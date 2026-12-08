package panel

import (
	"context"
	"crypto/ecdsa"
	"crypto/ed25519"
	"crypto/elliptic"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/store"
)

const (
	maxLoginKeys = 20
	// maxKeyExchange is how many keys one API token may be exchanged for: a device's everyday
	// key and its hardware key, with room to spare.
	maxKeyExchange   = 4
	keyChallengeTTL  = time.Minute
	maxKeyChallenges = 256
	// A hardware key asks its owner each time it signs, so its session is short: one touch
	// covers a few minutes of changes. Any other key signs by itself and comes back for more.
	keySessionTTL      = 24 * time.Hour
	hardwareSessionTTL = 5 * time.Minute
	// loginKeyMessage is what a key signs, followed by the challenge. It keeps a login
	// signature from meaning anything else the key might sign.
	loginKeyMessage = "mintyx login key\n"
)

var errTooManyLoginKeys = errors.New("there are already 20 login keys; remove some first")

type loginKeyDTO struct {
	ID         int64                   `json:"id"`
	Name       string                  `json:"name"`
	Algorithm  model.LoginKeyAlgorithm `json:"algorithm"`
	Hardware   bool                    `json:"hardware"`
	Scope      model.TokenScope        `json:"scope"`
	CreatedAt  time.Time               `json:"createdAt"`
	LastUsedAt *time.Time              `json:"lastUsedAt"`
}

func toLoginKeyDTO(k model.LoginKey) loginKeyDTO {
	return loginKeyDTO{ID: k.ID, Name: k.Name, Algorithm: k.Algorithm, Hardware: k.Hardware, Scope: k.Scope,
		CreatedAt: k.CreatedAt, LastUsedAt: k.LastUsedAt}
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

func (s *Server) postLoginKeyChallenge(w http.ResponseWriter, r *http.Request) {
	now := s.now()
	if wait := s.limiter.blocked(s.remoteIP(r), now); wait > 0 {
		s.writeRateLimited(w, wait)
		return
	}
	tok := newToken()
	s.authMu.Lock()
	for k, expires := range s.keyChallenges {
		if !now.Before(expires) {
			delete(s.keyChallenges, k)
		}
	}
	full := len(s.keyChallenges) >= maxKeyChallenges
	if !full {
		s.keyChallenges[tokenKey(tok)] = now.Add(keyChallengeTTL)
	}
	s.authMu.Unlock()
	if full {
		s.writeRateLimited(w, keyChallengeTTL)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"challenge": tok})
}

// postLoginWithKey signs in with a challenge signed by a login key. The challenge is used up
// whether or not the signature is right.
func (s *Server) postLoginWithKey(w http.ResponseWriter, r *http.Request) {
	ip := s.remoteIP(r)
	if wait := s.limiter.blocked(ip, s.now()); wait > 0 {
		s.writeRateLimited(w, wait)
		return
	}
	var in struct {
		PublicKey string `json:"publicKey"`
		Challenge string `json:"challenge"`
		Signature string `json:"signature"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	k := tokenKey(in.Challenge)
	s.authMu.Lock()
	expires, ok := s.keyChallenges[k]
	delete(s.keyChallenges, k)
	s.authMu.Unlock()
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
		s.limiter.fail(ip, s.now())
		s.audit(r, "login.fail", user, "login key")
		writeErr(w, http.StatusUnauthorized, codeUnauthorized, "unknown login key or wrong signature", "")
		return
	}
	s.limiter.reset(ip)
	ttl := keySessionTTL
	if key.Hardware {
		ttl = hardwareSessionTTL
	}
	se := session{cred: credTag(hash), keyID: key.ID}
	if key.Scope == model.TokenRead {
		se.scope = model.TokenRead
	}
	until := s.openSession(w, r, ttl, se)
	if err := s.st.TouchLoginKey(context.WithoutCancel(r.Context()), key.ID, s.now()); err != nil {
		s.log.Error("panel: touch login key", "key", key.Name, "err", err)
	}
	s.audit(r, "login.ok", user, "login key: "+key.Name)
	writeJSON(w, http.StatusOK, map[string]any{"scope": key.Scope, "expiresAt": until})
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
	var in loginKeyInput
	if !decodeJSON(w, r, &in) {
		return
	}
	k, err := in.key()
	if err != nil {
		s.writeFail(w, err)
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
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

// exchangeLoginKeys turns the write token that calls it into login keys. A device paired with
// a token moves to keys without the password, and the token stops working.
func (s *Server) exchangeLoginKeys(w http.ResponseWriter, r *http.Request) {
	c := callerOf(r.Context())
	if c == nil || c.token == nil {
		writeErr(w, http.StatusForbidden, codeForbidden, "only an API token can be exchanged; signed in, add a key instead", "")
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

func (s *Server) loginKeyByID(ctx context.Context, id int64) (model.LoginKey, error) {
	ks, err := s.st.ListLoginKeys(ctx)
	if err != nil {
		return model.LoginKey{}, err
	}
	for _, k := range ks {
		if k.ID == id {
			return k, nil
		}
	}
	return model.LoginKey{}, store.ErrNotFound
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
	k, err := s.loginKeyByID(r.Context(), id)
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
	k, err := s.loginKeyByID(r.Context(), id)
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
