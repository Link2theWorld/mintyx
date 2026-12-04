package app

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"os/exec"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/naive"
	"github.com/Link2theWorld/mintyx/internal/panel"
)

// ErrNoCaddy is returned by Sync when an enabled Naive line needs Caddy and the panel has none.
var ErrNoCaddy = errors.New("naive lines need Caddy with the forwardproxy plugin, which is not installed on this server")

// naiveRunner keeps Caddy running with the config the Naive lines describe, and stopped when
// there are none. Callers hold Engine.mu.
type naiveRunner struct {
	proc     Process
	bin      string
	stateDir string
	validate func(ctx context.Context, config []byte) error

	applied []byte
	// certs fingerprints the certificate files Caddy loaded with applied.
	certs   string
	started bool
	version string
}

// SetNaive gives the engine a Caddy to run for Naive lines. stateDir is Caddy's own directory
// inside the panel's data directory. Without it, Naive lines are kept but not served.
func (e *Engine) SetNaive(proc Process, bin, stateDir string) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.naive = &naiveRunner{proc: proc, bin: bin, stateDir: stateDir,
		validate: func(ctx context.Context, config []byte) error {
			return naive.Validate(ctx, bin, stateDir, config)
		}}
}

// buildNaive returns Caddy's config, or nil when no enabled line needs Caddy.
func (e *Engine) buildNaive(lines []model.Line, clients []model.Client) ([]byte, error) {
	if !naive.Needed(lines) {
		return nil, nil
	}
	if e.naive == nil {
		return nil, ErrNoCaddy
	}
	return naive.BuildConfig(lines, clients, naive.Options{StorageDir: e.naive.stateDir})
}

// changed says whether Caddy has to be started, stopped, given config, or restarted to load
// certificates that changed on disk.
func (n *naiveRunner) changed(config []byte, certs string) bool {
	if config == nil {
		return n.started
	}
	return !n.started || !bytes.Equal(config, n.applied) || certs != n.certs
}

// check asks Caddy about config. Only Caddy's own refusal is marked ErrConfigRejected.
func (n *naiveRunner) check(ctx context.Context, config []byte) error {
	err := n.validate(ctx, config)
	var cte *naive.ConfigTestError
	if err != nil && errors.As(err, &cte) {
		return fmt.Errorf("%w: %w", panel.ErrConfigRejected, err)
	}
	return err
}

// apply runs Caddy on config, or stops it when config is nil. certs is what changed sees.
func (n *naiveRunner) apply(config []byte, certs string) error {
	if config == nil {
		n.proc.Stop()
		n.started, n.applied, n.certs = false, nil, ""
		return nil
	}
	if err := n.proc.Apply(config); err != nil {
		return err
	}
	n.applied, n.certs = config, certs
	if !n.started {
		if err := n.proc.Start(); err != nil {
			return err
		}
		n.started = true
	}
	return nil
}

func (n *naiveRunner) stop() {
	if n.started {
		n.proc.Stop()
		n.started = false
	}
}

func (n *naiveRunner) status(ctx context.Context) panel.NaiveStatus {
	_, lookErr := exec.LookPath(n.bin)
	if n.version == "" && lookErr == nil {
		if v, err := naive.Version(ctx, n.bin); err == nil {
			n.version = v
		}
	}
	st := n.proc.Status()
	return panel.NaiveStatus{
		BinaryFound: lookErr == nil,
		Running:     st.Running,
		PID:         st.PID,
		StartedAt:   st.StartedAt,
		LastExit:    st.LastExit,
		Restarts:    st.Restarts,
		Version:     n.version,
	}
}
