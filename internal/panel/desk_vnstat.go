package panel

import (
	"net/http"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

func (s *Server) vnstatRoutes(m *http.ServeMux) {
	m.HandleFunc("GET /api/vnstat", s.authed(s.getVnstat))
}

type vnstatDTO struct {
	Supported  bool                 `json:"supported"`
	Reason     string               `json:"reason"`
	Installed  bool                 `json:"installed"`
	Running    bool                 `json:"running"`
	Interfaces []vnstatInterfaceDTO `json:"interfaces"`
}

type vnstatInterfaceDTO struct {
	Name   string          `json:"name"`
	RX     uint64          `json:"rx"`
	TX     uint64          `json:"tx"`
	Hours  []vnstatSlotDTO `json:"hours"`
	Days   []vnstatSlotDTO `json:"days"`
	Months []vnstatSlotDTO `json:"months"`
}

type vnstatSlotDTO struct {
	// At keeps the server's zone: in another one it can fall in the day or month before.
	At time.Time `json:"at"`
	RX uint64    `json:"rx"`
	TX uint64    `json:"tx"`
}

func (s *Server) getVnstat(w http.ResponseWriter, r *http.Request) {
	reason := s.apps.Unsupported()
	d := vnstatDTO{Supported: reason == "", Reason: reason, Interfaces: []vnstatInterfaceDTO{}}
	if st, _ := s.apps.Get(r.Context(), "vnstat"); st.Installed {
		d.Installed, d.Running = true, st.Service == hostapps.ServiceRunning
		found, err := s.apps.Vnstat(r.Context())
		if err != nil {
			s.writeToolFail(w, err)
			return
		}
		for _, i := range found {
			d.Interfaces = append(d.Interfaces, vnstatInterfaceDTO{
				Name: i.Name, RX: i.RX, TX: i.TX, Hours: vnstatSlots(i.Hours), Days: vnstatSlots(i.Days), Months: vnstatSlots(i.Months),
			})
		}
	}
	writeJSON(w, http.StatusOK, d)
}

func vnstatSlots(slots []hostapps.TrafficSlot) []vnstatSlotDTO {
	out := make([]vnstatSlotDTO, len(slots))
	for i, t := range slots {
		out[i] = vnstatSlotDTO(t)
	}
	return out
}
