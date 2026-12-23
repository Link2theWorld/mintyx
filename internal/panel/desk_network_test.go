package panel

import (
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/hosttune"
	"github.com/Link2theWorld/mintyx/internal/model"
)

func (f *fakeFirewall) List(context.Context) (hostfw.Backend, []hostfw.Opening) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.backend == hostfw.None {
		return hostfw.None, nil
	}
	out := slices.Clone(f.wide)
	for _, r := range f.open {
		out = append(out, hostfw.Opening{From: r.Port, To: r.Port, Proto: r.Proto})
	}
	return f.backend, out
}

func (f *fakeFirewall) Withdraw(_ context.Context, b hostfw.Backend, o hostfw.Opening) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls = append(f.calls, "withdraw "+string(b)+" "+o.String())
	if f.fail != nil {
		return f.fail
	}
	f.wide = slices.DeleteFunc(f.wide, func(x hostfw.Opening) bool { return x == o })
	f.open = slices.DeleteFunc(f.open, func(r hostfw.Rule) bool { return r.Port == o.From && r.Port == o.To && r.Proto == o.Proto })
	return nil
}

type networkBody struct {
	Firewall struct {
		Backend string        `json:"backend"`
		Ports   []openPortDTO `json:"ports"`
	} `json:"firewall"`
	Boost boostDTO `json:"boost"`
}

// networkFixture has SSH on 2222 and a kernel of its own.
func networkFixture(t *testing.T, mod func(*Config)) (*fixture, *http.Cookie, string) {
	root := t.TempDir()
	for name, text := range map[string]string{
		"net/ipv4/tcp_congestion_control":           "cubic\n",
		"net/ipv4/tcp_available_congestion_control": "reno cubic bbr\n",
		"net/core/default_qdisc":                    "fq_codel\n",
	} {
		p := filepath.Join(root, "proc/sys", name)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(text), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	f := newFixture(t, func(c *Config) {
		c.SSHPorts = func(context.Context) []int { return []int{2222} }
		c.Tuner = hosttune.New(hosttune.Options{Root: root})
		if mod != nil {
			mod(c)
		}
	})
	return f, f.setup(), root
}

func (f *fixture) network(c *http.Cookie, opts ...reqOpt) networkBody {
	f.t.Helper()
	w := f.do("GET", "/api/host/network", nil, append(opts, withCookie(c))...)
	expectStatus(f.t, w, http.StatusOK)
	return decodeBody[networkBody](f.t, w)
}

func TestNetworkShowsWhatEachPortIsFor(t *testing.T) {
	f, c, _ := networkFixture(t, nil)
	if got := f.network(c); got.Firewall.Backend != "" || got.Firewall.Ports == nil || len(got.Firewall.Ports) != 0 {
		t.Fatalf("with no firewall: %+v", got.Firewall)
	}
	f.fw.set(hostfw.UFW)
	expectStatus(t, f.do("POST", "/api/lines", realityLine("reality", 443), withCookie(c)), http.StatusCreated)
	w := f.do("POST", "/api/lines", hysteria2Line("hy2", 8443), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	hy2 := decodeBody[lineDTO](t, w)
	expectStatus(t, f.do("POST", "/api/lines/"+itoa(hy2.ID)+"/disable", nil, withCookie(c)), http.StatusNoContent)

	f.fw.set(hostfw.UFW, hostfw.Rule{Port: 2222, Proto: "tcp"}, hostfw.Rule{Port: 443, Proto: "tcp"}, hostfw.Rule{Port: 8443, Proto: "udp"},
		hostfw.Rule{Port: 443, Proto: "udp"}, hostfw.Rule{Port: 2222, Proto: "udp"}, hostfw.Rule{Port: 443, Proto: "udp"})
	f.fw.wide = []hostfw.Opening{
		{From: 2000, To: 3000, Proto: "tcp"}, {From: 443, To: 443}, {From: 8000, To: 9000}, {From: 9000, To: 9000, Proto: "tcp", Fixed: true},
	}
	got := f.network(c)
	want := []openPortDTO{
		// A range that holds SSH's port, 2222 and the panel's 2096.
		{From: 2000, To: 3000, Proto: "tcp", Locked: true, LockedBy: "ssh"},
		{From: 443, To: 443, Line: "reality", Locked: true, LockedBy: "line"},
		{From: 8000, To: 9000, Line: "hy2"},
		{From: 9000, To: 9000, Proto: "tcp", Locked: true, LockedBy: "rule"},
		{From: 2222, To: 2222, Proto: "tcp", Locked: true, LockedBy: "ssh"},
		{From: 443, To: 443, Proto: "tcp", Line: "reality", Locked: true, LockedBy: "line"},
		{From: 8443, To: 8443, Proto: "udp", Line: "hy2"},
		// Two rules, one row.
		{From: 443, To: 443, Proto: "udp"},
		{From: 2222, To: 2222, Proto: "udp"},
	}
	if got.Firewall.Backend != "ufw" || !slices.Equal(got.Firewall.Ports, want) {
		t.Fatalf("firewall = %+v", got.Firewall)
	}
	if got.Boost != (boostDTO{Supported: true, Congestion: "cubic", Qdisc: "fq_codel"}) {
		t.Fatalf("boost = %+v", got.Boost)
	}
}

func TestOpenAndClosePorts(t *testing.T) {
	f, c, _ := networkFixture(t, nil)
	expectError(t, f.do("POST", "/api/host/firewall", map[string]any{"port": 8080, "proto": "tcp"}, withCookie(c)), http.StatusConflict, codeConflict, "state")
	expectError(t, f.do("DELETE", "/api/host/firewall/tcp/8080", nil, withCookie(c)), http.StatusConflict, codeConflict, "state")
	f.fw.set(hostfw.UFW, hostfw.Rule{Port: 2222, Proto: "tcp"}, hostfw.Rule{Port: 2096, Proto: "tcp"}, hostfw.Rule{Port: 8080, Proto: "udp"})
	f.fw.wide = []hostfw.Opening{{From: 3000, To: 3010, Proto: "tcp"}, {From: 9090, To: 9090}, {From: 7000, To: 7000, Proto: "tcp", Fixed: true}}

	for _, body := range []map[string]any{{"port": 0, "proto": "tcp"}, {"port": 65536, "proto": "tcp"}, {"proto": "tcp"}} {
		expectError(t, f.do("POST", "/api/host/firewall", body, withCookie(c)), http.StatusBadRequest, codeInvalid, "port")
	}
	expectError(t, f.do("POST", "/api/host/firewall", map[string]any{"port": 1, "proto": "sctp"}, withCookie(c)), http.StatusBadRequest, codeInvalid, "proto")

	// Both transports, of which one is open already.
	expectStatus(t, f.do("POST", "/api/host/firewall", map[string]any{"port": 8080, "proto": ""}, withCookie(c)), http.StatusNoContent)
	if a := f.lastAudit(); a.Action != "firewall.open" || a.Target != "8080/tcp" || a.Detail != "ufw" {
		t.Fatalf("audit = %+v", a)
	}
	// Inside a range that is open already.
	expectStatus(t, f.do("POST", "/api/host/firewall", map[string]any{"port": 3005, "proto": "tcp"}, withCookie(c)), http.StatusNoContent)
	if got := f.fw.took(); !slices.Equal(got, []string{"open ufw 8080/tcp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	// What the admin opened here is not the panel's to take back with a line.
	if _, found, _ := f.st.FirewallRule(t.Context(), 8080, model.TCP); found {
		t.Fatal("recorded as a line's")
	}

	for path, field := range map[string]string{"tcp/2222": "port", "tcp/2096": "port", "tcp/7000": "port"} {
		expectError(t, f.do("DELETE", "/api/host/firewall/"+path, nil, withCookie(c)), http.StatusConflict, codeConflict, field)
	}
	for _, path := range []string{"tcp/8081", "sctp/8080", "tcp/x", "tcp/3000", "tcp/3000-3009", "tcp/0", "any/8080", "tcp/-22"} {
		expectError(t, f.do("DELETE", "/api/host/firewall/"+path, nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")
	}
	f.fw.set(f.fw.backend, f.fw.open...)
	for _, path := range []string{"tcp/8080", "tcp/3000-3010", "any/9090"} {
		expectStatus(t, f.do("DELETE", "/api/host/firewall/"+path, nil, withCookie(c)), http.StatusNoContent)
	}
	if got := f.fw.took(); !slices.Equal(got, []string{"withdraw ufw 8080/tcp", "withdraw ufw 3000-3010/tcp", "withdraw ufw 9090"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	if a := f.lastAudit(); a.Action != "firewall.close" || a.Target != "9090" {
		t.Fatalf("audit = %+v", a)
	}
}

// A client that goes away while the server looks for SSH's ports must not leave them unfound.
func TestClosePortAfterTheClientLeft(t *testing.T) {
	ctx, leave := context.WithCancel(t.Context())
	f, c, _ := networkFixture(t, func(cfg *Config) {
		cfg.SSHPorts = func(ctx context.Context) []int {
			leave()
			if ctx.Err() != nil {
				return []int{22} // what hostcheck says when nothing answers
			}
			return []int{2222}
		}
	})
	f.fw.set(hostfw.UFW, hostfw.Rule{Port: 2222, Proto: "tcp"})
	w := f.do("DELETE", "/api/host/firewall/tcp/2222", nil, withCookie(c), func(r *http.Request) { *r = *r.WithContext(ctx) })
	if got := f.fw.took(); w.Code != http.StatusConflict || len(got) != 0 {
		t.Fatalf("status = %d, firewall calls = %q", w.Code, got)
	}
}

// timedFirewall notes how long each look at it may take.
type timedFirewall struct {
	*fakeFirewall
	left []time.Duration
}

func (f *timedFirewall) note(ctx context.Context) {
	at, _ := ctx.Deadline()
	f.left = append(f.left, time.Until(at))
}

func (f *timedFirewall) Look(ctx context.Context) hostfw.Snapshot {
	f.note(ctx)
	return f.fakeFirewall.Look(ctx)
}

func (f *timedFirewall) List(ctx context.Context) (hostfw.Backend, []hostfw.Opening) {
	f.note(ctx)
	return f.fakeFirewall.List(ctx)
}

// Waiting for another change to finish is not the firewall's fault: with that taken off its time,
// one that is on would look as if none were.
func TestFirewallTimeStartsWithItsTurn(t *testing.T) {
	const turn = 500 * time.Millisecond
	f, c, _ := networkFixture(t, nil)
	f.fw.set(hostfw.UFW)
	fw := &timedFirewall{fakeFirewall: f.fw}
	f.srv.fw = fw
	for name, tc := range map[string]struct {
		do   func()
		wait time.Duration
	}{
		"open":       {func() { f.do("POST", "/api/host/firewall", map[string]any{"port": 1, "proto": "tcp"}, withCookie(c)) }, firewallWait},
		"close":      {func() { f.do("DELETE", "/api/host/firewall/tcp/1", nil, withCookie(c)) }, firewallWait},
		"speed test": {func() { _ = f.srv.openIperf3(20000) }, iperf3FirewallWait},
	} {
		fw.left = nil
		f.srv.mu.Lock()
		time.AfterFunc(turn, f.srv.mu.Unlock)
		tc.do()
		if len(fw.left) == 0 || fw.left[0] < tc.wait-turn/2 {
			t.Errorf("%s: time left = %v of %v", name, fw.left, tc.wait)
		}
	}
}

// The port of a line that is switched off can be closed; switching the line on opens it again,
// and it is then the panel's to take back.
func TestClosePortOfALineSwitchedOff(t *testing.T) {
	f, c, _ := networkFixture(t, nil)
	f.fw.set(hostfw.UFW)
	w := f.do("POST", "/api/lines", hysteria2Line("hy2", 8443), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	line := "/api/lines/" + itoa(decodeBody[lineDTO](t, w).ID)
	expectError(t, f.do("DELETE", "/api/host/firewall/udp/8443", nil, withCookie(c)), http.StatusConflict, codeConflict, "port")
	expectStatus(t, f.do("POST", line+"/disable", nil, withCookie(c)), http.StatusNoContent)
	expectStatus(t, f.do("DELETE", "/api/host/firewall/udp/8443", nil, withCookie(c)), http.StatusNoContent)
	if _, found, _ := f.st.FirewallRule(t.Context(), 8443, model.UDP); found {
		t.Fatal("still recorded")
	}
	expectStatus(t, f.do("POST", line+"/enable", nil, withCookie(c)), http.StatusNoContent)
	if got := f.network(c).Firewall.Ports; len(got) != 1 || got[0].LockedBy != "line" {
		t.Fatalf("ports = %+v", got)
	}
}

func TestPortsKeptForTheCertificateAndTheProxy(t *testing.T) {
	f, c, _ := networkFixture(t, func(cfg *Config) {
		cfg.TrustProxy = true
		cfg.Certs = &fakeCerts{have: map[string]time.Time{}, now: time.Now}
	})
	f.fw.set(hostfw.UFW, hostfw.Rule{Port: 80, Proto: "tcp"}, hostfw.Rule{Port: 443, Proto: "tcp"}, hostfw.Rule{Port: 8444, Proto: "tcp"})
	locks := func(opts ...reqOpt) map[int]string {
		out := map[int]string{}
		for _, p := range f.network(c, opts...).Firewall.Ports {
			out[p.From] = p.LockedBy
		}
		return out
	}
	if got := locks(); got[80] != "" || got[443] != "" {
		t.Fatalf("locks = %v", got)
	}
	proxied := []reqOpt{fromAddr("127.0.0.1:5000"), withHeader("X-Forwarded-For", "198.51.100.7"), withHeader("X-Forwarded-Proto", "https")}
	if got := locks(proxied...); got[80] != "" || got[443] != "panel" || got[8444] != "" {
		t.Fatalf("behind a proxy: %v", got)
	}
	if got := locks(append(proxied, func(r *http.Request) { r.Host = testHost + ":8444" })...); got[443] != "" || got[8444] != "panel" {
		t.Fatalf("behind a proxy on 8444: %v", got)
	}

	line := hysteria2Line("hy2", 8443)
	line["hysteria2"] = map[string]any{"domain": "hy2.example", "autoCert": true}
	w := f.do("POST", "/api/lines", line, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	// The certificate is renewed whether or not the line is on.
	expectStatus(t, f.do("POST", "/api/lines/"+itoa(decodeBody[lineDTO](t, w).ID)+"/disable", nil, withCookie(c)), http.StatusNoContent)
	if got := locks(); got[80] != "certificate" {
		t.Fatalf("with an automatic certificate: %v", got)
	}
}

func TestFirewallThatDoesNotDoIt(t *testing.T) {
	f, c, _ := networkFixture(t, nil)
	f.fw.set(hostfw.UFW, hostfw.Rule{Port: 8080, Proto: "tcp"})
	f.fw.fail = os.ErrDeadlineExceeded
	expectError(t, f.do("POST", "/api/host/firewall", map[string]any{"port": 9000, "proto": "udp"}, withCookie(c)), http.StatusBadGateway, codeTool, "")
	if a := f.lastAudit(); a.Action != "firewall.open.fail" {
		t.Fatalf("audit = %+v", a)
	}
	expectError(t, f.do("DELETE", "/api/host/firewall/tcp/8080", nil, withCookie(c)), http.StatusBadGateway, codeTool, "")
	if a := f.lastAudit(); a.Action != "firewall.close.fail" {
		t.Fatalf("audit = %+v", a)
	}
}

func TestBoost(t *testing.T) {
	f, c, root := networkFixture(t, nil)
	put := func(on any) *httptest.ResponseRecorder {
		return f.do("PUT", "/api/host/boost", map[string]any{"on": on}, withCookie(c))
	}
	expectError(t, f.do("PUT", "/api/host/boost", map[string]any{}, withCookie(c)), http.StatusBadRequest, codeInvalid, "on")
	w := put(true)
	expectStatus(t, w, http.StatusOK)
	if got := decodeBody[boostDTO](t, w); got != (boostDTO{Supported: true, On: true, Congestion: "bbr", Qdisc: "fq"}) {
		t.Fatalf("boost = %+v", got)
	}
	if a := f.lastAudit(); a.Action != "boost.on" {
		t.Fatalf("audit = %+v", a)
	}
	w = put(false)
	expectStatus(t, w, http.StatusOK)
	if got := decodeBody[boostDTO](t, w); got.On || got.Congestion != "cubic" || got.Qdisc != "fq_codel" {
		t.Fatalf("boost = %+v", got)
	}
	if a := f.lastAudit(); a.Action != "boost.off" {
		t.Fatalf("audit = %+v", a)
	}

	// Turned on by someone else.
	live := filepath.Join(root, "proc/sys/net/ipv4/tcp_congestion_control")
	other := filepath.Join(root, "etc/sysctl.d/99-other.conf")
	for p, text := range map[string]string{live: "bbr\n", other: "net.ipv4.tcp_congestion_control=bbr\n"} {
		if err := os.WriteFile(p, []byte(text), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	w = put(false)
	expectError(t, w, http.StatusConflict, codeConflict, "state")
	if !strings.Contains(w.Body.String(), "/etc/sysctl.d/99-other.conf") {
		t.Fatalf("body = %s", w.Body)
	}

	// No BBR at all.
	if err := os.WriteFile(live, []byte("cubic\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(root, "proc/sys/net/ipv4/tcp_available_congestion_control"), []byte("reno cubic\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	expectError(t, put(true), http.StatusConflict, codeConflict, "state")
}
