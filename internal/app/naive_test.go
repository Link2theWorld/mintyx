package app

import (
	"context"
	"errors"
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

// Caddy refusing the config is a refusal like Xray's, and nothing is applied to either.
func TestSyncMarksCaddyRefusals(t *testing.T) {
	e, xray, _ := newTestEngine(t)
	caddy := withNaive(t, e)
	ctx := context.Background()
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	addNaiveLine(t, e, true)
	e.naive.validate = func(context.Context, []byte) error {
		return &naive.ConfigTestError{ExitErr: "exit status 1", Output: "loading certificates: open /c: no such file"}
	}
	if err := e.Sync(ctx); !errors.Is(err, panel.ErrConfigRejected) {
		t.Fatalf("Sync = %v, want ErrConfigRejected", err)
	}
	if xray.applies != 1 || len(caddy.configs) != 0 {
		t.Fatalf("a refused change was applied: xray %d applies, caddy %+v", xray.applies, caddy)
	}
	if err := e.Check(ctx); !errors.Is(err, panel.ErrConfigRejected) {
		t.Fatalf("Check = %v, want ErrConfigRejected", err)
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
