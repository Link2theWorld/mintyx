package panel

import (
	"context"
	"crypto/ecdsa"
	"crypto/ed25519"
	"crypto/elliptic"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"errors"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/store"
)

const (
	maxLoginKeys = 20
	// maxKeyExchange is how many keys one API token may be exchanged for: a device's everyday
	// key and its hardware key, with room to spare.
	maxKeyExchange = 4
	// keyChallengeTTL leaves a hardware key time to ask its owner.
	keyChallengeTTL = 5 * time.Minute
	// keyChallengeBody is what a challenge says before its HMAC: when it expires, in Unix
	// nanoseconds, and 16 random bytes.
	keyChallengeBody = 8 + 16
	// A hardware key asks its owner each time it signs, so its session is short: one touch
	// covers a few minutes of changes. Any other key signs by itself and comes back for more.
	keySessionTTL      = 24 * time.Hour
	hardwareSessionTTL = 5 * time.Minute
	// maxKeySessions is how many sessions one key keeps; signing in again ends its oldest.
	// Myntra shares one session per key, so the cap is for a stolen key signing in over and
	// over, which would otherwise fill the panel's memory with sessions.
	maxKeySessions = 8
	// A key signs in at most maxKeySignIns times in keySignInWindow; more get 429. Myntra signs
	// in once per session, and again when a scope change ends it, so only a stolen key gets
	// there, and what its sign-ins leave behind, a used challenge and a login.ok entry each,
	// stays bounded. The window is no shorter than a challenge lives, so a used challenge is
	// remembered until it has expired.
	maxKeySignIns   = 20
	keySignInWindow = keyChallengeTTL
	// loginKeyMessage is what a key signs, followed by the challenge. It keeps a login
	// signature from meaning anything else the key might sign.
	loginKeyMessage = "mintyx login key\n"
)

var errTooManyLoginKeys = errors.New("there are already 20 login keys; remove some first")

type loginKeyDTO struct {
	ID        int64                   `json:"id"`
	Name      string                  `json:"name"`
	Algorithm model.LoginKeyAlgorithm `json:"algorithm"`
	Hardware  bool                    `json:"hardware"`
	Scope     model.TokenScope        `json:"scope"`
	// PublicKey is the key as stored: standard base64, padded, of the bytes it was sent as. A
	// device finds its own keys by it.
	PublicKey  string     `json:"publicKey"`
	CreatedAt  time.Time  `json:"createdAt"`
	LastUsedAt *time.Time `json:"lastUsedAt"`
}

func toLoginKeyDTO(k model.LoginKey) loginKeyDTO {
	return loginKeyDTO{ID: k.ID, Name: k.Name, Algorithm: k.Algorithm, Hardware: k.Hardware, Scope: k.Scope,
		PublicKey: k.PublicKey, CreatedAt: k.CreatedAt, LastUsedAt: k.LastUsedAt}
}

type loginKeyInput struct {
	Name      string                  `json:"name"`
	Algorithm model.LoginKeyAlgorithm `json:"algorithm"`
	Hardware  bool                    `json:"hardware"`
	Scope     model.TokenScope        `json:"scope"`
	PublicKey string                  `json:"publicKey"`
}

// key checks in and gives the key to store, its public key in standard base64.
func (in loginKeyInput) key() (*model.LoginKey, error) {
	name := strings.TrimSpace(in.Name)
	if err := validateName("name", name); err != nil {
		return nil, err
	}
	if in.Scope != model.TokenRead && in.Scope != model.TokenWrite {
		return nil, invalid("scope", `scope must be "read" or "write"`)
	}
	raw, err := base64.StdEncoding.DecodeString(in.PublicKey)
	if err != nil {
		return nil, invalid("publicKey", "publicKey is not base64")
	}
	switch in.Algorithm {
	case model.LoginKeyEd25519:
		if len(raw) != ed25519.PublicKeySize {
			return nil, invalid("publicKey", "an Ed25519 public key is 32 bytes")
		}
	case model.LoginKeyP256:
		if _, err := ecdsa.ParseUncompressedPublicKey(elliptic.P256(), raw); err != nil {
			return nil, invalid("publicKey", "not an uncompressed P-256 point")
		}
	default:
		return nil, invalid("algorithm", `algorithm must be "ed25519" or "p256"`)
	}
	return &model.LoginKey{Name: name, Algorithm: in.Algorithm, Hardware: in.Hardware, Scope: in.Scope,
		PublicKey: base64.StdEncoding.EncodeToString(raw)}, nil
}

// verifyLoginKey says whether sig, base64, is k's signature of the login message for challenge.
func verifyLoginKey(k model.LoginKey, challenge, sig string) bool {
	pub, err := base64.StdEncoding.DecodeString(k.PublicKey)
	if err != nil {
		return false
	}
	raw, err := base64.StdEncoding.DecodeString(sig)
	if err != nil {
		return false
	}
	msg := []byte(loginKeyMessage + challenge)
	switch k.Algorithm {
	case model.LoginKeyEd25519:
		return len(pub) == ed25519.PublicKeySize && ed25519.Verify(pub, msg, raw)
	case model.LoginKeyP256:
		pk, err := ecdsa.ParseUncompressedPublicKey(elliptic.P256(), pub)
		if err != nil {
			return false
		}
		digest := sha256.Sum256(msg)
		return ecdsa.VerifyASN1(pk, digest[:], raw)
	}
	return false
}

// newKeyChallenge makes a challenge for a login key to sign, expiring keyChallengeTTL after now.
// It carries its own HMAC instead of being stored, so asking for any number keeps nobody out.
func (s *Server) newKeyChallenge(now time.Time) string {
	b := make([]byte, keyChallengeBody, keyChallengeBody+sha256.Size)
	binary.BigEndian.PutUint64(b, uint64(now.Add(keyChallengeTTL).UnixNano()))
	_, _ = rand.Read(b[8:])
	mac := hmac.New(sha256.New, s.keyChallengeKey[:])
	mac.Write(b)
	return base64.RawURLEncoding.EncodeToString(mac.Sum(b))
}

// keyChallengeExpiry says when ch expires, or false when this panel did not make it.
func (s *Server) keyChallengeExpiry(ch string) (time.Time, bool) {
	b, err := base64.RawURLEncoding.Strict().DecodeString(ch)
	if err != nil || len(b) != keyChallengeBody+sha256.Size {
		return time.Time{}, false
	}
	mac := hmac.New(sha256.New, s.keyChallengeKey[:])
	mac.Write(b[:keyChallengeBody])
	if !hmac.Equal(mac.Sum(nil), b[keyChallengeBody:]) {
		return time.Time{}, false
	}
	return time.Unix(0, int64(binary.BigEndian.Uint64(b))), true
}

// usedKeyChallenge is a challenge that signed login key keyID in, at at.
type usedKeyChallenge struct {
	keyID int64
	at    time.Time
}

// useKeyChallenge records that ch, good until expires, signed key id in. It says false if ch
// has expired or signed someone in already. When the key has signed in maxKeySignIns times in
// the last keySignInWindow it records nothing and says how long until it may again. Each key
// keeps at most maxKeySignIns entries, so going over them all stays cheap.
func (s *Server) useKeyChallenge(ch string, expires time.Time, id int64) (ok bool, wait time.Duration) {
	k := tokenKey(ch)
	now := s.now()
	s.authMu.Lock()
	defer s.authMu.Unlock()
	if _, used := s.usedKeyChallenges[k]; used || !now.Before(expires) {
		return false, 0
	}
	n, oldest := 0, now
	for old, u := range s.usedKeyChallenges {
		switch {
		case !now.Before(u.at.Add(keySignInWindow)):
			delete(s.usedKeyChallenges, old)
		case u.keyID == id:
			n++
			if u.at.Before(oldest) {
				oldest = u.at
			}
		}
	}
	if n >= maxKeySignIns {
		return false, oldest.Add(keySignInWindow).Sub(now)
	}
	s.usedKeyChallenges[k] = usedKeyChallenge{keyID: id, at: now}
	return true, 0
}

// postLoginKeyChallenge is not throttled: a challenge costs an HMAC and is stored nowhere, and
// only a key the panel knows can sign in with it. Throttling it would let failures elsewhere
// keep the admin's keys out.
func (s *Server) postLoginKeyChallenge(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{"challenge": s.newKeyChallenge(s.now())})
}

// postLoginWithKey signs in with a challenge signed by a login key. A challenge signs in once;
// only the challenges that did are remembered, so nobody without a key can add to them.
func (s *Server) postLoginWithKey(w http.ResponseWriter, r *http.Request) {
	var in struct {
		PublicKey string `json:"publicKey"`
		Challenge string `json:"challenge"`
		Signature string `json:"signature"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	expires, ok := s.keyChallengeExpiry(in.Challenge)
	if !ok || !s.now().Before(expires) {
		writeErr(w, http.StatusUnauthorized, codeUnauthorized, "the challenge has expired; ask for a new one", "challenge")
		return
	}
	user, hash, exists, err := s.admin(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	key, err := s.st.LoginKeyByPublicKey(r.Context(), in.PublicKey)
	if err != nil && !errors.Is(err, store.ErrNotFound) {
		s.writeFail(w, err)
		return
	}
	if err != nil || !exists || !verifyLoginKey(key, in.Challenge, in.Signature) {
		s.keySignInFailed(w, r, user)
		return
	}
	ok, wait := s.useKeyChallenge(in.Challenge, expires, key.ID)
	if wait > 0 {
		// Not a failure: the limiter is left alone, and the challenge can still sign in.
		w.Header().Set("Retry-After", strconv.Itoa(int(wait.Seconds()+1)))
		writeErr(w, http.StatusTooManyRequests, codeRateLimited, "this key has signed in too often; try again later", "")
		return
	}
	if !ok {
		writeErr(w, http.StatusUnauthorized, codeUnauthorized, "the challenge has expired or was used already; ask for a new one", "challenge")
		return
	}
	// The limiters are left alone: a key that may only read must not clear wrong passwords.
	ttl := keySessionTTL
	if key.Hardware {
		ttl = hardwareSessionTTL
	}
	until := s.openSession(w, r, ttl, session{cred: credTag(hash), keyID: key.ID})
	if err := s.st.TouchLoginKey(context.WithoutCancel(r.Context()), key.ID, s.now()); err != nil {
		s.log.Error("panel: touch login key", "key", key.Name, "err", err)
	}
	s.auditAs(r, keyActor(key.Name), "login.ok", user, "login key: "+key.Name)
	writeJSON(w, http.StatusOK, map[string]any{"scope": key.Scope, "expiresAt": until})
}

// keySignInFailed answers a key sign-in that failed. Only failures are throttled, apart from
// passwords and for what they cost to answer and log: no signature can be guessed, and a key
// that signs right gets in whatever failed before it, so nobody can keep the admin's keys out.
func (s *Server) keySignInFailed(w http.ResponseWriter, r *http.Request, user string) {
	src, now := s.loginSource(r), s.now()
	if wait := s.keyLimiter.take(src, now); wait > 0 {
		s.writeRateLimited(w, wait)
		return
	}
	s.keyLimiter.done(src, now, checkFailed)
	s.audit(r, "login.fail", user, "login key")
	writeErr(w, http.StatusUnauthorized, codeUnauthorized, "unknown login key or wrong signature", "")
}

// endKeySessions signs out every session opened with login key id.
func (s *Server) endKeySessions(id int64) {
	s.authMu.Lock()
	defer s.authMu.Unlock()
	for k, se := range s.sessions {
		if se.keyID == id {
			delete(s.sessions, k)
		}
	}
}

func (s *Server) listLoginKeys(w http.ResponseWriter, r *http.Request) {
	ks, err := s.st.ListLoginKeys(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	out := make([]loginKeyDTO, 0, len(ks))
	for _, k := range ks {
		out = append(out, toLoginKeyDTO(k))
	}
	writeJSON(w, http.StatusOK, out)
}

// roomForLoginKeys fails unless n more login keys fit.
func (s *Server) roomForLoginKeys(ctx context.Context, n int) error {
	ks, err := s.st.ListLoginKeys(ctx)
	if err != nil {
		return err
	}
	if len(ks)+n > maxLoginKeys {
		return invalid("publicKey", errTooManyLoginKeys.Error())
	}
	return nil
}

func (s *Server) writeLoginKeyFail(w http.ResponseWriter, err error) {
	var ce *store.ConflictError
	if errors.As(err, &ce) {
		writeErr(w, http.StatusConflict, codeConflict, "this public key is already a login key", "publicKey")
		return
	}
	s.writeFail(w, err)
}

func (s *Server) createLoginKey(w http.ResponseWriter, r *http.Request) {
	var in struct {
		loginKeyInput
		// Password is the admin's; see confirmPassword.
		Password string `json:"password"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	k, err := in.key()
	if err != nil {
		s.writeFail(w, err)
		return
	}
	// Checked holding the lock, as createToken does.
	s.mu.Lock()
	defer s.mu.Unlock()
	if !s.confirmPassword(w, r, in.Password) {
		return
	}
	if err := s.roomForLoginKeys(r.Context(), 1); err != nil {
		s.writeFail(w, err)
		return
	}
	if err := s.st.CreateLoginKey(r.Context(), k); err != nil {
		s.writeLoginKeyFail(w, err)
		return
	}
	s.audit(r, "loginkey.add", k.Name, loginKeyDetail(*k))
	writeJSON(w, http.StatusCreated, toLoginKeyDTO(*k))
}

func loginKeyDetail(k model.LoginKey) string {
	kind := "software"
	if k.Hardware {
		kind = "hardware"
	}
	return kind + ", " + string(k.Scope)
}

// exchangeLoginKeys turns the write pairing token that calls it into login keys. A device
// paired with a token moves to keys without the password, and the token stops working.
func (s *Server) exchangeLoginKeys(w http.ResponseWriter, r *http.Request) {
	c := callerOf(r.Context())
	if c == nil || c.token == nil {
		writeErr(w, http.StatusForbidden, codeForbidden, "only an API token can be exchanged; signed in, add a key instead", "")
		return
	}
	// A script's token would become a session's powers, which tokens do not have.
	if !c.token.Pairing {
		writeErr(w, http.StatusForbidden, codeForbidden, "only a pairing token can be exchanged for login keys", "pairing")
		return
	}
	var in struct {
		Keys []loginKeyInput `json:"keys"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	if len(in.Keys) == 0 || len(in.Keys) > maxKeyExchange {
		s.writeFail(w, invalid("keys", "give between 1 and 4 keys"))
		return
	}
	keys := make([]*model.LoginKey, 0, len(in.Keys))
	for _, ki := range in.Keys {
		k, err := ki.key()
		if err != nil {
			s.writeFail(w, err)
			return
		}
		keys = append(keys, k)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := s.roomForLoginKeys(r.Context(), len(keys)); err != nil {
		s.writeFail(w, err)
		return
	}
	if err := s.st.ExchangeAPIToken(r.Context(), c.token.ID, keys); err != nil {
		if errors.Is(err, store.ErrNotFound) {
			writeErr(w, http.StatusUnauthorized, codeUnauthorized, "unknown API token", "")
			return
		}
		s.writeLoginKeyFail(w, err)
		return
	}
	out := make([]loginKeyDTO, 0, len(keys))
	names := make([]string, 0, len(keys))
	for _, k := range keys {
		out = append(out, toLoginKeyDTO(*k))
		names = append(names, k.Name+" ("+loginKeyDetail(*k)+")")
	}
	s.audit(r, "loginkey.exchange", c.token.Name, strings.Join(names, "; "))
	writeJSON(w, http.StatusCreated, out)
}

// putLoginKey changes what a key may do. Its sessions end, so the change takes hold at once.
func (s *Server) putLoginKey(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r)
	if !ok {
		return
	}
	var in struct {
		Scope model.TokenScope `json:"scope"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	if in.Scope != model.TokenRead && in.Scope != model.TokenWrite {
		s.writeFail(w, invalid("scope", `scope must be "read" or "write"`))
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	k, err := s.st.LoginKeyByID(r.Context(), id)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	if err := s.st.SetLoginKeyScope(r.Context(), id, in.Scope); err != nil {
		s.writeFail(w, err)
		return
	}
	k.Scope = in.Scope
	s.endKeySessions(id)
	s.audit(r, "loginkey.update", k.Name, loginKeyDetail(k))
	writeJSON(w, http.StatusOK, toLoginKeyDTO(k))
}

func (s *Server) deleteLoginKey(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r)
	if !ok {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	k, err := s.st.LoginKeyByID(r.Context(), id)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	if err := s.st.DeleteLoginKey(r.Context(), id); err != nil {
		s.writeFail(w, err)
		return
	}
	s.endKeySessions(id)
	s.audit(r, "loginkey.revoke", k.Name, "")
	w.WriteHeader(http.StatusNoContent)
}
