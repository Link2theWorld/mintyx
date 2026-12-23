package panel

import (
	"net/http"
	"strings"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

func (s *Server) fail2banRoutes(m *http.ServeMux) {
	m.HandleFunc("GET /api/fail2ban", s.authed(s.getFail2ban))
	m.HandleFunc("POST /api/fail2ban/unban", s.authed(s.postUnban))
	m.HandleFunc("PUT /api/fail2ban/settings", s.authed(s.putFail2banSettings))
}

type fail2banDTO struct {
	Supported   bool                `json:"supported"`
	Reason      string              `json:"reason"`
	Installed   bool                `json:"installed"`
	Running     bool                `json:"running"`
	BannedNow   int                 `json:"bannedNow"`
	BannedTotal int                 `json:"bannedTotal"`
	FailedNow   int                 `json:"failedNow"`
	FailedTotal int                 `json:"failedTotal"`
	Addresses   []bannedAddressDTO  `json:"addresses"`
	Days        []banDayDTO         `json:"days"`
	Settings    fail2banSettingsDTO `json:"settings"`
}

type bannedAddressDTO struct {
	IP    string     `json:"ip"`
	Since *time.Time `json:"since"`
	Until *time.Time `json:"until"`
}

type banDayDTO struct {
	Date string `json:"date"`
	Bans int    `json:"bans"`
}

type fail2banSettingsDTO struct {
	MaxRetry    int      `json:"maxRetry"`
	FindTimeSec int64    `json:"findTimeSec"`
	BanTimeSec  int64    `json:"banTimeSec"`
	Ignore      []string `json:"ignore"`
	Port        string   `json:"port"`
	Editable    bool     `json:"editable"`
}

func (s *Server) getFail2ban(w http.ResponseWriter, r *http.Request) {
	reason := s.apps.Unsupported()
	d := fail2banDTO{Supported: reason == "", Reason: reason, Addresses: []bannedAddressDTO{}, Days: []banDayDTO{}, Settings: fail2banSettingsDTO{Ignore: []string{}}}
	if reason != "" {
		writeJSON(w, http.StatusOK, d)
		return
	}
	f, err := s.apps.Fail2ban(r.Context())
	if err != nil {
		s.writeToolFail(w, err)
		return
	}
	d.Installed, d.Running = f.Installed, f.Running
	d.BannedNow, d.BannedTotal, d.FailedNow, d.FailedTotal = f.BannedNow, f.BannedTotal, f.FailedNow, f.FailedTotal
	for _, a := range f.Addresses {
		d.Addresses = append(d.Addresses, bannedAddressDTO{IP: a.IP, Since: timeOrNil(a.Since), Until: timeOrNil(a.Until)})
	}
	for _, day := range f.Days {
		d.Days = append(d.Days, banDayDTO(day))
	}
	if f.Running {
		d.Settings = fail2banSettingsDTO(f.Settings)
	}
	writeJSON(w, http.StatusOK, d)
}

func (s *Server) postUnban(w http.ResponseWriter, r *http.Request) {
	var req struct {
		IP string `json:"ip"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	if err := s.apps.Unban(r.Context(), req.IP); err != nil {
		s.writeToolFail(w, err)
		return
	}
	s.audit(r, "fail2ban.unban", strings.TrimSpace(req.IP), "")
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) putFail2banSettings(w http.ResponseWriter, r *http.Request) {
	var req fail2banSettingsDTO
	if !decodeJSON(w, r, &req) {
		return
	}
	changed, err := s.apps.SetFail2ban(r.Context(), hostapps.Fail2banSettings(req))
	if err != nil {
		s.writeToolFail(w, err)
		return
	}
	if len(changed) > 0 {
		s.audit(r, "fail2ban.settings", "sshd", strings.Join(changed, ","))
	}
	s.getFail2ban(w, r)
}
