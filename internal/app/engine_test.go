package app

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/panel"
	"github.com/Link2theWorld/mintyx/internal/quota"
	"github.com/Link2theWorld/mintyx/internal/store"
)

type fakeProc struct {
	applies int
	starts  int
	stops   int
	// usedDownAtApply records client 1's stored usage at the moment each config was applied.
	usedDownAtApply []int64
	st              *store.Store
	// last is the config most recently applied.
	last []byte
}

func (f *fakeProc) Start() error { f.starts++; return nil }
func (f *fakeProc) Stop()        { f.stops++ }
func (f *fakeProc) Apply(config []byte) error {
	f.applies++
	f.last = config
	if c, err := f.st.GetClient(context.Background(), 1); err == nil {
		f.usedDownAtApply = append(f.usedDownAtApply, c.UsedDown)
	}
	return nil
}
func (f *fakeProc) Status() engine.Status { return engine.Status{Running: f.starts > f.stops} }
func (f *fakeProc) Logs() []string        { return nil }

func newTestEngine(t *testing.T) (*Engine, *fakeProc, *store.Store) {
	t.Helper()
	st, err := store.Open(filepath.Join(t.TempDir(), "mintyx.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { st.Close() })

	priv, pub, err := engine.NewRealityKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	line := &model.Line{
		Name: "tokyo", Protocol: model.VLESSReality, Port: 8443, Enabled: true,
		Reality: &model.RealityParams{
			PrivateKey: priv, PublicKey: pub, ShortIDs: []string{"0123456789abcdef"},
			ServerNames: []string{"www.example.com"}, Target: "www.example.com:443",
		},
	}
	if err := st.CreateLine(context.Background(), line); err != nil {
		t.Fatal(err)
	}
	addClient(t, st, "phone")

	proc := &fakeProc{st: st}
	e := &Engine{
		Store:    st,
		Proc:     proc,
		Options:  engine.Options{APIPort: 10085},
		validate: func(context.Context, []byte) error { return nil },
		query:    func(context.Context) (map[string]model.Traffic, error) { return nil, nil },
		now:      time.Now,
	}
	return e, proc, st
}

func addClient(t *testing.T, st *store.Store, name string) {
	t.Helper()
	c := &model.Client{Name: name, Secret: engine.NewUUID(), SubToken: engine.NewUUID()}
	if err := st.CreateClient(context.Background(), c); err != nil {
		t.Fatal(err)
	}
}

func TestSyncDoesNotRestartWhenConfigIsUnchanged(t *testing.T) {
	e, proc, st := newTestEngine(t)
	ctx := context.Background()

	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	// A rename leaves the Xray config byte-identical; restarting would drop every live connection.
	c, _ := st.GetClient(ctx, 1)
	c.Name = "my phone"
	if err := st.UpdateClient(ctx, &c); err != nil {
		t.Fatal(err)
	}
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if proc.applies != 1 || proc.starts != 1 {
		t.Fatalf("applies=%d starts=%d, want 1 and 1", proc.applies, proc.starts)
	}

	addClient(t, st, "laptop")
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if proc.applies != 2 || proc.starts != 1 {
		t.Fatalf("after a real change applies=%d starts=%d, want 2 and 1", proc.applies, proc.starts)
	}
}

// The stored traffic policy reaches Xray, and changing it is a config change like any other.
func TestSyncAppliesTheStoredTrafficPolicy(t *testing.T) {
	e, proc, st := newTestEngine(t)
	ctx := context.Background()
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	// Nothing saved yet: the default policy, which blocks mainland China.
	for _, want := range []string{`"geosite:cn"`, `"bittorrent"`, `"::/0"`, `"ForceIPv4"`, `"UseIPv4"`} {
		if !strings.Contains(string(proc.last), want) {
			t.Errorf("default config lacks %s", want)
		}
	}
	if err := st.SetTrafficPolicy(ctx, model.TrafficPolicy{BlockBitTorrent: true}); err != nil {
		t.Fatal(err)
	}
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if proc.applies != 2 {
		t.Fatalf("applies = %d, want 2", proc.applies)
	}
	for _, gone := range []string{`"geosite:cn"`, `"::/0"`, `"ForceIPv4"`, `"dns"`} {
		if strings.Contains(string(proc.last), gone) {
			t.Errorf("config still has %s after the policy turned it off", gone)
		}
	}
	if !strings.Contains(string(proc.last), `"bittorrent"`) {
		t.Error("config lost the BitTorrent block")
	}
}

// Stored rules, a visitor's own exit and the fallback exit reach Xray.
func TestSyncAppliesStoredRulesAndExits(t *testing.T) {
	e, proc, st := newTestEngine(t)
	ctx := context.Background()
	exit := &model.Exit{Name: "ss", Params: model.ExitParams{Protocol: model.ExitShadowsocks, Host: "203.0.113.9", Port: 8388,
		Method: "2022-blake3-aes-128-gcm", Secret: "c2VjcmV0LWtleS0xMjM0NQ=="}}
	if err := st.CreateExit(ctx, exit); err != nil {
		t.Fatal(err)
	}
	rule := &model.Rule{Enabled: true, Network: "udp", Action: model.RuleBlock}
	if err := st.CreateRule(ctx, rule); err != nil {
		t.Fatal(err)
	}
	if err := st.SetFallbackExit(ctx, exit.ID); err != nil {
		t.Fatal(err)
	}
	c, _ := st.GetClient(ctx, 1)
	c.ExitID = exit.ID
	if err := st.UpdateClient(ctx, &c); err != nil {
		t.Fatal(err)
	}
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	var compact bytes.Buffer
	if err := json.Compact(&compact, proc.last); err != nil {
		t.Fatal(err)
	}
	tag := engine.ExitTag([]int64{exit.ID})
	for _, want := range []string{
		`{"network":"udp","outboundTag":"block"}`,
		`{"outboundTag":"` + tag + `","user":["c1"]}`,
		`{"network":"tcp,udp","outboundTag":"` + tag + `"}`,
	} {
		if !strings.Contains(compact.String(), want) {
			t.Errorf("config lacks %s", want)
		}
	}
}

func TestSyncSavesTrafficBeforeRestartingXray(t *testing.T) {
	e, proc, st := newTestEngine(t)
	ctx := context.Background()
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}

	// Xray's counters die with the process, so they must be stored before the restart.
	e.query = func(context.Context) (map[string]model.Traffic, error) {
		return map[string]model.Traffic{"c1": {Up: 5, Down: 700}}, nil
	}
	addClient(t, st, "laptop")
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}

	if len(proc.usedDownAtApply) != 2 || proc.usedDownAtApply[1] != 700 {
		t.Fatalf("usage seen at each apply = %v, want the second apply to already see 700", proc.usedDownAtApply)
	}
}

func TestRestartSavesTrafficAndStartsAgain(t *testing.T) {
	e, proc, st := newTestEngine(t)
	ctx := context.Background()
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	// The first look at the clock, as the counters are read, gives drained; every later look is a
	// minute on, so recording the time they get stored instead shows.
	drained := time.Date(2026, 12, 8, 3, 4, 5, 0, time.UTC)
	clock := drained
	e.now = func() time.Time {
		now := clock
		clock = clock.Add(time.Minute)
		return now
	}
	e.query = func(context.Context) (map[string]model.Traffic, error) {
		return map[string]model.Traffic{"c1": {Up: 9}}, nil
	}
	if err := e.Restart(ctx); err != nil {
		t.Fatal(err)
	}
	c, _ := st.GetClient(ctx, 1)
	if c.UsedUp != 9 || proc.stops != 1 || proc.starts != 2 {
		t.Fatalf("usedUp=%d stops=%d starts=%d, want 9, 1, 2", c.UsedUp, proc.stops, proc.starts)
	}
	// The visitor was active when the counters were read, not whenever they got stored.
	if c.LastActiveAt == nil || !c.LastActiveAt.Equal(drained) {
		t.Fatalf("last active = %v, want %v", c.LastActiveAt, drained)
	}
}

func TestRestartTrafficStartsDueCycleBeforeSavingCounters(t *testing.T) {
	for _, test := range []struct {
		name    string
		restart bool
		badZone bool
		stop    bool
	}{
		{name: "scheduled tick only"},
		{name: "restart before tick", restart: true},
		{name: "restart with unreadable zone", restart: true, badZone: true},
		{name: "shutdown before tick", stop: true},
	} {
		t.Run(test.name, func(t *testing.T) {
			e, _, st := newTestEngine(t)
			ctx := t.Context()
			loc := time.FixedZone("UTC+9", 9*60*60)
			start := time.Date(2026, 5, 15, 0, 0, 0, 0, loc).UTC()
			next := start.In(loc).AddDate(0, 1, 0).Add(time.Minute)
			e.now = func() time.Time { return next }
			c, err := st.GetClient(ctx, 1)
			if err != nil {
				t.Fatal(err)
			}
			c.QuotaResetDay, c.CycleStart = 15, &start
			if err := st.UpdateClient(ctx, &c); err != nil {
				t.Fatal(err)
			}
			if err := st.AddTraffic(ctx, map[int64]model.Traffic{c.ID: {Down: 20}}, start.Add(time.Hour)); err != nil {
				t.Fatal(err)
			}
			if err := e.Sync(ctx); err != nil {
				t.Fatal(err)
			}
			batch := map[string]model.Traffic{c.StatsTag(): {Down: 5}}
			e.query = func(context.Context) (map[string]model.Traffic, error) {
				out := batch
				batch = nil
				return out, nil
			}
			if test.badZone {
				if err := st.SetSetting(ctx, "timeZone", "Mars/Olympus"); err != nil {
					t.Fatal(err)
				}
			}
			if test.restart {
				if err := e.Restart(ctx); err != nil {
					t.Fatal(err)
				}
				got, err := st.GetClient(ctx, c.ID)
				want := int64(5)
				if test.badZone {
					want = 20
				}
				if err != nil || got.UsedDown != want {
					t.Fatalf("usage after restart = %d, err=%v; want %d", got.UsedDown, err, want)
				}
			}
			if test.stop {
				e.Stop()
			}
			if test.badZone {
				if err := st.SetSetting(ctx, "timeZone", "Asia/Seoul"); err != nil {
					t.Fatal(err)
				}
			}
			if _, err := quota.Tick(ctx, st, e.Traffic, next, loc); err != nil {
				t.Fatal(err)
			}
			got, err := st.GetClient(ctx, c.ID)
			if err != nil || got.UsedDown != 5 || !got.CycleStart.Equal(next.Add(-time.Minute)) {
				t.Fatalf("new cycle usage = %d, started %v, err=%v; want 5 from %v", got.UsedDown, got.CycleStart, err, next.Add(-time.Minute))
			}
		})
	}
}

// Xray drains its counters when they are read. A write failure just before a restart must not
// erase the batch; the next quota read carries it, exactly once, together with newer traffic.
func TestRestartKeepsTrafficWhoseStoreWriteFailed(t *testing.T) {
	e, _, st := newTestEngine(t)
	ctx := context.Background()
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	batches := []map[string]model.Traffic{
		{"c1": {Up: 5, Down: 700}},
		{"c1": {Down: 10}},
		{},
	}
	e.query = func(context.Context) (map[string]model.Traffic, error) {
		batch := batches[0]
		batches = batches[1:]
		return batch, nil
	}
	cancelled, cancel := context.WithCancel(ctx)
	cancel()
	if err := e.Restart(cancelled); err != nil {
		t.Fatal(err)
	}
	if c, _ := st.GetClient(ctx, 1); c.UsedDown != 0 {
		t.Fatalf("the cancelled write stored %d bytes", c.UsedDown)
	}

	batch, err := e.Traffic(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if got := batch["c1"]; got.Up != 5 || got.Down != 710 {
		t.Fatalf("next quota read = %+v, want the failed batch plus 10 newer bytes", got)
	}
	if err := st.AddTraffic(ctx, quota.ByClientID(batch), time.Now()); err != nil {
		t.Fatal(err)
	}
	again, err := e.Traffic(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if _, dup := again["c1"]; dup {
		t.Fatalf("the drained batch was offered again: %+v", again["c1"])
	}
	if c, _ := st.GetClient(ctx, 1); c.UsedUp != 5 || c.UsedDown != 710 {
		t.Fatalf("stored usage = up %d down %d, want 5 and 710 exactly once", c.UsedUp, c.UsedDown)
	}
}

// Xray's own refusal is marked so the panel can roll back the change that caused it, and the
// exit secrets Xray may echo are gone from the text.
func TestSyncMarksAndScrubsXrayRefusals(t *testing.T) {
	e, _, st := newTestEngine(t)
	ctx := context.Background()
	exit := &model.Exit{Name: "ss", Params: model.ExitParams{Protocol: model.ExitShadowsocks, Host: "203.0.113.9", Port: 8388,
		Method: "2022-blake3-aes-128-gcm", Secret: "c2VjcmV0LWtleS0xMjM0NQ=="}}
	if err := st.CreateExit(ctx, exit); err != nil {
		t.Fatal(err)
	}
	e.validate = func(context.Context, []byte) error {
		return &engine.ConfigTestError{ExitErr: "exit status 23", Output: "invalid key: c2VjcmV0LWtleS0xMjM0NQ=="}
	}
	err := e.Sync(ctx)
	if !errors.Is(err, panel.ErrConfigRejected) {
		t.Fatalf("Sync = %v, want ErrConfigRejected", err)
	}
	if strings.Contains(err.Error(), "c2VjcmV0LWtleS0xMjM0NQ==") {
		t.Fatalf("Sync error leaks the exit key: %v", err)
	}
}

// Xray that cannot be asked at all is not a refusal: nothing should be rolled back for it.
func TestSyncDoesNotMarkAMissingXrayAsARefusal(t *testing.T) {
	e, _, _ := newTestEngine(t)
	e.validate = func(context.Context, []byte) error {
		return errors.New("exec: \"xray\": executable file not found in $PATH")
	}
	if err := e.Sync(context.Background()); err == nil || errors.Is(err, panel.ErrConfigRejected) {
		t.Fatalf("Sync = %v, want a plain error, not ErrConfigRejected", err)
	}
}

// Sync does not ask Xray again about the config it is running; Check does, so the panel can
// tell when that config stopped being one Xray takes (a certificate gone from disk, say).
func TestCheckAsksXrayEvenAboutTheRunningConfig(t *testing.T) {
	e, proc, _ := newTestEngine(t)
	ctx := context.Background()
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	asked := 0
	e.validate = func(context.Context, []byte) error {
		asked++
		return &engine.ConfigTestError{ExitErr: "exit status 23", Output: "open cert.pem: no such file"}
	}
	if err := e.Sync(ctx); err != nil || asked != 0 {
		t.Fatalf("Sync of the running config = %v after asking Xray %d times, want nil without asking", err, asked)
	}
	if err := e.Check(ctx); !errors.Is(err, panel.ErrConfigRejected) || asked != 1 {
		t.Fatalf("Check = %v after asking Xray %d times, want ErrConfigRejected after 1", err, asked)
	}
	if proc.applies != 1 {
		t.Fatalf("Check applied a config: %d applies, want 1", proc.applies)
	}
}
