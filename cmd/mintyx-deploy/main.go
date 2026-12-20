// Command mintyx-deploy runs on the user's own computer: it serves a local page that
// installs Mintyx on a server over SSH and tunnels to the panel afterwards. The same work is
// available as commands (cli.go), for scripts and AI agents.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"log/slog"
	"net"
	"net/http"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"runtime"
	"syscall"
	"time"

	"github.com/Link2theWorld/mintyx/internal/deploy"
	"github.com/Link2theWorld/mintyx/internal/deploy/localui"
)

// version is filled in by scripts/build-deployer.sh with the release tag.
var version = "dev"

func main() {
	if len(os.Args) > 1 {
		if cmd, ok := lookupCommand(os.Args[1]); ok {
			ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
			code := cmd(ctx, os.Args[2:], osEnv())
			stop()
			os.Exit(code)
		}
	}
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, "mintyx-deploy:", err)
		var usage usageErr
		if errors.As(err, &usage) {
			os.Exit(exitUsage)
		}
		os.Exit(exitFailed)
	}
}

// usageErr is a command line that run cannot make sense of.
type usageErr struct{ error }

func run() error {
	var (
		panelBinary   = flag.String("panel-binary", "", "upload this Linux build of the panel instead of the one built into this program")
		releaseTag    = flag.String("release-tag", "", "download mintyx-linux-<arch> on the server from this GitHub release tag when no panel is embedded or given")
		releaseSHA256 = flag.String("release-sha256", "", "expected SHA-256 hex digest (or amd64=<hex>,arm64=<hex>) for -release-tag; otherwise verified against SHA256SUMS.txt")
		releaseBase   = flag.String("release-base", "", "release download root URL for -release-tag (default: "+deploy.DefaultPanelReleaseBase+")")
		noBrowser     = flag.Bool("no-browser", false, "print the address but do not open a browser")
	)
	flag.Usage = func() {
		fmt.Fprint(flag.CommandLine.Output(), helpText, "\nFlags of the page:\n")
		flag.PrintDefaults()
	}
	flag.Parse()
	if flag.NArg() > 0 {
		return usageErr{fmt.Errorf("unexpected argument %q; run \"mintyx-deploy help\" for the commands", flag.Arg(0))}
	}

	logger := slog.New(slog.NewTextHandler(os.Stderr, nil))

	pl, cliErr := resolvePayload(osEnv(), *panelBinary, *releaseTag, *releaseSHA256, *releaseBase)
	if cliErr != nil {
		if cliErr.Field == "panel-binary" {
			return errors.New(cliErr.Message)
		}
		return usageErr{errors.New(cliErr.Message)}
	}
	binary, rel, archs := pl.binary, pl.release, pl.archs
	if len(archs) == 0 {
		fmt.Fprintln(os.Stderr, "mintyx-deploy: this build has no panel program inside, so it cannot deploy.\n"+
			"  Build a release with scripts/build-deployer.sh, pass -panel-binary <path to a Linux mintyx build>, or pass -release-tag <tag>.")
	}

	knownHostsPath, err := deploy.DefaultKnownHostsPath()
	if err != nil {
		return err
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return err
	}

	// Port 0 on the literal loopback address: nothing on the network can connect, and the
	// page's origin is unguessable until the address below is printed.
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return err
	}
	ui, err := localui.New(localui.Config{
		KnownHosts:   deploy.OpenKnownHosts(knownHostsPath),
		KeyDir:       filepath.Join(home, ".ssh"),
		PanelBinary:  binary,
		PanelRelease: rel,
		PayloadArchs: archs,
		Logger:       logger,
	}, ln.Addr().String())
	if err != nil {
		return err
	}
	defer ui.Close()

	httpServer := &http.Server{Handler: ui, ReadHeaderTimeout: 10 * time.Second}
	serveErr := make(chan error, 1)
	go func() { serveErr <- httpServer.Serve(ln) }()

	// Most people meet this window after double-clicking the download, so it speaks their language first.
	fmt.Printf("\nMintyx 部署器 %[1]s 已启动。浏览器没有自动打开的话，把下面的地址复制到浏览器里：\n"+
		"Mintyx deployer %[1]s is running. If no browser opened, copy this address into one:\n\n  %[2]s\n\n"+
		"用完之前别关这个窗口，按 Ctrl+C 退出。\nKeep this window open; press Ctrl+C to quit.\n\n", version, ui.URL())
	if !*noBrowser {
		if err := openBrowser(ui.URL()); err != nil {
			fmt.Fprintln(os.Stderr, "mintyx-deploy: could not open a browser, copy the address above instead:", err)
		}
	}

	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer cancel()
	select {
	case err := <-serveErr:
		return err
	case <-ctx.Done():
	}
	shutdownCtx, stop := context.WithTimeout(context.Background(), 3*time.Second)
	defer stop()
	if err := httpServer.Shutdown(shutdownCtx); err != nil && !errors.Is(err, context.DeadlineExceeded) {
		return err
	}
	return nil
}

func openBrowser(url string) error {
	switch runtime.GOOS {
	case "darwin":
		return exec.Command("open", url).Start()
	case "windows":
		return exec.Command("rundll32", "url.dll,FileProtocolHandler", url).Start()
	default:
		return exec.Command("xdg-open", url).Start()
	}
}
