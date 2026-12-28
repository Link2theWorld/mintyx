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
	"net/netip"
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
	"github.com/Link2theWorld/mintyx/internal/certfile"
	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/naive"
	"github.com/Link2theWorld/mintyx/internal/panel"
	"github.com/Link2theWorld/mintyx/internal/pathrtt"
	"github.com/Link2theWorld/mintyx/internal/probe"
	"github.com/Link2theWorld/mintyx/internal/store"
	"github.com/Link2theWorld/mintyx/web"
)

func main() {
	var err error
	switch {
	case len(os.Args) > 1 && os.Args[1] == "reset-password":
		err = resetPassword(os.Args[2:])
	case len(os.Args) > 1 && os.Args[1] == "token":
		err = tokenCmd(os.Args[2:], os.Stdout, os.Stderr)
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
	noTOTP := set.Bool("disable-totp", false, "also turn two-step sign-in off, for when the phone with the authenticator app is lost")
	noKeys := set.Bool("remove-login-keys", false, "also remove every login key, for when a device that signs in with one is lost")
	set.Usage = func() {
		fmt.Fprintln(set.Output(), "Usage: mintyx reset-password [-data DIR] [-disable-totp] [-remove-login-keys]")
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
	ctx := context.Background()
	var user, password string
	if *noKeys {
		// One transaction: a failure leaves both the keys and the old password, never a new
		// password nobody saw, and a session of the old one cannot add a key in between.
		var n int64
		if user, password, n, err = panel.ResetAdminPasswordRemovingLoginKeys(ctx, st); err != nil {
			return fmt.Errorf("the password was not reset and no login key was removed: %w", err)
		} else if n > 0 {
			fmt.Fprintf(os.Stderr, "Removed %d login keys; devices that used them need the password again.\n", n)
		}
	} else if user, password, err = panel.ResetAdminPassword(ctx, st); err != nil {
		return err
	}
	fmt.Fprintln(os.Stderr, "The admin password was reset. Everyone signed in with the old one is signed out.")
	if *noTOTP {
		if was, err := panel.DisableTOTP(ctx, st); err != nil {
			return fmt.Errorf("the password was reset, but two-step sign-in could not be turned off: %w", err)
		} else if was {
			fmt.Fprintln(os.Stderr, "Two-step sign-in is off; turn it on again under Settings once you are in.")
		}
	} else if on, err := panel.TOTPEnabled(ctx, st); err == nil && on {
		fmt.Fprintln(os.Stderr, "Two-step sign-in is still on. Lost the phone? Run this again with -disable-totp.")
	}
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

// splitList splits a comma-separated flag value, dropping empty items.
func splitList(v string) []string {
	var out []string
	for item := range strings.SplitSeq(v, ",") {
		if item = strings.TrimSpace(item); item != "" {
			out = append(out, item)
		}
	}
	return out
}

// parseProxies reads -trusted-proxies: addresses and CIDR ranges, separated by commas.
func parseProxies(v string) ([]netip.Prefix, error) {
	var out []netip.Prefix
	for _, f := range splitList(v) {
		if p, err := netip.ParsePrefix(f); err == nil {
			out = append(out, p)
			continue
		}
		a, err := netip.ParseAddr(f)
		if err != nil {
			return nil, fmt.Errorf("%q is neither an address nor a CIDR range", f)
		}
		out = append(out, netip.PrefixFrom(a, a.BitLen()))
	}
	return out, nil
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
		fmt.Fprintln(out, "  mintyx reset-password [-data DIR] [-disable-totp] [-remove-login-keys]")
		fmt.Fprintln(out, "                                       give the admin account a new password")
		fmt.Fprintln(out, "  mintyx token create [-data DIR] [-name NAME] [-scope read|write] [-json]")
		fmt.Fprintln(out, "                                       create a pairing token for a device, such as Myntra")
		fmt.Fprintln(out, "  mintyx token revoke [-data DIR] (-id ID | -sha256 HEX)")
		fmt.Fprintln(out, "                                       revoke an API token directly in the panel database")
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
		trustProxy = flag.Bool("trust-proxy", false, "trust X-Forwarded-* headers from a reverse proxy in front of the panel, connecting over loopback unless -trusted-proxies names it; required when the proxy terminates TLS, or browser requests fail the same-origin check")
		proxiesArg = flag.String("trusted-proxies", "", "comma-separated addresses or CIDR ranges the reverse proxy connects from, when not loopback; implies -trust-proxy")
		tick       = flag.Duration("tick", 30*time.Second, "how often traffic is collected and quotas are enforced")
		tlsCert    = flag.String("tls-cert", "", "certificate file (PEM, full chain) for serving the panel over HTTPS itself; with -tls-key. A renewed file is picked up within a minute, or at once on SIGHUP")
		tlsKey     = flag.String("tls-key", "", "private key file (PEM) for -tls-cert")
		hosts      = flag.String("allowed-hosts", "", "comma-separated further host names browsers may reach the panel under, such as the one a reverse proxy serves it at; *.example.com stands for any one name under example.com. Without them browsers may only use IP addresses, localhost, the public host and the subscription address's host from the settings, and the names in -tls-cert")
	)
	flag.Parse()
	if (*tlsCert == "") != (*tlsKey == "") {
		return errors.New("-tls-cert and -tls-key go together")
	}
	proxies, err := parseProxies(*proxiesArg)
	if err != nil {
		return fmt.Errorf("-trusted-proxies: %w", err)
	}

	logger := slog.New(slog.NewTextHandler(os.Stderr, nil))

	if err := os.MkdirAll(*dataDir, 0o700); err != nil {
		return err
	}
	// Host health finds the disk the data is on by walking up this path, so it must be absolute
	// and free of symlinks.
	dataAbs, err := filepath.Abs(*dataDir)
	if err != nil {
		return err
	}
	if p, err := filepath.EvalSymlinks(dataAbs); err == nil {
		dataAbs = p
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
	eng.Attacks = attacks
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
	distance := pathrtt.NewKeeper(logger)
	eng.Distance = distance
	defer eng.Stop()

	var certs *certfile.Reloader
	// Left nil without a certificate: a nil *Reloader in the interface would not be.
	var panelCert panel.PanelCert
	if *tlsCert != "" {
		if certs, err = certfile.New(*tlsCert, *tlsKey); err != nil {
			return fmt.Errorf("-tls-cert: %w", err)
		}
		panelCert = certs
	}

	srv, err := panel.New(panel.Config{
		Store:          st,
		Engine:         eng,
		Keys:           app.Keys{},
		Static:         web.Dist(),
		TrustProxy:     *trustProxy || len(proxies) > 0,
		TrustedProxies: proxies,
		ReservedPorts:  []int{panelPort, *apiPort},
		DataDir:        dataAbs,
		Covers:         &probe.Prober{},
		Attacks:        attacks,
		TLS:            panelCert,
		AllowedHosts:   splitList(*hosts),
		SetupKeyFile:   filepath.Join(dataAbs, panel.SetupKeyFileName),
		Logger:         logger,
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
	runner := srv.NewRunner(*tick)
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
	healthRunner := srv.NewHealthRunner(time.Minute)
	healthRunner.Start(ctx)
	defer healthRunner.Stop()
	certRunner := srv.NewCertRunner(time.Hour)
	certRunner.Start(ctx)
	defer certRunner.Stop()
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
	go distance.Watch(ctx) // somebody setting up the network anew can take away what it has there

	httpServer := &http.Server{
		Addr:              *listen,
		Handler:           srv,
		ReadHeaderTimeout: 10 * time.Second,
	}
	// SIGHUP would end the process, Xray with it, so it is always caught: with TLS it rereads
	// the certificate, as a renewal hook can ask with `systemctl reload mintyx`.
	hup := make(chan os.Signal, 1)
	signal.Notify(hup, syscall.SIGHUP)
	defer signal.Stop(hup)
	if certs != nil {
		httpServer.TLSConfig = certs.Config()
	}
	go func() {
		for {
			select {
			case <-ctx.Done():
				return
			case <-hup:
				if certs == nil {
					logger.Info("SIGHUP: the panel serves plain HTTP; there is no certificate to reload")
					continue
				}
				if changed, err := certs.Reload(); err != nil {
					logger.Error("SIGHUP: certificate not reloaded; the old one stays in use", "error", err)
				} else {
					logger.Info("SIGHUP: certificate reloaded", "changed", changed)
				}
			}
		}
	}()
	serveErr := make(chan error, 1)
	go func() {
		if certs != nil {
			serveErr <- httpServer.ListenAndServeTLS("", "")
			return
		}
		serveErr <- httpServer.ListenAndServe()
	}()
	logger.Info("panel listening", "address", *listen, "https", certs != nil, "frontendBuilt", web.Built())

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
