package panel

import (
	"context"
	"errors"
	"io/fs"
	"net/http"
	"strconv"

	"github.com/Link2theWorld/mintyx/internal/hostproc"
)

func (s *Server) processRoutes(m *http.ServeMux) {
	m.HandleFunc("GET /api/host/processes", s.authed(s.listProcesses))
	m.HandleFunc("POST /api/host/processes/{pid}/end", s.authed(s.endProcess))
}

type processDTO struct {
	PID        int     `json:"pid"`
	Started    uint64  `json:"started"`
	Name       string  `json:"name"`
	Command    string  `json:"command"`
	User       string  `json:"user"`
	CPUPercent float64 `json:"cpuPercent"`
	Memory     uint64  `json:"memory"`
	Role       string  `json:"role"`
}

// ownPrograms are the panel's Xray and its Caddy for Naive lines.
func (s *Server) ownPrograms(ctx context.Context) hostproc.Own {
	st := s.eng.Status(ctx)
	own := hostproc.Own{}
	if st.Running {
		own.Xray = st.PID
	}
	if st.Naive != nil && st.Naive.Running {
		own.Caddy = st.Naive.PID
	}
	return own
}

// listProcesses needs a sign-in that may write: a command line can hold a password.
func (s *Server) listProcesses(w http.ResponseWriter, r *http.Request) {
	if !s.mayWrite(w, r) {
		return
	}
	list, err := s.procs.List(r.Context(), s.ownPrograms(r.Context()))
	if err != nil {
		s.writeHostFail(w, err)
		return
	}
	out := make([]processDTO, len(list))
	for i, p := range list {
		out[i] = processDTO{PID: p.PID, Started: p.Started, Name: p.Name, Command: p.Command, User: p.User, CPUPercent: p.CPU, Memory: p.Memory, Role: p.Role}
	}
	writeJSON(w, http.StatusOK, map[string]any{"processes": out})
}

func (s *Server) endProcess(w http.ResponseWriter, r *http.Request) {
	pid, err := strconv.Atoi(r.PathValue("pid"))
	if err != nil || pid <= 0 {
		writeErr(w, http.StatusNotFound, codeNotFound, "not found", "")
		return
	}
	var req struct {
		Started *uint64 `json:"started"`
		Force   bool    `json:"force"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	if req.Started == nil {
		s.writeFail(w, invalid("started", "started says which process is meant; take it from the list"))
		return
	}
	name, err := s.procs.End(pid, *req.Started, req.Force, s.ownPrograms(r.Context()))
	switch {
	case errors.Is(err, hostproc.ErrNotFound):
		writeErr(w, http.StatusNotFound, codeNotFound, "not found", "")
	case errors.Is(err, hostproc.ErrOther):
		s.writeFail(w, conflict("state", "that process has ended; another one has its number now"))
	case errors.Is(err, hostproc.ErrProtected):
		writeErr(w, http.StatusForbidden, codeForbidden, "the server or the panel does not work without this process", "pid")
	case err != nil:
		s.writeHostFail(w, err)
	default:
		detail := "pid " + strconv.Itoa(pid)
		if req.Force {
			detail += ", SIGKILL"
		}
		s.audit(r, "process.end", name, detail)
		w.WriteHeader(http.StatusNoContent)
	}
}

// writeHostFail answers for what the panel does to the host itself, without an app: a panel that
// is not root may not, and one that is not on Linux has nothing to look at.
func (s *Server) writeHostFail(w http.ResponseWriter, err error) {
	if errors.Is(err, fs.ErrPermission) || errors.Is(err, fs.ErrNotExist) {
		err = conflict("host", "the panel cannot do this on this server")
	}
	s.writeToolFail(w, err)
}
