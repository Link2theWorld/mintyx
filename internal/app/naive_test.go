package app

import (
	"bytes"
	"context"
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/naive"
	"github.com/Link2theWorld/mintyx/internal/panel"
)

// caddyProc stands in for Caddy's supervisor and records what it was given.
type caddyProc struct {
	configs       [][]byte
	starts, stops int
}

func (c *caddyProc) Start() error { c.starts++; return nil }
func (c *caddyProc) Stop()        { c.stops++ }
func (c *caddyProc) Apply(b []byte) error {
	c.configs = append(c.configs, b)
	return nil
}
func (c *caddyProc) Status() engine.Status { return engine.Status{Running: c.starts > c.stops} }
func (c *caddyProc) Logs() []string        { return []string{"caddy says hi"} }

func withNaive(t *testing.T, e *Engine) *caddyProc {
	t.Helper()
	caddy := &caddyProc{}
	e.naive = &naiveRunner{proc: caddy, bin: "caddy-naive", stateDir: t.TempDir(),
		validate: func(context.Context, []byte) error { return nil }}
	return caddy
}

func addNaiveLine(t *testing.T, e *Engine, enabled bool) model.Line {
	t.Helper()
	l := model.Line{Name: "naive", Protocol: model.Naive, Port: 9443, Enabled: enabled,
		Naive: &model.NaiveParams{Domain: "n.example.com", CertFile: "/c", KeyFile: "/k", RelayPort: 20001}}
	if err := e.Store.CreateLine(context.Background(), &l); err != nil {
		t.Fatal(err)
	}
	return l
}

// Caddy runs only while an enabled Naive line needs it, and restarts only when its config changes.
func TestSyncRunsCaddyOnlyForNaiveLines(t *testing.T) {
	e, xray, st := newTestEngine(t)
	caddy := withNaive(t, e)
	ctx := context.Background()

	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if caddy.starts != 0 || len(caddy.configs) != 0 {
		t.Fatalf("Caddy started with no Naive line: %+v", caddy)
	}

	l := addNaiveLine(t, e, true)
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if caddy.starts != 1 || len(caddy.configs) != 1 || xray.applies != 2 {
		t.Fatalf("after adding a Naive line: caddy %+v, xray applies %d", caddy, xray.applies)
	}
	if !strings.Contains(string(caddy.configs[0]), `"forward_proxy"`) {
		t.Fatalf("Caddy config has no forward proxy:\n%s", caddy.configs[0])
	}

	// A change that leaves Caddy's config alone does not restart it.
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if len(caddy.configs) != 1 {
		t.Fatalf("Caddy given its unchanged config again: %d configs", len(caddy.configs))
	}
	// A new visitor changes both.
	addClient(t, st, "laptop")
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if len(caddy.configs) != 2 || caddy.starts != 1 || xray.applies != 3 {
		t.Fatalf("after a new visitor: caddy %+v, xray applies %d", caddy, xray.applies)
	}

	l.Enabled = false
	if err := st.UpdateLine(ctx, &l); err != nil {
		t.Fatal(err)
	}
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if caddy.stops != 1 || e.naive.started {
		t.Fatalf("Caddy still running with no enabled Naive line: %+v", caddy)
	}

	if logs := e.Logs(); len(logs) != 1 || logs[0] != "[caddy] caddy says hi" {
		t.Fatalf("Logs = %q", logs)
	}
}

// Caddy refusing its config is a refusal like Xray's. Caddy keeps what it runs, but Xray still
// takes its change: a visitor switched off must not keep the Xray lines because a Naive line's
// certificate went missing.
func TestSyncWritesTheBuiltinWebsite(t *testing.T) {
	e, _, _ := newTestEngine(t)
	withNaive(t, e)
	l := addNaiveLine(t, e, true)
	if err := e.Sync(t.Context()); err != nil {
		t.Fatal(err)
	}
	index := filepath.Join(naive.SiteDir(e.naive.stateDir, l.ID), "index.html")
	if _, err := os.Stat(index); !errors.Is(err, fs.ErrNotExist) {
		t.Fatalf("stat %s = %v; want nothing written for a line that shows an empty page", index, err)
	}
	l.Naive.Cover = naive.BuiltinCover
	if err := e.Store.UpdateLine(t.Context(), &l); err != nil {
		t.Fatal(err)
	}
	if err := e.Sync(t.Context()); err != nil {
		t.Fatal(err)
	}
	if b, err := os.ReadFile(index); err != nil || len(b) == 0 {
		t.Fatalf("index.html = %q, %v; want the line's website", b, err)
	}
}

func TestSyncMarksCaddyRefusals(t *testing.T) {
	e, xray, st := newTestEngine(t)
	caddy := withNaive(t, e)
	ctx := context.Background()
	addNaiveLine(t, e, true)
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	e.naive.validate = func(context.Context, []byte) error {
		return &naive.ConfigTestError{ExitErr: "exit status 1", Output: "loading certificates: open /c: no such file"}
	}
	addClient(t, st, "laptop")
	if err := e.Sync(ctx); !errors.Is(err, panel.ErrConfigRejected) {
		t.Fatalf("Sync = %v, want ErrConfigRejected", err)
	}
	if xray.applies != 2 || len(caddy.configs) != 1 {
		t.Fatalf("xray %d applies, caddy %+v; want Xray updated and Caddy left as it was", xray.applies, caddy)
	}
	if err := e.Check(ctx); !errors.Is(err, panel.ErrConfigRejected) {
		t.Fatalf("Check = %v, want ErrConfigRejected", err)
	}
}

// The other way round too: Caddy drops a visitor even while Xray refuses its config.
func TestSyncAppliesCaddyWhenXrayRefuses(t *testing.T) {
	e, xray, st := newTestEngine(t)
	caddy := withNaive(t, e)
	ctx := context.Background()
	addNaiveLine(t, e, true)
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	e.validate = func(context.Context, []byte) error {
		return &engine.ConfigTestError{ExitErr: "exit status 23", Output: "failed to load certificate"}
	}
	addClient(t, st, "laptop")
	if err := e.Sync(ctx); !errors.Is(err, panel.ErrConfigRejected) {
		t.Fatalf("Sync = %v, want ErrConfigRejected", err)
	}
	if xray.applies != 1 || len(caddy.configs) != 2 {
		t.Fatalf("xray %d applies, caddy %d configs; want Xray left alone and Caddy updated", xray.applies, len(caddy.configs))
	}
}

// Caddy reads certificates only when it loads its config, so one renewed in place restarts it.
func TestSyncReloadsCaddyForRenewedCertificates(t *testing.T) {
	e, _, st := newTestEngine(t)
	caddy := withNaive(t, e)
	ctx := context.Background()
	dir := t.TempDir()
	cert, key := filepath.Join(dir, "fullchain.pem"), filepath.Join(dir, "privkey.pem")
	os.WriteFile(cert, []byte("cert 1"), 0o644)
	os.WriteFile(key, []byte("key 1"), 0o600)
	l := model.Line{Name: "naive", Protocol: model.Naive, Port: 9443, Enabled: true,
		Naive: &model.NaiveParams{Domain: "n.example.com", CertFile: cert, KeyFile: key, RelayPort: 20001}}
	if err := st.CreateLine(ctx, &l); err != nil {
		t.Fatal(err)
	}
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if err := e.Sync(ctx); err != nil || len(caddy.configs) != 1 {
		t.Fatalf("unchanged files: %d configs (err %v), want 1", len(caddy.configs), err)
	}
	os.WriteFile(cert, []byte("cert 2"), 0o644)
	if err := e.Sync(ctx); err != nil || len(caddy.configs) != 2 {
		t.Fatalf("after renewal: %d configs (err %v), want Caddy given its config again", len(caddy.configs), err)
	}
	if !bytes.Equal(caddy.configs[0], caddy.configs[1]) {
		t.Fatal("a renewal changed the config itself")
	}
}

// Without Caddy, a Naive line is reported but does not hold back the other lines' changes.
func TestSyncWithoutCaddyStillAppliesXray(t *testing.T) {
	e, xray, _ := newTestEngine(t)
	ctx := context.Background()
	addNaiveLine(t, e, true)
	if err := e.Sync(ctx); !errors.Is(err, ErrNoCaddy) || errors.Is(err, panel.ErrConfigRejected) {
		t.Fatalf("Sync without SetNaive = %v, want ErrNoCaddy", err)
	}
	if xray.applies != 1 {
		t.Fatalf("Xray applies = %d, want 1", xray.applies)
	}

	caddy := withNaive(t, e)
	e.naive.validate = func(context.Context, []byte) error {
		return errors.New(`exec: "caddy-naive": executable file not found in $PATH`)
	}
	addClient(t, e.Store, "laptop")
	err := e.Sync(ctx)
	if err == nil || errors.Is(err, panel.ErrConfigRejected) {
		t.Fatalf("Sync with Caddy missing = %v, want a plain error", err)
	}
	if xray.applies != 2 || caddy.starts != 0 {
		t.Fatalf("xray applies %d, caddy %+v; want Xray updated and Caddy left alone", xray.applies, caddy)
	}
}

func TestRestartAndStopTakeCaddyAlong(t *testing.T) {
	e, _, _ := newTestEngine(t)
	caddy := withNaive(t, e)
	ctx := context.Background()
	addNaiveLine(t, e, true)
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if err := e.Restart(ctx); err != nil {
		t.Fatal(err)
	}
	if caddy.starts != 2 || caddy.stops != 1 {
		t.Fatalf("after Restart: %+v, want Caddy restarted", caddy)
	}
	e.Stop()
	if caddy.stops != 2 || e.naive.started {
		t.Fatalf("after Stop: %+v, want Caddy stopped", caddy)
	}
}

// storingCaddy is a caddyProc that also takes a config without a restart, as the supervisor does.
type storingCaddy struct {
	caddyProc
	stored [][]byte
	down   bool
}

func (c *storingCaddy) Store(b []byte) error { c.stored = append(c.stored, b); return nil }
func (c *storingCaddy) Status() engine.Status {
	return engine.Status{Running: !c.down && c.starts > c.stops}
}

// A running Caddy takes a new config over its admin socket: a REALITY line whose target is a
// Naive line would fail every handshake while Caddy restarts. It is restarted only when that
// cannot work.
func TestSyncReloadsCaddyInPlace(t *testing.T) {
	e, _, st := newTestEngine(t)
	caddy := &storingCaddy{}
	var reloads [][]byte
	var reloadErr error
	stamp := "v1"
	e.naive = &naiveRunner{proc: caddy, bin: "caddy-naive", stateDir: t.TempDir(), socket: "/run/caddy.sock",
		validate: func(context.Context, []byte) error { return nil },
		reload: func(_ context.Context, b []byte) error {
			reloads = append(reloads, b)
			return reloadErr
		},
		stamp: func() string { return stamp },
	}
	ctx := context.Background()
	addNaiveLine(t, e, true)
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if caddy.starts != 1 || len(caddy.configs) != 1 || len(reloads) != 0 {
		t.Fatalf("first start: %+v, %d reloads", caddy.caddyProc, len(reloads))
	}
	if !strings.Contains(string(caddy.configs[0]), `"unix//run/caddy.sock"`) {
		t.Fatalf("config has no admin socket:\n%s", caddy.configs[0])
	}

	addClient(t, st, "laptop")
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if len(caddy.configs) != 1 || caddy.stops != 0 || len(reloads) != 1 || len(caddy.stored) != 1 ||
		!bytes.Equal(reloads[0], caddy.stored[0]) {
		t.Fatalf("new visitor: caddy %+v, %d stored, %d reloads; want one reload and no restart", caddy.caddyProc, len(caddy.stored), len(reloads))
	}

	// Caddy could not take it: restart.
	reloadErr = errors.New("caddy admin: connection refused")
	addClient(t, st, "desktop")
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if len(reloads) != 2 || len(caddy.configs) != 2 {
		t.Fatalf("failed reload: %d reloads, %d restarts; want a restart after the reload", len(reloads), len(caddy.configs))
	}
	reloadErr = nil

	// A new binary is started, not reloaded into.
	stamp = "v2"
	addClient(t, st, "tablet")
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if len(reloads) != 2 || len(caddy.configs) != 3 {
		t.Fatalf("new binary: %d reloads, %d restarts; want a restart", len(reloads), len(caddy.configs))
	}
	addClient(t, st, "watch")
	if err := e.Sync(ctx); err != nil || len(reloads) != 3 {
		t.Fatalf("after the new binary started: %d reloads (err %v), want reloads again", len(reloads), err)
	}

	// Nor is a Caddy that is not running.
	caddy.down = true
	addClient(t, st, "tv")
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if len(reloads) != 3 || len(caddy.configs) != 4 {
		t.Fatalf("Caddy down: %d reloads, %d restarts; want a restart", len(reloads), len(caddy.configs))
	}
}

// Caddy's admin socket is an absolute path in its state directory, and none at all when that path
// is too long for a socket address: Caddy could not start, so changes restart it instead.
func TestSetNaiveAdminSocket(t *testing.T) {
	e, _, _ := newTestEngine(t)
	e.SetNaive(&caddyProc{}, "caddy-naive", "@caddy")
	if s := e.naive.socket; !filepath.IsAbs(s) || filepath.Base(s) != "admin.sock" || e.naive.reload == nil {
		t.Fatalf("socket = %q, want an absolute path, not an abstract socket", s)
	}
	long := "/" + strings.Repeat("d", maxSocketPath)
	e.SetNaive(&caddyProc{}, "caddy-naive", long)
	if e.naive.socket != "" || e.naive.reload != nil {
		t.Fatalf("socket = %q for a %d-byte directory, want none", e.naive.socket, len(long))
	}
	cfg, err := e.buildNaive([]model.Line{{ID: 1, Protocol: model.Naive, Port: 9443, Enabled: true,
		Naive: &model.NaiveParams{Domain: "n.example.com", CertFile: "/c", KeyFile: "/k", RelayPort: 20001}}}, nil)
	if err != nil || !strings.Contains(string(cfg), `"disabled": true`) {
		t.Fatalf("config without a socket (%v):\n%s", err, cfg)
	}
}
