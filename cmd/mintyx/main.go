// Command mintyx runs the panel and supervises Xray, and Caddy for Naive lines.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io/fs"
	"log/slog"
	"net"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"
	// Monthly quota days are read in an IANA zone; minimal server images may have no zoneinfo.
	_ "time/tzdata"

	"github.com/Link2theWorld/mintyx/internal/app"
	"github.com/Link2theWorld/mintyx/internal/attack"
	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/naive"
	"github.com/Link2theWorld/mintyx/internal/panel"
	"github.com/Link2theWorld/mintyx/internal/probe"
	"github.com/Link2theWorld/mintyx/internal/store"
	"github.com/Link2theWorld/mintyx/web"
)

func main() {
	var err error
	switch {
	case len(os.Args) > 1 && os.Args[1] == "reset-password":
		err = resetPassword(os.Args[2:])
	case len(os.Args) > 1 && os.Args[1] == "import-3xui":
		err = importXUI(os.Args[2:])
	default:
		err = run()
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "mintyx:", err)
		os.Exit(1)
	}
}

// resetPassword is `mintyx reset-password`: a new admin password for whoever has root on the
// server and lost the old one. The password goes to stdout and nowhere else.
func resetPassword(args []string) error {
	set := flag.NewFlagSet("reset-password", flag.ExitOnError)
	dataDir := set.String("data", "data", "the panel's data directory (the deployer uses /var/lib/mintyx)")
	set.Usage = func() {
		fmt.Fprintln(set.Output(), "Usage: mintyx reset-password [-data DIR]")
		fmt.Fprintln(set.Output(), "Gives the admin account a new random password and signs out every session that used the old one.")
		set.PrintDefaults()
	}
	_ = set.Parse(args)
	if set.NArg() > 0 {
		return fmt.Errorf("reset-password: unexpected argument %q", set.Arg(0))
	}
	path := filepath.Join(*dataDir, "mintyx.db")
	// Opening a missing file would create an empty database, so look first.
	if _, err := os.Stat(path); errors.Is(err, fs.ErrNotExist) {
		return fmt.Errorf("there is no panel database at %s; pass -data with the panel's data directory", path)
	} else if errors.Is(err, fs.ErrPermission) {
		return fmt.Errorf("%w; run it as root, for example with sudo", err)
	} else if err != nil {
		return err
	}
	st, err := store.Open(path)
	if err != nil {
		return err
	}
	defer st.Close()
	user, password, err := panel.ResetAdminPassword(context.Background(), st)
	if err != nil {
		return err
	}
	fmt.Fprintln(os.Stderr, "The admin password was reset. Everyone signed in with the old one is signed out.")
	fmt.Printf("username: %s\npassword: %s\n", user, password)
	return nil
}

// checkGeoDir says whether dir ("" for none) holds both geo files; otherwise Xray would only
// say which rule it could not load.
func checkGeoDir(dir string) error {
	if dir == "" {
		return nil
	}
	fi, err := os.Stat(dir)
	if err != nil {
		return err
	}
	if !fi.IsDir() {
		return fmt.Errorf("%s is not a directory", dir)
	}
	for _, f := range []string{"geoip.dat", "geosite.dat"} {
		if _, err := os.Stat(filepath.Join(dir, f)); err != nil {
			return err
		}
	}
	return nil
}

// defaultCaddy is where the deployer puts Caddy: beside Xray. A bare Xray name means both are
// looked up on PATH.
func defaultCaddy(xrayBin string) string {
	if !strings.ContainsAny(xrayBin, `/`+string(filepath.Separator)) {
		return "caddy-naive"
	}
	return filepath.Dir(xrayBin) + string(filepath.Separator) + "caddy-naive"
}

func run() error {
	flag.Usage = func() {
		out := flag.CommandLine.Output()
		fmt.Fprintln(out, "Usage:")
		fmt.Fprintln(out, "  mintyx [flags]                       run the panel")
		fmt.Fprintln(out, "  mintyx reset-password [-data DIR]    give the admin account a new password")
		fmt.Fprintln(out, "  mintyx import-3xui [-db FILE] [-data DIR] [-apply]")
		fmt.Fprintln(out, "                                       move lines, visitors, exits and rules over from 3x-ui")
		fmt.Fprintln(out, "\nFlags:")
		flag.PrintDefaults()
	}
	var (
		dataDir    = flag.String("data", "data", "directory for the database and the generated Xray config")
		listen     = flag.String("listen", "127.0.0.1:8088", "address the panel listens on")
		xrayBin    = flag.String("xray", "xray", "path to the Xray binary")
		caddyBin   = flag.String("caddy", "", "path to Caddy built with the forwardproxy plugin, which serves Naive lines (default: caddy-naive next to the Xray binary)")
		apiPort    = flag.Int("xray-api-port", 10085, "loopback port for Xray's stats API")
		geoDir     = flag.String("geo-dir", "", "directory holding the geoip.dat and geosite.dat Xray reads, passed to it as "+engine.AssetEnvVar+" (default: beside the Xray binary)")
		trustProxy = flag.Bool("trust-proxy", false, "trust X-Forwarded-* headers from a reverse proxy in front of the panel; required when the proxy terminates TLS, or browser requests fail the same-origin check")
		tick       = flag.Duration("tick", 30*time.Second, "how often traffic is collected and quotas are enforced")
	)
	flag.Parse()

	logger := slog.New(slog.NewTextHandler(os.Stderr, nil))

	if err := os.MkdirAll(*dataDir, 0o700); err != nil {
		return err
	}
	st, err := store.Open(filepath.Join(*dataDir, "mintyx.db"))
	if err != nil {
		return err
	}
	defer st.Close()

	_, portText, err := net.SplitHostPort(*listen)
	if err != nil {
		return fmt.Errorf("-listen: %w", err)
	}
	panelPort, err := strconv.Atoi(portText)
	if err != nil {
		return fmt.Errorf("-listen: %w", err)
	}

	// Xray reports a connection that fails a line's handshake only at info level, so it runs at
	// info and XrayTap keeps the extra lines out of the log the panel shows.
	attacks := attack.NewCollector()
	opt := engine.Options{APIPort: *apiPort, LogLevel: "info"}
	if *geoDir != "" && !filepath.IsAbs(*geoDir) {
		return fmt.Errorf("-geo-dir: %q is not an absolute path", *geoDir)
	}
	// A missing directory is only logged: the panel must come up to show why Xray cannot.
	if err := checkGeoDir(*geoDir); err != nil {
		logger.Error("-geo-dir is not usable; Xray will not find its geo files there", "error", err)
	}
	xrayEnv := engine.Env(*geoDir)
	sup := engine.NewSupervisor(*xrayBin, filepath.Join(*dataDir, "xray.json"),
		engine.SupervisorOptions{OnLine: app.XrayTap(attacks, time.Now), Env: xrayEnv})
	eng := app.NewEngine(st, sup, *xrayBin, opt, logger)
	eng.Env = xrayEnv
	caddyDir := filepath.Join(*dataDir, "caddy")
	if err := os.MkdirAll(caddyDir, 0o700); err != nil {
		return err
	}
	caddyPath := *caddyBin
	if caddyPath == "" {
		caddyPath = defaultCaddy(*xrayBin)
	}
	eng.SetNaive(engine.NewSupervisor(caddyPath, filepath.Join(*dataDir, "caddy.json"),
		engine.SupervisorOptions{Args: naive.RunArgs, Env: naive.Env(caddyDir)}), caddyPath, caddyDir)
	defer eng.Stop()

	srv, err := panel.New(panel.Config{
		Store:         st,
		Engine:        eng,
		Keys:          app.Keys{},
		Static:        web.Dist(),
		TrustProxy:    *trustProxy,
		ReservedPorts: []int{panelPort, *apiPort},
		Covers:        &probe.Prober{},
		Attacks:       attacks,
		Logger:        logger,
	})
	if err != nil {
		return err
	}

	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer cancel()

	// The panel must come up even when Xray cannot, so the admin can see why.
	if err := srv.Sync(ctx); err != nil {
		logger.Error("Xray did not start; the panel is running without it and will retry", "error", err)
	}
	runner := srv.NewRunner(eng.Traffic, *tick)
	runner.Start(ctx)
	defer runner.Stop()
	reachRunner := srv.NewReachRunner(time.Minute)
	reachRunner.Start(ctx)
	defer reachRunner.Stop()
	coverRunner := srv.NewCoverRunner(10 * time.Minute)
	coverRunner.Start(ctx)
	defer coverRunner.Stop()
	attackRunner := srv.NewAttackRunner(*tick)
	attackRunner.Start(ctx)
	defer attackRunner.Stop()
	// Caddy reads the Naive lines' certificates only when it loads its config, unlike Xray,
	// which rereads its own; a Sync notices one renewed in place and restarts Caddy with it.
	go func() {
		t := time.NewTicker(10 * time.Minute)
		defer t.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-t.C:
				_ = srv.Sync(ctx) // failures are logged and retried by the runner
			}
		}
	}()

	httpServer := &http.Server{
		Addr:              *listen,
		Handler:           srv,
		ReadHeaderTimeout: 10 * time.Second,
	}
	serveErr := make(chan error, 1)
	go func() { serveErr <- httpServer.ListenAndServe() }()
	logger.Info("panel listening", "address", *listen, "frontendBuilt", web.Built())

	select {
	case err := <-serveErr:
		return err
	case <-ctx.Done():
	}
	srv.Close()
	shutdownCtx, stop := context.WithTimeout(context.Background(), 5*time.Second)
	defer stop()
	if err := httpServer.Shutdown(shutdownCtx); err != nil && !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	return nil
}
