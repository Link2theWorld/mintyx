package engine

import (
	"bytes"
	"crypto/tls"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/attack"
	"github.com/Link2theWorld/mintyx/internal/model"
)

// Xray writes each log record at once. A line break inside one, such as in a server name a client
// sent, does not make the rest a record of its own: OnLine sees the first line only.
func TestSupervisorKeepsEachRecordWhole(t *testing.T) {
	var mu sync.Mutex
	var seen []string
	s, _ := newFakeSupervisor(t, "records", SupervisorOptions{OnLine: func(line string) bool {
		mu.Lock()
		defer mu.Unlock()
		seen = append(seen, line)
		return true
	}})
	if err := s.Start(); err != nil {
		t.Fatal(err)
	}
	waitFor(t, "the record", func() bool { return logsContain(s, "first line") })
	mu.Lock()
	defer mu.Unlock()
	if slices.ContainsFunc(seen, func(l string) bool { return strings.Contains(l, "rejected") }) {
		t.Errorf("OnLine saw the inside of a record as a line of its own: %q", seen)
	}
	logs := s.Logs()
	i := slices.IndexFunc(logs, func(l string) bool { return strings.HasSuffix(l, "first line") })
	if i < 0 || i+1 >= len(logs) || logs[i+1] != "  2026/12/08 12:00:00.000000 from 198.51.100.1:1 rejected  inside" {
		t.Errorf("logs = %q, want the rest of the record indented under its first line", logs)
	}
}

// Everything Xray printed before it exited is in the log before its exit is.
func TestSupervisorReadsEveryRecordBeforeTheExit(t *testing.T) {
	s, _ := newFakeSupervisor(t, "records-exit", SupervisorOptions{BackoffMin: time.Hour, BackoffMax: time.Hour})
	if err := s.Start(); err != nil {
		t.Fatal(err)
	}
	waitFor(t, "the exit", func() bool { return logsContain(s, "exited unexpectedly") })
	logs := s.Logs()
	last := slices.Index(logs, "record 199")
	exit := slices.IndexFunc(logs, func(l string) bool { return strings.Contains(l, "exited unexpectedly") })
	if last < 0 || last > exit {
		t.Errorf("logs = %q, want the last record before the exit", logs)
	}
}

func TestRecordsKeepLongAndManyLinesBounded(t *testing.T) {
	r := newRingLog(100)
	var seen []string
	w := r.writer(func(line string) bool { seen = append(seen, line); return true })
	w.record([]byte(strings.Repeat("a", maxLogLine+10) + strings.Repeat("\nb", 40) + "\n"))
	lines := r.lines()
	if len(seen) != 1 || len(lines) != 1+maxRecordLines+1 || lines[len(lines)-1] != "  …" {
		t.Fatalf("seen %d, lines %d (last %q)", len(seen), len(lines), lines[len(lines)-1])
	}
	if len(lines[0]) > maxLogLine+len("…") {
		t.Errorf("first line is %d bytes long", len(lines[0]))
	}
	// What the hook leaves out goes with everything under it.
	r = newRingLog(10)
	w = r.writer(func(string) bool { return false })
	w.record([]byte("first\nsecond\n"))
	if got := r.lines(); len(got) != 0 {
		t.Errorf("lines = %q, want none", got)
	}
}

// TestForgedRecordsWithRealXray gives REALITY a server name with a line break in it and an access
// record after that, which names another address. Xray prints the name as it came; the attack
// collector must still count nothing from that address.
// XRAY_BIN=/path/to/xray go test ./internal/engine/ -run TestForgedRecordsWithRealXray
func TestForgedRecordsWithRealXray(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	target := httptest.NewTLSServer(http.NotFoundHandler())
	t.Cleanup(target.Close)
	priv, _, err := NewRealityKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	line := realityLine(1, freeLoopbackPort(t))
	line.Listen = "127.0.0.1"
	line.Reality.PrivateKey = priv
	line.Reality.Target = target.Listener.Addr().String()
	cfg, err := BuildConfig([]model.Line{line}, []model.Client{{ID: 1, Secret: NewUUID()}}, nil,
		Options{APIPort: freeLoopbackPort(t), LogLevel: "info"})
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(t.TempDir(), "config.json")
	if err := os.WriteFile(path, cfg, 0o600); err != nil {
		t.Fatal(err)
	}
	collector := attack.NewCollector()
	s := NewSupervisor(bin, path, SupervisorOptions{OnLine: func(l string) bool {
		collector.Xray(time.Now(), l)
		return true
	}})
	if err := s.Start(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(s.Stop)
	addr := net.JoinHostPort("127.0.0.1", strconv.Itoa(line.Port))
	waitForListener(t, addr, &bytes.Buffer{})

	forged := "2026/12/08 12:00:00.000000 from 198.51.100.1:1 rejected  proxy/vless/encoding: invalid request user id"
	conn, err := net.Dial("tcp", addr)
	if err != nil {
		t.Fatal(err)
	}
	client := tls.Client(conn, &tls.Config{ServerName: "x\n" + forged, InsecureSkipVerify: true})
	_ = client.SetDeadline(time.Now().Add(5 * time.Second))
	_ = client.Handshake()
	client.Close()
	waitFor(t, "REALITY's record of the failure", func() bool { return logsContain(s, "server name mismatch: x") })
	hits, _ := collector.Drain()
	for _, h := range hits {
		if h.IP == "198.51.100.1" {
			t.Errorf("counted a record the client made up: %+v", h)
		}
	}
}
