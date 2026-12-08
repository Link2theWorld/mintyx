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
	version string
	// trafficDebt holds restart batches until they can be assigned to their quota cycles.
	trafficDebt []trafficBatch
	// naive runs Caddy for Naive lines; nil until SetNaive.
	naive *naiveRunner
	// Attacks, when set, is told whether a REALITY line hands connections to a Naive line, whose
	// visitors it must then not take for probes.
	Attacks *attack.Collector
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
// hands Naive traffic to it.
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
	if xrayChanged {
		if err := e.applyXray(ctx, b.xray); err != nil {
			xrayErr = err
		}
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

// flushTraffic assigns older batches before advancing the cycle for a newer batch.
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
		if err := e.Store.AddTraffic(ctx, quota.ByClientID(batch.inCurrentCycles(clients))); err != nil {
			return err
		}
		e.trafficDebt[0] = trafficBatch{}
		e.trafficDebt = e.trafficDebt[1:]
	}
	return nil
}

func (b trafficBatch) inCurrentCycles(clients []model.Client) map[string]model.Traffic {
	out := make(map[string]model.Traffic, len(b.traffic))
	for _, c := range clients {
		// If another accounting pass already advanced the cycle, do not bill old bytes again.
		if c.QuotaResetDay != 0 && c.CycleStart != nil && b.at.Before(*c.CycleStart) {
			continue
		}
		tag := c.StatsTag()
		if traffic, ok := b.traffic[tag]; ok {
			out[tag] = traffic
		}
	}
	return out
}

func mergeTraffic(dst, src map[string]model.Traffic) map[string]model.Traffic {
	if len(src) == 0 {
		return dst
	}
	if dst == nil {
		dst = make(map[string]model.Traffic, len(src))
	}
	for tag, tr := range src {
		total := dst[tag]
		total.Up += tr.Up
		total.Down += tr.Down
		dst[tag] = total
	}
	return dst
}

// Traffic is the quota runner's source. It reports nothing new while Xray is not running,
// but still hands over a batch an earlier restart could not store.
func (e *Engine) Traffic(ctx context.Context) (map[string]model.Traffic, error) {
	e.mu.Lock()
	defer e.mu.Unlock()
	var out map[string]model.Traffic
	if len(e.trafficDebt) != 0 {
		clients, err := e.Store.ListClients(ctx)
		if err != nil {
			return nil, err
		}
		for _, batch := range e.trafficDebt {
			out = mergeTraffic(out, batch.inCurrentCycles(clients))
		}
		e.trafficDebt = nil
	}
	if !e.started || !e.Proc.Status().Running {
		return out, nil
	}
	traffic, err := e.query(ctx)
	return mergeTraffic(out, traffic), err
}

func (e *Engine) Status(ctx context.Context) panel.EngineStatus {
	_, lookErr := exec.LookPath(e.Bin)
	st := e.Proc.Status()

	e.mu.Lock()
	if e.version == "" && lookErr == nil {
		if v, err := engine.Version(ctx, e.Bin); err == nil {
			e.version = v
		}
	}
	version := e.version
	var naive *panel.NaiveStatus
	if e.naive != nil {
		ns := e.naive.status(ctx)
		naive = &ns
	}
	e.mu.Unlock()

	return panel.EngineStatus{
		Running:     st.Running,
		PID:         st.PID,
		StartedAt:   st.StartedAt,
		LastExit:    st.LastExit,
		Restarts:    st.Restarts,
		Version:     version,
		BinaryFound: lookErr == nil,
		Naive:       naive,

		RecentRestarts: st.RecentRestarts,
	}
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
