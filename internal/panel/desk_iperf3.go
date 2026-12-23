package panel

import (
	"context"
	"errors"
	"math/rand/v2"
	"net"
	"net/http"
	"net/netip"
	"os/exec"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/model"
)

const (
	// iperf3Listen is how long this server waits for a speed test, the test itself included.
	iperf3Listen = time.Minute
	// iperf3Settle is how long an iPerf3 that cannot listen takes to say so.
	iperf3Settle = 300 * time.Millisecond
	// The ports it waits on are below those Linux gives outgoing connections.
	iperf3PortFrom, iperf3PortTo = 20000, 32767

	iperf3FirewallWait = 15 * time.Second
	iperf3Retry        = 30 * time.Second
	iperf3Retries      = 20

	// settingIperf3Rule is the firewall rule let in for a speed test, "<backend> <port>", kept
	// from before it is added until it is taken back: what a panel that crashed or was killed in
	// between left open, the next one closes.
	settingIperf3Rule = "iperf3.rule"
)

// iperf3State is the speed tests under way: at most one waiting for another machine and one
// going out.
type iperf3State struct {
	// starting keeps two requests to wait apart.
	starting sync.Mutex
	mu       sync.Mutex
	waiting  *iperf3Waiting
	running  atomic.Bool
}

type iperf3Waiting struct {
	port  int
	until time.Time
	stop  context.CancelFunc
	// over is closed once iPerf3 is told to stop or has ended: it takes no test any more.
	over <-chan struct{}
	// done is closed once iPerf3 is gone and its port is shut again; err is then why it ended early.
	done chan struct{}
	err  error
}

func (st *iperf3State) current() *iperf3Waiting {
	st.mu.Lock()
	defer st.mu.Unlock()
	return st.waiting
}

func (st *iperf3State) set(l *iperf3Waiting) {
	st.mu.Lock()
	st.waiting = l
	st.mu.Unlock()
}

func (s *Server) iperf3Routes(m *http.ServeMux) {
	m.HandleFunc("GET /api/iperf3", s.authed(s.getIperf3))
	m.HandleFunc("POST /api/iperf3/listen", s.authed(s.postIperf3Listen))
	m.HandleFunc("DELETE /api/iperf3/listen", s.authed(s.deleteIperf3Listen))
	m.HandleFunc("POST /api/iperf3/run", s.authed(s.postIperf3Run))
}

type iperf3DTO struct {
	Supported bool                `json:"supported"`
	Reason    string              `json:"reason"`
	Installed bool                `json:"installed"`
	Listening *iperf3ListeningDTO `json:"listening"`
}

type iperf3ListeningDTO struct {
	Host  string    `json:"host"`
	Port  int       `json:"port"`
	Until time.Time `json:"until"`
}

// iperf3Listening is where the other machine connects to. Without a publicHost the client is left
// to say the address it reaches this server at.
func (s *Server) iperf3Listening(ctx context.Context, l *iperf3Waiting) (*iperf3ListeningDTO, error) {
	host, _, err := s.st.GetSetting(ctx, settingPublicHost)
	if err != nil {
		return nil, err
	}
	return &iperf3ListeningDTO{Host: host, Port: l.port, Until: l.until}, nil
}

func (s *Server) getIperf3(w http.ResponseWriter, r *http.Request) {
	reason := s.apps.Unsupported()
	st, _ := s.apps.Get(r.Context(), "iperf3")
	d := iperf3DTO{Supported: reason == "", Reason: reason, Installed: st.Installed}
	if l := s.iperf3.current(); l != nil {
		var err error
		if d.Listening, err = s.iperf3Listening(r.Context(), l); err != nil {
			s.writeFail(w, err)
			return
		}
	}
	writeJSON(w, http.StatusOK, d)
}

func (s *Server) postIperf3Listen(w http.ResponseWriter, r *http.Request) {
	l, err := s.listenIperf3(r)
	if err != nil {
		s.writeToolFail(w, err)
		return
	}
	d, err := s.iperf3Listening(r.Context(), l)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	writeJSON(w, http.StatusOK, d)
}

// listenIperf3 starts an iPerf3 that takes one speed test, or answers with the one waiting.
func (s *Server) listenIperf3(r *http.Request) (*iperf3Waiting, error) {
	s.iperf3.starting.Lock()
	defer s.iperf3.starting.Unlock()
	if l := s.iperf3.current(); l != nil {
		select {
		case <-l.over:
			<-l.done
		default:
			return l, nil
		}
	}
	if err := s.apps.Iperf3Ready(r.Context()); err != nil {
		return nil, err
	}
	port, err := s.iperf3Port(r.Context())
	if err != nil {
		return nil, err
	}
	if err := s.openIperf3(port); err != nil {
		s.settleIperf3()
		return nil, err
	}
	ctx, stop := context.WithTimeout(s.life, iperf3Listen)
	l := &iperf3Waiting{port: port, until: s.now().Add(iperf3Listen), stop: stop, over: ctx.Done(), done: make(chan struct{})}
	s.iperf3.set(l)
	go func() {
		l.err = s.apps.ServeIperf3(ctx, port)
		stop()
		s.settleIperf3()
		s.iperf3.set(nil)
		close(l.done)
	}()
	select {
	case <-l.done:
		if l.err != nil {
			return nil, l.err
		}
	case <-time.After(iperf3Settle):
	}
	s.audit(r, "iperf3.listen", strconv.Itoa(port)+"/tcp", "")
	return l, nil
}

// iperf3Port picks a port nothing listens on and no line, running or not, is set to.
func (s *Server) iperf3Port(ctx context.Context) (int, error) {
	lines, err := s.st.ListLines(ctx)
	if err != nil {
		return 0, err
	}
	taken := map[int]bool{}
	for _, l := range lines {
		taken[l.Port] = true
	}
	for range 50 {
		p := iperf3PortFrom + rand.IntN(iperf3PortTo-iperf3PortFrom+1)
		if !taken[p] && !s.reserved[p] && s.portFree("", p, model.TCP) {
			return p, nil
		}
	}
	return 0, errors.New("panel: no free port for a speed test")
}

// openIperf3 lets port in when the host runs ufw or firewalld and keeps it out.
func (s *Server) openIperf3(port int) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	ctx, cancel := context.WithTimeout(context.Background(), iperf3FirewallWait)
	defer cancel()
	// The setting has room for one rule.
	if err := s.closeIperf3(ctx); err != nil {
		return err
	}
	rule := hostfw.Rule{Port: port, Proto: "tcp"}
	snap := s.fw.Look(ctx)
	if snap.Backend == hostfw.None || snap.Allows(rule) {
		return nil
	}
	if err := s.st.SetSetting(ctx, settingIperf3Rule, string(snap.Backend)+" "+strconv.Itoa(port)); err != nil {
		return err
	}
	defer s.forgetFirewall()
	if err := s.fw.Open(ctx, snap.Backend, rule); err != nil {
		return &hostapps.ToolError{Command: string(snap.Backend), Output: err.Error()}
	}
	return nil
}

// closeIperf3 takes back the rule openIperf3 added, if it did, and nothing else. Callers hold s.mu.
func (s *Server) closeIperf3(ctx context.Context) error {
	v, _, err := s.st.GetSetting(ctx, settingIperf3Rule)
	if err != nil || v == "" {
		return err
	}
	backend, portText, _ := strings.Cut(v, " ")
	if port, err := strconv.Atoi(portText); err == nil {
		defer s.forgetFirewall()
		err := s.fw.Close(ctx, hostfw.Backend(backend), hostfw.Rule{Port: port, Proto: "tcp"})
		// A firewall uninstalled since took its rules with it.
		if err != nil && !errors.Is(err, exec.ErrNotFound) {
			return &hostapps.ToolError{Command: backend, Output: err.Error()}
		}
	}
	return s.st.SetSetting(ctx, settingIperf3Rule, "")
}

// settleIperf3 shuts the port of a speed test that is over. While the firewall refuses, as one
// still starting with the server does, it is asked again in the background.
func (s *Server) settleIperf3() {
	if s.tryCloseIperf3() {
		return
	}
	go func() {
		for range iperf3Retries {
			select {
			case <-s.life.Done():
				return
			case <-time.After(iperf3Retry):
			}
			// A test that waits by now has the setting for its own rule.
			if s.iperf3.current() != nil || s.tryCloseIperf3() {
				return
			}
		}
	}()
}

func (s *Server) tryCloseIperf3() bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	ctx, cancel := context.WithTimeout(context.Background(), iperf3FirewallWait)
	defer cancel()
	if err := s.closeIperf3(ctx); err != nil {
		s.log.Error("panel: shut the port of a speed test", "err", err)
		return false
	}
	return true
}

// stopIperf3 ends the iPerf3 waiting for another machine and waits until its port is shut.
func (s *Server) stopIperf3(ctx context.Context) {
	l := s.iperf3.current()
	if l == nil {
		return
	}
	l.stop()
	select {
	case <-l.done:
	case <-ctx.Done():
	}
}

func (s *Server) deleteIperf3Listen(w http.ResponseWriter, r *http.Request) {
	s.stopIperf3(r.Context())
	w.WriteHeader(http.StatusNoContent)
}

type iperf3ResultDTO struct {
	BitsPerSecond float64           `json:"bitsPerSecond"`
	Retransmits   int64             `json:"retransmits"`
	Samples       []iperf3SampleDTO `json:"samples"`
}

type iperf3SampleDTO struct {
	Second        int     `json:"second"`
	BitsPerSecond float64 `json:"bitsPerSecond"`
}

func (s *Server) postIperf3Run(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Host    string `json:"host"`
		Port    int    `json:"port"`
		Reverse bool   `json:"reverse"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	if !validPort(req.Port) {
		s.writeFail(w, invalid("port", "port must be between 1 and 65535"))
		return
	}
	if !s.iperf3.running.CompareAndSwap(false, true) {
		s.writeToolFail(w, hostapps.ErrBusy)
		return
	}
	defer s.iperf3.running.Store(false)
	if err := s.apps.Iperf3Ready(r.Context()); err != nil {
		s.writeToolFail(w, err)
		return
	}
	addr, err := s.iperf3Peer(r.Context(), strings.TrimSpace(req.Host))
	if err != nil {
		s.writeToolFail(w, err)
		return
	}
	s.audit(r, "iperf3.run", net.JoinHostPort(strings.Trim(strings.TrimSpace(req.Host), "[]"), strconv.Itoa(req.Port)), "")
	ctx, cancel := context.WithCancel(r.Context())
	defer cancel()
	defer context.AfterFunc(s.life, cancel)()
	res, err := s.apps.RunIperf3(ctx, addr, req.Port, req.Reverse)
	if err != nil {
		s.writeToolFail(w, err)
		return
	}
	d := iperf3ResultDTO{BitsPerSecond: res.BitsPerSecond, Retransmits: res.Retransmits, Samples: []iperf3SampleDTO{}}
	for _, p := range res.Samples {
		d.Samples = append(d.Samples, iperf3SampleDTO(p))
	}
	writeJSON(w, http.StatusOK, d)
}

// iperf3Peer is the address of the other machine. The name is looked up here, and iPerf3 given
// the address, so that what is checked is what it connects to: never this server itself, whose
// loopback has services that take anyone who reaches them for the admin.
func (s *Server) iperf3Peer(ctx context.Context, host string) (netip.Addr, error) {
	if !validDialHost(host) {
		return netip.Addr{}, invalid("host", "host must be a domain name or IP address")
	}
	var addrs []netip.Addr
	if a, err := netip.ParseAddr(strings.Trim(host, "[]")); err == nil {
		addrs = []netip.Addr{a}
	} else {
		lookup, cancel := context.WithTimeout(ctx, 5*time.Second)
		defer cancel()
		if addrs, err = s.resolveHost(lookup, host); err != nil {
			return netip.Addr{}, &hostapps.ToolError{Command: "iperf3", Output: err.Error()}
		}
	}
	if len(addrs) == 0 {
		return netip.Addr{}, &hostapps.ToolError{Command: "iperf3", Output: host + " has no address"}
	}
	for i, a := range addrs {
		a = a.Unmap()
		addrs[i] = a
		if a.IsLoopback() || a.IsUnspecified() || a.IsLinkLocalUnicast() || a.IsMulticast() || s.localAddr(a) {
			return netip.Addr{}, invalid("host", "host must be another machine, not this server")
		}
	}
	return addrs[0], nil
}
