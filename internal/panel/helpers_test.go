package panel

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"testing"
	"testing/fstest"
	"time"

	"golang.org/x/crypto/bcrypt"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/hostport"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/store"
)

type fakeEngine struct {
	mu       sync.Mutex
	syncs    int
	checks   int
	syncErr  error
	restarts int
	pid      int
	traffic  func(context.Context) (map[string]model.Traffic, error)

	// With refuse set (see refuseWhen), Sync and Check judge what the store holds, like Xray
	// judging the config built from it, and Sync skips judging the state it last applied, as
	// the real engine skips asking about the config already running.
	st      *store.Store
	refuse  func(context.Context) error
	applied string

	// naive is the Caddy Status reports; nil means the panel has none.
	naive *NaiveStatus
	// recentRestarts is the RecentRestarts Status reports for Xray.
	recentRestarts int
	// rtt is the RTT Status reports.
	rtt RTTStatus
}

func (e *fakeEngine) Sync(ctx context.Context) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.syncs++
	if e.refuse == nil {
		return e.syncErr
	}
	state := e.state(ctx)
	if state == e.applied {
		return nil
	}
	if err := e.refuse(ctx); err != nil {
		return err
	}
	e.applied = state
	return nil
}

func (e *fakeEngine) Check(ctx context.Context) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.checks++
	if e.refuse == nil {
		return e.syncErr
	}
	return e.refuse(ctx)
}

// state stands for the config built from the store: everything Xray would be given.
func (e *fakeEngine) state(ctx context.Context) string {
	lines, _ := e.st.ListLines(ctx)
	clients, _ := e.st.ListClients(ctx)
	exits, _ := e.st.ListExits(ctx)
	policy, _ := e.st.TrafficPolicy(ctx)
	rules, _ := e.st.ListRules(ctx)
	fallback, _ := e.st.FallbackExit(ctx)
	conn, _ := e.st.ConnPolicy(ctx)
	b, _ := json.Marshal([]any{lines, clients, exits, policy, rules, fallback, conn})
	return string(b)
}

func (e *fakeEngine) Restart(context.Context) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.restarts++
	return nil
}

func (e *fakeEngine) Status(context.Context) EngineStatus {
	e.mu.Lock()
	defer e.mu.Unlock()
	pid := e.pid
	if pid == 0 {
		pid = 42
	}
	return EngineStatus{Running: true, PID: pid, Version: "25.1.1", BinaryFound: true, Naive: e.naive, RTT: e.rtt, RecentRestarts: e.recentRestarts}
}

// withCaddy makes the engine report a Caddy for Naive lines; nil reports none.
func (e *fakeEngine) withCaddy(n *NaiveStatus) {
	e.mu.Lock()
	e.naive = n
	e.mu.Unlock()
}

func (e *fakeEngine) Logs() []string { return nil }

func (e *fakeEngine) Traffic(ctx context.Context) (map[string]model.Traffic, error) {
	if e.traffic == nil {
		return nil, nil
	}
	return e.traffic(ctx)
}

func (e *fakeEngine) syncCount() int {
	e.mu.Lock()
	defer e.mu.Unlock()
	return e.syncs
}

func (e *fakeEngine) checkCount() int {
	e.mu.Lock()
	defer e.mu.Unlock()
	return e.checks
}

func (e *fakeEngine) failSync(err error) {
	e.mu.Lock()
	e.syncErr = err
	e.mu.Unlock()
}

// refuseWhen makes Sync and Check fail with ErrConfigRejected whenever bad reports the stored
// state as one Xray would refuse; nil goes back to syncErr. Whatever the store holds now counts
// as running already, as if bad started to hold (a certificate went) while Xray kept going.
func (e *fakeEngine) refuseWhen(bad func(context.Context) (string, bool)) {
	e.mu.Lock()
	defer e.mu.Unlock()
	if bad == nil {
		e.refuse = nil
		return
	}
	e.applied = e.state(context.Background())
	e.refuse = func(ctx context.Context) error {
		if why, refused := bad(ctx); refused {
			return fmt.Errorf("%w: %s", ErrConfigRejected, why)
		}
		return nil
	}
}

// fakeKeys is deterministic so tests can tell which key pair a line carries.
type fakeKeys struct {
	mu sync.Mutex
	n  int
}

func (k *fakeKeys) next() int {
	k.mu.Lock()
	defer k.mu.Unlock()
	k.n++
	return k.n
}

func (k *fakeKeys) NewUUID() string {
	return fmt.Sprintf("00000000-0000-4000-8000-%012d", k.next())
}

func (k *fakeKeys) NewRealityKeyPair() (string, string, error) {
	n := k.next()
	return fmt.Sprintf("PRIVATEKEY%d", n), fmt.Sprintf("pub%d", n), nil
}

// RealityPublicKey stands in for X25519: the same private key always gives the same public one.
func (k *fakeKeys) RealityPublicKey(private string) (string, error) {
	return "pub-of-" + private[:8], nil
}

func (k *fakeKeys) NewShortID() string  { return fmt.Sprintf("%016x", k.next()) }
func (k *fakeKeys) NewPassword() string { return fmt.Sprintf("pw%d", k.next()) }

// fakePorts stands in for the host's 443/tcp: what it "stops" and whether it fails are set by the test.
type fakePorts struct {
	mu      sync.Mutex
	eng     *fakeEngine
	stopped []hostport.Stopped
	err     error
	calls   []portsCall
}

type portsCall struct {
	port int
	keep []int
	// syncs is how many times the engine had synced when the port was freed.
	syncs int
}

func (p *fakePorts) FreeTCP(_ context.Context, port int, keep []int) ([]hostport.Stopped, error) {
	syncs := p.eng.syncCount()
	p.mu.Lock()
	defer p.mu.Unlock()
	p.calls = append(p.calls, portsCall{port: port, keep: append([]int(nil), keep...), syncs: syncs})
	return p.stopped, p.err
}

func (p *fakePorts) callsMade() []portsCall {
	p.mu.Lock()
	defer p.mu.Unlock()
	return append([]portsCall(nil), p.calls...)
}

// fakeFirewall stands in for the host's firewall: none until a test picks ufw or firewalld.
type fakeFirewall struct {
	mu      sync.Mutex
	backend hostfw.Backend
	open    []hostfw.Rule
	wide    []hostfw.Opening // what only List shows, such as ranges
	calls   []string
	fail    error
}

func (f *fakeFirewall) Look(context.Context) hostfw.Snapshot {
	f.mu.Lock()
	defer f.mu.Unlock()
	return hostfw.NewSnapshot(f.backend, f.open...)
}

func (f *fakeFirewall) Open(_ context.Context, b hostfw.Backend, r hostfw.Rule) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls = append(f.calls, "open "+string(b)+" "+r.String())
	if f.fail != nil {
		return f.fail
	}
	f.open = append(f.open, r)
	return nil
}

func (f *fakeFirewall) Close(_ context.Context, b hostfw.Backend, r hostfw.Rule) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls = append(f.calls, "close "+string(b)+" "+r.String())
	if f.fail != nil {
		return f.fail
	}
	f.open = slices.DeleteFunc(f.open, func(x hostfw.Rule) bool { return x == r })
	return nil
}

func (f *fakeFirewall) set(b hostfw.Backend, open ...hostfw.Rule) {
	f.mu.Lock()
	f.backend, f.open, f.calls = b, open, nil
	f.mu.Unlock()
}

func (f *fakeFirewall) took() []string {
	f.mu.Lock()
	defer f.mu.Unlock()
	return slices.Clone(f.calls)
}

type fixture struct {
	t      *testing.T
	srv    *Server
	st     *store.Store
	eng    *fakeEngine
	ports  *fakePorts
	fw     *fakeFirewall
	host   *fakeHost
	clock  *time.Time
	dbPath string
}

const (
	testHost     = "panel.test"
	testUser     = "admin"
	testPassword = "correct horse battery"
)

var testStatic = fstest.MapFS{
	"index.html":    {Data: []byte("<!doctype html><title>Mintyx</title>")},
	"assets/app.js": {Data: []byte("console.log(1)")},
}

func newFixture(t *testing.T, mod func(*Config)) *fixture {
	t.Helper()
	dbPath := filepath.Join(t.TempDir(), "panel.db")
	st, err := store.Open(dbPath)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	eng := &fakeEngine{st: st}
	ports := &fakePorts{eng: eng}
	fw := &fakeFirewall{}
	host := newFakeHost(t)
	cfg := Config{Store: st, Engine: eng, Keys: &fakeKeys{}, Static: testStatic, ReservedPorts: []int{2096},
		// The name the tests' requests come under; servesHost decides what else browsers may use.
		AllowedHosts: []string{testHost},
		// Nor read this machine's disks and memory.
		HostHealth: host.reader(),
		// No test may reach the real package manager, nor stop anything on the real host, nor
		// touch its firewall.
		Apps: hostapps.New(hostapps.Options{Unsupported: func() string { return hostapps.ReasonOS }}),
		AppDial: func(context.Context, int) (net.Conn, error) {
			return nil, errors.New("no test may dial this host's ports")
		},
		Ports:    ports,
		Firewall: fw,
		// No test may ask real DNS; names under .example resolve to documentation addresses.
		ResolveHost: func(_ context.Context, host string) ([]netip.Addr, error) {
			if strings.HasSuffix(host, ".example") {
				return []netip.Addr{netip.MustParseAddr("2001:db8::53"), netip.MustParseAddr("192.0.2.53")}, nil
			}
			return nil, errors.New("no such host")
		},
		// Nor ask a real cover site for its headers.
		CoverHeaders: func(context.Context, string) (http.Header, error) {
			return nil, errors.New("no network in tests")
		},
		CoverSite: func(_ context.Context, region string) string {
			if region == "" {
				return "www.campus.example"
			}
			return "www." + region + ".example"
		}}
	if mod != nil {
		mod(&cfg)
	}
	srv, err := New(cfg)
	if err != nil {
		t.Fatal(err)
	}
	srv.bcryptCost = bcrypt.MinCost
	// Which ports this machine has taken must not decide a test; tests that care set their own.
	srv.portFree = func(string, int, model.Network) bool { return true }
	srv.portFreeOffLoopback = func(int) bool { return true }
	srv.localAddr = func(a netip.Addr) bool {
		return a == netip.MustParseAddr("192.0.2.10") || a == netip.MustParseAddr("2001:db8::10")
	}
	clock := time.Date(2026, 6, 1, 12, 0, 0, 0, time.UTC)
	f := &fixture{t: t, srv: srv, st: st, eng: eng, ports: ports, fw: fw, host: host, clock: &clock, dbPath: dbPath}
	srv.now = func() time.Time { return *f.clock }
	return f
}

type reqOpt func(*http.Request)

func withCookie(c *http.Cookie) reqOpt { return func(r *http.Request) { r.AddCookie(c) } }
func withHeader(k, v string) reqOpt    { return func(r *http.Request) { r.Header.Set(k, v) } }
func fromAddr(a string) reqOpt         { return func(r *http.Request) { r.RemoteAddr = a } }
func noMintyx() reqOpt                 { return func(r *http.Request) { r.Header.Del("X-Mintyx") } }

func (f *fixture) do(method, path string, body any, opts ...reqOpt) *httptest.ResponseRecorder {
	f.t.Helper()
	var buf bytes.Buffer
	switch b := body.(type) {
	case nil:
	case string:
		buf.WriteString(b)
	default:
		if err := json.NewEncoder(&buf).Encode(b); err != nil {
			f.t.Fatal(err)
		}
	}
	r := httptest.NewRequest(method, path, &buf)
	r.Host = testHost
	r.RemoteAddr = "198.51.100.7:40000"
	r.Header.Set("X-Mintyx", "1")
	for _, o := range opts {
		o(r)
	}
	w := httptest.NewRecorder()
	f.srv.ServeHTTP(w, r)
	return w
}

func sessionCookieOf(t *testing.T, w *httptest.ResponseRecorder) *http.Cookie {
	t.Helper()
	for _, c := range w.Result().Cookies() {
		if c.Name == sessionCookie && c.Value != "" {
			return c
		}
	}
	t.Fatalf("no session cookie in response (status %d, body %s)", w.Code, w.Body)
	return nil
}

// setupKey is the key setup asks for, as the server's root would read it; "" once set up.
func (f *fixture) setupKey() string {
	f.srv.mu.Lock()
	defer f.srv.mu.Unlock()
	return f.srv.setupKey
}

// setupBody is a setup request for user and password that carries the setup key.
func (f *fixture) setupBody(user, password string) map[string]string {
	return map[string]string{"username": user, "password": password, "setupKey": f.setupKey()}
}

// setup creates the admin and returns its session cookie.
func (f *fixture) setup() *http.Cookie {
	f.t.Helper()
	w := f.do("POST", "/api/setup", f.setupBody(testUser, testPassword))
	if w.Code != http.StatusNoContent {
		f.t.Fatalf("setup: %d %s", w.Code, w.Body)
	}
	return sessionCookieOf(f.t, w)
}

func expectStatus(t *testing.T, w *httptest.ResponseRecorder, want int) {
	t.Helper()
	if w.Code != want {
		t.Fatalf("status = %d, want %d; body: %s", w.Code, want, w.Body)
	}
}

func expectError(t *testing.T, w *httptest.ResponseRecorder, status int, code, field string) {
	t.Helper()
	expectStatus(t, w, status)
	var b errorBody
	if err := json.Unmarshal(w.Body.Bytes(), &b); err != nil {
		t.Fatalf("error body %q: %v", w.Body, err)
	}
	if b.Error.Code != code || b.Error.Field != field {
		t.Fatalf("error = {code %q, field %q}, want {%q, %q}; message %q", b.Error.Code, b.Error.Field, code, field, b.Error.Message)
	}
}

func decodeBody[T any](t *testing.T, w *httptest.ResponseRecorder) T {
	t.Helper()
	var v T
	if err := json.Unmarshal(w.Body.Bytes(), &v); err != nil {
		t.Fatalf("decode %q: %v", w.Body, err)
	}
	return v
}

func realityLine(name string, port int) map[string]any {
	return map[string]any{
		"name": name, "protocol": "vless-reality", "port": port, "enabled": true,
		"reality": map[string]any{"shortId": "abcd", "serverName": "www.example.com", "target": "www.example.com:443"},
	}
}

func xhttpLine(name string, port int) map[string]any {
	return map[string]any{
		"name": name, "protocol": "vless-xhttp", "port": port, "enabled": true,
		"xhttp": map[string]any{"path": "/p", "domain": "cdn.example.com", "security": "none"},
	}
}

func (f *fixture) createClient(c *http.Cookie, name string, quota int64) clientDTO {
	f.t.Helper()
	w := f.do("POST", "/api/clients", map[string]any{"name": name, "quotaBytes": quota, "expiresAt": nil}, withCookie(c))
	expectStatus(f.t, w, http.StatusCreated)
	return decodeBody[clientDTO](f.t, w)
}
