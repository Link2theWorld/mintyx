package panel

import (
	"errors"
	"fmt"
	"net/http"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

func (s *Server) dockerRoutes(m *http.ServeMux) {
	m.HandleFunc("GET /api/docker", s.authed(s.getDocker))
	m.HandleFunc("GET /api/docker/stats", s.authed(s.getDockerStats))
	m.HandleFunc("GET /api/docker/containers/{id}/log", s.authed(s.getDockerLog))
	m.HandleFunc("POST /api/docker/containers/{id}/{action}", s.authed(s.postDockerContainer))
	m.HandleFunc("DELETE /api/docker/containers/{id}", s.authed(s.deleteDockerContainer))
	m.HandleFunc("DELETE /api/docker/images/{id}", s.authed(s.deleteDockerImage))
	m.HandleFunc("POST /api/docker/prune", s.authed(s.pruneDocker))
}

type dockerDTO struct {
	Supported  bool                 `json:"supported"`
	Reason     string               `json:"reason"`
	Installed  bool                 `json:"installed"`
	Running    bool                 `json:"running"`
	Version    string               `json:"version"`
	Containers []dockerContainerDTO `json:"containers"`
	Images     []dockerImageDTO     `json:"images"`
	Usage      []dockerUsageDTO     `json:"usage"`
}

type dockerContainerDTO struct {
	ID        string          `json:"id"`
	Name      string          `json:"name"`
	Image     string          `json:"image"`
	State     string          `json:"state"`
	Status    string          `json:"status"`
	Health    string          `json:"health"`
	Ports     []dockerPortDTO `json:"ports"`
	Project   string          `json:"project"`
	CreatedAt *time.Time      `json:"createdAt"`
}

type dockerPortDTO struct {
	Address   string `json:"address"`
	Host      int    `json:"host"`
	Container int    `json:"container"`
	Proto     string `json:"proto"`
}

type dockerImageDTO struct {
	ID         string     `json:"id"`
	Name       string     `json:"name"`
	Size       int64      `json:"size"`
	CreatedAt  *time.Time `json:"createdAt"`
	Containers int        `json:"containers"`
}

type dockerUsageDTO struct {
	Kind        string `json:"kind"`
	Size        int64  `json:"size"`
	Reclaimable int64  `json:"reclaimable"`
}

type dockerStatsDTO struct {
	ID         string  `json:"id"`
	CPUPercent float64 `json:"cpuPercent"`
	MemUsed    uint64  `json:"memUsed"`
	MemLimit   uint64  `json:"memLimit"`
	NetRx      uint64  `json:"netRx"`
	NetTx      uint64  `json:"netTx"`
}

func (s *Server) getDocker(w http.ResponseWriter, r *http.Request) {
	reason := s.apps.Unsupported()
	out := dockerDTO{Supported: reason == "", Reason: reason, Containers: []dockerContainerDTO{}, Images: []dockerImageDTO{}, Usage: []dockerUsageDTO{}}
	if reason != "" {
		writeJSON(w, http.StatusOK, out)
		return
	}
	d, err := s.apps.Docker(r.Context())
	if err != nil {
		s.writeDockerFail(w, err)
		return
	}
	out.Installed, out.Running, out.Version = d.Installed, d.Running, d.Version
	for _, c := range d.Containers {
		dto := dockerContainerDTO{
			ID: c.ID, Name: c.Name, Image: c.Image, State: c.State, Status: c.Status, Health: c.Health,
			Ports: []dockerPortDTO{}, Project: c.Project, CreatedAt: timeOrNil(c.CreatedAt),
		}
		for _, p := range c.Ports {
			dto.Ports = append(dto.Ports, dockerPortDTO(p))
		}
		out.Containers = append(out.Containers, dto)
	}
	for _, i := range d.Images {
		out.Images = append(out.Images, dockerImageDTO{ID: i.ID, Name: i.Name, Size: i.Size, CreatedAt: timeOrNil(i.CreatedAt), Containers: i.Containers})
	}
	for _, u := range d.Usage {
		out.Usage = append(out.Usage, dockerUsageDTO(u))
	}
	writeJSON(w, http.StatusOK, out)
}

func (s *Server) getDockerStats(w http.ResponseWriter, r *http.Request) {
	stats, err := s.apps.DockerStats(r.Context())
	if err != nil {
		s.writeDockerFail(w, err)
		return
	}
	out := []dockerStatsDTO{}
	for _, v := range stats {
		out = append(out, dockerStatsDTO(v))
	}
	writeJSON(w, http.StatusOK, map[string]any{"containers": out})
}

// getDockerLog needs a sign-in that may write: programs print passwords and people's data.
func (s *Server) getDockerLog(w http.ResponseWriter, r *http.Request) {
	if !s.mayWrite(w, r) {
		return
	}
	lines, err := s.apps.DockerLog(r.Context(), r.PathValue("id"))
	if err != nil {
		s.writeDockerFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"lines": lines})
}

func (s *Server) postDockerContainer(w http.ResponseWriter, r *http.Request) {
	action := r.PathValue("action")
	name, err := s.apps.DockerContainerAction(r.Context(), r.PathValue("id"), action)
	s.dockerChanged(w, r, "docker."+action, name, err)
}

func (s *Server) deleteDockerContainer(w http.ResponseWriter, r *http.Request) {
	name, err := s.apps.RemoveDockerContainer(r.Context(), r.PathValue("id"))
	s.dockerChanged(w, r, "docker.remove", name, err)
}

func (s *Server) deleteDockerImage(w http.ResponseWriter, r *http.Request) {
	name, err := s.apps.RemoveDockerImage(r.Context(), r.PathValue("id"))
	s.dockerChanged(w, r, "docker.image.remove", name, err)
}

func (s *Server) dockerChanged(w http.ResponseWriter, r *http.Request, action, name string, err error) {
	if err != nil {
		s.writeDockerFail(w, err)
		return
	}
	s.audit(r, action, name, "")
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) pruneDocker(w http.ResponseWriter, r *http.Request) {
	freed, err := s.apps.PruneDocker(r.Context())
	// One that failed halfway has removed images all the same.
	if err == nil || freed > 0 {
		s.audit(r, "docker.prune", "docker", fmt.Sprintf("freed %d bytes", freed))
	}
	if err != nil {
		s.writeDockerFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"freed": freed})
}

func (s *Server) writeDockerFail(w http.ResponseWriter, err error) {
	if errors.Is(err, hostapps.ErrUnknownContainer) || errors.Is(err, hostapps.ErrUnknownImage) {
		writeErr(w, http.StatusNotFound, codeNotFound, "not found", "")
		return
	}
	s.writeToolFail(w, err)
}
