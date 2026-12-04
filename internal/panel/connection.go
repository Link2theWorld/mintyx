package panel

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"strings"

	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/model"
)

const (
	// A connection idle for less than this is too eager to close: a chat app between messages,
	// say, would reconnect all day.
	minConnIdle  = 10
	maxConnIdle  = 86400
	maxHandshake = 60
)

// connectionDTO is how long Xray keeps connections. 0 means the default shown beside it.
type connectionDTO struct {
	ConnIdle         int `json:"connIdle"`
	Handshake        int `json:"handshake"`
	DefaultConnIdle  int `json:"defaultConnIdle"`
	DefaultHandshake int `json:"defaultHandshake"`
}

func connectionToDTO(p model.ConnPolicy) connectionDTO {
	return connectionDTO{ConnIdle: p.ConnIdle, Handshake: p.Handshake,
		DefaultConnIdle: engine.DefaultConnIdle, DefaultHandshake: engine.DefaultHandshake}
}

func (s *Server) getConnection(w http.ResponseWriter, r *http.Request) {
	p, err := s.st.ConnPolicy(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, connectionToDTO(p))
}

func (s *Server) putConnection(w http.ResponseWriter, r *http.Request) {
	var in connectionDTO
	if !decodeJSON(w, r, &in) {
		return
	}
	switch {
	case in.ConnIdle != 0 && (in.ConnIdle < minConnIdle || in.ConnIdle > maxConnIdle):
		s.writeFail(w, invalid("connIdle", fmt.Sprintf("connIdle must be 0 for the default, or %d to %d seconds", minConnIdle, maxConnIdle)))
		return
	case in.Handshake < 0 || in.Handshake > maxHandshake:
		s.writeFail(w, invalid("handshake", fmt.Sprintf("handshake must be 0 for the default, or 1 to %d seconds", maxHandshake)))
		return
	}
	p := model.ConnPolicy{ConnIdle: in.ConnIdle, Handshake: in.Handshake}
	s.mu.Lock()
	defer s.mu.Unlock()
	wasRefused := s.configRefused
	ctx := context.WithoutCancel(r.Context())
	prev, err := s.st.ConnPolicy(ctx)
	if err == nil {
		err = s.st.SetConnPolicy(ctx, p)
	}
	if err != nil {
		s.writeFail(w, err)
		return
	}
	syncErr := s.syncLocked(ctx)
	if errors.Is(syncErr, ErrConfigRejected) {
		undone, err := s.undoRefused(ctx, wasRefused,
			func(ctx context.Context) error { return s.st.SetConnPolicy(ctx, prev) },
			func(ctx context.Context) error { return s.st.SetConnPolicy(ctx, p) })
		if err != nil {
			s.writeFail(w, errors.Join(syncErr, err))
			return
		}
		if undone {
			s.writeFail(w, invalid("connection", "Xray refused these values, so they were not saved: "+syncErr.Error()))
			return
		}
	}
	s.audit(r, "settings.connection", "connection", connectionChanges(prev, p))
	respondSynced(w, syncErr, http.StatusOK, connectionToDTO(p))
}

func connectionChanges(prev, next model.ConnPolicy) string {
	seconds := func(v, def int) string {
		if v == 0 {
			return fmt.Sprintf("default (%ds)", def)
		}
		return fmt.Sprintf("%ds", v)
	}
	var out []string
	if prev.ConnIdle != next.ConnIdle {
		out = append(out, "connIdle "+seconds(prev.ConnIdle, engine.DefaultConnIdle)+" → "+seconds(next.ConnIdle, engine.DefaultConnIdle))
	}
	if prev.Handshake != next.Handshake {
		out = append(out, "handshake "+seconds(prev.Handshake, engine.DefaultHandshake)+" → "+seconds(next.Handshake, engine.DefaultHandshake))
	}
	return strings.Join(out, "; ")
}
