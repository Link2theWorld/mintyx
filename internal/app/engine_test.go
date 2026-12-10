package app

import (
	"bytes"
	"context"
	"database/sql"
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
	return newTestEngineAt(t, filepath.Join(t.TempDir(), "mintyx.db"))
}

// newTestEngineAt is newTestEngine with its database at path, for tests that reach into it.
func newTestEngineAt(t *testing.T, path string) (*Engine, *fakeProc, *store.Store) {
	t.Helper()
	st, err := store.Open(path)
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
	// Nothing saved yet: the default policy, which leaves mainland China open.
	for _, want := range []string{`"bittorrent"`, `"::/0"`, `"ForceIPv4"`, `"UseIPv4"`} {
		if !strings.Contains(string(proc.last), want) {
			t.Errorf("default config lacks %s", want)
		}
	}
	if strings.Contains(string(proc.last), `"geosite:cn"`) {
		t.Error("default config blocks mainland China")
	}
	if err := st.SetTrafficPolicy(ctx, model.TrafficPolicy{BlockChina: true, BlockBitTorrent: true}); err != nil {
		t.Fatal(err)
	}
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	if proc.applies != 2 {
		t.Fatalf("applies = %d, want 2", proc.applies)
	}
	for _, gone := range []string{`"::/0"`, `"ForceIPv4"`, `"dns"`} {
		if strings.Contains(string(proc.last), gone) {
			t.Errorf("config still has %s after the policy turned it off", gone)
		}
	}
	for _, want := range []string{`"geosite:cn"`, `"bittorrent"`} {
		if !strings.Contains(string(proc.last), want) {
			t.Errorf("config lacks %s the saved policy asks for", want)
		}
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

// readOnce makes Xray hand e traffic at the next read, and nothing after.
func readOnce(e *Engine, traffic map[string]model.Traffic) {
	e.query = func(context.Context) (map[string]model.Traffic, error) {
		out := traffic
		traffic = nil
		return out, nil
	}
}

// failRestartWrite restarts e while the store cannot take the counters the restart drains: an
// unreadable time zone fails the write the way a full disk would, and is then put right.
func failRestartWrite(t *testing.T, e *Engine, st *store.Store) {
	t.Helper()
	ctx := t.Context()
	before, err := st.GetClient(ctx, 1)
	if err != nil {
		t.Fatal(err)
	}
	if err := st.SetSetting(ctx, "timeZone", "Mars/Olympus"); err != nil {
		t.Fatal(err)
	}
	if err := e.Restart(ctx); err != nil {
		t.Fatal(err)
	}
	after, err := st.GetClient(ctx, 1)
	if err != nil || after.UsedUp != before.UsedUp || after.UsedDown != before.UsedDown {
		t.Fatalf("usage after the failed write = %d/%d, %v; want %d/%d unchanged",
			after.UsedUp, after.UsedDown, err, before.UsedUp, before.UsedDown)
	}
	if err := st.SetSetting(ctx, "timeZone", "UTC"); err != nil {
		t.Fatal(err)
	}
}

// A batch a restart could not store is stored by the next quota read, however much later, and its
// visitors count as active as of when the restart read it, not as of that quota read.
func TestRestartBatchStoredLateKeepsItsReadTime(t *testing.T) {
	e, _, st := newTestEngine(t)
	ctx := t.Context()
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	drained := time.Date(2026, 12, 8, 10, 0, 10, 0, time.UTC)
	e.now = func() time.Time { return drained }
	readOnce(e, map[string]model.Traffic{"c1": {Down: 5000}})
	failRestartWrite(t, e, st)

	if _, err := quota.Tick(ctx, st, e.Traffic, drained.Add(3*time.Hour), time.UTC); err != nil {
		t.Fatal(err)
	}
	c, err := st.GetClient(ctx, 1)
	if err != nil || c.UsedDown != 5000 || c.LastActiveAt == nil || !c.LastActiveAt.Equal(drained) {
		t.Fatalf("after the tick: down %d, last active %v, err %v; want 5000 and %v", c.UsedDown, c.LastActiveAt, err, drained)
	}
}

// A batch read before a visitor's monthly cycle ended but stored after the next one began is not
// billed to the new cycle; the visitor still carried it, so it still counts as activity.
func TestRestartBatchFromAnEndedCycleStillCountsAsActivity(t *testing.T) {
	e, _, st := newTestEngine(t)
	ctx := t.Context()
	end := time.Date(2026, 12, 15, 0, 0, 0, 0, time.UTC)
	start := end.AddDate(0, -1, 0)
	c, err := st.GetClient(ctx, 1)
	if err != nil {
		t.Fatal(err)
	}
	c.QuotaResetDay, c.CycleStart = 15, &start
	if err := st.UpdateClient(ctx, &c); err != nil {
		t.Fatal(err)
	}
	earlier := start.Add(time.Hour)
	if err := st.AddTraffic(ctx, map[int64]model.Traffic{c.ID: {Down: 20}}, earlier); err != nil {
		t.Fatal(err)
	}
	// A second visitor in the same cycle that Xray lists, idle, with zeros.
	addClient(t, st, "laptop")
	idle, err := st.GetClient(ctx, 2)
	if err != nil {
		t.Fatal(err)
	}
	idle.QuotaResetDay, idle.CycleStart = 15, &start
	if err := st.UpdateClient(ctx, &idle); err != nil {
		t.Fatal(err)
	}
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	drained := end.Add(-20 * time.Second)
	e.now = func() time.Time { return drained }
	readOnce(e, map[string]model.Traffic{c.StatsTag(): {Down: 5}, idle.StatsTag(): {}})
	failRestartWrite(t, e, st)
	// The batch is stored an hour later: its activity still dates from the read.
	e.now = func() time.Time { return end.Add(time.Hour) }

	if _, err := quota.Tick(ctx, st, e.Traffic, end.Add(time.Hour), time.UTC); err != nil {
		t.Fatal(err)
	}
	got, err := st.GetClient(ctx, c.ID)
	if err != nil || got.UsedDown != 0 || !got.CycleStart.Equal(end) {
		t.Fatalf("new cycle: down %d from %v, err %v; want 0 from %v", got.UsedDown, got.CycleStart, err, end)
	}
	if got.LastActiveAt == nil || !got.LastActiveAt.Equal(drained) {
		t.Fatalf("last active = %v, want %v", got.LastActiveAt, drained)
	}
	if got, err := st.GetClient(ctx, idle.ID); err != nil || got.UsedDown != 0 || got.LastActiveAt != nil {
		t.Fatalf("idle visitor: down %d, last active %v, err %v; want 0 and never", got.UsedDown, got.LastActiveAt, err)
	}
}

// A restart batch that pushes a visitor over its quota blocks it in the tick that stores it, even
// when that tick reads nothing new from Xray.
func TestRestartBatchOverQuotaBlocksInTheSameTick(t *testing.T) {
	e, _, st := newTestEngine(t)
	ctx := t.Context()
	c, err := st.GetClient(ctx, 1)
	if err != nil {
		t.Fatal(err)
	}
	c.QuotaBytes = 100
	if err := st.UpdateClient(ctx, &c); err != nil {
		t.Fatal(err)
	}
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	drained := time.Date(2026, 12, 8, 10, 0, 0, 0, time.UTC)
	e.now = func() time.Time { return drained }
	readOnce(e, map[string]model.Traffic{"c1": {Down: 150}})
	failRestartWrite(t, e, st)

	res, err := quota.Tick(ctx, st, e.Traffic, drained.Add(30*time.Second), time.UTC)
	if err != nil {
		t.Fatal(err)
	}
	got, err := st.GetClient(ctx, 1)
	if err != nil || got.UsedDown != 150 || got.Disabled != model.DisabledQuota || !res.Changed {
		t.Fatalf("after the tick: down %d, disabled %q, changed %v, err %v; want 150, %q, true",
			got.UsedDown, got.Disabled, res.Changed, err, model.DisabledQuota)
	}
}

// Storing a restart batch marks visitors whose cycle ended before billing the rest. When marking
// fails the whole batch waits, unbilled, so the retry bills it exactly once.
func TestRestartBatchIsBilledOnceWhenMarkingFails(t *testing.T) {
	path := filepath.Join(t.TempDir(), "mintyx.db")
	e, _, st := newTestEngineAt(t, path)
	ctx := t.Context()
	addClient(t, st, "laptop")
	end := time.Date(2026, 12, 15, 0, 0, 0, 0, time.UTC)
	start := end.AddDate(0, -1, 0)
	laptop, err := st.GetClient(ctx, 2)
	if err != nil {
		t.Fatal(err)
	}
	laptop.QuotaResetDay, laptop.CycleStart = 15, &start
	if err := st.UpdateClient(ctx, &laptop); err != nil {
		t.Fatal(err)
	}
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	drained := end.Add(-20 * time.Second)
	e.now = func() time.Time { return drained }
	readOnce(e, map[string]model.Traffic{"c1": {Down: 100}, laptop.StatsTag(): {Down: 5}})
	failRestartWrite(t, e, st)
	// The laptop's next cycle starts before the batch is stored.
	clients, err := st.ListClients(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := quota.StartDueCycles(ctx, st, clients, end.Add(10*time.Second), time.UTC); err != nil {
		t.Fatal(err)
	}
	raw, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer raw.Close()
	// Recording activity without new usage (marking) fails for now.
	if _, err := raw.Exec(`CREATE TRIGGER fail_mark BEFORE UPDATE OF last_active_at ON clients
		WHEN NEW.used_up = OLD.used_up AND NEW.used_down = OLD.used_down
		BEGIN SELECT RAISE(FAIL, 'injected mark failure'); END`); err != nil {
		t.Fatal(err)
	}
	if _, err := e.Traffic(ctx); err == nil {
		t.Fatal("Traffic succeeded while marking fails")
	}
	if _, err := raw.Exec(`DROP TRIGGER fail_mark`); err != nil {
		t.Fatal(err)
	}
	if _, err := e.Traffic(ctx); err != nil {
		t.Fatal(err)
	}
	phone, err := st.GetClient(ctx, 1)
	if err != nil || phone.UsedDown != 100 {
		t.Fatalf("phone billed %d bytes, err %v; want 100, once", phone.UsedDown, err)
	}
	lap, err := st.GetClient(ctx, 2)
	if err != nil || lap.UsedDown != 0 || lap.LastActiveAt == nil || !lap.LastActiveAt.Equal(drained) {
		t.Fatalf("laptop: down %d, last active %v, err %v; want 0 and %v", lap.UsedDown, lap.LastActiveAt, err, drained)
	}
}

// Xray drains its counters when they are read. A write failure just before a restart must not
// erase the batch: the next quota read stores it, exactly once and as of when it was read, then
// hands over only newer traffic. While it still cannot be stored, Xray is not drained either, so
// no bytes reach the caller to be stored as of a later time.
func TestRestartKeepsTrafficWhoseStoreWriteFailed(t *testing.T) {
	e, _, st := newTestEngine(t)
	ctx := context.Background()
	if err := e.Sync(ctx); err != nil {
		t.Fatal(err)
	}
	drained := time.Date(2026, 12, 8, 9, 0, 0, 0, time.UTC)
	e.now = func() time.Time { return drained }
	batches := []map[string]model.Traffic{
		{"c1": {Up: 5, Down: 700}},
		{"c1": {Down: 10}},
		{},
	}
	reads := 0
	e.query = func(context.Context) (map[string]model.Traffic, error) {
		reads++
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

	if batch, err := e.Traffic(cancelled); err == nil || len(batch) != 0 || reads != 1 {
		t.Fatalf("quota read while the batch cannot be stored = %v, %v after %d Xray reads; want an error and no read", batch, err, reads)
	}
	batch, err := e.Traffic(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if got := batch["c1"]; got.Up != 0 || got.Down != 10 {
		t.Fatalf("next quota read = %+v, want only the 10 newer bytes", got)
	}
	c, _ := st.GetClient(ctx, 1)
	if c.UsedUp != 5 || c.UsedDown != 700 || c.LastActiveAt == nil || !c.LastActiveAt.Equal(drained) {
		t.Fatalf("stored before the newer bytes = up %d down %d, active %v; want 5, 700, %v", c.UsedUp, c.UsedDown, c.LastActiveAt, drained)
	}
	if err := st.AddTraffic(ctx, quota.ByClientID(batch), drained.Add(time.Hour)); err != nil {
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
