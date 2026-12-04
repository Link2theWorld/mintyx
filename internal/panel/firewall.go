package panel

import (
	"context"
	"net/http"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/model"
)

// HostFirewall lets a line's port in through the host's firewall; see hostfw.
type HostFirewall interface {
	Look(ctx context.Context) hostfw.Snapshot
	Open(ctx context.Context, b hostfw.Backend, r hostfw.Rule) error
	Close(ctx context.Context, b hostfw.Backend, r hostfw.Rule) error
}

// firewallLookEvery is how long the line list trusts what it last saw of the firewall.
const firewallLookEvery = time.Minute

// Line firewall states in the line list.
const (
	// firewallOpen: the host's ufw or firewalld lets the line's port in.
	firewallOpen = "open"
	// firewallClosed: ufw or firewalld is on and does not let the port in.
	firewallClosed = "closed"
	// firewallUnknown: no firewall the panel knows is on; there may be one of the admin's own.
	firewallUnknown = "unknown"
)

func lineRule(l model.Line) hostfw.Rule {
	return hostfw.Rule{Port: l.Port, Proto: string(l.Protocol.Network())}
}

// firewallSnapshot is what the host firewall lets in, looked at no more than once a minute.
func (s *Server) firewallSnapshot(ctx context.Context) hostfw.Snapshot {
	s.fwMu.Lock()
	defer s.fwMu.Unlock()
	if s.fwSeen != nil && s.now().Sub(s.fwSeenAt) < firewallLookEvery {
		return *s.fwSeen
	}
	snap := s.fw.Look(ctx)
	s.fwSeen, s.fwSeenAt = &snap, s.now()
	return snap
}

func (s *Server) forgetFirewall() {
	s.fwMu.Lock()
	s.fwSeen = nil
	s.fwMu.Unlock()
}

func lineFirewall(snap hostfw.Snapshot, l model.Line) string {
	switch {
	case snap.Backend == hostfw.None:
		return firewallUnknown
	case snap.Allows(lineRule(l)):
		return firewallOpen
	}
	return firewallClosed
}

// openFirewall lets line l's port in when the host runs ufw or firewalld and does not let it in
// yet. The rule is recorded as the panel's, to go with the line; a port the firewall let in
// already is someone else's and is left alone. Failing to open it does not undo the line: the
// line list then shows the port as closed. Callers hold s.mu.
func (s *Server) openFirewall(r *http.Request, l model.Line) {
	ctx := context.WithoutCancel(r.Context())
	rule := lineRule(l)
	snap := s.fw.Look(ctx)
	if snap.Backend == hostfw.None || snap.Allows(rule) {
		return
	}
	defer s.forgetFirewall()
	if err := s.fw.Open(ctx, snap.Backend, rule); err != nil {
		s.log.Error("panel: open the firewall", "rule", rule.String(), "err", err)
		s.audit(r, "firewall.open.fail", l.Name, rule.String()+": "+err.Error())
		return
	}
	if err := s.st.AddFirewallRule(ctx, rule.Port, l.Protocol.Network(), string(snap.Backend)); err != nil {
		s.log.Error("panel: record a firewall rule", "rule", rule.String(), "err", err)
	}
	s.audit(r, "firewall.open", l.Name, rule.String()+" ("+string(snap.Backend)+")")
}

// closeFirewall takes back the rule openFirewall added for a line's port, and nothing else.
// Callers hold s.mu.
func (s *Server) closeFirewall(r *http.Request, name string, port int, network model.Network) {
	ctx := context.WithoutCancel(r.Context())
	backend, found, err := s.st.FirewallRule(ctx, port, network)
	if err != nil {
		s.log.Error("panel: read a firewall rule", "port", port, "err", err)
		return
	}
	if !found {
		return
	}
	defer s.forgetFirewall()
	rule := hostfw.Rule{Port: port, Proto: string(network)}
	if err := s.fw.Close(ctx, hostfw.Backend(backend), rule); err != nil {
		// The record stays, so the next line on this port takes the rule over.
		s.log.Error("panel: close the firewall", "rule", rule.String(), "err", err)
		s.audit(r, "firewall.close.fail", name, rule.String()+": "+err.Error())
		return
	}
	if err := s.st.DeleteFirewallRule(ctx, port, network); err != nil {
		s.log.Error("panel: forget a firewall rule", "rule", rule.String(), "err", err)
	}
	s.audit(r, "firewall.close", name, rule.String()+" ("+backend+")")
}
