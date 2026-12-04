package panel

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/store"
)

const (
	tokenPrefix = "mtx_"
	maxTokens   = 50
	// tokenTouchEvery is how often a token's "last used" time is written, at most.
	tokenTouchEvery = time.Minute
)

// bearerToken is the API token a request carries in "Authorization: Bearer". Other schemes,
// such as the Basic credentials of a proxy in front of the panel, are left to the proxy.
func bearerToken(r *http.Request) (string, bool) {
	scheme, tok, ok := strings.Cut(r.Header.Get("Authorization"), " ")
	if !ok || !strings.EqualFold(scheme, "Bearer") {
		return "", false
	}
	return strings.TrimSpace(tok), true
}

func tokenHash(tok string) string {
	sum := sha256.Sum256([]byte(tok))
	return hex.EncodeToString(sum[:])
}

// statusRecorder keeps the status a handler answered with.
type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (w *statusRecorder) WriteHeader(code int) {
	if w.status == 0 {
		w.status = code
	}
	w.ResponseWriter.WriteHeader(code)
}

func (w *statusRecorder) Write(b []byte) (int, error) {
	if w.status == 0 {
		w.status = http.StatusOK
	}
	return w.ResponseWriter.Write(b)
}

// tokenCall runs h for a request signed with an API token. Every call that changes something
// lands in the audit log under the token's name; reads only update the token's last-used time.
func (s *Server) tokenCall(w http.ResponseWriter, r *http.Request, tok string, allowed bool, h http.HandlerFunc) {
	t, err := s.st.APITokenByHash(r.Context(), tokenHash(tok))
	if errors.Is(err, store.ErrNotFound) {
		writeErr(w, http.StatusUnauthorized, codeUnauthorized, "unknown API token", "")
		return
	}
	if err != nil {
		s.writeFail(w, err)
		return
	}
	c := &caller{token: &t}
	r = r.WithContext(context.WithValue(r.Context(), ctxKey{}, c))
	call := r.Method + " " + r.URL.Path
	switch {
	case !allowed:
		s.audit(r, "token.refused", call, "only the signed-in admin may do this")
		writeErr(w, http.StatusForbidden, codeForbidden, "API tokens cannot do this; sign in to the panel", "")
		return
	case !safeMethod(r.Method) && t.Scope != model.TokenWrite:
		s.audit(r, "token.refused", call, "read-only token")
		writeErr(w, http.StatusForbidden, codeForbidden, "this API token is read-only", "")
		return
	}
	if now := s.now(); t.LastUsedAt == nil || now.Sub(*t.LastUsedAt) >= tokenTouchEvery {
		if err := s.st.TouchAPIToken(context.WithoutCancel(r.Context()), t.ID, now); err != nil {
			s.log.Error("panel: touch API token", "token", t.Name, "err", err)
		}
	}
	rec := &statusRecorder{ResponseWriter: w}
	h(rec, r)
	if !safeMethod(r.Method) && !c.audited.Load() {
		status := rec.status
		if status == 0 {
			status = http.StatusOK
		}
		s.audit(r, "api.call", call, strconv.Itoa(status))
	}
}

type tokenDTO struct {
	ID         int64            `json:"id"`
	Name       string           `json:"name"`
	Scope      model.TokenScope `json:"scope"`
	CreatedAt  time.Time        `json:"createdAt"`
	LastUsedAt *time.Time       `json:"lastUsedAt"`
	// Token is the secret itself, sent once when the token is made and never again.
	Token string `json:"token,omitempty"`
}

func toTokenDTO(t model.APIToken) tokenDTO {
	return tokenDTO{ID: t.ID, Name: t.Name, Scope: t.Scope, CreatedAt: t.CreatedAt, LastUsedAt: t.LastUsedAt}
}

func (s *Server) listTokens(w http.ResponseWriter, r *http.Request) {
	ts, err := s.st.ListAPITokens(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	out := make([]tokenDTO, 0, len(ts))
	for _, t := range ts {
		out = append(out, toTokenDTO(t))
	}
	writeJSON(w, http.StatusOK, out)
}

func (s *Server) createToken(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Name  string           `json:"name"`
		Scope model.TokenScope `json:"scope"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	in.Name = strings.TrimSpace(in.Name)
	if err := validateName("name", in.Name); err != nil {
		s.writeFail(w, err)
		return
	}
	if in.Scope != model.TokenRead && in.Scope != model.TokenWrite {
		s.writeFail(w, invalid("scope", `scope must be "read" or "write"`))
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	ts, err := s.st.ListAPITokens(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	if len(ts) >= maxTokens {
		s.writeFail(w, invalid("name", "there are already 50 tokens; revoke some first"))
		return
	}
	// The audit log tells tokens apart by name.
	for _, t := range ts {
		if t.Name == in.Name {
			writeErr(w, http.StatusConflict, codeConflict, "another token has this name", "name")
			return
		}
	}
	secret := tokenPrefix + newToken()
	t := model.APIToken{Name: in.Name, Scope: in.Scope, Hash: tokenHash(secret)}
	if err := s.st.CreateAPIToken(r.Context(), &t); err != nil {
		s.writeFail(w, err)
		return
	}
	s.audit(r, "token.create", t.Name, string(t.Scope))
	out := toTokenDTO(t)
	out.Token = secret
	writeJSON(w, http.StatusCreated, out)
}

func (s *Server) deleteToken(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r)
	if !ok {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	ts, err := s.st.ListAPITokens(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	name := ""
	for _, t := range ts {
		if t.ID == id {
			name = t.Name
		}
	}
	if err := s.st.DeleteAPIToken(r.Context(), id); err != nil {
		s.writeFail(w, err)
		return
	}
	s.audit(r, "token.revoke", name, "")
	w.WriteHeader(http.StatusNoContent)
}
