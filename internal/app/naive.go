package app

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"time"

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
	// socket is Caddy's admin socket; empty leaves the admin API off.
	socket   string
	validate func(ctx context.Context, config []byte) error
	// reload hands the running Caddy a config over socket; nil means every change restarts it.
	reload func(ctx context.Context, config []byte) error
	// stamp tells Caddy binaries apart, so a new one is started rather than reloaded into.
	stamp  func() string
	logger *slog.Logger

	applied []byte
	// certs fingerprints the certificate files Caddy loaded with applied.
	certs   string
	started bool
	// running is stamp() when Caddy was last started.
	running string
	// version is that of the Caddy started at versionOf.
	version   string
	versionOf time.Time
}

// configStorer is a Process that can take a config without a restart; see Supervisor.Store.
type configStorer interface {
	Store(config []byte) error
}

// SetNaive gives the engine a Caddy to run for Naive lines. stateDir is Caddy's own directory
// inside the panel's data directory, its admin socket included. Without it, Naive lines are kept
// but not served.
func (e *Engine) SetNaive(proc Process, bin, stateDir string) {
	e.mu.Lock()
	defer e.mu.Unlock()
	n := &naiveRunner{proc: proc, bin: bin, stateDir: stateDir, socket: adminSocket(stateDir), logger: e.Logger,
		validate: func(ctx context.Context, config []byte) error {
			return naive.Validate(ctx, bin, stateDir, config)
		},
		stamp: func() string { return binaryStamp(bin) },
	}
	if socket := n.socket; socket != "" {
		n.reload = func(ctx context.Context, config []byte) error { return naive.Reload(ctx, socket, config) }
	} else if e.Logger != nil {
		e.Logger.Warn("the data directory's path is too long for Caddy's admin socket: Naive changes restart Caddy",
			"dir", stateDir)
	}
	e.naive = n
}

// maxSocketPath is the longest unix socket path Linux takes: sun_path holds 108 bytes, a NUL last.
const maxSocketPath = 107

// adminSocket is the admin socket Caddy listens on in stateDir, or "" when the path does not fit
// a socket address. The path is absolute: a relative one starting with @ would be an abstract
// socket, which no directory's mode keeps other users away from.
func adminSocket(stateDir string) string {
	socket, err := filepath.Abs(filepath.Join(stateDir, "admin.sock"))
	if err != nil || len(socket) > maxSocketPath {
		return ""
	}
	return socket
}

// binaryStamp is the size and modification time of the binary bin runs, or "" if there is none.
func binaryStamp(bin string) string {
	path, err := exec.LookPath(bin)
	if err != nil {
		return ""
	}
	fi, err := os.Stat(path)
	if err != nil {
		return ""
	}
	return fmt.Sprintf("%d %d", fi.Size(), fi.ModTime().UnixNano())
}

// buildNaive returns Caddy's config, or nil when no enabled line needs Caddy.
func (e *Engine) buildNaive(lines []model.Line, clients []model.Client) ([]byte, error) {
	if !naive.Needed(lines) {
		return nil, nil
	}
	if e.naive == nil {
		return nil, ErrNoCaddy
	}
	e.naive.ensureSites(lines)
	return naive.BuildConfig(lines, clients, naive.Options{StorageDir: e.naive.stateDir, AdminSocket: e.naive.socket})
}

// ensureSites makes the built-in website of every line that shows one and has none yet. A line
// whose website cannot be written still works: strangers then get Caddy's 404.
func (n *naiveRunner) ensureSites(lines []model.Line) {
	for _, l := range lines {
		if !l.Enabled || l.Protocol != model.Naive || l.Naive == nil {
			continue
		}
		if c, err := naive.ParseCover(l.Naive.Cover); err != nil || !c.Builtin {
			continue
		}
		if err := naive.EnsureSite(naive.SiteDir(n.stateDir, l.ID), time.Now()); err != nil && n.logger != nil {
			n.logger.Error("caddy: could not write the line's built-in website", "line", l.Name, "error", err)
		}
	}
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
//
// A running Caddy is reloaded in place: a REALITY line whose target is a Naive line fails every
// handshake while Caddy is down, so it is restarted only when it is not running, its binary was
// replaced, or the reload fails.
func (n *naiveRunner) apply(ctx context.Context, config []byte, certs string) error {
	if config == nil {
		n.proc.Stop()
		n.started, n.applied, n.certs = false, nil, ""
		return nil
	}
	if n.reloadable() {
		err := n.proc.(configStorer).Store(config)
		if err == nil {
			err = n.reload(ctx, config)
		}
		if err == nil {
			n.applied, n.certs = config, certs
			return nil
		}
		if n.logger != nil {
			n.logger.Warn("caddy: reload failed, restarting it instead", "error", err)
		}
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
	n.running = n.currentStamp()
	return nil
}

// reloadable says whether the Caddy running now can take a new config over its admin socket.
func (n *naiveRunner) reloadable() bool {
	if !n.started || n.reload == nil || !n.proc.Status().Running || n.running != n.currentStamp() {
		return false
	}
	_, ok := n.proc.(configStorer)
	return ok
}

func (n *naiveRunner) currentStamp() string {
	if n.stamp == nil {
		return ""
	}
	return n.stamp()
}

func (n *naiveRunner) stop() {
	if n.started {
		n.proc.Stop()
		n.started = false
	}
}

func (n *naiveRunner) status(ctx context.Context) panel.NaiveStatus {
	_, lookErr := exec.LookPath(n.bin)
	st := n.proc.Status()
	if lookErr == nil && (n.version == "" || !st.StartedAt.Equal(n.versionOf)) {
		if v, err := naive.Version(ctx, n.bin); err == nil {
			n.version, n.versionOf = v, st.StartedAt
		}
	}
	return panel.NaiveStatus{
		BinaryFound: lookErr == nil,
		Running:     st.Running,
		PID:         st.PID,
		StartedAt:   st.StartedAt,
		LastExit:    st.LastExit,
		Restarts:    st.Restarts,
		Version:     n.version,

		RecentRestarts: st.RecentRestarts,
	}
}
