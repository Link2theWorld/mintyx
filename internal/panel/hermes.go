package panel

import (
	"context"
	"errors"
	"net/http"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
	"github.com/Link2theWorld/mintyx/internal/model"
)

// codeAgent is a Hermes Agent command that ran and failed; the message is what it printed.
const codeAgent = "agent"

type hermesDTO struct {
	Account     string       `json:"account"`
	Home        string       `json:"home"`
	Version     string       `json:"version"`
	Model       string       `json:"model"`
	Provider    string       `json:"provider"`
	Paused      bool         `json:"paused"`
	PauseReason string       `json:"pauseReason"`
	PausedAt    *time.Time   `json:"pausedAt"`
	Soul        bool         `json:"soul"`
	Gateways    []gatewayDTO `json:"gateways"`
}

type gatewayDTO struct {
	Unit        string     `json:"unit"`
	Description string     `json:"description"`
	Status      string     `json:"status"`
	Enabled     bool       `json:"enabled"`
	Since       *time.Time `json:"since"`
}

func hermesOf(h hostapps.Hermes) hermesDTO {
	d := hermesDTO{
		Account: h.Account, Home: h.Home, Version: h.Version, Model: h.Model, Provider: h.Provider,
		Paused: h.Paused, PauseReason: h.PauseReason, PausedAt: timeOrNil(h.PausedAt), Soul: h.Soul,
		Gateways: []gatewayDTO{},
	}
	for _, g := range h.Gateways {
		d.Gateways = append(d.Gateways, gatewayDTO{Unit: g.Unit, Description: g.Description, Status: g.Status, Enabled: g.Enabled, Since: timeOrNil(g.Since)})
	}
	return d
}

func timeOrNil(t time.Time) *time.Time {
	if t.IsZero() {
		return nil
	}
	t = t.UTC()
	return &t
}

func (s *Server) listHermes(w http.ResponseWriter, r *http.Request) {
	job := s.apps.Job()
	reason := s.apps.Unsupported()
	agents := []hermesDTO{}
	if reason == "" {
		found, err := s.apps.HermesAgents(r.Context())
		if err != nil {
			s.writeHermesFail(w, err)
			return
		}
		for _, h := range found {
			agents = append(agents, hermesOf(h))
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{"supported": reason == "", "reason": reason, "agents": agents, "job": appJob(job)})
}

// respondHermes answers a change with the agent as it is now.
func (s *Server) respondHermes(w http.ResponseWriter, r *http.Request, account string) {
	h, err := s.apps.HermesAgent(r.Context(), account)
	if err != nil {
		s.writeHermesFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, hermesOf(h))
}

func (s *Server) pauseHermes(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Reason string `json:"reason"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	account := r.PathValue("account")
	if err := s.apps.PauseHermes(r.Context(), account, req.Reason); err != nil {
		s.writeHermesFail(w, err)
		return
	}
	s.audit(r, "hermes.pause", account, "")
	s.respondHermes(w, r, account)
}

func (s *Server) resumeHermes(w http.ResponseWriter, r *http.Request) {
	account := r.PathValue("account")
	if err := s.apps.ResumeHermes(r.Context(), account); err != nil {
		s.writeHermesFail(w, err)
		return
	}
	s.audit(r, "hermes.resume", account, "")
	s.respondHermes(w, r, account)
}

func (s *Server) putHermesModel(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Model string `json:"model"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	account := r.PathValue("account")
	if err := s.apps.SetHermesModel(r.Context(), account, req.Model); err != nil {
		s.writeHermesFail(w, err)
		return
	}
	s.audit(r, "hermes.model", account, req.Model)
	s.respondHermes(w, r, account)
}

func (s *Server) getHermesSoul(w http.ResponseWriter, r *http.Request) {
	text, exists, err := s.apps.HermesSoul(r.Context(), r.PathValue("account"))
	if err != nil {
		s.writeHermesFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"text": text, "exists": exists})
}

func (s *Server) putHermesSoul(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Text string `json:"text"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	account := r.PathValue("account")
	if err := s.apps.SetHermesSoul(r.Context(), account, req.Text); err != nil {
		s.writeHermesFail(w, err)
		return
	}
	s.audit(r, "hermes.soul", account, "")
	w.WriteHeader(http.StatusNoContent)
}

// postGatewayAction is accepted at once like an app's action; the job shows in GET /api/hermes
// and GET /api/apps.
func (s *Server) postGatewayAction(w http.ResponseWriter, r *http.Request) {
	account, unit, action := r.PathValue("account"), r.PathValue("unit"), r.PathValue("action")
	target := account + "/" + unit
	ip := s.remoteIP(r)
	done := func(j hostapps.Job) {
		if j.State != hostapps.JobFailed {
			return
		}
		e := model.AuditEntry{At: s.now(), Action: "hermes.gateway." + j.Action + ".fail", Target: target, Detail: j.Error, RemoteIP: ip}
		if err := s.st.AppendAudit(context.Background(), &e); err != nil {
			s.log.Error("panel: append audit", "action", e.Action, "err", err)
		}
	}
	err := s.apps.BeginGateway(r.Context(), account, unit, action, func() {
		s.audit(r, "hermes.gateway."+action, target, "")
	}, done)
	if err != nil {
		s.writeHermesFail(w, err)
		return
	}
	w.WriteHeader(http.StatusAccepted)
}

// getGatewayLog needs a sign-in that may write: the journal holds what people sent the agent.
func (s *Server) getGatewayLog(w http.ResponseWriter, r *http.Request) {
	if !s.mayWrite(w, r) {
		return
	}
	lines, err := s.apps.GatewayLog(r.Context(), r.PathValue("account"), r.PathValue("unit"))
	if err != nil {
		s.writeHermesFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"lines": lines})
}

func (s *Server) writeHermesFail(w http.ResponseWriter, err error) {
	var inv *hostapps.InvalidError
	var ae *hostapps.AgentError
	switch {
	case errors.Is(err, hostapps.ErrUnknownAgent), errors.Is(err, hostapps.ErrUnknownGateway), errors.Is(err, hostapps.ErrUnknownVerb):
		writeErr(w, http.StatusNotFound, codeNotFound, "not found", "")
	case errors.Is(err, hostapps.ErrUnsupported):
		writeErr(w, http.StatusConflict, codeConflict, "apps cannot be managed on this server", "host")
	case errors.Is(err, hostapps.ErrBusy):
		writeErr(w, http.StatusConflict, codeConflict, "another app job is still running", "job")
	case errors.Is(err, hostapps.ErrState):
		writeErr(w, http.StatusConflict, codeConflict, "the file is not one the panel can edit", "state")
	case errors.As(err, &inv):
		writeErr(w, http.StatusBadRequest, codeInvalid, inv.Msg, inv.Field)
	case errors.As(err, &ae):
		writeErr(w, http.StatusBadGateway, codeAgent, ae.Error(), "")
	default:
		s.writeFail(w, err)
	}
}
