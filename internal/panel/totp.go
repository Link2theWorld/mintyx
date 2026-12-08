package panel

import (
	"context"
	"net"
	"net/http"
	"strconv"
	"time"

	"github.com/Link2theWorld/mintyx/internal/totp"
)

const (
	settingTOTPSecret = "admin.totpSecret"
	// settingTOTPStep is the time step of the last code accepted, so a code works only once.
	settingTOTPStep = "admin.totpLastStep"

	challengeTTL   = 5 * time.Minute
	challengeTries = 3
	totpSetupTTL   = 10 * time.Minute
	totpIssuer     = "Mintyx"
)

// totpSetup is a key shown to the admin and not yet confirmed with a code.
type totpSetup struct {
	secret  string
	expires time.Time
}

// totpSecret is the admin's two-step key, or "" when two-step sign-in is off.
func (s *Server) totpSecret(ctx context.Context) (string, error) {
	v, _, err := s.st.GetSetting(ctx, settingTOTPSecret)
	return v, err
}

// useTOTPCode checks a code against secret and, when it is right, marks its time step used:
// the same code, or an older one, is then refused.
func (s *Server) useTOTPCode(ctx context.Context, secret, code string) bool {
	step, ok := totp.Verify(secret, code, s.now())
	if !ok {
		return false
	}
	s.totpMu.Lock()
	defer s.totpMu.Unlock()
	if v, found, err := s.st.GetSetting(ctx, settingTOTPStep); err != nil {
		return false
	} else if last, perr := strconv.ParseInt(v, 10, 64); found && perr == nil && step <= last {
		return false
	}
	if err := s.st.SetSetting(ctx, settingTOTPStep, strconv.FormatInt(step, 10)); err != nil {
		s.log.Error("panel: store two-step step", "err", err)
		return false
	}
	return true
}

func (s *Server) getTOTP(w http.ResponseWriter, r *http.Request) {
	secret, err := s.totpSecret(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"enabled": secret != ""})
}

// postTOTPSetup makes a new key for the admin to add to an authenticator app. Nothing changes
// until postTOTPEnable gets a code made from it.
func (s *Server) postTOTPSetup(w http.ResponseWriter, r *http.Request) {
	user, _, _, err := s.admin(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	if secret, err := s.totpSecret(r.Context()); err != nil {
		s.writeFail(w, err)
		return
	} else if secret != "" {
		writeErr(w, http.StatusConflict, codeConflict, "two-step sign-in is already on", "")
		return
	}
	secret := totp.NewSecret()
	s.authMu.Lock()
	s.totpPending = totpSetup{secret: secret, expires: s.now().Add(totpSetupTTL)}
	s.authMu.Unlock()
	// The host the panel was opened on tells two panels apart in the app.
	account := user
	if host := hostOnly(r.Host); host != "" {
		account += "@" + host
	}
	writeJSON(w, http.StatusOK, map[string]string{"secret": secret, "uri": totp.URI(totpIssuer, account, secret)})
}

func hostOnly(hostport string) string {
	if h, _, err := net.SplitHostPort(hostport); err == nil {
		return h
	}
	return hostport
}

// postTOTPEnable turns two-step sign-in on once the admin proves the app has the key. Every
// other session ends: whoever opened one did not need a code. It takes the password as well, as
// postTOTPDisable does: otherwise a session left open on some computer could turn it on with a key
// of its own and lock the admin out. Wrong passwords count like failed sign-ins; a missing one,
// as clients from before this change send, can never be right and does not count, so trying
// with such a client does not lock the admin's address out of signing in.
func (s *Server) postTOTPEnable(w http.ResponseWriter, r *http.Request) {
	ip := s.remoteIP(r)
	if wait := s.limiter.blocked(ip, s.now()); wait > 0 {
		s.writeRateLimited(w, wait)
		return
	}
	var in struct {
		Password string `json:"password"`
		Code     string `json:"code"`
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
	if secret, err := s.totpSecret(r.Context()); err != nil {
		s.writeFail(w, err)
		return
	} else if secret != "" {
		writeErr(w, http.StatusConflict, codeConflict, "two-step sign-in is already on", "")
		return
	}
	if in.Password == "" {
		s.writeFail(w, invalid("password", "password is required"))
		return
	}
	if !s.stillAllowed(w, ip) {
		return
	}
	if !s.checkPassword(hash, in.Password) {
		s.limiter.fail(ip, s.now())
		s.writeFail(w, invalid("password", "password is wrong"))
		return
	}
	s.authMu.Lock()
	pending := s.totpPending
	s.authMu.Unlock()
	if pending.secret == "" || !s.now().Before(pending.expires) {
		writeErr(w, http.StatusConflict, codeConflict, "the key has expired; start again", "")
		return
	}
	step, ok := totp.Verify(pending.secret, in.Code, s.now())
	if !ok {
		s.writeFail(w, invalid("code", "wrong code; check the phone's clock"))
		return
	}
	if err := s.st.SetSettings(r.Context(), map[string]string{
		settingTOTPSecret: pending.secret,
		settingTOTPStep:   strconv.FormatInt(step, 10),
	}); err != nil {
		s.writeFail(w, err)
		return
	}
	s.authMu.Lock()
	s.totpPending = totpSetup{}
	s.authMu.Unlock()
	s.endOtherSessions(r, hash)
	s.audit(r, "totp.enable", user, "")
	w.WriteHeader(http.StatusNoContent)
}

// postTOTPDisable turns two-step sign-in off. It takes the password and a code, so a session
// left open on some computer cannot do it alone; failures count like failed sign-ins.
func (s *Server) postTOTPDisable(w http.ResponseWriter, r *http.Request) {
	ip := s.remoteIP(r)
	if wait := s.limiter.blocked(ip, s.now()); wait > 0 {
		s.writeRateLimited(w, wait)
		return
	}
	var in struct {
		Password string `json:"password"`
		Code     string `json:"code"`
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
	secret, err := s.totpSecret(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	if secret == "" {
		writeErr(w, http.StatusConflict, codeConflict, "two-step sign-in is already off", "")
		return
	}
	if !s.stillAllowed(w, ip) {
		return
	}
	if !s.checkPassword(hash, in.Password) {
		s.limiter.fail(ip, s.now())
		s.writeFail(w, invalid("password", "password is wrong"))
		return
	}
	if !s.useTOTPCode(r.Context(), secret, in.Code) {
		s.limiter.fail(ip, s.now())
		s.writeFail(w, invalid("code", "wrong code"))
		return
	}
	if err := disableTOTP(r.Context(), s.st); err != nil {
		s.writeFail(w, err)
		return
	}
	s.audit(r, "totp.disable", user, "")
	w.WriteHeader(http.StatusNoContent)
}
