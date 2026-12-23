package panel

import "net/http"

func (s *Server) agentRoutes(m *http.ServeMux) {
	m.HandleFunc("GET /api/agents", s.authed(s.listAgents))
	m.HandleFunc("PUT /api/agents/{id}/model", s.authed(s.putAgentModel))
}

type agentDTO struct {
	ID        string           `json:"id"`
	Installed bool             `json:"installed"`
	Version   string           `json:"version"`
	SignedIn  *bool            `json:"signedIn"`
	Account   string           `json:"account"`
	Plan      string           `json:"plan"`
	Model     string           `json:"model"`
	Models    []string         `json:"models"`
	Commands  agentCommandsDTO `json:"commands"`
}

type agentCommandsDTO struct {
	Open    string `json:"open"`
	SignIn  string `json:"signIn"`
	SignOut string `json:"signOut"`
	Update  string `json:"update"`
}

func (s *Server) listAgents(w http.ResponseWriter, r *http.Request) {
	reason := s.apps.Unsupported()
	agents := []agentDTO{}
	if reason == "" {
		found, err := s.apps.Agents(r.Context())
		if err != nil {
			s.writeToolFail(w, err)
			return
		}
		for _, a := range found {
			agents = append(agents, agentDTO{
				ID: a.ID, Installed: a.Installed, Version: a.Version, SignedIn: a.SignedIn, Account: a.Account, Plan: a.Plan,
				Model: a.Model, Models: a.Models, Commands: agentCommandsDTO(a.Commands),
			})
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{"supported": reason == "", "reason": reason, "agents": agents})
}

func (s *Server) putAgentModel(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Model *string `json:"model"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	if req.Model == nil {
		s.writeFail(w, invalid("model", `model must be a name, or "" for the default`))
		return
	}
	id := r.PathValue("id")
	if err := s.apps.SetAgentModel(r.Context(), id, *req.Model); err != nil {
		s.writeToolFail(w, err)
		return
	}
	s.audit(r, "agent.model", id, *req.Model)
	w.WriteHeader(http.StatusNoContent)
}
