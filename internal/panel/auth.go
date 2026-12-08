package panel

import (
	"cmp"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"errors"
	"net/http"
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
	// model.TokenRead while that key may only read, otherwise ""; currentSession sets it.
	scope model.TokenScope
	keyID int64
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
	token   *model.APIToken
	// audited is set once the handler wrote an audit entry, so a token's write call that
	// logged nothing of its own still gets one.
	audited atomic.Bool
}

func callerOf(ctx context.Context) *caller {
	c, _ := ctx.Value(ctxKey{}).(*caller)
	return c
}

// actor is how the audit log names the caller: "" for the admin's session.
func (c *caller) actor() string {
	if c == nil || c.token == nil {
		return ""
	}
	return "token:" + c.token.Name
}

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
		h(w, r.WithContext(context.WithValue(r.Context(), ctxKey{}, &caller{session: k})))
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

// stillAllowed looks at the limiter again for a handler that holds s.mu and is about to check a
// password. Requests that passed the first look while another one's password was being checked
// wait for the lock, and would otherwise each get a guess past the limit.
func (s *Server) stillAllowed(w http.ResponseWriter, ip string) bool {
	if wait := s.limiter.blocked(ip, s.now()); wait > 0 {
		s.writeRateLimited(w, wait)
		return false
	}
	return true
}

func (s *Server) postLogin(w http.ResponseWriter, r *http.Request) {
	ip := s.remoteIP(r)
	if wait := s.limiter.blocked(ip, s.now()); wait > 0 {
		s.writeRateLimited(w, wait)
		return
	}
	var in credentials
	if !decodeJSON(w, r, &in) {
		return
	}
	user, hash, exists, err := s.admin(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	userOK := subtle.ConstantTimeCompare([]byte(in.Username), []byte(user)) == 1
	pwOK := s.checkPassword(hash, in.Password)
	if !exists || !userOK || !pwOK {
		s.limiter.fail(ip, s.now())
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
		// The limiter is left alone: a wrong code still counts against this address.
		tok := s.newChallenge(hash)
		writeJSON(w, http.StatusOK, map[string]any{"totpRequired": true, "challenge": tok})
		return
	}
	s.limiter.reset(ip)
	s.startSession(w, r, hash)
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
	ip := s.remoteIP(r)
	if wait := s.limiter.blocked(ip, s.now()); wait > 0 {
		s.writeRateLimited(w, wait)
		return
	}
	var in struct {
		Challenge string `json:"challenge"`
		Code      string `json:"code"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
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
	s.authMu.Unlock()
	if !ok {
		writeErr(w, http.StatusUnauthorized, codeUnauthorized, "the sign-in has expired; enter the password again", "challenge")
		return
	}
	if !s.useTOTPCode(r.Context(), secret, in.Code) {
		s.limiter.fail(ip, s.now())
		s.authMu.Lock()
		if ch, ok := s.challenges[k]; ok {
			if ch.tries++; ch.tries >= challengeTries {
				delete(s.challenges, k)
			} else {
				s.challenges[k] = ch
			}
		}
		s.authMu.Unlock()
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
	s.limiter.reset(ip)
	s.startSession(w, r, hash)
	s.audit(r, "login.ok", user, "two-step")
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) postLogout(w http.ResponseWriter, r *http.Request) {
	if k, _, ok, _ := s.currentSession(r); ok {
		s.authMu.Lock()
		delete(s.sessions, k)
		s.authMu.Unlock()
		user, _, _, _ := s.admin(r.Context())
		s.audit(r, "logout", user, "")
	}
	http.SetCookie(w, &http.Cookie{
		Name: sessionCookie, Value: "", Path: "/", MaxAge: -1,
		HttpOnly: true, SameSite: http.SameSiteStrictMode, Secure: s.isHTTPS(r),
	})
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) putPassword(w http.ResponseWriter, r *http.Request) {
	ip := s.remoteIP(r)
	if wait := s.limiter.blocked(ip, s.now()); wait > 0 {
		s.writeRateLimited(w, wait)
		return
	}
	var in struct {
		Current string `json:"current"`
		New     string `json:"new"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	user, hash, _, err := s.admin(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	if !s.stillAllowed(w, ip) {
		return
	}
	if !s.checkPassword(hash, in.Current) {
		s.limiter.fail(ip, s.now())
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

// loginLimiter locks an IP out for loginLockout after loginMaxFailures failures within that window.
type loginLimiter struct {
	mu sync.Mutex
	m  map[string]*attempts
}

type attempts struct {
	fails int
	last  time.Time
	until time.Time
}

const limiterSweepAt = 4096

func newLoginLimiter() *loginLimiter { return &loginLimiter{m: map[string]*attempts{}} }

func (l *loginLimiter) blocked(ip string, now time.Time) time.Duration {
	l.mu.Lock()
	defer l.mu.Unlock()
	if a, tracked := l.m[ip]; tracked {
		if now.Before(a.until) {
			return a.until.Sub(now)
		}
		return 0
	}
	// Once the table is full further source addresses share the empty key rather than
	// either growing memory without bound or bypassing the throttle untracked. An address
	// that already has its own entry keeps it instead of inheriting the flood's lockout.
	if a := l.m[""]; a != nil && now.Before(a.until) {
		return a.until.Sub(now)
	}
	return 0
}

func (l *loginLimiter) fail(ip string, now time.Time) {
	l.mu.Lock()
	defer l.mu.Unlock()
	if len(l.m) >= limiterSweepAt {
		for k, a := range l.m {
			if now.Sub(a.last) > loginLockout && !now.Before(a.until) {
				delete(l.m, k)
			}
		}
	}
	a := l.m[ip]
	if a == nil && len(l.m) >= limiterSweepAt-1 {
		// Leave one slot for this shared bucket, keeping the table at the cap. A flood of
		// spoofed or botnet addresses then throttles itself collectively instead of evicting
		// the protection or allocating one entry per address.
		ip = ""
		a = l.m[ip]
	}
	if a == nil || now.Sub(a.last) > loginLockout {
		a = &attempts{}
		l.m[ip] = a
	}
	a.fails++
	a.last = now
	if a.fails >= loginMaxFailures {
		a.fails = 0
		a.until = now.Add(loginLockout)
	}
}

func (l *loginLimiter) reset(ip string) {
	l.mu.Lock()
	delete(l.m, ip)
	l.mu.Unlock()
}
