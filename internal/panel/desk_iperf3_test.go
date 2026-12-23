package panel

import (
	"context"
	"errors"
	"io"
	"net/http"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostfw"
)

// fakeIperf3 waits as a server until it is killed or its test is over, and answers as a client.
type fakeIperf3 struct {
	mu      sync.Mutex
	ran     []string
	over    chan struct{} // closed: the server's test is over
	refuse  bool          // the server cannot listen
	client  chan struct{} // when set, a client waits for it
	serving int
}

func (i *fakeIperf3) run(ctx context.Context, _ io.Reader, _ string, args ...string) ([]byte, []byte, error) {
	args = args[slices.Index(args, "iperf3")+1:]
	i.mu.Lock()
	i.ran = append(i.ran, strings.Join(args, " "))
	i.mu.Unlock()
	if args[0] != "-s" {
		if i.client != nil {
			<-i.client
		}
		return []byte(`{"intervals":[{"sum":{"end":1.0,"seconds":1.0,"bits_per_second":5}}],"end":{"sum_sent":{"bits_per_second":7,"retransmits":2},"sum_received":{"bits_per_second":6}}}`), nil, nil
	}
	if i.refuse {
		return nil, []byte("iperf3: error - unable to start listener"), errors.New("exit status 1")
	}
	i.count(1)
	defer i.count(-1)
	select {
	case <-ctx.Done():
		return nil, nil, errors.New("signal: killed")
	case <-i.over:
		return nil, nil, nil
	}
}

func (i *fakeIperf3) count(n int) {
	i.mu.Lock()
	i.serving += n
	i.mu.Unlock()
}

func (i *fakeIperf3) running() int {
	i.mu.Lock()
	defer i.mu.Unlock()
	return i.serving
}

func iperf3Fixture(t *testing.T) (*fixture, *fakeIperf3, *http.Cookie) {
	t.Helper()
	i := &fakeIperf3{over: make(chan struct{})}
	f, _, c := deskFixture(t, i.run)
	t.Cleanup(f.srv.Close)
	return f, i, c
}

func TestIperf3Listen(t *testing.T) {
	f, i, c := iperf3Fixture(t)
	f.fw.set(hostfw.UFW)
	w := f.do("POST", "/api/iperf3/listen", nil, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	l := decodeBody[iperf3ListeningDTO](t, w)
	if l.Host != "" || l.Port < iperf3PortFrom || l.Port > iperf3PortTo || !l.Until.Equal(f.clock.Add(time.Minute)) {
		t.Fatalf("listening = %+v", l)
	}
	rule := itoa(int64(l.Port)) + "/tcp"
	if got := f.fw.took(); !slices.Equal(got, []string{"open ufw " + rule}) {
		t.Fatalf("firewall calls = %q", got)
	}
	if a := f.lastAudit(); a.Action != "iperf3.listen" || a.Target != rule {
		t.Fatalf("audit = %+v", a)
	}

	// A second request gets the one that waits.
	if again := decodeBody[iperf3ListeningDTO](t, f.do("POST", "/api/iperf3/listen", nil, withCookie(c))); again.Port != l.Port || i.running() != 1 {
		t.Fatalf("second = %+v, %d running", again, i.running())
	}
	expectStatus(t, f.do("PUT", "/api/settings", map[string]any{"publicHost": "vps.example.com", "subscriptionBaseUrl": ""}, withCookie(c)), http.StatusOK)
	if d := decodeBody[iperf3DTO](t, f.do("GET", "/api/iperf3", nil, withCookie(c))); d.Listening == nil || d.Listening.Host != "vps.example.com" || d.Listening.Port != l.Port {
		t.Fatalf("status = %+v", d)
	}

	// Once stopped, neither the process nor the rule is left.
	expectStatus(t, f.do("DELETE", "/api/iperf3/listen", nil, withCookie(c)), http.StatusNoContent)
	if got := f.fw.took(); i.running() != 0 || !slices.Equal(got[1:], []string{"close ufw " + rule}) {
		t.Fatalf("%d running, firewall calls = %q", i.running(), got)
	}
	if d := decodeBody[iperf3DTO](t, f.do("GET", "/api/iperf3", nil, withCookie(c))); d.Listening != nil {
		t.Fatalf("status = %+v", d)
	}
	expectStatus(t, f.do("DELETE", "/api/iperf3/listen", nil, withCookie(c)), http.StatusNoContent)
}

func TestIperf3ListenEndsWithItsTest(t *testing.T) {
	f, i, c := iperf3Fixture(t)
	f.fw.set(hostfw.Firewalld)
	expectStatus(t, f.do("POST", "/api/iperf3/listen", nil, withCookie(c)), http.StatusOK)
	l := f.srv.iperf3.current()
	close(i.over)
	<-l.done
	if got := f.fw.took(); len(got) != 2 || !strings.HasPrefix(got[1], "close firewalld ") || f.srv.iperf3.current() != nil {
		t.Fatalf("firewall calls = %q", got)
	}
}

// Once its test is over an iPerf3 takes no other, though its port has yet to be shut.
func TestIperf3ListenAgainWhileThePortIsBeingShut(t *testing.T) {
	f, i, c := iperf3Fixture(t)
	f.fw.set(hostfw.UFW)
	expectStatus(t, f.do("POST", "/api/iperf3/listen", nil, withCookie(c)), http.StatusOK)
	f.srv.mu.Lock() // the firewall waits for its turn
	close(i.over)
	for i.running() != 0 {
		time.Sleep(time.Millisecond)
	}
	i.mu.Lock()
	i.over = make(chan struct{})
	i.mu.Unlock()
	time.AfterFunc(50*time.Millisecond, f.srv.mu.Unlock)
	expectStatus(t, f.do("POST", "/api/iperf3/listen", nil, withCookie(c)), http.StatusOK)
	if i.running() != 1 {
		t.Fatal("answered with one that is over")
	}
}

// Only what the panel opened is shut: a port that was open already stays.
func TestIperf3ListenWithoutARuleOfItsOwn(t *testing.T) {
	f, _, c := iperf3Fixture(t)
	expectStatus(t, f.do("POST", "/api/iperf3/listen", nil, withCookie(c)), http.StatusOK)
	expectStatus(t, f.do("DELETE", "/api/iperf3/listen", nil, withCookie(c)), http.StatusNoContent)
	if got := f.fw.took(); len(got) != 0 {
		t.Fatalf("firewall calls = %q", got)
	}
}

func TestIperf3ListenFails(t *testing.T) {
	f, i, c := iperf3Fixture(t)
	f.fw.set(hostfw.UFW)
	i.refuse = true
	expectError(t, f.do("POST", "/api/iperf3/listen", nil, withCookie(c)), http.StatusBadGateway, codeTool, "")
	if got := f.fw.took(); len(got) != 2 || !strings.HasPrefix(got[1], "close ufw ") {
		t.Fatalf("firewall calls = %q", got)
	}
	// Shut out by the firewall, a test could never connect: iPerf3 is not started.
	i.refuse, f.fw.fail = false, errors.New("ufw: locked")
	expectError(t, f.do("POST", "/api/iperf3/listen", nil, withCookie(c)), http.StatusBadGateway, codeTool, "")
	if len(i.ran) != 1 {
		t.Fatalf("ran %q", i.ran)
	}
}

// A panel that stops takes iPerf3 and the rule along; one that was killed leaves the rule to the
// next start.
func TestIperf3LeavesNothingBehind(t *testing.T) {
	f, i, c := iperf3Fixture(t)
	f.fw.set(hostfw.UFW)
	expectStatus(t, f.do("POST", "/api/iperf3/listen", nil, withCookie(c)), http.StatusOK)
	port := f.srv.iperf3.current().port
	left, _, err := f.st.GetSetting(t.Context(), settingIperf3Rule)
	if err != nil || left != "ufw "+itoa(int64(port)) {
		t.Fatalf("recorded %q, %v", left, err)
	}
	f.srv.Close()
	if got := f.fw.took(); i.running() != 0 || len(got) != 2 {
		t.Fatalf("%d running, firewall calls = %q", i.running(), got)
	}
	if v, _, _ := f.st.GetSetting(t.Context(), settingIperf3Rule); v != "" {
		t.Fatalf("still recorded: %q", v)
	}

	if err := f.st.SetSetting(t.Context(), settingIperf3Rule, left); err != nil {
		t.Fatal(err)
	}
	f.fw.set(hostfw.UFW, hostfw.Rule{Port: port, Proto: "tcp"}, hostfw.Rule{Port: 443, Proto: "tcp"})
	next, err := New(Config{Store: f.st, Engine: f.eng, Keys: &fakeKeys{}, Firewall: f.fw, Ports: f.ports})
	if err != nil {
		t.Fatal(err)
	}
	defer next.Close()
	if got := f.fw.took(); !slices.Equal(got, []string{"close ufw " + itoa(int64(port)) + "/tcp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	if v, _, _ := f.st.GetSetting(t.Context(), settingIperf3Rule); v != "" {
		t.Fatalf("still recorded: %q", v)
	}
}

func TestIperf3Run(t *testing.T) {
	f, i, c := iperf3Fixture(t)
	run := func(host string, port int) map[string]any {
		return map[string]any{"host": host, "port": port, "reverse": true}
	}
	w := f.do("POST", "/api/iperf3/run", run(" other.example ", 28811), withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if got := strings.TrimSpace(w.Body.String()); got != `{"bitsPerSecond":6,"retransmits":2,"samples":[{"second":1,"bitsPerSecond":5}]}` {
		t.Fatalf("body = %s", got)
	}
	// The name was looked up here and iPerf3 given its address.
	if len(i.ran) != 1 || !strings.HasSuffix(i.ran[0], "-p 28811 -R -c 2001:db8::53") {
		t.Fatalf("ran %q", i.ran)
	}
	if a := f.lastAudit(); a.Action != "iperf3.run" || a.Target != "other.example:28811" {
		t.Fatalf("audit = %+v", a)
	}
	for _, host := range []string{"", "127.0.0.1", "127.9.9.9", "::1", "[::1]", "::ffff:127.0.0.1", "0.0.0.0", "169.254.169.254", "192.0.2.10", "-R", "a b"} {
		expectError(t, f.do("POST", "/api/iperf3/run", run(host, 28811), withCookie(c)), http.StatusBadRequest, codeInvalid, "host")
	}
	expectError(t, f.do("POST", "/api/iperf3/run", run("203.0.113.5", 0), withCookie(c)), http.StatusBadRequest, codeInvalid, "port")
	expectError(t, f.do("POST", "/api/iperf3/run", run("unknown.invalid", 28811), withCookie(c)), http.StatusBadGateway, codeTool, "")
	if len(i.ran) != 1 {
		t.Fatalf("ran %q", i.ran)
	}

	i.client = make(chan struct{})
	first := make(chan int)
	go func() {
		first <- f.do("POST", "/api/iperf3/run", run("203.0.113.5", 28811), withCookie(c)).Code
	}()
	for !f.srv.iperf3.running.Load() {
		time.Sleep(time.Millisecond)
	}
	expectError(t, f.do("POST", "/api/iperf3/run", run("203.0.113.5", 28811), withCookie(c)), http.StatusConflict, codeConflict, "job")
	close(i.client)
	if code := <-first; code != http.StatusOK {
		t.Fatalf("first = %d", code)
	}
}
