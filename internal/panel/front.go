package panel

import (
	"context"
	"net/http"
	"slices"
	"strings"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// A REALITY line may hand what it does not recognise to a Naive line of this server instead of
// another site: the two then share one port, usually 443. The Naive line listens on loopback,
// its visitors dial the REALITY line's port, and probes see the Naive line's own certificate
// and cover site. These keep the pair consistent.

// checkFront validates REALITY line l whose target is a Naive line, among the stored lines,
// and fills in its Target, which the line list shows.
func checkFront(lines []model.Line, l *model.Line) error {
	if l.Protocol != model.VLESSReality || l.Reality == nil || l.Reality.TargetLineID == 0 {
		return nil
	}
	id := l.Reality.TargetLineID
	i := slices.IndexFunc(lines, func(t model.Line) bool { return t.ID == id })
	if i < 0 || lines[i].Protocol != model.Naive || lines[i].Naive == nil {
		return invalid("reality.targetLineId", "target line must be a Naive line of this server")
	}
	n := lines[i]
	if l.Enabled && !n.Enabled {
		return invalid("reality.targetLineId", "the Naive line "+n.Name+" is switched off; switch it on first")
	}
	if !hasName(l.Reality.ServerNames, n.Naive.Domain) {
		return invalid("reality.serverNames", "server names must include "+n.Naive.Domain+", the Naive line's domain: probes are shown its certificate, which is for that name")
	}
	others := slices.DeleteFunc(slices.Clone(lines), func(o model.Line) bool { return o.ID == l.ID })
	l.Reality.Target = model.NaiveTarget(append(others, *l), n)
	return nil
}

// checkFronted refuses a change to Naive line l that would break a REALITY line handing it
// connections: switching it off under an enabled one, or a domain it no longer answers to.
func checkFronted(lines []model.Line, l model.Line) error {
	if l.Protocol != model.Naive || l.Naive == nil {
		return nil
	}
	for _, f := range model.Fronts(lines, l.ID) {
		if f.Enabled && !l.Enabled {
			return conflict("enabled", "the REALITY line "+f.Name+" hands connections to this line; point its target elsewhere or switch it off first")
		}
		if !hasName(f.Reality.ServerNames, l.Naive.Domain) {
			return conflict("naive.domain", "the REALITY line "+f.Name+" hands connections to this line and does not answer to "+l.Naive.Domain+"; add the name to its server names first")
		}
	}
	return nil
}

// checkUnfronted refuses to delete a Naive line a REALITY line hands connections to.
func checkUnfronted(lines []model.Line, l model.Line) error {
	if fronts := model.Fronts(lines, l.ID); l.Protocol == model.Naive && len(fronts) > 0 {
		return conflict("line", "the REALITY line "+fronts[0].Name+" hands connections to this line; point its target elsewhere first")
	}
	return nil
}

func hasName(names []string, name string) bool {
	return slices.ContainsFunc(names, func(n string) bool { return strings.EqualFold(n, name) })
}

// frontOf is the REALITY line a fronted Naive line's visitors dial, else the first one pointing
// at it, enabled or not. ok is false when none does.
func frontOf(lines []model.Line, naiveID int64) (model.Line, bool) {
	if f, ok := model.Front(lines, naiveID); ok {
		return f, true
	}
	if fronts := model.Fronts(lines, naiveID); len(fronts) > 0 {
		return fronts[0], true
	}
	return model.Line{}, false
}

// fronted is the set of Naive lines some REALITY line hands connections to.
func fronted(lines []model.Line) map[int64]bool {
	out := map[int64]bool{}
	for _, l := range lines {
		if l.Protocol == model.VLESSReality && l.Reality != nil && l.Reality.TargetLineID != 0 {
			out[l.Reality.TargetLineID] = true
		}
	}
	return out
}

// refront fixes the firewall after a change to which Naive lines are fronted: one reached
// through a REALITY line now listens on loopback and its own port is closed again, and one no
// longer fronted listens on every address and has its port opened. before is the fronted set
// ahead of the change. Callers hold s.mu.
func (s *Server) refront(r *http.Request, before map[int64]bool) {
	lines, err := s.st.ListLines(context.WithoutCancel(r.Context()))
	if err != nil {
		s.log.Error("panel: list lines for the firewall", "err", err)
		return
	}
	after := fronted(lines)
	for _, l := range lines {
		switch {
		case l.Protocol != model.Naive || before[l.ID] == after[l.ID]:
		case after[l.ID]:
			s.closeFirewall(r, l.Name, l.Port, l.Network())
		default:
			s.openFirewall(r, l)
		}
	}
}
