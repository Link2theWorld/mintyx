package panel

import (
	"context"
	"net/http"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/model"
)

// HostFirewall lets a line's port in through the host's firewall, and shows the admin what it lets
// in; see hostfw.
type HostFirewall interface {
	Look(ctx context.Context) hostfw.Snapshot
	Open(ctx context.Context, b hostfw.Backend, r hostfw.Rule) error
	Close(ctx context.Context, b hostfw.Backend, r hostfw.Rule) error
	List(ctx context.Context) (hostfw.Backend, []hostfw.Opening)
	Withdraw(ctx context.Context, b hostfw.Backend, o hostfw.Opening) error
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

// lineRules are the firewall rules that let line l in: one for each transport it listens on.
func lineRules(l model.Line) []hostfw.Rule {
	networks := l.Networks()
	rules := make([]hostfw.Rule, len(networks))
	for i, n := range networks {
		rules[i] = hostfw.Rule{Port: l.Port, Proto: string(n)}
	}
	return rules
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

// lineFirewall is open only when every one of the line's transports is let in.
func lineFirewall(snap hostfw.Snapshot, l model.Line) string {
	if snap.Backend == hostfw.None {
		return firewallUnknown
	}
	for _, rule := range lineRules(l) {
		if !snap.Allows(rule) {
			return firewallClosed
		}
	}
	return firewallOpen
}

// openFirewall lets line l's port in, on each transport it listens on, when the host runs ufw or
// firewalld and does not let it in yet. Each rule is recorded as the panel's, to go with the line;
// a port the firewall let in already is someone else's and is left alone. Failing to open one does
// not undo the line: the line list then shows the port as closed. Callers hold s.mu.
func (s *Server) openFirewall(r *http.Request, l model.Line) {
	s.openRules(context.WithoutCancel(r.Context()), func(action, detail string) { s.audit(r, action, l.Name, detail) }, lineRules(l))
}

// openRules is openFirewall for any rules; note writes the audit log entries. Callers hold s.mu.
func (s *Server) openRules(ctx context.Context, note func(action, detail string), rules []hostfw.Rule) {
	snap := s.fw.Look(ctx)
	if snap.Backend == hostfw.None {
		return
	}
	for _, rule := range rules {
		if snap.Allows(rule) {
			continue
		}
		defer s.forgetFirewall()
		if err := s.fw.Open(ctx, snap.Backend, rule); err != nil {
			s.log.Error("panel: open the firewall", "rule", rule.String(), "err", err)
			note("firewall.open.fail", rule.String()+": "+err.Error())
			continue
		}
		if err := s.st.AddFirewallRule(ctx, rule.Port, model.Network(rule.Proto), string(snap.Backend)); err != nil {
			s.log.Error("panel: record a firewall rule", "rule", rule.String(), "err", err)
		}
		note("firewall.open", rule.String()+" ("+string(snap.Backend)+")")
	}
}

// closeLineFirewall takes back the rules openFirewall added for line l, on each of its transports.
func (s *Server) closeLineFirewall(r *http.Request, name string, l model.Line) {
	for _, network := range l.Networks() {
		s.closeFirewall(r, name, l.Port, network)
	}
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
