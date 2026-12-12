package panel

import (
	"bufio"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"net"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"
	"unicode/utf8"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/store"
)

const (
	tokenPrefix = "mtx_"
	maxTokens   = 50
	// tokenTouchEvery is how often a token's "last used" time is written, at most.
	tokenTouchEvery = time.Minute
)

var (
	// ErrTooManyTokens means the panel already holds the maximum number of API tokens.
	ErrTooManyTokens     = errors.New("there are already 50 tokens; revoke some first")
	ErrTokenNotFound     = errors.New("there is no API token with this id")
	ErrTokenHashNotFound = errors.New("there is no API token with this SHA-256")
	errTokenNameConflict = errors.New("another token has this name")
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

// Hijack hands the connection over, as the terminal's WebSocket upgrade needs. Without it a
// token's terminal is turned down with 501 before it starts.
func (w *statusRecorder) Hijack() (net.Conn, *bufio.ReadWriter, error) {
	conn, rw, err := http.NewResponseController(w.ResponseWriter).Hijack()
	if err == nil && w.status == 0 {
		w.status = http.StatusSwitchingProtocols
	}
	return conn, rw, err
}

// Unwrap lets http.ResponseController reach the writer underneath, to flush or set deadlines.
func (w *statusRecorder) Unwrap() http.ResponseWriter { return w.ResponseWriter }

const (
	// refusedLogBudget is how many refused calls a token may have logged per refusedLogWindow.
	// Past it a call is still refused, only not logged: a token refused over and over would
	// otherwise fill the audit log.
	refusedLogBudget = 20
	refusedLogWindow = 15 * time.Minute
)

// logBudget counts the refused calls each token had logged in its current window.
type logBudget struct {
	mu   sync.Mutex
	used map[int64]budgetUse
}

type budgetUse struct {
	since time.Time
	n     int
}

// allow says whether token id may have one more refused call logged now, and counts it if so.
func (b *logBudget) allow(id int64, now time.Time) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.used == nil {
		b.used = map[int64]budgetUse{}
	}
	u, ok := b.used[id]
	if !ok || now.Sub(u.since) >= refusedLogWindow || now.Before(u.since) {
		if !ok && len(b.used) >= 2*maxTokens {
			for k, old := range b.used {
				if now.Sub(old.since) >= refusedLogWindow {
					delete(b.used, k)
				}
			}
		}
		u = budgetUse{since: now}
	}
	if u.n >= refusedLogBudget {
		return false
	}
	u.n++
	b.used[id] = u
	return true
}

// auditRefused logs a call refused to token t, within the token's budget. The call is named by
// its route, so calls that differ only in an id merge into one entry.
func (s *Server) auditRefused(r *http.Request, t *model.APIToken, why string) {
	if !s.refusedLog.allow(t.ID, s.now()) {
		return
	}
	call := r.Pattern
	if call == "" {
		call = r.Method + " " + r.URL.Path
	}
	s.audit(r, "token.refused", call, why)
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
		s.auditRefused(r, &t, "only the signed-in admin may do this")
		writeErr(w, http.StatusForbidden, codeForbidden, "API tokens cannot do this; sign in to the panel", "")
		return
	case !safeMethod(r.Method) && t.Scope != model.TokenWrite:
		s.auditRefused(r, &t, "read-only token")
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
		// A call turned down for what it asked changed nothing. It is logged as refused, with
		// the failures and within the token's budget, so calls that fail cannot push out of
		// the log what was done.
		if status >= http.StatusBadRequest && status < http.StatusInternalServerError {
			s.auditRefused(r, &t, strconv.Itoa(status))
			return
		}
		s.audit(r, "api.call", call, strconv.Itoa(status))
	}
}

type tokenDTO struct {
	ID         int64            `json:"id"`
	Name       string           `json:"name"`
	Scope      model.TokenScope `json:"scope"`
	Pairing    bool             `json:"pairing"`
	CreatedAt  time.Time        `json:"createdAt"`
	LastUsedAt *time.Time       `json:"lastUsedAt"`
	// Token is the secret itself, sent once when the token is made and never again.
	Token string `json:"token,omitempty"`
}

func toTokenDTO(t model.APIToken) tokenDTO {
	return tokenDTO{ID: t.ID, Name: t.Name, Scope: t.Scope, Pairing: t.Pairing, CreatedAt: t.CreatedAt, LastUsedAt: t.LastUsedAt}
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

func pickUniqueTokenName(base string, taken map[string]bool) string {
	if !taken[base] {
		return base
	}
	baseRunes := []rune(base)
	for n := 2; ; n++ {
		suffix := " " + strconv.Itoa(n)
		suffixRunes := utf8.RuneCountInString(suffix)
		prefix := base
		if len(baseRunes)+suffixRunes > maxNameRunes {
			cut := maxNameRunes - suffixRunes
			if cut < 1 {
				cut = 1
			}
			prefix = strings.TrimSpace(string(baseRunes[:cut]))
		}
		candidate := prefix + suffix
		if !taken[candidate] {
			return candidate
		}
	}
}

func createAPIToken(ctx context.Context, st *store.Store, name string, scope model.TokenScope, pairing, uniqueName bool) (model.APIToken, string, error) {
	name = strings.TrimSpace(name)
	if err := validateName("name", name); err != nil {
		return model.APIToken{}, "", err
	}
	if scope != model.TokenRead && scope != model.TokenWrite {
		return model.APIToken{}, "", invalid("scope", `scope must be "read" or "write"`)
	}
	ts, err := st.ListAPITokens(ctx)
	if err != nil {
		return model.APIToken{}, "", err
	}
	if len(ts) >= maxTokens {
		return model.APIToken{}, "", ErrTooManyTokens
	}
	// The audit log tells tokens apart by name.
	taken := make(map[string]bool, len(ts))
	for _, t := range ts {
		taken[t.Name] = true
	}
	if uniqueName {
		name = pickUniqueTokenName(name, taken)
	} else if taken[name] {
		return model.APIToken{}, "", errTokenNameConflict
	}
	secret := tokenPrefix + newToken()
	t := model.APIToken{Name: name, Scope: scope, Pairing: pairing, Hash: tokenHash(secret)}
	if err := st.CreateAPIToken(ctx, &t); err != nil {
		return model.APIToken{}, "", err
	}
	return t, secret, nil
}

// CreateAPIToken creates a new API token directly in st, backing `mintyx token create`.
// If name is already taken, it appends " 2", " 3", … until free. The token takes effect
// immediately in a panel process already running against st. It is a pairing token: the
// deployer pairs Myntra with it.
func CreateAPIToken(ctx context.Context, st *store.Store, name string, scope model.TokenScope) (model.APIToken, string, error) {
	if _, found, err := st.GetSetting(ctx, settingAdminHash); err != nil {
		return model.APIToken{}, "", err
	} else if !found {
		return model.APIToken{}, "", ErrNoAdmin
	}
	t, secret, err := createAPIToken(ctx, st, name, scope, true, true)
	if err != nil {
		return model.APIToken{}, "", err
	}
	// Best effort, as for reset-password: a token already stored must still be returned.
	_ = st.AppendAudit(ctx, &model.AuditEntry{
		Action: "token.create",
		Target: t.Name,
		Detail: string(t.Scope),
		Actor:  "cli",
	})
	return t, secret, nil
}

// RevokeAPIToken deletes token id directly in st, backing `mintyx token revoke`, and returns
// its name. mintyx-deploy uses it to take back a token from a pairing that did not complete.
func RevokeAPIToken(ctx context.Context, st *store.Store, id int64) (string, error) {
	ts, err := st.ListAPITokens(ctx)
	if err != nil {
		return "", err
	}
	name := ""
	for _, t := range ts {
		if t.ID == id {
			name = t.Name
		}
	}
	if name == "" {
		return "", ErrTokenNotFound
	}
	if err := st.DeleteAPIToken(ctx, id); err != nil {
		return "", err
	}
	_ = st.AppendAudit(ctx, &model.AuditEntry{Action: "token.revoke", Target: name, Actor: "cli"})
	return name, nil
}

// RevokeAPITokenByHash deletes the token whose SHA-256 is sum (hex) directly in st and returns
// its name. mintyx-deploy names an earlier pairing's token this way: after the database is
// rebuilt, its id and name may belong to another computer's token, its hash never.
func RevokeAPITokenByHash(ctx context.Context, st *store.Store, sum string) (string, error) {
	t, err := st.APITokenByHash(ctx, strings.ToLower(sum))
	if errors.Is(err, store.ErrNotFound) {
		return "", ErrTokenHashNotFound
	}
	if err != nil {
		return "", err
	}
	if err := st.DeleteAPIToken(ctx, t.ID); errors.Is(err, store.ErrNotFound) {
		return "", ErrTokenHashNotFound
	} else if err != nil {
		return "", err
	}
	_ = st.AppendAudit(ctx, &model.AuditEntry{Action: "token.revoke", Target: t.Name, Actor: "cli"})
	return t.Name, nil
}

// myntraTokenName says whether name is one the settings page's Myntra card and Myntra's
// "connect another device" give the tokens they pair with: "Myntra", or "Myntra <n>" with n a
// decimal number from 2, without leading zeros. The pairing migration picks out the same names.
func myntraTokenName(name string) bool {
	if name == "Myntra" {
		return true
	}
	n, ok := strings.CutPrefix(name, "Myntra ")
	return ok && n != "" && n != "1" && n[0] != '0' && strings.Trim(n, "0123456789") == ""
}

func (s *Server) createToken(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Name  string           `json:"name"`
		Scope model.TokenScope `json:"scope"`
		// Pairing is left out by Myntra releases from before pairing tokens, and by settings
		// pages loaded before the upgrade. The read-write tokens they name as Myntra does are
		// for pairing, as the migration took the ones made before.
		Pairing *bool `json:"pairing"`
		// Password is the admin's; see confirmPassword.
		Password string `json:"password"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	// The password is checked holding the lock a password change holds, so a request that
	// waited out a change is checked against the new password.
	s.mu.Lock()
	defer s.mu.Unlock()
	if !s.confirmPassword(w, r, in.Password) {
		return
	}
	pairing := in.Scope == model.TokenWrite && myntraTokenName(strings.TrimSpace(in.Name))
	if in.Pairing != nil {
		pairing = *in.Pairing
	}
	t, secret, err := createAPIToken(r.Context(), s.st, in.Name, in.Scope, pairing, false)
	switch {
	case errors.Is(err, ErrTooManyTokens):
		s.writeFail(w, invalid("name", ErrTooManyTokens.Error()))
		return
	case errors.Is(err, errTokenNameConflict):
		writeErr(w, http.StatusConflict, codeConflict, "another token has this name", "name")
		return
	case err != nil:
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
