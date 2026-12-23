package panel

import (
	"errors"
	"net/http"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
	"github.com/Link2theWorld/mintyx/internal/model"
)

func (s *Server) siteRoutes(m *http.ServeMux) {
	m.HandleFunc("GET /api/sites/{server}", s.authed(s.listSites))
	m.HandleFunc("POST /api/sites/{server}", s.authed(s.createSite))
	m.HandleFunc("PUT /api/sites/{server}/{id}", s.authed(s.updateSite))
	m.HandleFunc("DELETE /api/sites/{server}/{id}", s.authed(s.deleteSite))
	m.HandleFunc("POST /api/sites/{server}/reload", s.authed(s.reloadSites))
	m.HandleFunc("GET /api/sites/{server}/log", s.authed(s.getSiteLog))
}

type siteDTO struct {
	ID      string   `json:"id"`
	Domains []string `json:"domains"`
	Ports   []int    `json:"ports"`
	HTTPS   bool     `json:"https"`
	Kind    string   `json:"kind"`
	Target  string   `json:"target"`
	Managed bool     `json:"managed"`
	File    string   `json:"file"`
}

func siteOf(v hostapps.Site) siteDTO {
	return siteDTO{
		ID: v.ID, Domains: append([]string{}, v.Domains...), Ports: append([]int{}, v.Ports...), HTTPS: v.HTTPS,
		Kind: v.Kind, Target: v.Target, Managed: v.ID != "", File: v.File,
	}
}

type siteRequest struct {
	Domain string `json:"domain"`
	Port   int    `json:"port"`
	Kind   string `json:"kind"`
	Target string `json:"target"`
	HTTPS  bool   `json:"https"`
}

func (r siteRequest) site() hostapps.SiteRequest {
	return hostapps.SiteRequest{Domain: r.Domain, Port: r.Port, Kind: r.Kind, Target: r.Target, HTTPS: r.HTTPS}
}

func (s *Server) listSites(w http.ResponseWriter, r *http.Request) {
	reason := s.apps.Unsupported()
	found, err := s.apps.Sites(r.Context(), r.PathValue("server"))
	if err != nil && !errors.Is(err, hostapps.ErrUnsupported) {
		s.writeSiteFail(w, err)
		return
	}
	sites := []siteDTO{}
	for _, v := range found.Sites {
		sites = append(sites, siteOf(v))
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"supported": reason == "", "reason": reason, "installed": found.Installed, "running": found.Running,
		"configOk": found.ConfigError == "", "configError": found.ConfigError, "sites": sites,
	})
}

func (s *Server) createSite(w http.ResponseWriter, r *http.Request) {
	var req siteRequest
	if !decodeJSON(w, r, &req) {
		return
	}
	lineOn, ok := s.lineOnPort(w, r)
	if !ok {
		return
	}
	server := r.PathValue("server")
	made, err := s.apps.CreateSite(r.Context(), server, req.site(), lineOn)
	if err != nil {
		s.writeSiteFail(w, err)
		return
	}
	s.audit(r, "site.create", server+"/"+made.ID, made.Kind+" "+made.Target)
	writeJSON(w, http.StatusCreated, siteOf(made))
}

func (s *Server) updateSite(w http.ResponseWriter, r *http.Request) {
	var req siteRequest
	if !decodeJSON(w, r, &req) {
		return
	}
	lineOn, ok := s.lineOnPort(w, r)
	if !ok {
		return
	}
	server, id := r.PathValue("server"), r.PathValue("id")
	made, err := s.apps.UpdateSite(r.Context(), server, id, req.site(), lineOn)
	if err != nil {
		s.writeSiteFail(w, err)
		return
	}
	detail := made.Kind + " " + made.Target
	if made.ID != id {
		detail = made.ID + " " + detail
	}
	s.audit(r, "site.update", server+"/"+id, detail)
	writeJSON(w, http.StatusOK, siteOf(made))
}

func (s *Server) deleteSite(w http.ResponseWriter, r *http.Request) {
	server, id := r.PathValue("server"), r.PathValue("id")
	if err := s.apps.DeleteSite(r.Context(), server, id); err != nil {
		s.writeSiteFail(w, err)
		return
	}
	s.audit(r, "site.delete", server+"/"+id, "")
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) reloadSites(w http.ResponseWriter, r *http.Request) {
	server := r.PathValue("server")
	if err := s.apps.ReloadSites(r.Context(), server); err != nil {
		s.writeSiteFail(w, err)
		return
	}
	s.audit(r, "site.reload", server, "")
	w.WriteHeader(http.StatusNoContent)
}

// getSiteLog needs a sign-in that may write: the log tells who visited what.
func (s *Server) getSiteLog(w http.ResponseWriter, r *http.Request) {
	if !s.mayWrite(w, r) {
		return
	}
	lines, err := s.apps.SiteLog(r.Context(), r.PathValue("server"))
	if err != nil {
		s.writeSiteFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"lines": lines})
}

// lineOnPort looks a port up among the lines, those switched off included: switching one on
// again takes its port back, from whatever holds it.
func (s *Server) lineOnPort(w http.ResponseWriter, r *http.Request) (hostapps.LineOn, bool) {
	lines, err := s.st.ListLines(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return nil, false
	}
	return func(port int, udp bool) string {
		network := model.TCP
		if udp {
			network = model.UDP
		}
		for _, l := range lines {
			if usedPorts([]model.Line{l})[portKey{port, network}] {
				return l.Name
			}
		}
		return ""
	}, true
}

func (s *Server) writeSiteFail(w http.ResponseWriter, err error) {
	var ce *hostapps.SiteConflictError
	switch {
	case errors.Is(err, hostapps.ErrUnknownSite):
		writeErr(w, http.StatusNotFound, codeNotFound, "not found", "")
	case errors.As(err, &ce):
		writeErr(w, http.StatusConflict, codeConflict, ce.Msg, ce.Field)
	default:
		s.writeToolFail(w, err)
	}
}
