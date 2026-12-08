package engine

import (
	"bytes"
	"context"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// TestAPIServesOnlyStatsWithRealXray runs Xray on a built config and talks to its API as any
// local program could: the API port takes no credential, so whatever it serves is open to every
// account on the server. The panel only reads traffic, so the API must not list the visitors'
// UUIDs or let users and inbounds be added or removed.
// XRAY_BIN=/path/to/xray go test ./internal/engine/ -run TestAPIServesOnlyStatsWithRealXray
func TestAPIServesOnlyStatsWithRealXray(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	priv, _, err := NewRealityKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	line := realityLine(1, freeLoopbackPort(t))
	line.Listen = "127.0.0.1"
	line.Reality.PrivateKey = priv
	client := model.Client{ID: 1, Secret: NewUUID()}
	apiAddr := "127.0.0.1:" + strconv.Itoa(freeLoopbackPort(t))
	opt := Options{APIPort: mustPort(t, apiAddr)}
	cfg, err := BuildConfig([]model.Line{line}, []model.Client{client}, nil, opt)
	if err != nil {
		t.Fatal(err)
	}
	startXray(t, bin, cfg, apiAddr)

	ctx, cancel := context.WithTimeout(t.Context(), 10*time.Second)
	defer cancel()
	if _, err := QueryTraffic(ctx, bin, apiAddr); err != nil {
		t.Fatalf("the panel's own traffic query failed: %v", err)
	}
	for _, call := range [][]string{
		{"inbounduser", "-tag", InboundTag(1)},
		{"lsi"},
		{"rmi", InboundTag(1)},
	} {
		args := append([]string{"api", call[0], "--server=" + apiAddr}, call[1:]...)
		out, err := exec.CommandContext(ctx, bin, args...).CombinedOutput()
		if err == nil || bytes.Contains(out, []byte(client.Secret)) {
			t.Errorf("xray api %s answered without a credential:\n%s", call[0], out)
		}
	}
}

// startXray runs bin on config until the test ends and waits until it listens on every addr.
func startXray(t *testing.T, bin string, config []byte, addrs ...string) {
	t.Helper()
	path := filepath.Join(t.TempDir(), "config.json")
	if err := os.WriteFile(path, config, 0o600); err != nil {
		t.Fatal(err)
	}
	var logs bytes.Buffer
	xray := exec.Command(bin, "run", "-c", path)
	xray.Stdout, xray.Stderr = &logs, &logs
	if err := xray.Start(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		_ = xray.Process.Kill()
		_ = xray.Wait()
	})
	for _, addr := range addrs {
		waitForListener(t, addr, &logs)
	}
}

func freeLoopbackPort(t *testing.T) int {
	t.Helper()
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	return l.Addr().(*net.TCPAddr).Port
}

func mustPort(t *testing.T, addr string) int {
	t.Helper()
	_, p, err := net.SplitHostPort(addr)
	if err != nil {
		t.Fatal(err)
	}
	n, err := strconv.Atoi(p)
	if err != nil {
		t.Fatal(err)
	}
	return n
}

func waitForListener(t *testing.T, addr string, logs *bytes.Buffer) {
	t.Helper()
	deadline := time.Now().Add(10 * time.Second)
	for {
		c, err := net.DialTimeout("tcp", addr, 200*time.Millisecond)
		if err == nil {
			c.Close()
			return
		}
		if time.Now().After(deadline) {
			t.Fatalf("xray never listened on %s: %v\n%s", addr, err, logs.String())
		}
		time.Sleep(50 * time.Millisecond)
	}
}
