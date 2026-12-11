package panel

import (
	"cmp"
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"net/http"
	"net/netip"
	"slices"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"
	"unicode"
	"unicode/utf8"

	"golang.org/x/crypto/bcrypt"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/store"
)

const (
	settingAdminUser = "admin.username"
	settingAdminHash = "admin.passwordHash"
	minPasswordRunes = 10
	// bcrypt ignores everything past 72 bytes, so longer passwords would silently be truncated.
	maxPasswordBytes = 72
	maxNameRunes     = 64
)

type session struct {
	expires time.Time
	// cred is credTag of the password hash the session was opened under.
	cred [32]byte
	// keyID is the login key the session was opened with, 0 for the password. scope is
	// model.TokenRead while that key may only read, otherwise "", and keyName is the key's
	// name; currentSession sets both.
	scope   model.TokenScope
	keyID   int64
	keyName string
	// opened numbers the sessions in the order they opened, so a key's oldest can be ended.
	opened uint64
}

// credTag identifies a stored password hash. Sessions live in this process's memory, but the
// password can also be replaced from outside it by `mintyx reset-password`; checking the tag
// against the stored hash on every request ends the old sessions in that case too.
func credTag(hash []byte) [32]byte { return sha256.Sum256(hash) }

type ctxKey struct{}

// caller is who sent a request that passed auth: the admin's session, or a script's API token.
type caller struct {
	session [32]byte
	// key names the login key that opened the session, "" for the password.
	key   string
	scope model.TokenScope
	token *model.APIToken
	// audited is set once the handler wrote an audit entry, so a token's write call that
	// logged nothing of its own still gets one.
	audited atomic.Bool
}

func callerOf(ctx context.Context) *caller {
	c, _ := ctx.Value(ctxKey{}).(*caller)
	return c
}

// actor is how the audit log names the caller: "" for a session opened with the password,
// "key:NAME" for one login key NAME opened, "token:NAME" for a call with API token NAME.
func (c *caller) actor() string {
	switch {
	case c == nil:
		return ""
	case c.token != nil:
		return "token:" + c.token.Name
	case c.key != "":
		return keyActor(c.key)
	}
	return ""
}

func keyActor(name string) string { return "key:" + name }

func newToken() string {
	var b [32]byte
	_, _ = rand.Read(b[:])
	return base64.RawURLEncoding.EncodeToString(b[:])
}

// Sessions are keyed by the token's hash so lookups never compare the secret itself.
func tokenKey(tok string) [32]byte { return sha256.Sum256([]byte(tok)) }

// startSession signs the request's sender in; hash is the password hash they just proved.
func (s *Server) startSession(w http.ResponseWriter, r *http.Request, hash []byte) {
	s.openSession(w, r, sessionTTL, session{cred: credTag(hash)})
}

// openSession stores se, valid for ttl from now, and sets its cookie; it returns when it expires.
// A login key keeps its maxKeySessions newest sessions: opening another ends its oldest.
func (s *Server) openSession(w http.ResponseWriter, r *http.Request, ttl time.Duration, se session) time.Time {
	tok := newToken()
	now := s.now()
	se.expires = now.Add(ttl)
	s.authMu.Lock()
	s.sessionsOpened++
	se.opened = s.sessionsOpened
	var sameKey [][32]byte
	for k, old := range s.sessions {
		switch {
		case !now.Before(old.expires):
			delete(s.sessions, k)
		case se.keyID != 0 && old.keyID == se.keyID:
			sameKey = append(sameKey, k)
		}
	}
	if extra := len(sameKey) + 1 - maxKeySessions; extra > 0 {
		slices.SortFunc(sameKey, func(a, b [32]byte) int { return cmp.Compare(s.sessions[a].opened, s.sessions[b].opened) })
		for _, k := range sameKey[:extra] {
			delete(s.sessions, k)
		}
	}
	s.sessions[tokenKey(tok)] = se
	s.authMu.Unlock()
	http.SetCookie(w, &http.Cookie{
		Name: sessionCookie, Value: tok, Path: "/", MaxAge: int(ttl / time.Second),
		HttpOnly: true, SameSite: http.SameSiteStrictMode, Secure: s.isHTTPS(r),
	})
	return se.expires
}

// currentSession finds the request's session. It is valid while unexpired and opened under
// the password that is stored now; a login key's session also while the key is stored, with
// the scope stored for it now.
func (s *Server) currentSession(r *http.Request) ([32]byte, session, bool, error) {
	c, err := r.Cookie(sessionCookie)
	if err != nil || c.Value == "" {
		return [32]byte{}, session{}, false, nil
	}
	_, hash, exists, err := s.admin(r.Context())
	if err != nil {
		return [32]byte{}, session{}, false, err
	}
	k := tokenKey(c.Value)
	s.authMu.Lock()
	se, ok := s.sessions[k]
	if ok && !s.now().Before(se.expires) {
		delete(s.sessions, k)
		ok = false
	}
	s.authMu.Unlock()
	// Not deleted on a mismatch: putPassword may have stored the new hash and not yet
	// re-tagged the session that made the change.
	if !ok || !exists || se.cred != credTag(hash) {
		return k, session{}, false, nil
	}
	if se.keyID == 0 {
		return k, se, true, nil
	}
	// Asked every time: a sign-in can store its session just after its key was deleted or
	// narrowed, and `mintyx reset-password` removes keys from another process.
	key, err := s.st.LoginKeyByID(r.Context(), se.keyID)
	if errors.Is(err, store.ErrNotFound) {
		s.authMu.Lock()
		delete(s.sessions, k)
		s.authMu.Unlock()
		return k, session{}, false, nil
	}
	if err != nil {
		return k, session{}, false, err
	}
	if key.Scope == model.TokenRead {
		se.scope = model.TokenRead
	}
	se.keyName = key.Name
	return k, se, true, nil
}

// authed lets in the admin's session and API tokens; a read-only token only for reads.
func (s *Server) authed(h http.HandlerFunc) http.HandlerFunc { return s.auth(h, true) }

// sessionOnly lets in the admin's session alone: the password, two-step sign-in and the
// tokens themselves are not for scripts.
func (s *Server) sessionOnly(h http.HandlerFunc) http.HandlerFunc { return s.auth(h, false) }

func (s *Server) auth(h http.HandlerFunc, tokens bool) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		// A request that carries a token is judged by it alone, never by a cookie it also has.
		if tok, ok := bearerToken(r); ok {
			s.tokenCall(w, r, tok, tokens, h)
			return
		}
		k, se, ok, err := s.currentSession(r)
		if err != nil {
			s.writeFail(w, err)
			return
		}
		if !ok {
			writeErr(w, http.StatusUnauthorized, codeUnauthorized, "login required", "")
			return
		}
		if se.scope == model.TokenRead && !safeMethod(r.Method) {
			writeErr(w, http.StatusForbidden, codeForbidden, "this sign-in may only read; sign in with a key that may write", "scope")
			return
		}
		h(w, r.WithContext(context.WithValue(r.Context(), ctxKey{}, &caller{session: k, key: se.keyName, scope: se.scope})))
	}
}

func (s *Server) admin(ctx context.Context) (user string, hash []byte, ok bool, err error) {
	h, found, err := s.st.GetSetting(ctx, settingAdminHash)
	if err != nil || !found {
		return "", nil, false, err
	}
	u, _, err := s.st.GetSetting(ctx, settingAdminUser)
	if err != nil {
		return "", nil, false, err
	}
	return u, []byte(h), true, nil
}

func (s *Server) getSession(w http.ResponseWriter, r *http.Request) {
	user, _, exists, err := s.admin(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	_, _, ok, err := s.currentSession(r)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	var name *string
	if ok && exists {
		name = &user
	}
	writeJSON(w, http.StatusOK, map[string]any{"needsSetup": !exists, "username": name})
}

type credentials struct {
	Username string `json:"username"`
	Password string `json:"password"`
}

// loginChallenge is a sign-in whose password was right and whose two-step code is still due.
type loginChallenge struct {
	expires time.Time
	cred    [32]byte
	tries   int
}

func validateName(field, v string) error {
	if v == "" {
		return invalid(field, field+" is required")
	}
	if utf8.RuneCountInString(v) > maxNameRunes {
		return invalid(field, field+" is too long")
	}
	if strings.IndexFunc(v, unicode.IsControl) >= 0 {
		return invalid(field, field+" contains control characters")
	}
	return nil
}

func validatePassword(field, pw string) error {
	if utf8.RuneCountInString(pw) < minPasswordRunes {
		return invalid(field, "password must be at least 10 characters")
	}
	if len(pw) > maxPasswordBytes {
		return invalid(field, "password must be at most 72 bytes")
	}
	return nil
}

// postSetup creates the admin, for whoever gives the setup key (see setupkey.go).
func (s *Server) postSetup(w http.ResponseWriter, r *http.Request) {
	var in struct {
		credentials
		SetupKey string `json:"setupKey"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	in.Username = strings.TrimSpace(in.Username)
	s.mu.Lock()
	defer s.mu.Unlock()
	_, _, exists, err := s.admin(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	if exists {
		writeErr(w, http.StatusConflict, codeConflict, "the admin account already exists", "")
		return
	}
	// Not counted against the address like a wrong password: nobody guesses 130 random bits,
	// and other users of the server share 127.0.0.1 with the deployer.
	if !s.setupKeyMatches(in.SetupKey) {
		s.writeFail(w, invalid("setupKey", "the setup key is missing or wrong; it is in the file "+SetupKeyFileName+" in the panel's data directory"))
		return
	}
	if err := errors.Join(validateName("username", in.Username), validatePassword("password", in.Password)); err != nil {
		s.writeFail(w, err)
		return
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(in.Password), s.bcryptCost)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	// The hash is written last: its presence is what marks setup as done.
	if err := s.st.SetSetting(r.Context(), settingAdminUser, in.Username); err != nil {
		s.writeFail(w, err)
		return
	}
	if err := s.st.SetSetting(r.Context(), settingAdminHash, string(hash)); err != nil {
		s.writeFail(w, err)
		return
	}
	s.dropSetupKey()
	s.startSession(w, r, hash)
	s.vouch(w, r)
	s.audit(r, "setup", in.Username, "")
	w.WriteHeader(http.StatusNoContent)
}

// checkPassword runs bcrypt even when there is no admin, so timing does not reveal whether setup happened.
func (s *Server) checkPassword(hash []byte, pw string) bool {
	if hash == nil {
		s.dummyOnce.Do(func() {
			s.dummyHash, _ = bcrypt.GenerateFromPassword([]byte("mintyx-no-admin-yet"), s.bcryptCost)
		})
		_ = bcrypt.CompareHashAndPassword(s.dummyHash, []byte(pw))
		return false
	}
	return bcrypt.CompareHashAndPassword(hash, []byte(pw)) == nil
}

func (s *Server) writeRateLimited(w http.ResponseWriter, wait time.Duration) {
	w.Header().Set("Retry-After", strconv.Itoa(int(wait.Seconds()+1)))
	writeErr(w, http.StatusTooManyRequests, codeRateLimited, "too many failed attempts, try again later", "")
}

func (s *Server) postLogin(w http.ResponseWriter, r *http.Request) {
	var in credentials
	if !decodeJSON(w, r, &in) {
		return
	}
	at := s.admit(w, r)
	if at == nil {
		return
	}
	defer at.finish()
	user, hash, exists, err := s.admin(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	userOK := subtle.ConstantTimeCompare([]byte(in.Username), []byte(user)) == 1
	pwOK := s.checkPassword(hash, in.Password)
	if !exists || !userOK || !pwOK {
		at.failed()
		// A user name that is not the admin's stays out of the log: it may be the password,
		// typed into the wrong box.
		target, detail := user, ""
		if !userOK {
			target, detail = "", "unknown user name"
		}
		s.audit(r, "login.fail", target, detail)
		writeErr(w, http.StatusUnauthorized, codeUnauthorized, "wrong username or password", "")
		return
	}
	secret, err := s.totpSecret(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	if secret != "" {
		// Neither failed nor passed: a wrong code still counts against this source.
		tok := s.newChallenge(hash)
		writeJSON(w, http.StatusOK, map[string]any{"totpRequired": true, "challenge": tok})
		return
	}
	at.passed()
	s.startSession(w, r, hash)
	s.vouch(w, r)
	s.audit(r, "login.ok", user, "")
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) newChallenge(hash []byte) string {
	tok := newToken()
	now := s.now()
	s.authMu.Lock()
	defer s.authMu.Unlock()
	for k, c := range s.challenges {
		if !now.Before(c.expires) {
			delete(s.challenges, k)
		}
	}
	s.challenges[tokenKey(tok)] = loginChallenge{expires: now.Add(challengeTTL), cred: credTag(hash)}
	return tok
}

// postLoginTOTP is the second step of signing in: the code from the authenticator app.
func (s *Server) postLoginTOTP(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Challenge string `json:"challenge"`
		Code      string `json:"code"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	at := s.admit(w, r)
	if at == nil {
		return
	}
	defer at.finish()
	user, hash, exists, err := s.admin(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	secret, err := s.totpSecret(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	k := tokenKey(in.Challenge)
	now := s.now()
	s.authMu.Lock()
	ch, ok := s.challenges[k]
	// The challenge ends with the password it was opened under, and when two-step sign-in was
	// turned off meanwhile: the password alone is then the way in.
	if ok && (!now.Before(ch.expires) || !exists || ch.cred != credTag(hash) || secret == "") {
		delete(s.challenges, k)
		ok = false
	}
	// A try counts from when it starts, as wrong passwords do, so codes sent at once get no more
	// tries than codes sent in turn.
	if ok && ch.tries >= challengeTries {
		ok = false
	} else if ok {
		ch.tries++
		s.challenges[k] = ch
	}
	s.authMu.Unlock()
	if !ok {
		writeErr(w, http.StatusUnauthorized, codeUnauthorized, "the sign-in has expired; enter the password again", "challenge")
		return
	}
	if !s.useTOTPCode(r.Context(), secret, in.Code) {
		at.failed()
		if ch.tries >= challengeTries {
			s.authMu.Lock()
			delete(s.challenges, k)
			s.authMu.Unlock()
		}
		s.audit(r, "login.fail", user, "wrong two-step code")
		writeErr(w, http.StatusUnauthorized, codeUnauthorized, "wrong code", "code")
		return
	}
	s.authMu.Lock()
	_, still := s.challenges[k]
	delete(s.challenges, k)
	s.authMu.Unlock()
	if !still {
		// Another request with the same challenge got there first.
		writeErr(w, http.StatusUnauthorized, codeUnauthorized, "the sign-in has expired; enter the password again", "challenge")
		return
	}
	at.passed()
	s.startSession(w, r, hash)
	s.vouch(w, r)
	s.audit(r, "login.ok", user, "two-step")
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) postLogout(w http.ResponseWriter, r *http.Request) {
	if k, se, ok, _ := s.currentSession(r); ok {
		s.authMu.Lock()
		delete(s.sessions, k)
		s.authMu.Unlock()
		user, _, _, _ := s.admin(r.Context())
		s.auditAs(r, (&caller{key: se.keyName}).actor(), "logout", user, "")
	}
	http.SetCookie(w, &http.Cookie{
		Name: sessionCookie, Value: "", Path: "/", MaxAge: -1,
		HttpOnly: true, SameSite: http.SameSiteStrictMode, Secure: s.isHTTPS(r),
	})
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) putPassword(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Current string `json:"current"`
		New     string `json:"new"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	at := s.admit(w, r)
	if at == nil {
		return
	}
	defer at.finish()
	s.mu.Lock()
	defer s.mu.Unlock()
	user, hash, _, err := s.admin(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	if !s.checkPassword(hash, in.Current) {
		at.failed()
		s.writeFail(w, invalid("current", "current password is wrong"))
		return
	}
	if err := validatePassword("new", in.New); err != nil {
		s.writeFail(w, err)
		return
	}
	newHash, err := bcrypt.GenerateFromPassword([]byte(in.New), s.bcryptCost)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	if err := s.st.SetSetting(r.Context(), settingAdminHash, string(newHash)); err != nil {
		s.writeFail(w, err)
		return
	}
	s.endOtherSessions(r, newHash)
	s.audit(r, "password.change", user, "")
	w.WriteHeader(http.StatusNoContent)
}

// endOtherSessions signs out every session but the request's own, which is re-tagged with
// hash, the password hash now stored. A login key's session ends with the password it was
// opened under, its own too. Unfinished two-step sign-ins end as well.
func (s *Server) endOtherSessions(r *http.Request, hash []byte) {
	var keep [32]byte
	if c := callerOf(r.Context()); c != nil {
		keep = c.session
	}
	s.authMu.Lock()
	defer s.authMu.Unlock()
	for k, se := range s.sessions {
		if k != keep || se.keyID != 0 && se.cred != credTag(hash) {
			delete(s.sessions, k)
			continue
		}
		se.cred = credTag(hash)
		s.sessions[k] = se
	}
	clear(s.challenges)
}

func truncateRunes(v string, n int) string {
	if utf8.RuneCountInString(v) <= n {
		return v
	}
	return string([]rune(v)[:n])
}

// limitSource is what a sign-in attempt counts against: a browser the panel vouches for, or else
// the address the attempt came from.
type limitSource struct {
	key string
	// vouched is set for a browser that signed in with the password before; see loginLimiter.
	vouched bool
}

// addrSource is the source an attempt from ip counts as: the address itself for IPv4, its /64
// for IPv6, since whoever has one address of a /64 can usually send from all of them.
func addrSource(ip string) limitSource {
	a, err := netip.ParseAddr(ip)
	if err != nil {
		return limitSource{key: ip}
	}
	if a = a.Unmap().WithZone(""); a.Is4() {
		return limitSource{key: a.String()}
	}
	return limitSource{key: netip.PrefixFrom(a, 64).Masked().String()}
}

// checkOutcome is how a check the limiter let go ahead ended.
type checkOutcome int

const (
	// checkUndecided counts for nothing: the check could not be made, or the password was right
	// and the two-step code is still due.
	checkUndecided checkOutcome = iota
	checkFailed
	// checkPassed proved the password: the source's failures are forgotten.
	checkPassed
)

const (
	// loginMaxSharedFailures is how many failures the sources the panel does not vouch for may
	// have between them in any loginLockout.
	loginMaxSharedFailures = 50
	// limiterBusyWait is what a source waits while its checks still running could use up what
	// it may fail.
	limiterBusyWait = time.Second
	limiterSweepAt  = 4096
)

// loginLimiter throttles password checks; another one throttles failed key sign-ins.
//
// A source may fail loginMaxFailures times in a row, each within loginLockout of the one before,
// and then waits out loginLockout. A check counts as failed from the moment it starts until it
// is done, so sending many at once gets no more checked than sending them one by one. Sources
// the panel does not vouch for also share one count: together they may fail
// loginMaxSharedFailures times in any loginLockout, so a new address for every guess gains
// nothing either. A browser the panel vouches for is held to its own count alone: neither a
// flood from other addresses nor failures sent from its own address keep it out.
//
// The table stays small without a cap: an address is in it only for a failure in the shared
// count or a check still running, and a vouched browser only after signing in with the password.
type loginLimiter struct {
	mu sync.Mutex
	m  map[string]*attempts
	// shared are the times unvouched sources failed in the last loginLockout, oldest first;
	// sharedChecking counts their checks still running.
	shared         []time.Time
	sharedChecking int
}

type attempts struct {
	fails    int
	checking int
	last     time.Time
	until    time.Time
}

func newLoginLimiter() *loginLimiter { return &loginLimiter{m: map[string]*attempts{}} }

// idle says whether a source has nothing left to remember.
func (a *attempts) idle(now time.Time) bool {
	return a.checking == 0 && !now.Before(a.until) && (a.fails == 0 || now.Sub(a.last) > loginLockout)
}

// take lets a check from src go ahead, counting it as failed until done is called for it, or
// says how long src must wait.
func (l *loginLimiter) take(src limitSource, now time.Time) time.Duration {
	l.mu.Lock()
	defer l.mu.Unlock()
	if wait := l.waitLocked(src, now); wait > 0 {
		return wait
	}
	l.entryLocked(src, now).checking++
	if !src.vouched {
		l.sharedChecking++
	}
	return 0
}

// done ends a check take let go ahead.
func (l *loginLimiter) done(src limitSource, now time.Time, outcome checkOutcome) {
	l.mu.Lock()
	defer l.mu.Unlock()
	if !src.vouched && l.sharedChecking > 0 {
		l.sharedChecking--
	}
	a := l.m[src.key]
	if a != nil && a.checking > 0 {
		a.checking--
	}
	switch {
	case outcome == checkFailed:
		l.failLocked(src, now)
		return
	case a == nil:
		return
	case outcome == checkPassed:
		a.fails, a.until = 0, time.Time{}
	}
	if a.idle(now) {
		delete(l.m, src.key)
	}
}

func (l *loginLimiter) waitLocked(src limitSource, now time.Time) time.Duration {
	if a := l.m[src.key]; a != nil {
		if now.Before(a.until) {
			return a.until.Sub(now)
		}
		if a.fails > 0 && now.Sub(a.last) > loginLockout {
			a.fails = 0
		}
		if a.fails+a.checking >= loginMaxFailures {
			return limiterBusyWait
		}
	}
	if src.vouched {
		return 0
	}
	l.expireLocked(now)
	if len(l.shared)+l.sharedChecking < loginMaxSharedFailures {
		return 0
	}
	if len(l.shared) == 0 {
		return limiterBusyWait
	}
	return l.shared[0].Add(loginLockout).Sub(now)
}

func (l *loginLimiter) entryLocked(src limitSource, now time.Time) *attempts {
	a := l.m[src.key]
	if a == nil {
		if len(l.m) >= limiterSweepAt {
			for k, old := range l.m {
				if old.idle(now) {
					delete(l.m, k)
				}
			}
		}
		a = &attempts{}
		l.m[src.key] = a
	}
	return a
}

func (l *loginLimiter) failLocked(src limitSource, now time.Time) {
	a := l.entryLocked(src, now)
	if now.Sub(a.last) > loginLockout {
		a.fails = 0
	}
	a.fails++
	a.last = now
	if a.fails >= loginMaxFailures {
		a.fails = 0
		a.until = now.Add(loginLockout)
	}
	if !src.vouched {
		l.expireLocked(now)
		l.shared = append(l.shared, now)
		if extra := len(l.shared) - loginMaxSharedFailures; extra > 0 {
			l.shared = l.shared[extra:]
		}
	}
}

// expireLocked forgets the shared failures older than loginLockout.
func (l *loginLimiter) expireLocked(now time.Time) {
	i := 0
	for i < len(l.shared) && !now.Before(l.shared[i].Add(loginLockout)) {
		i++
	}
	l.shared = l.shared[i:]
}

// confirmPassword checks the password a change that makes lasting credentials came with, so a
// session left open, or one a lost device's key opened, cannot make credentials of its own. It
// answers and returns false when the change must not go ahead. A missing password can never be
// right and is not counted, so trying with a client from before, which sends none, locks nobody
// out; a wrong one counts like a failed sign-in.
func (s *Server) confirmPassword(w http.ResponseWriter, r *http.Request, password string) bool {
	if password == "" {
		s.writeFail(w, invalid("password", "password is required"))
		return false
	}
	at := s.admit(w, r)
	if at == nil {
		return false
	}
	defer at.finish()
	_, hash, _, err := s.admin(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return false
	}
	if !s.checkPassword(hash, password) {
		at.failed()
		s.writeFail(w, invalid("password", "password is wrong"))
		return false
	}
	at.passed()
	return true
}

// attempt is a password check the limiter let go ahead. The handler marks how it went, and
// finish, deferred, tells the limiter.
type attempt struct {
	s       *Server
	src     limitSource
	outcome checkOutcome
}

// admit lets a password check from r go ahead, or answers 429 and returns nil.
func (s *Server) admit(w http.ResponseWriter, r *http.Request) *attempt {
	src := s.loginSource(r)
	if wait := s.limiter.take(src, s.now()); wait > 0 {
		s.writeRateLimited(w, wait)
		return nil
	}
	return &attempt{s: s, src: src}
}

func (a *attempt) failed() { a.outcome = checkFailed }
func (a *attempt) passed() { a.outcome = checkPassed }
func (a *attempt) finish() { a.s.limiter.done(a.src, a.s.now(), a.outcome) }

// loginSource is what a sign-in attempt from r counts against.
func (s *Server) loginSource(r *http.Request) limitSource {
	if id, ok := s.deviceOf(r); ok {
		return limitSource{key: "device " + id, vouched: true}
	}
	return addrSource(s.remoteIP(r))
}

const (
	deviceCookie = "mintyx_device"
	// deviceTTL is how long a browser stays known after it last signed in with the password.
	deviceTTL      = 365 * 24 * time.Hour
	deviceIDBytes  = 16
	deviceMACBytes = 16
	// settingDeviceKey keeps the key device cookies are signed with, so they outlast a restart.
	settingDeviceKey = "admin.deviceKey"
)

// loadDeviceKey reads the key device cookies are signed with, making it the first time.
func (s *Server) loadDeviceKey(ctx context.Context) error {
	v, found, err := s.st.GetSetting(ctx, settingDeviceKey)
	if err != nil {
		return err
	}
	if b, err := base64.StdEncoding.DecodeString(v); found && err == nil && len(b) == len(s.deviceKey) {
		copy(s.deviceKey[:], b)
		return nil
	}
	_, _ = rand.Read(s.deviceKey[:])
	return s.st.SetSetting(ctx, settingDeviceKey, base64.StdEncoding.EncodeToString(s.deviceKey[:]))
}

func (s *Server) deviceMAC(id []byte) []byte {
	m := hmac.New(sha256.New, s.deviceKey[:])
	m.Write([]byte("mintyx device\n"))
	m.Write(id)
	return m.Sum(nil)[:deviceMACBytes]
}

// deviceID is the id in r's device cookie when the panel made the cookie.
func (s *Server) deviceID(r *http.Request) ([]byte, bool) {
	c, err := r.Cookie(deviceCookie)
	if err != nil {
		return nil, false
	}
	b, err := base64.RawURLEncoding.Strict().DecodeString(c.Value)
	if err != nil || len(b) != deviceIDBytes+deviceMACBytes {
		return nil, false
	}
	id := b[:deviceIDBytes]
	return id, hmac.Equal(s.deviceMAC(id), b[deviceIDBytes:])
}

// deviceOf names the browser r came from, when it is one the panel vouches for.
func (s *Server) deviceOf(r *http.Request) (string, bool) {
	id, ok := s.deviceID(r)
	return hex.EncodeToString(id), ok
}

// vouch gives the browser that just signed in with the password a cookie that tells it apart
// from everyone else at its address the next time it signs in. It is no credential: it only
// gives the browser its own count of failures. A browser vouched for already keeps its id.
func (s *Server) vouch(w http.ResponseWriter, r *http.Request) {
	id, ok := s.deviceID(r)
	if !ok {
		id = make([]byte, deviceIDBytes)
		_, _ = rand.Read(id)
	}
	http.SetCookie(w, &http.Cookie{
		Name: deviceCookie, Value: base64.RawURLEncoding.EncodeToString(append(id[:deviceIDBytes:deviceIDBytes], s.deviceMAC(id)...)),
		Path: "/", MaxAge: int(deviceTTL / time.Second),
		HttpOnly: true, SameSite: http.SameSiteStrictMode, Secure: s.isHTTPS(r),
	})
}
