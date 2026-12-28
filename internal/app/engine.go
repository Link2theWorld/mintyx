// Package app connects the store, the Xray and Caddy supervisors and the panel.
package app

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"log/slog"
	"os/exec"
	"strings"
	"sync"
	"time"

	"github.com/Link2theWorld/mintyx/internal/attack"
	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/naive"
	"github.com/Link2theWorld/mintyx/internal/panel"
	"github.com/Link2theWorld/mintyx/internal/pathrtt"
	"github.com/Link2theWorld/mintyx/internal/quota"
	"github.com/Link2theWorld/mintyx/internal/store"
)

type Process interface {
	Start() error
	Stop()
	Apply(config []byte) error
	Status() engine.Status
	Logs() []string
}

// Engine keeps Xray's running config equal to what the store describes, and Caddy's too when
// there are Naive lines.
type Engine struct {
	Store *store.Store
	Proc  Process
	Bin   string
	// Options is what Xray is built with; the traffic policy, the rules and the fallback exit
	// are read from the store instead.
	Options engine.Options
	// Env, when non-nil, is the environment Xray validates configs with; it must match the
	// running Xray's, which reads the same geo files. See engine.Env.
	Env    []string
	Logger *slog.Logger

	validate func(ctx context.Context, config []byte) error
	query    func(ctx context.Context) (map[string]model.Traffic, error)
	now      func() time.Time

	mu      sync.Mutex
	applied []byte
	started bool
	// version is that of the Xray started at versionOf: the file may be another by now.
	version   engine.Release
	versionOf time.Time
	// trafficDebt holds restart batches until they can be stored, each with the time it was read.
	trafficDebt []trafficBatch
	// naive runs Caddy for Naive lines; nil until SetNaive.
	naive *naiveRunner
	// Attacks, when set, is told whether a REALITY line hands connections to a Naive line, whose
	// visitors it must then not take for probes.
	Attacks *attack.Collector
	// Distance, when set, does the kernel's part of ShadowsocksParams.MatchRTT.
	Distance Distance
}

// Distance keeps what websites can time about a connection in step with how far away its visitor
// is; it is a pathrtt.Keeper.
type Distance interface {
	Want(on bool)
	Status() pathrtt.Status
}

func NewEngine(st *store.Store, proc Process, bin string, opt engine.Options, logger *slog.Logger) *Engine {
	e := &Engine{Store: st, Proc: proc, Bin: bin, Options: opt, Logger: logger, now: time.Now}
	e.validate = func(ctx context.Context, config []byte) error { return engine.Validate(ctx, bin, e.Env, config) }
	e.query = func(ctx context.Context) (map[string]model.Traffic, error) {
		return engine.QueryTraffic(ctx, bin, opt.APIAddr())
	}
	return e
}

// Sync rebuilds the configs and restarts Xray, or Caddy, only when its config differs from
// what is running (for Caddy, also when its certificate files changed on disk). Each is checked
// before it is applied, and a config one of them refuses would crash-loop it, so that one keeps
// running as it was. The other still takes its change: a visitor switched off must lose the
// Xray lines even while, say, a Naive line's certificate is missing. Xray goes first: Caddy
// hands Naive traffic to it. What the kernel does for Xray's connections is there before Xray
// starts to count on it, and until it has stopped.
func (e *Engine) Sync(ctx context.Context) error {
	e.mu.Lock()
	defer e.mu.Unlock()

	b, err := e.build(ctx)
	if err != nil {
		return err
	}
	if e.Attacks != nil {
		e.Attacks.SkipRealityProbes(b.frontsNaive)
	}
	xrayChanged := !e.started || !bytes.Equal(b.xray, e.applied)
	naiveChanged := e.naive != nil && e.naive.changed(b.naive, b.naiveCerts)
	var xrayErr, naiveErr error
	if xrayChanged {
		if xrayErr = e.check(ctx, b.xray, b.exits); xrayErr != nil {
			xrayChanged = false
		}
	}
	if naiveChanged && b.naive != nil {
		if naiveErr = e.naive.check(ctx, b.naive); naiveErr != nil {
			naiveChanged = false
		}
	}
	if e.Distance != nil && b.matchesRTT {
		e.Distance.Want(true)
	}
	if xrayChanged {
		if err := e.applyXray(ctx, b.xray); err != nil {
			xrayErr = err
		}
	}
	if e.Distance != nil && !b.matchesRTT && xrayErr == nil {
		e.Distance.Want(false)
	}
	if naiveChanged {
		if err := e.naive.apply(ctx, b.naive, b.naiveCerts); err != nil {
			naiveErr = fmt.Errorf("caddy: %w", err)
		}
	}
	return errors.Join(xrayErr, naiveErr, b.naiveErr)
}

// applyXray hands Xray config and starts it the first time. Callers hold e.mu.
func (e *Engine) applyXray(ctx context.Context, config []byte) error {
	if e.started {
		e.saveTraffic(ctx)
	}
	if err := e.Proc.Apply(config); err != nil {
		return err
	}
	e.applied = config
	if !e.started {
		if err := e.Proc.Start(); err != nil {
			return err
		}
		e.started = true
	}
	return nil
}

// Check asks Xray whether it would take the config the store describes now, also when that is
// the config already running, which Sync does not ask about again: a certificate may have gone
// from disk, or Xray been upgraded, since it started. Nothing is applied.
func (e *Engine) Check(ctx context.Context) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	b, err := e.build(ctx)
	if err != nil {
		return err
	}
	if err := e.check(ctx, b.xray, b.exits); err != nil {
		return err
	}
	if b.naive != nil {
		if err := e.naive.check(ctx, b.naive); err != nil {
			return err
		}
	}
	return b.naiveErr
}

// built is what the store describes, as configs.
type built struct {
	xray  []byte
	exits []model.Exit
	// naive is Caddy's config, nil when no line needs Caddy or there is no Caddy to run
	// (naiveErr then says so).
	naive    []byte
	naiveErr error
	// naiveCerts fingerprints the certificate files naive loads.
	naiveCerts string
	// frontsNaive is whether an enabled REALITY line's target is a Naive line.
	frontsNaive bool
	// matchesRTT is whether an enabled line has ShadowsocksParams.MatchRTT on.
	matchesRTT bool
}

// build makes the configs from the store; callers hold e.mu.
func (e *Engine) build(ctx context.Context) (built, error) {
	lines, err := e.Store.ListLines(ctx)
	if err != nil {
		return built{}, err
	}
	clients, err := e.Store.ListClients(ctx)
	if err != nil {
		return built{}, err
	}
	exits, err := e.Store.ListExits(ctx)
	if err != nil {
		return built{}, err
	}
	opt := e.Options
	if opt.Policy, err = e.Store.TrafficPolicy(ctx); err != nil {
		return built{}, err
	}
	if opt.Rules, err = e.Store.ListRules(ctx); err != nil {
		return built{}, err
	}
	if opt.FallbackExitID, err = e.Store.FallbackExit(ctx); err != nil {
		return built{}, err
	}
	conn, err := e.Store.ConnPolicy(ctx)
	if err != nil {
		return built{}, err
	}
	if conn.ConnIdle > 0 {
		opt.ConnIdle = conn.ConnIdle
	}
	if conn.Handshake > 0 {
		opt.Handshake = conn.Handshake
	}
	b := built{exits: exits}
	for _, l := range lines {
		if l.Enabled && l.Protocol == model.VLESSReality && l.Reality != nil && l.Reality.TargetLineID != 0 {
			b.frontsNaive = true
		}
		if l.Enabled && l.Protocol == model.Shadowsocks && l.Shadowsocks != nil && l.Shadowsocks.MatchRTT {
			b.matchesRTT = true
		}
	}
	if b.xray, err = engine.BuildConfig(lines, clients, exits, opt); err != nil {
		return built{}, err
	}
	b.naive, err = e.buildNaive(lines, clients)
	if errors.Is(err, ErrNoCaddy) {
		b.naive, b.naiveErr = nil, err
	} else if err != nil {
		return built{}, err
	}
	if b.naive != nil {
		b.naiveCerts = naive.Certificates(lines)
	}
	return b, nil
}

// check runs `xray run -test` on config. Only Xray's own refusal is marked ErrConfigRejected.
func (e *Engine) check(ctx context.Context, config []byte, exits []model.Exit) error {
	if err := e.validate(ctx, config); err != nil {
		var cte *engine.ConfigTestError
		if !errors.As(err, &cte) {
			// Xray could not be asked at all (missing binary, no temp dir): not a refusal.
			return err
		}
		return fmt.Errorf("%w: %w", panel.ErrConfigRejected, redactExitSecrets(err, exits))
	}
	return nil
}

// Restart restarts Xray, and Caddy when it is running.
func (e *Engine) Restart(ctx context.Context) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	if e.started {
		e.saveTraffic(ctx)
		e.Proc.Stop()
		e.started = false
	}
	if err := e.Proc.Start(); err != nil {
		return err
	}
	e.started = true
	if n := e.naive; n != nil && n.started {
		n.proc.Stop()
		if err := n.proc.Start(); err != nil {
			n.started = false
			return fmt.Errorf("caddy: %w", err)
		}
		n.running = n.currentStamp()
	}
	return nil
}

func (e *Engine) Stop() {
	e.mu.Lock()
	defer e.mu.Unlock()
	if e.naive != nil {
		e.naive.stop()
	}
	if e.started {
		e.saveTraffic(context.Background())
		e.Proc.Stop()
		e.started = false
	} else if err := e.flushTraffic(context.Background()); err != nil && e.Logger != nil {
		e.Logger.Warn("pending traffic was not saved before shutdown", "error", err)
	}
	if e.Distance != nil {
		e.Distance.Want(false)
	}
}

// saveTraffic stores Xray's counters, which are lost when the process exits. Callers hold e.mu.
func (e *Engine) saveTraffic(ctx context.Context) {
	at := e.now()
	traffic, queryErr := e.query(ctx)
	if len(traffic) != 0 {
		e.trafficDebt = append(e.trafficDebt, trafficBatch{at, traffic})
	}
	if err := errors.Join(queryErr, e.flushTraffic(ctx)); err != nil && e.Logger != nil {
		e.Logger.Warn("traffic since the last tick was not saved before the restart", "error", err)
	}
}

type trafficBatch struct {
	at      time.Time
	traffic map[string]model.Traffic
}

// flushTraffic stores the restart batches, oldest first, each as of the time it was read: it
// starts the cycles due by then, bills the bytes to them, and records the visitors as active
// then. Callers hold e.mu.
func (e *Engine) flushTraffic(ctx context.Context) error {
	if len(e.trafficDebt) == 0 {
		return nil
	}
	loc, err := panel.QuotaLocation(ctx, e.Store)
	if err != nil {
		return err
	}
	for len(e.trafficDebt) != 0 {
		batch := e.trafficDebt[0]
		clients, err := e.Store.ListClients(ctx)
		if err != nil {
			return err
		}
		resets, err := quota.StartDueCycles(ctx, e.Store, clients, batch.at, loc)
		for _, c := range resets {
			entry := model.AuditEntry{At: e.now(), Action: "client.cycle-reset", Target: c.Name}
			if auditErr := e.Store.AppendAudit(context.WithoutCancel(ctx), &entry); auditErr != nil && e.Logger != nil {
				e.Logger.Error("append cycle reset audit", "error", auditErr)
			}
		}
		if err != nil {
			return err
		}
		bill, ended := batch.byCycle(clients)
		// Mark first: marking again on a retry does no harm, while a batch kept for a retry must
		// not have been billed yet.
		if err := e.Store.MarkActive(ctx, ended, batch.at); err != nil {
			return err
		}
		if err := e.Store.AddTraffic(ctx, bill, batch.at); err != nil {
			return err
		}
		e.trafficDebt[0] = trafficBatch{}
		e.trafficDebt = e.trafficDebt[1:]
	}
	return nil
}

// byCycle splits the batch by the clients' current cycles. bill is the traffic, by client id,
// of clients still in the cycle the batch was read in. A client whose cycle began after the read
// (another accounting pass started it) is not billed for bytes of a cycle that has ended, but if
// it carried any it is listed in ended: it was active all the same.
func (b trafficBatch) byCycle(clients []model.Client) (bill map[int64]model.Traffic, ended []int64) {
	bill = make(map[int64]model.Traffic, len(b.traffic))
	for _, c := range clients {
		traffic, ok := b.traffic[c.StatsTag()]
		if !ok {
			continue
		}
		if c.QuotaResetDay != 0 && c.CycleStart != nil && b.at.Before(*c.CycleStart) {
			if traffic.Up != 0 || traffic.Down != 0 {
				ended = append(ended, c.ID)
			}
			continue
		}
		bill[c.ID] = traffic
	}
	return bill, ended
}

// Traffic is the quota runner's source. It first stores what earlier restarts drained but could
// not store, each batch as of when it was read. Until that works it returns the error and drains
// nothing: handed to the caller, those bytes would be stored as of the caller's time. It reports
// nothing new while Xray is not running.
func (e *Engine) Traffic(ctx context.Context) (map[string]model.Traffic, error) {
	e.mu.Lock()
	defer e.mu.Unlock()
	if err := e.flushTraffic(ctx); err != nil {
		return nil, fmt.Errorf("store traffic drained before a restart: %w", err)
	}
	if !e.started || !e.Proc.Status().Running {
		return nil, nil
	}
	return e.query(ctx)
}

func (e *Engine) Status(ctx context.Context) panel.EngineStatus {
	_, lookErr := exec.LookPath(e.Bin)
	st := e.Proc.Status()

	e.mu.Lock()
	if lookErr == nil && (e.version.Number == "" || !st.StartedAt.Equal(e.versionOf)) {
		if v, err := engine.Version(ctx, e.Bin); err == nil {
			e.version, e.versionOf = v, st.StartedAt
		}
	}
	version := e.version
	var naive *panel.NaiveStatus
	if e.naive != nil {
		ns := e.naive.status(ctx)
		naive = &ns
	}
	distance := e.Distance
	e.mu.Unlock()

	return panel.EngineStatus{
		Running:     st.Running,
		PID:         st.PID,
		StartedAt:   st.StartedAt,
		LastExit:    st.LastExit,
		Restarts:    st.Restarts,
		Version:     version.Number,
		BinaryFound: lookErr == nil,
		Naive:       naive,
		RTT:         rttStatus(version, naive, distance),

		RecentRestarts: st.RecentRestarts,
	}
}

func rttStatus(xray engine.Release, caddy *panel.NaiveStatus, d Distance) panel.RTTStatus {
	s := panel.RTTStatus{Xray: xray.Own(), Caddy: caddy != nil && naive.TellsRTT(caddy.Version)}
	if d == nil {
		return s
	}
	on := d.Status()
	s.Wanted, s.On, s.Conns = on.Wanted, on.On, on.Conns
	if on.Err != nil {
		s.Detail = on.Err.Error()
		switch {
		case errors.Is(on.Err, pathrtt.ErrUnsupported):
			s.Problem = panel.RTTUnsupported
		case errors.Is(on.Err, pathrtt.ErrConflict):
			s.Problem = panel.RTTConflict
		case errors.Is(on.Err, pathrtt.ErrInterface):
			s.Problem = panel.RTTInterface
		default:
			s.Problem = panel.RTTRefused
		}
	}
	return s
}

// Logs returns Xray's recent output, then Caddy's, each of Caddy's lines marked as such.
func (e *Engine) Logs() []string {
	out := e.Proc.Logs()
	e.mu.Lock()
	n := e.naive
	e.mu.Unlock()
	if n == nil {
		return out
	}
	for _, line := range n.proc.Logs() {
		out = append(out, "[caddy] "+line)
	}
	return out
}

// Keys adapts the engine package's generators to panel.KeyGen.
type Keys struct{}

func (Keys) NewUUID() string                            { return engine.NewUUID() }
func (Keys) NewRealityKeyPair() (string, string, error) { return engine.NewRealityKeyPair() }
func (Keys) RealityPublicKey(private string) (string, error) {
	return engine.RealityPublicKey(private)
}
func (Keys) NewShortID() string  { return engine.NewShortID() }
func (Keys) NewPassword() string { return engine.NewPassword() }

// redactExitSecrets hides exit credentials that Xray may echo in its error text, such as a
// Shadowsocks key it could not decode, before the error reaches the API response and the log.
func redactExitSecrets(err error, exits []model.Exit) error {
	var cte *engine.ConfigTestError
	if !errors.As(err, &cte) {
		return err
	}
	out := cte.Output
	for _, x := range exits {
		for _, secret := range []string{x.Params.Secret, x.Params.ObfsPassword, x.Params.Encryption} {
			if len(secret) >= 4 && secret != "none" {
				out = strings.ReplaceAll(out, secret, "[redacted]")
			}
		}
	}
	return &engine.ConfigTestError{ExitErr: cte.ExitErr, Output: out}
}
