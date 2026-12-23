package panel

import (
	"context"
	"errors"
	"io/fs"
	"net"
	"net/http"
	"net/url"
	"slices"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/hosttune"
	"github.com/Link2theWorld/mintyx/internal/model"
)

func (s *Server) networkRoutes(m *http.ServeMux) {
	m.HandleFunc("GET /api/host/network", s.authed(s.getNetwork))
	m.HandleFunc("POST /api/host/firewall", s.authed(s.openPort))
	m.HandleFunc("DELETE /api/host/firewall/{proto}/{port}", s.authed(s.closePort))
	m.HandleFunc("PUT /api/host/boost", s.authed(s.putBoost))
}

// firewallWait bounds one change of the firewall: one that hangs, as when something else holds its
// lock, would keep every line from being changed.
const firewallWait = time.Minute

// Why an open port cannot be closed in the firewall window.
const (
	lockedBySSH         = "ssh"
	lockedByPanel       = "panel"
	lockedByLine        = "line"
	lockedByCertificate = "certificate"
	// lockedByRule: the firewall rule says more than a port; see hostfw.Opening.Fixed.
	lockedByRule = "rule"
)

type openPortDTO struct {
	From     int    `json:"from"`
	To       int    `json:"to"`
	Proto    string `json:"proto"`
	Line     string `json:"line"`
	Locked   bool   `json:"locked"`
	LockedBy string `json:"lockedBy"`
}

type boostDTO struct {
	Supported  bool   `json:"supported"`
	On         bool   `json:"on"`
	Congestion string `json:"congestion"`
	Qdisc      string `json:"qdisc"`
}

func boostOf(st hosttune.State) boostDTO {
	return boostDTO{Supported: st.Supported, On: st.On, Congestion: st.Congestion, Qdisc: st.Qdisc}
}

func (s *Server) getNetwork(w http.ResponseWriter, r *http.Request) {
	backend, open := s.fw.List(r.Context())
	uses, err := s.portUses(r)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	ports := []openPortDTO{}
	for _, o := range open {
		by := uses.lock(o)
		p := openPortDTO{From: o.From, To: o.To, Proto: o.Proto, Line: uses.lineNames(o), Locked: by != "", LockedBy: by}
		// Two rules may open the same port, such as ufw's "OpenSSH" and "22/tcp". They show as one,
		// which can be closed when one of them can.
		i := slices.IndexFunc(ports, func(q openPortDTO) bool { return q.From == p.From && q.To == p.To && q.Proto == p.Proto })
		if i < 0 {
			ports = append(ports, p)
		} else if !p.Locked {
			ports[i] = p
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"firewall": map[string]any{"backend": string(backend), "ports": ports},
		"boost":    boostOf(s.tuner.State()),
	})
}

// portUses are what this server needs its open ports for.
type portUses struct {
	// needed are the ports that stay open, by why, most important first.
	needed []neededPort
	lines  []namedPort
}

type neededPort struct {
	rule hostfw.Rule
	by   string
}

type namedPort struct {
	rule hostfw.Rule
	name string
}

func (s *Server) portUses(r *http.Request) (portUses, error) {
	ctx := r.Context()
	lines, err := s.st.ListLines(ctx)
	if err != nil {
		return portUses{}, err
	}
	var u portUses
	tcp := func(port int, by string) {
		u.needed = append(u.needed, neededPort{hostfw.Rule{Port: port, Proto: string(model.TCP)}, by})
	}
	for _, p := range s.sshPorts(ctx) {
		tcp(p, lockedBySSH)
	}
	for _, p := range s.panelPorts(r) {
		tcp(p, lockedByPanel)
	}
	behind := fronted(lines)
	for _, l := range lines {
		// Reached through the REALITY line in front of it, on that line's port.
		if behind[l.ID] && l.Listen == "" {
			continue
		}
		for _, rule := range lineRules(l) {
			u.lines = append(u.lines, namedPort{rule, l.Name})
			if l.Enabled {
				u.needed = append(u.needed, neededPort{rule, lockedByLine})
			}
		}
	}
	if slices.ContainsFunc(lines, func(l model.Line) bool { return lineCertDomain(l) != "" }) {
		u.needed = append(u.needed, neededPort{certPort, lockedByCertificate})
	}
	return u, nil
}

// panelPorts are the ports the panel is reached on: its own, and through a reverse proxy the one
// this request was sent to.
func (s *Server) panelPorts(r *http.Request) []int {
	var out []int
	for p := range s.reserved {
		out = append(out, p)
	}
	if a, ok := r.Context().Value(http.LocalAddrContextKey).(*net.TCPAddr); ok {
		out = append(out, a.Port)
	}
	if s.fromProxy(r) && viaProxy(r) {
		port := 80
		if s.isHTTPS(r) {
			port = 443
		}
		if p, err := strconv.Atoi((&url.URL{Host: r.Host}).Port()); err == nil {
			port = p
		}
		out = append(out, port)
	}
	return out
}

// lock says why o has to stay, "" when it may be closed.
func (u portUses) lock(o hostfw.Opening) string {
	for _, n := range u.needed {
		if o.Covers(n.rule) {
			return n.by
		}
	}
	if o.Fixed {
		return lockedByRule
	}
	return ""
}

// lineNames are the lines on o's ports, switched off or not.
func (u portUses) lineNames(o hostfw.Opening) string {
	var names []string
	for _, l := range u.lines {
		if o.Covers(l.rule) && !slices.Contains(names, l.name) {
			names = append(names, l.name)
		}
	}
	return strings.Join(names, ", ")
}

// firewallError is a refusal of ufw or firewalld, in its own words.
func firewallError(err error) error {
	return &hostapps.ToolError{Command: "firewall", Output: err.Error()}
}

func (s *Server) openPort(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Port  int    `json:"port"`
		Proto string `json:"proto"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	if !validPort(req.Port) {
		s.writeFail(w, invalid("port", "port must be between 1 and 65535"))
		return
	}
	var rules []hostfw.Rule
	switch req.Proto {
	case "tcp", "udp":
		rules = []hostfw.Rule{{Port: req.Port, Proto: req.Proto}}
	case "":
		rules = []hostfw.Rule{{Port: req.Port, Proto: "tcp"}, {Port: req.Port, Proto: "udp"}}
	default:
		s.writeFail(w, invalid("proto", `proto must be "tcp", "udp" or "" for both`))
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	ctx, cancel := context.WithTimeout(context.WithoutCancel(r.Context()), firewallWait)
	defer cancel()
	backend, open := s.fw.List(ctx)
	if backend == hostfw.None {
		s.writeFail(w, conflict("state", "neither ufw nor firewalld is on"))
		return
	}
	for _, rule := range rules {
		// The rule is the admin's, not recorded as the panel's for a line, so it stays when a line
		// on this port goes.
		if slices.ContainsFunc(open, func(o hostfw.Opening) bool { return o.Covers(rule) }) {
			continue
		}
		s.forgetFirewall()
		if err := s.fw.Open(ctx, backend, rule); err != nil {
			s.audit(r, "firewall.open.fail", rule.String(), err.Error())
			s.writeToolFail(w, firewallError(err))
			return
		}
		s.audit(r, "firewall.open", rule.String(), string(backend))
	}
	w.WriteHeader(http.StatusNoContent)
}

// pathOpening reads {proto}/{port} of the path, "any" standing for both and "8000-8100" for a range.
func pathOpening(r *http.Request) (from, to int, proto string, ok bool) {
	switch proto = r.PathValue("proto"); proto {
	case "tcp", "udp":
	case "any":
		proto = ""
	default:
		return 0, 0, "", false
	}
	lo, hi, isRange := strings.Cut(r.PathValue("port"), "-")
	from, err := strconv.Atoi(lo)
	to = from
	if err == nil && isRange {
		to, err = strconv.Atoi(hi)
	}
	return from, to, proto, err == nil && validPort(from) && validPort(to)
}

func (s *Server) closePort(w http.ResponseWriter, r *http.Request) {
	from, to, proto, ok := pathOpening(r)
	if !ok {
		writeErr(w, http.StatusNotFound, codeNotFound, "not found", "")
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	ctx, cancel := context.WithTimeout(context.WithoutCancel(r.Context()), firewallWait)
	defer cancel()
	same := func(o hostfw.Opening) bool { return o.From == from && o.To == to && o.Proto == proto }
	find := func() (hostfw.Backend, hostfw.Opening, bool) {
		backend, open := s.fw.List(ctx)
		// A plain rule goes before one of the same ports that says more.
		i := slices.IndexFunc(open, func(o hostfw.Opening) bool { return same(o) && !o.Fixed })
		if i < 0 {
			i = slices.IndexFunc(open, same)
		}
		if i < 0 {
			return backend, hostfw.Opening{}, false
		}
		return backend, open[i], true
	}
	backend, o, found := find()
	if backend == hostfw.None {
		s.writeFail(w, conflict("state", "neither ufw nor firewalld is on"))
		return
	}
	if !found {
		writeErr(w, http.StatusNotFound, codeNotFound, "not found", "")
		return
	}
	// Not cut short with the request: SSH's port has to be found before anything is shut.
	uses, err := s.portUses(r.WithContext(ctx))
	if err != nil {
		s.writeFail(w, err)
		return
	}
	if by := uses.lock(o); by != "" {
		s.writeFail(w, conflict("port", lockedText[by]))
		return
	}
	defer s.forgetFirewall()
	if err := s.fw.Withdraw(ctx, backend, o); err != nil {
		s.audit(r, "firewall.close.fail", o.String(), err.Error())
		s.writeToolFail(w, firewallError(err))
		return
	}
	// ufw answers "Could not delete non-existent rule" with success.
	if _, still, found := find(); found && !still.Fixed {
		err := errors.New("the firewall still lets " + o.String() + " in")
		s.audit(r, "firewall.close.fail", o.String(), err.Error())
		s.writeToolFail(w, firewallError(err))
		return
	}
	// One the panel opened for a line that is now switched off: there is no rule left to go with
	// the line, and switching it on opens the port again.
	if o.From == o.To {
		for _, n := range []model.Network{model.TCP, model.UDP} {
			if !o.Covers(hostfw.Rule{Port: o.From, Proto: string(n)}) {
				continue
			}
			if err := s.st.DeleteFirewallRule(ctx, o.From, n); err != nil {
				s.log.Error("panel: forget a firewall rule", "rule", o.String(), "err", err)
			}
		}
	}
	s.audit(r, "firewall.close", o.String(), string(backend))
	w.WriteHeader(http.StatusNoContent)
}

var lockedText = map[string]string{
	lockedBySSH:         "SSH is reached on this port; closing it would lock you out of the server",
	lockedByPanel:       "the panel is reached on this port",
	lockedByLine:        "a line that is switched on uses this port",
	lockedByCertificate: "Let's Encrypt checks this port to renew a line's certificate",
	lockedByRule:        "this firewall rule covers more than the port; change it in the terminal",
}

func (s *Server) putBoost(w http.ResponseWriter, r *http.Request) {
	var req struct {
		On *bool `json:"on"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	if req.On == nil {
		s.writeFail(w, invalid("on", "on must be true or false"))
		return
	}
	before := s.tuner.State()
	st, err := s.tuner.Set(*req.On)
	var elsewhere *hosttune.ElsewhereError
	switch {
	case errors.Is(err, hosttune.ErrUnsupported):
		s.writeFail(w, conflict("state", "this server's kernel has no BBR"))
		return
	case errors.As(err, &elsewhere):
		text := "BBR was turned on outside the panel; turn it off where it was turned on"
		if elsewhere.File != "" {
			text = elsewhere.File + " sets this as well, and it counts at the next start; change it there"
		}
		s.writeFail(w, conflict("state", text))
		return
	case errors.Is(err, fs.ErrPermission), errors.Is(err, syscall.EROFS):
		s.writeHostFail(w, fs.ErrPermission)
		return
	case err != nil:
		s.writeToolFail(w, &hostapps.ToolError{Command: "sysctl", Output: err.Error()})
		return
	}
	if before.On != st.On {
		action := "boost.off"
		if st.On {
			action = "boost.on"
		}
		s.audit(r, action, st.Congestion, "")
	}
	writeJSON(w, http.StatusOK, boostOf(st))
}
