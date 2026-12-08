package panel

import (
	"database/sql"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"mime"
	"net"
	"net/http"
	"net/mail"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hosthealth"
	"github.com/Link2theWorld/mintyx/internal/model"
)

const (
	hostGiB = uint64(1) << 30
	hostMiB = uint64(1) << 20
)

// fakeHost stands in for the server the panel runs on: procfs files in a temporary directory and
// disks in a table. It starts healthy: two CPUs, 2 GiB of memory with half of it available, and
// a 20 GiB root disk with 12 GiB free.
type fakeHost struct {
	t    *testing.T
	proc string

	mu    sync.Mutex
	disks map[string][2]uint64
}

func newFakeHost(t *testing.T) *fakeHost {
	h := &fakeHost{t: t, proc: t.TempDir(), disks: map[string][2]uint64{"/": {20 * hostGiB, 12 * hostGiB}}}
	h.write("uptime", "93784.12 180000.00\n")
	h.write("loadavg", "0.20 0.15 0.10 1/180 4242\n")
	h.memory(2*hostGiB, hostGiB)
	return h
}

func (h *fakeHost) write(name, content string) {
	h.t.Helper()
	if err := os.WriteFile(filepath.Join(h.proc, name), []byte(content), 0o600); err != nil {
		h.t.Fatal(err)
	}
}

func (h *fakeHost) memory(total, available uint64) {
	h.write("meminfo", fmt.Sprintf("MemTotal:  %d kB\nMemFree:  %d kB\nMemAvailable:  %d kB\nSwapTotal:  0 kB\nSwapFree:  0 kB\n",
		total>>10, available>>11, available>>10))
}

func (h *fakeHost) disk(mount string, total, free uint64) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.disks[mount] = [2]uint64{total, free}
}

// rootFree leaves free bytes on the 20 GiB root disk.
func (h *fakeHost) rootFree(free uint64) { h.disk("/", 20*hostGiB, free) }

func (h *fakeHost) statfs(path string) (uint64, uint64, error) {
	h.mu.Lock()
	defer h.mu.Unlock()
	d, ok := h.disks[path]
	if !ok {
		return 0, 0, os.ErrNotExist
	}
	return d[0], d[1], nil
}

// reader reads the fake host. Every path is on one device, so only the root disk is listed.
func (h *fakeHost) reader() *hosthealth.Reader {
	return hosthealth.New(hosthealth.Options{
		ProcDir: h.proc, DataDir: "/var/lib/mintyx", Statfs: h.statfs,
		Device: func(string) (uint64, error) { return 1, nil },
		NumCPU: func() int { return 2 },
	})
}

const healthyHost = `{"uptimeSec":93784,"load":[0.2,0.15,0.1],"cpus":2,"memTotal":2147483648,"memAvailable":1073741824,` +
	`"swapTotal":0,"swapFree":0,"disks":[{"mount":"/","total":21474836480,"free":12884901888}],"level":"ok","issues":[]}`

func (f *fixture) hostHealth(opts ...reqOpt) string {
	f.t.Helper()
	w := f.do("GET", "/api/host/health", nil, opts...)
	expectStatus(f.t, w, http.StatusOK)
	return strings.TrimSpace(w.Body.String())
}

func TestHostHealth(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	if got := f.hostHealth(withCookie(c)); got != healthyHost {
		t.Errorf("health = %s\nwant     %s", got, healthyHost)
	}
	// What a monitoring device holds: a read-only token.
	_, secret, err := CreateAPIToken(t.Context(), f.st, "monitor", model.TokenRead)
	if err != nil {
		t.Fatal(err)
	}
	if got := f.hostHealth(bearer(secret)); got != healthyHost {
		t.Errorf("health with a read-only token = %s", got)
	}
	expectError(t, f.do("GET", "/api/host/health", nil), http.StatusUnauthorized, codeUnauthorized, "")
}

func TestHostHealthLevels(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	f.host.rootFree(20 * hostGiB / 25) // 4%
	f.host.memory(2*hostGiB, 200*hostMiB)
	f.host.write("loadavg", "6.00 5.50 4.50 3/200 4242\n")
	got := decodeBody[map[string]any](t, f.do("GET", "/api/host/health", nil, withCookie(c)))
	issues, _ := json.Marshal(got["issues"])
	if got["level"] != "danger" || string(issues) != `[{"kind":"disk","level":"danger","target":"/"},{"kind":"memory","level":"warn"},{"kind":"load","level":"warn"}]` {
		t.Errorf("level %v, issues %s", got["level"], issues)
	}
}

// Some containers hide /proc/meminfo; the rest of the report still comes, with 200.
func TestHostHealthWithoutMeminfo(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	if err := os.Remove(filepath.Join(f.host.proc, "meminfo")); err != nil {
		t.Fatal(err)
	}
	want := `{"uptimeSec":93784,"load":[0.2,0.15,0.1],"cpus":2,"disks":[{"mount":"/","total":21474836480,"free":12884901888}],"level":"ok","issues":[]}`
	if got := f.hostHealth(withCookie(c)); got != want {
		t.Errorf("health = %s\nwant     %s", got, want)
	}
}

type healthFixture struct {
	*fixture
	c    *http.Cookie
	sink *mailSink
}

// newHealthFixture has host alerts on, mailing a sink, on a server whose public host is
// vpn.example.com. The line check stays off.
func newHealthFixture(t *testing.T) *healthFixture {
	t.Helper()
	return newHealthFixtureAt(t, "vpn.example.com")
}

// newHealthFixtureAt is newHealthFixture on a server with the given public host; with "" it has
// none, as a server whose panel was installed by hand.
func newHealthFixtureAt(t *testing.T, publicHost string) *healthFixture {
	t.Helper()
	f := newFixture(t, nil)
	hf := &healthFixture{fixture: f, c: f.setup(), sink: newMailSink(t)}
	if publicHost != "" {
		expectStatus(t, f.do("PUT", "/api/settings", map[string]string{"publicHost": publicHost}, withCookie(hf.c)), http.StatusOK)
	}
	hf.alerts(true, hf.sink.smtp())
	return hf
}

func (f *healthFixture) alerts(on bool, smtp map[string]any) {
	f.t.Helper()
	body := map[string]any{"enabled": false, "intervalMinutes": 30, "confirmRounds": 2, "hostAlerts": on, "smtp": smtp}
	expectStatus(f.t, f.do("PUT", "/api/reach/config", body, withCookie(f.c)), http.StatusOK)
}

func (f *healthFixture) tickOn(s *Server) (bool, error) {
	return s.NewHealthRunner(time.Minute).Tick(f.t.Context())
}

func (f *healthFixture) tick() bool {
	f.t.Helper()
	ran, err := f.tickOn(f.srv)
	if err != nil {
		f.t.Fatal(err)
	}
	return ran
}

// check moves the clock on to when the next check is due and runs it.
func (f *healthFixture) check() {
	f.t.Helper()
	*f.clock = f.clock.Add(healthCheckEvery)
	if !f.tick() {
		f.t.Fatal("the check did not run")
	}
}

// mail decodes the i-th message the sink got.
func (f *healthFixture) mail(i int) (subject, body string) {
	f.t.Helper()
	f.sink.mu.Lock()
	raw := f.sink.got[i]
	f.sink.mu.Unlock()
	m, err := mail.ReadMessage(strings.NewReader(raw))
	if err != nil {
		f.t.Fatal(err)
	}
	subject, _ = new(mime.WordDecoder).DecodeHeader(m.Header.Get("Subject"))
	b, _ := io.ReadAll(base64.NewDecoder(base64.StdEncoding, m.Body))
	return subject, string(b)
}

func (f *healthFixture) expectMails(n int) {
	f.t.Helper()
	if got := f.sink.count(); got != n {
		f.t.Fatalf("%d mails sent, want %d", got, n)
	}
}

func (f *healthFixture) storedState() string {
	f.t.Helper()
	raw, _, err := f.st.GetSetting(f.t.Context(), settingHealthState)
	if err != nil {
		f.t.Fatal(err)
	}
	return raw
}

func TestHostAlertMailsOnceAndOnceOnRecovery(t *testing.T) {
	f := newHealthFixture(t)
	if !f.tick() || f.tick() {
		t.Fatal("want one check at once and none again within 5 minutes")
	}
	f.host.rootFree(800 * hostMiB) // 3.9%
	*f.clock = f.clock.Add(healthCheckEvery - time.Minute)
	if f.tick() {
		t.Fatal("checked at the wake-up before 5 minutes were up")
	}
	*f.clock = f.clock.Add(time.Minute)
	if !f.tick() {
		t.Fatal("did not check once 5 minutes were up")
	}
	f.expectMails(0) // one check alone does not tell
	f.check()
	f.expectMails(1)
	subject, body := f.mail(0)
	if subject != "Mintyx：vpn.example.com 的磁盘快满了 / vpn.example.com: disk almost full" {
		t.Errorf("subject = %q", subject)
	}
	for _, want := range []string{"服务器：vpn.example.com", "- 磁盘 /：只剩 800 MB（3%），共 20 GB。", "journalctl --vacuum-size=200M", "apt-get clean", "Disk /: only 800 MB"} {
		if !strings.Contains(body, want) {
			t.Errorf("body lacks %q:\n%s", want, body)
		}
	}
	if !reflect.DeepEqual(f.sink.rcpt[0], []string{"me@example.org"}) {
		t.Errorf("mail went to %q", f.sink.rcpt[0])
	}

	for range 4 {
		f.check()
	}
	f.expectMails(1) // still full: nothing more

	f.host.rootFree(5 * hostGiB / 2) // 12.5%: a warning, which counts as recovered
	f.check()
	f.expectMails(1)
	f.check()
	f.expectMails(2)
	subject, body = f.mail(1)
	if subject != "Mintyx：vpn.example.com 的磁盘已恢复 / vpn.example.com: disk recovered" || !strings.Contains(body, "- 磁盘 /：已恢复，剩余 2.5 GB（12%），共 20 GB，仍然偏少。") {
		t.Errorf("recovery mail: %q\n%s", subject, body)
	}
	for range 3 {
		f.check()
	}
	f.expectMails(2)
}

// The runner wakes once a minute and reads the clock a moment later, at times a little sooner
// after the wake-up than at the last check. Checks still come every fifth wake-up, as the
// documentation says, not every sixth.
func TestHostChecksEveryFifthWakeUp(t *testing.T) {
	f := newHealthFixture(t)
	start := *f.clock
	var checked []int
	for i := range 21 {
		// 2, 1.3 or 0.6 ms after the wake-up: sooner than at the last check, or later.
		*f.clock = start.Add(time.Duration(i)*time.Minute + 2*time.Millisecond - time.Duration(i%3)*700*time.Microsecond)
		if f.tick() {
			checked = append(checked, i)
		}
	}
	if want := []int{0, 5, 10, 15, 20}; !reflect.DeepEqual(checked, want) {
		t.Errorf("checked at wake-ups %v, want %v", checked, want)
	}
}

// Without a public host, as on a server whose panel was installed by hand, the mail names the
// server by its hostname.
func TestHostAlertNamesServerByHostname(t *testing.T) {
	name, err := os.Hostname()
	if err != nil || name == "" {
		t.Skip("this machine has no hostname to name the server by")
	}
	f := newHealthFixtureAt(t, "")
	f.host.rootFree(800 * hostMiB)
	f.check()
	f.check()
	f.expectMails(1)
	subject, body := f.mail(0)
	if want := "Mintyx：" + name + " 的磁盘快满了 / " + name + ": disk almost full"; subject != want {
		t.Errorf("subject = %q, want %q", subject, want)
	}
	for _, want := range []string{"服务器：" + name + "\n", "Server: " + name + "\n"} {
		if !strings.Contains(body, want) {
			t.Errorf("body lacks %q:\n%s", want, body)
		}
	}
}

func TestHostAlertSurvivesRestart(t *testing.T) {
	f := newHealthFixture(t)
	f.host.rootFree(800 * hostMiB)
	f.check()
	f.check()
	f.expectMails(1)

	again, err := New(Config{Store: f.st, Engine: f.eng, Keys: &fakeKeys{}, HostHealth: f.host.reader()})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(again.Close)
	again.now = func() time.Time { return *f.clock }
	*f.clock = f.clock.Add(healthCheckEvery)
	if ran, err := f.tickOn(again); !ran || err != nil {
		t.Fatalf("check after restart: ran %v, %v", ran, err)
	}
	f.expectMails(1)

	f.host.rootFree(10 * hostGiB)
	for range 2 {
		*f.clock = f.clock.Add(healthCheckEvery)
		if _, err := f.tickOn(again); err != nil {
			t.Fatal(err)
		}
	}
	f.expectMails(2)
}

func TestHostAlertDiskAndMemoryInOneMail(t *testing.T) {
	f := newHealthFixture(t)
	f.host.rootFree(400 * hostMiB)
	f.host.memory(2*hostGiB, 60*hostMiB)
	f.check()
	f.check()
	f.expectMails(1)
	subject, body := f.mail(0)
	if subject != "Mintyx：vpn.example.com 的磁盘和内存都快用完了 / vpn.example.com: disk and memory running out" {
		t.Errorf("subject = %q", subject)
	}
	for _, want := range []string{"- 磁盘 /：", "- 内存：可用内存只剩 60 MB（2%），共 2 GB。", "htop", "swap"} {
		if !strings.Contains(body, want) {
			t.Errorf("body lacks %q:\n%s", want, body)
		}
	}

	// The disk is cleaned up while memory stays short: the recovery is the disk's alone.
	f.host.rootFree(10 * hostGiB)
	f.check()
	f.check()
	f.expectMails(2)
	subject, body = f.mail(1)
	if subject != "Mintyx：vpn.example.com 的磁盘已恢复 / vpn.example.com: disk recovered" || strings.Contains(body, "- 内存") {
		t.Errorf("recovery mail: %q\n%s", subject, body)
	}
}

func TestHostLoadNeverMails(t *testing.T) {
	f := newHealthFixture(t)
	f.host.write("loadavg", "30.00 25.00 20.00 9/300 4242\n")
	for range 4 {
		f.check()
	}
	f.expectMails(0)
	if got := decodeBody[map[string]any](t, f.do("GET", "/api/host/health", nil, withCookie(f.c))); got["level"] != "warn" {
		t.Errorf("level = %v, want warn", got["level"])
	}
}

func TestHostAlertChecksFarApartAreNotInARow(t *testing.T) {
	f := newHealthFixture(t)
	f.host.rootFree(800 * hostMiB)
	f.check()
	*f.clock = f.clock.Add(20 * time.Minute) // the panel was stopped for a while
	f.tick()
	f.expectMails(0)
	f.check()
	f.expectMails(1)
}

func TestHostAlertsOffSendNothingAndForget(t *testing.T) {
	for _, tc := range []struct {
		name string
		off  func(f *healthFixture)
	}{
		{"host alerts turned off", func(f *healthFixture) { f.alerts(false, f.sink.smtp()) }},
		{"SMTP removed", func(f *healthFixture) {
			f.alerts(true, map[string]any{"host": "", "port": 587, "security": "starttls"})
		}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			f := newHealthFixture(t)
			f.host.rootFree(800 * hostMiB)
			f.check()
			f.check()
			f.expectMails(1)

			tc.off(f)
			*f.clock = f.clock.Add(healthCheckEvery)
			if f.tick() {
				t.Error("checked with host alerts off")
			}
			if got := f.storedState(); got != "{}" {
				t.Errorf("stored state = %s, want it cleared", got)
			}
			for range 3 {
				*f.clock = f.clock.Add(healthCheckEvery)
				f.tick()
			}
			f.expectMails(1)

			// Back on, the disk still full: a fresh alert, as nothing is remembered.
			f.alerts(true, f.sink.smtp())
			f.check()
			f.check()
			f.expectMails(2)
		})
	}
}

// Turned off and back on before the next check, as an admin trying them again would, host
// alerts start afresh: a disk still full is mailed about again two checks later.
func TestHostAlertsOffAndOnBetweenChecksStartAfresh(t *testing.T) {
	f := newHealthFixture(t)
	f.host.rootFree(800 * hostMiB)
	f.check()
	f.check()
	f.expectMails(1)

	f.alerts(false, f.sink.smtp())
	if got := f.storedState(); got != "{}" {
		t.Errorf("stored state after turning alerts off = %s, want it cleared at once", got)
	}
	f.alerts(true, f.sink.smtp())
	f.check()
	f.expectMails(1)
	f.check()
	f.expectMails(2)
}

func TestHostAlertRetriesFailedMail(t *testing.T) {
	f := newHealthFixture(t)
	closed, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	dead := f.sink.smtp()
	dead["port"] = closed.Addr().(*net.TCPAddr).Port
	_ = closed.Close()
	f.alerts(true, dead)

	f.host.rootFree(800 * hostMiB)
	f.check()
	f.check()
	got := decodeBody[map[string]any](t, f.do("GET", "/api/host/health", nil, withCookie(f.c)))
	if msg, _ := got["alertError"].(string); msg == "" {
		t.Fatalf("no alertError after a failed mail: %v", got)
	}

	f.alerts(true, f.sink.smtp())
	f.check()
	f.expectMails(1)
	if subject, _ := f.mail(0); !strings.Contains(subject, "disk almost full") {
		t.Errorf("retried mail subject = %q", subject)
	}
	if got := f.hostHealth(withCookie(f.c)); strings.Contains(got, "alertError") {
		t.Errorf("alertError stayed after the mail went out: %s", got)
	}
	f.check()
	f.expectMails(1)
}

// alertError is shown only while host alerts are on.
func TestHostHealthAlertErrorOnlyWhileOn(t *testing.T) {
	f := newHealthFixture(t)
	f.srv.health.rec.AlertError = "dial tcp: connection refused"
	f.srv.health.loaded = true
	if got := f.hostHealth(withCookie(f.c)); !strings.Contains(got, `"alertError":"dial tcp: connection refused"`) {
		t.Errorf("health = %s, want the alert error", got)
	}
	f.alerts(false, f.sink.smtp())
	if got := f.hostHealth(withCookie(f.c)); strings.Contains(got, "alertError") {
		t.Errorf("health with host alerts off = %s", got)
	}
}

// A full disk may refuse to store the alert state. The state in memory counts, so the alert is
// not sent again; it is stored once the disk takes it.
func TestHostAlertNotRepeatedWhenStateCannotBeStored(t *testing.T) {
	f := newHealthFixture(t)
	f.tick()
	raw, err := sql.Open("sqlite", f.dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer raw.Close()
	for _, op := range []string{"INSERT", "UPDATE"} {
		if _, err := raw.Exec(`CREATE TRIGGER fail_health_` + op + ` BEFORE ` + op + ` ON settings WHEN NEW.key = 'health.state'
			BEGIN SELECT RAISE(FAIL, 'injected disk full'); END`); err != nil {
			t.Fatal(err)
		}
	}
	f.host.rootFree(100 * hostMiB)
	for i := range 4 {
		*f.clock = f.clock.Add(healthCheckEvery)
		ran, err := f.tickOn(f.srv)
		if !ran || err == nil || !strings.Contains(err.Error(), "injected disk full") {
			t.Fatalf("check %d: ran %v, error %v; want the store failure reported", i, ran, err)
		}
	}
	f.expectMails(1)

	for _, op := range []string{"INSERT", "UPDATE"} {
		if _, err := raw.Exec(`DROP TRIGGER fail_health_` + op); err != nil {
			t.Fatal(err)
		}
	}
	f.check()
	var stored hosthealth.AlertState
	if err := json.Unmarshal([]byte(f.storedState()), &stored); err != nil || !stored.Items["disk:/"].Alerted {
		t.Errorf("stored state = %s, %v; want the alert recorded", f.storedState(), err)
	}
	f.expectMails(1)
}

func TestHostAlertsTurnedOffForgetEvenIfStoringFailedOnce(t *testing.T) {
	f := newHealthFixture(t)
	f.host.rootFree(800 * hostMiB)
	f.check()
	raw, err := sql.Open("sqlite", f.dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer raw.Close()
	if _, err := raw.Exec(`CREATE TRIGGER fail_health BEFORE UPDATE ON settings WHEN NEW.key = 'health.state'
		BEGIN SELECT RAISE(FAIL, 'injected disk full'); END`); err != nil {
		t.Fatal(err)
	}
	f.alerts(false, f.sink.smtp())
	if _, err := f.tickOn(f.srv); err == nil {
		t.Fatal("clearing the state reported no store failure")
	}
	if _, err := raw.Exec(`DROP TRIGGER fail_health`); err != nil {
		t.Fatal(err)
	}
	f.tick()
	if got := f.storedState(); got != "{}" {
		t.Errorf("stored state = %s, want it cleared on the next tick", got)
	}
}

func TestHealthRunnerStartStop(t *testing.T) {
	f := newHealthFixture(t)
	r := f.srv.NewHealthRunner(5 * time.Millisecond)
	r.Start(t.Context())
	r.Start(t.Context()) // a no-op
	deadline := time.Now().Add(10 * time.Second)
	for f.storedState() == "" {
		if time.Now().After(deadline) {
			t.Fatal("the runner never checked")
		}
		time.Sleep(5 * time.Millisecond)
	}
	r.Stop()
	r.Stop()
}

func TestReachConfigKeepsHostAlertsWhenLeftOut(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	put := func(body map[string]any) map[string]any {
		t.Helper()
		w := f.do("PUT", "/api/reach/config", body, withCookie(c))
		expectStatus(t, w, http.StatusOK)
		return decodeBody[map[string]any](t, w)
	}
	smtp := map[string]any{"host": "", "port": 587, "security": "starttls"}
	if got := put(map[string]any{"enabled": false, "intervalMinutes": 30, "confirmRounds": 2, "hostAlerts": true, "smtp": smtp}); got["hostAlerts"] != true {
		t.Fatalf("saved hostAlerts = %v", got["hostAlerts"])
	}
	// What a client that predates host alerts sends.
	if got := put(map[string]any{"enabled": true, "intervalMinutes": 60, "confirmRounds": 2, "smtp": smtp}); got["hostAlerts"] != true {
		t.Errorf("leaving hostAlerts out turned it to %v", got["hostAlerts"])
	}
	if got := decodeBody[map[string]any](t, f.do("GET", "/api/reach/config", nil, withCookie(c))); got["hostAlerts"] != true || got["enabled"] != true {
		t.Errorf("stored config = %v", got)
	}
	put(map[string]any{"enabled": true, "intervalMinutes": 60, "confirmRounds": 2, "hostAlerts": false, "smtp": smtp})

	entries, err := f.st.ListAudit(t.Context(), 10, 0)
	if err != nil {
		t.Fatal(err)
	}
	var details []string
	for _, e := range entries {
		if e.Action == "reach.configure" {
			details = append(details, e.Detail)
		}
	}
	if want := []string{"hostAlerts", "enabled, intervalMinutes", "hostAlerts"}; !reflect.DeepEqual(details, want) {
		t.Errorf("reach.configure details, newest first = %q, want %q", details, want)
	}
}
