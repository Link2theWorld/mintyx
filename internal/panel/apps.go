package panel

import (
	"context"
	"errors"
	"net/http"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
	"github.com/Link2theWorld/mintyx/internal/model"
)

type appOpenDTO struct {
	Kind    string `json:"kind"`
	Command string `json:"command,omitempty"`
	Port    int    `json:"port,omitempty"`
}

type appDTO struct {
	ID       string      `json:"id"`
	Category string      `json:"category"`
	Open     *appOpenDTO `json:"open"`
	Ports    []int       `json:"ports"`
	// Service says whether the app runs in the background, i.e. can be started and stopped.
	Service   bool   `json:"service"`
	Installed bool   `json:"installed"`
	Version   string `json:"version"`
	Status    string `json:"status"`
}

type appJobDTO struct {
	App       string     `json:"app"`
	Action    string     `json:"action"`
	State     string     `json:"state"`
	StartedAt time.Time  `json:"startedAt"`
	EndedAt   *time.Time `json:"endedAt"`
	Error     string     `json:"error"`
	Log       []string   `json:"log"`
}

func (s *Server) listApps(w http.ResponseWriter, r *http.Request) {
	// Keep the job running in this response if it finishes during the inventory scan.
	currentJob := s.apps.Job()
	reason := s.apps.Unsupported()
	apps := []appDTO{}
	for _, st := range s.apps.List(r.Context()) {
		ports := st.App.Ports
		if ports == nil {
			ports = []int{}
		}
		apps = append(apps, appDTO{
			ID: st.App.ID, Category: st.App.Category, Open: appOpen(st.App, st.Installed), Ports: ports, Service: len(st.App.Units) > 0,
			Installed: st.Installed, Version: st.Version, Status: st.Service,
		})
	}
	var job *appJobDTO
	if j := currentJob; j != nil {
		job = &appJobDTO{App: j.App, Action: j.Action, State: j.State, StartedAt: j.StartedAt.UTC(), Error: j.Error, Log: j.Log}
		if !j.EndedAt.IsZero() {
			t := j.EndedAt.UTC()
			job.EndedAt = &t
		}
		if job.Log == nil {
			job.Log = []string{}
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{"supported": reason == "", "reason": reason, "apps": apps, "job": job})
}

// appOpen is how an installed app is meant to be used. A web service opens its
// first port through the SSH forward; a terminal program runs as a shell command.
func appOpen(a hostapps.App, installed bool) *appOpenDTO {
	if !installed {
		return nil
	}
	if len(a.Ports) > 0 {
		return &appOpenDTO{Kind: "web", Port: a.Ports[0]}
	}
	if a.Vendor != nil {
		return &appOpenDTO{Kind: "cli", Command: a.Vendor.Command}
	}
	if a.Terminal != "" {
		return &appOpenDTO{Kind: "cli", Command: a.Terminal}
	}
	return nil
}

// postAppAction accepts the job and answers at once; the outcome is read from GET /api/apps.
func (s *Server) postAppAction(w http.ResponseWriter, r *http.Request) {
	id, action := r.PathValue("id"), r.PathValue("action")
	ip := s.remoteIP(r)
	// Record the outcome here because the request may have ended before the job finishes.
	done := func(j hostapps.Job) {
		if j.State != hostapps.JobFailed {
			return
		}
		e := model.AuditEntry{At: s.now(), Action: "app." + j.Action + ".fail", Target: j.App, Detail: j.Error, RemoteIP: ip}
		if err := s.st.AppendAudit(context.Background(), &e); err != nil {
			s.log.Error("panel: append audit", "action", e.Action, "err", err)
		}
	}
	err := s.apps.Begin(r.Context(), id, action, func() {
		s.audit(r, "app."+action, id, "")
	}, done)
	var pe *hostapps.PortError
	switch {
	case err == nil:
		w.WriteHeader(http.StatusAccepted)
	case errors.Is(err, hostapps.ErrUnknownApp), errors.Is(err, hostapps.ErrUnknownVerb):
		writeErr(w, http.StatusNotFound, codeNotFound, "not found", "")
	case errors.Is(err, hostapps.ErrBusy):
		writeErr(w, http.StatusConflict, codeConflict, "another app job is still running", "job")
	case errors.Is(err, hostapps.ErrUnsupported):
		writeErr(w, http.StatusConflict, codeConflict, "apps cannot be managed on this server", "host")
	case errors.As(err, &pe):
		writeErr(w, http.StatusConflict, codeConflict, pe.Error(), "port")
	case errors.Is(err, hostapps.ErrState):
		writeErr(w, http.StatusConflict, codeConflict, "the app is not in a state that allows this", "state")
	default:
		s.writeFail(w, err)
	}
}
