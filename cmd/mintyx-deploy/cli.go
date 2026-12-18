package main

// The deployer's work as commands, for scripts and AI agents. Nothing opens a browser or asks a
// question; secrets come from the environment or stdin, never from the command line, where other
// users of the machine could read them; and with -json each outcome is one JSON object on one
// line of stdout. Progress goes to stderr and never carries a secret.

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"github.com/Link2theWorld/mintyx/internal/deploy"
	"github.com/Link2theWorld/mintyx/internal/deploy/payload"
)

const (
	envSSHPassword   = "MINTYX_SSH_PASSWORD"
	envSSHPassphrase = "MINTYX_SSH_PASSPHRASE"
	envAdminPassword = "MINTYX_ADMIN_PASSWORD"

	exitFailed = 1
	exitUsage  = 2

	// The same bounds the deployer page uses.
	connectTimeout = 40 * time.Second
	resetTimeout   = time.Minute
	checkTimeout   = 2 * time.Minute
	myntraTimeout  = 3 * time.Minute
	maxClientName  = 64
)

const helpText = `Usage:
  mintyx-deploy [-no-browser] [-panel-binary FILE | -release-tag TAG]
                                                      open the deployer page in a browser
  mintyx-deploy <command> [flags]                     do the same work from the command line

Commands:
  check           log in and report whether Mintyx can be deployed to the server
  deploy          install Mintyx and create the first line (not with -no-line); safe to run again
  myntra          pair a deployed server with Myntra on this computer (-no-client: no visitor)
  reset-password  give the panel's admin account a new password
  tunnel          forward a local port to the panel until stopped
  forget-host     forget a server's remembered host key, after the server was reinstalled
  version         print this program's version and the server CPUs it can deploy to
  help            print this text

Run "mintyx-deploy <command> -h" for the flags of a command.

Logging in: -host is required; -port defaults to 22 and -user to root. The SSH password comes
from $MINTYX_SSH_PASSWORD, or from the first line of stdin with -password-stdin. To log in with
a key pass -key FILE, with its passphrase, if it has one, in $MINTYX_SSH_PASSPHRASE. A user other
than root must be able to sudo; the SSH password is also what sudo is given.

With -json a command prints one JSON object on one line of stdout. "ok" says whether it
succeeded; when not, "error" holds a "code", a "message" and often a "hint" on what to do next.
The tunnel command prints a second object if the connection drops. Progress goes to stderr.
Exit status: 0 on success, 1 when the work failed, 2 when the command line was wrong.
`

// cliEnv is everything a command uses besides its arguments, so tests can supply their own.
type cliEnv struct {
	stdin   io.Reader
	stdout  io.Writer
	stderr  io.Writer
	getenv  func(string) string
	payload func(path string) (panelPayload, error)
	// knownHosts names the host key store used when -known-hosts is not given.
	knownHosts func() (string, error)
	// myntraOpts returns pairing defaults; tests override InboxDir/OpenPair/CheckAvailable here.
	myntraOpts func() deploy.PairMyntraOptions
}

func osEnv() cliEnv {
	return cliEnv{
		stdin: os.Stdin, stdout: os.Stdout, stderr: os.Stderr, getenv: os.Getenv,
		payload: loadPayload, knownHosts: deploy.DefaultKnownHostsPath,
		myntraOpts: func() deploy.PairMyntraOptions { return deploy.PairMyntraOptions{} },
	}
}

// panelPayload is the panel builds or release source the deployer can install.
type panelPayload struct {
	binary  func(arch string) ([]byte, error)
	release *deploy.PanelRelease
	archs   []string
}

// loadPayload returns the builds inside this program, or the one file given with -panel-binary.
func loadPayload(path string) (panelPayload, error) {
	if path == "" {
		return panelPayload{binary: payload.Embedded, archs: payload.Available()}, nil
	}
	file, err := payload.Open(path)
	if err != nil {
		return panelPayload{}, err
	}
	return panelPayload{binary: file.Binary, archs: []string{file.Arch}}, nil
}

// resolvePayload chooses between an explicit -panel-binary, an explicit -release-tag, and the
// embedded payload built into the program (which remains the default whenever embedded).
func resolvePayload(env cliEnv, panelBinary, releaseTag, releaseSHA256, releaseBase string) (panelPayload, *cliError) {
	tag := strings.TrimSpace(releaseTag)
	sha := strings.TrimSpace(releaseSHA256)
	base := strings.TrimSpace(releaseBase)
	if panelBinary != "" && tag != "" {
		return panelPayload{}, usageError("release-tag", "-release-tag cannot be combined with -panel-binary")
	}
	if tag == "" && sha != "" {
		return panelPayload{}, usageError("release-sha256", "-release-sha256 requires -release-tag")
	}
	if tag == "" && base != "" {
		return panelPayload{}, usageError("release-base", "-release-base requires -release-tag")
	}
	if panelBinary != "" {
		pl, err := env.payload(panelBinary)
		if err != nil {
			return panelPayload{}, usageError("panel-binary", "-panel-binary: %v", err)
		}
		return pl, nil
	}
	if tag == "" {
		pl, err := env.payload("")
		if err != nil {
			return panelPayload{}, &cliError{Code: "error", Message: err.Error()}
		}
		return pl, nil
	}
	if !deploy.ValidReleaseTag(tag) {
		return panelPayload{}, usageError("release-tag", "-release-tag %q is not a valid release tag", releaseTag)
	}
	if base != "" && !deploy.ValidReleaseBase(base) {
		return panelPayload{}, usageError("release-base", "-release-base %q must be an http:// or https:// URL without query or fragment", releaseBase)
	}
	single, perArch, err := deploy.ParseReleaseSHA256(sha)
	if err != nil {
		return panelPayload{}, usageError("release-sha256", "-release-sha256: %v", err)
	}
	rel := &deploy.PanelRelease{Tag: tag, BaseURL: base, SHA256: single, PerArchSHA256: perArch}
	if err := rel.Validate(); err != nil {
		return panelPayload{}, usageError("release-tag", "%v", err)
	}
	return panelPayload{release: rel, archs: rel.Archs()}, nil
}

type commandFunc func(ctx context.Context, args []string, env cliEnv) int

func lookupCommand(name string) (commandFunc, bool) {
	cmd, ok := commandNamed(name)
	if !ok {
		return nil, false
	}
	return func(ctx context.Context, args []string, env cliEnv) int {
		env.stdout, env.stderr = terminalText{env.stdout}, terminalText{env.stderr}
		return cmd(ctx, args, env)
	}, true
}

// terminalText writes control characters other than line breaks and tabs as \u escapes. Much
// of what a command prints comes from the server, and a compromised one could otherwise retitle
// the terminal, move its cursor or wipe what was printed before. encoding/json escapes C0
// controls itself; the C1 ones it leaves can only be inside its strings, where \u means the same.
type terminalText struct{ w io.Writer }

func (t terminalText) Write(p []byte) (int, error) {
	out := make([]byte, 0, len(p))
	for i := 0; i < len(p); {
		r, n := utf8.DecodeRune(p[i:])
		switch {
		case r == utf8.RuneError && n == 1:
			out = fmt.Appendf(out, `\x%02x`, p[i])
		case r == '\n' || r == '\t':
			out = append(out, p[i])
		case r < 0x20 || r >= 0x7f && r <= 0x9f:
			out = fmt.Appendf(out, `\u%04x`, r)
		default:
			out = append(out, p[i:i+n]...)
		}
		i += n
	}
	if _, err := t.w.Write(out); err != nil {
		return 0, err
	}
	return len(p), nil
}

func commandNamed(name string) (commandFunc, bool) {
	switch name {
	case "check":
		return cmdCheck, true
	case "deploy":
		return cmdDeploy, true
	case "myntra":
		return cmdMyntra, true
	case "reset-password":
		return cmdResetPassword, true
	case "tunnel":
		return cmdTunnel, true
	case "forget-host":
		return cmdForgetHost, true
	case "version":
		return cmdVersion, true
	case "help":
		return cmdHelp, true
	}
	return nil, false
}

// status heads every object a command prints.
type status struct {
	OK    bool      `json:"ok"`
	Error *cliError `json:"error,omitempty"`
}

func (s *status) state() *status { return s }

type outcome interface{ state() *status }

// cliError uses the codes the deployer page uses, so both name a failure alike.
type cliError struct {
	Code    string `json:"code"`
	Message string `json:"message"`
	// Field names the flag or environment variable at fault, when there is one.
	Field string `json:"field,omitempty"`
	// Known and Presented are the two fingerprints of a host_key_changed error.
	Known     string `json:"known,omitempty"`
	Presented string `json:"presented,omitempty"`
	Hint      string `json:"hint,omitempty"`
}

func usageError(field, format string, a ...any) *cliError {
	return &cliError{Code: "usage", Field: field, Message: fmt.Sprintf(format, a...)}
}

// classify turns the deploy package's typed errors into codes, with a hint where the next step is clear.
func classify(err error) *cliError {
	var (
		unreachable *deploy.UnreachableError
		changed     *deploy.HostKeyChangedError
		needsRoot   *deploy.NeedsRootError
		unsupported *deploy.UnsupportedError
		panelErr    *deploy.PanelError
		myntraRej   *deploy.MyntraRejectedError
		fwdErr      *deploy.SSHDForwardingError
		verifyErr   *deploy.LinkVerifyError
	)
	e := &cliError{Code: "error", Message: err.Error()}
	switch {
	case errors.Is(err, deploy.ErrAuth):
		e.Code, e.Hint = "auth", "check -user and the password or key"
	case errors.As(err, &changed):
		e.Code, e.Known, e.Presented = "host_key_changed", changed.Known, changed.Presented
		e.Hint = "if the server was reinstalled, run mintyx-deploy forget-host for it, then try again; otherwise do not connect"
	case errors.As(err, &unreachable):
		e.Code, e.Hint = "unreachable", "check -host and -port, and that the server is up"
	case errors.As(err, &needsRoot):
		e.Code, e.Hint = "needs_root", "log in as root, or as a user that may sudo; when sudo asks for a password, put the login password in $"+envSSHPassword
	case errors.Is(err, deploy.ErrPassphraseRequired):
		e.Code, e.Field, e.Hint = "passphrase_required", envSSHPassphrase, "put the key's passphrase in $"+envSSHPassphrase
	case errors.Is(err, deploy.ErrPassphraseWrong):
		e.Code, e.Field = "passphrase_wrong", envSSHPassphrase
	case errors.Is(err, deploy.ErrBadPrivateKey):
		e.Code, e.Field = "bad_key", "key"
	case errors.As(err, &unsupported):
		e.Code = "unsupported"
	case errors.Is(err, deploy.ErrNoPayload):
		e.Code, e.Hint = "no_payload", "use a release download of mintyx-deploy, pass -panel-binary with a Linux build of the panel for the server's CPU, or pass -release-tag"
	case errors.Is(err, deploy.ErrNoCoverSite):
		e.Code, e.Hint = "no_cover_site", "the server reached no cover site; try again later, or with another -region"
	case errors.Is(err, deploy.ErrPanelNotAnswering):
		e.Code = "panel_not_answering"
	case errors.Is(err, deploy.ErrPanelTaken):
		e.Code, e.Hint = "panel_taken", "whoever set the new panel up can act as root on the server; find out how, and preferably reinstall the server's system before deploying again"
	case errors.Is(err, deploy.ErrUploadCorrupt):
		e.Code, e.Hint = "upload_corrupt", "the upload was damaged on the way; try again"
	case errors.Is(err, deploy.ErrNotDeployed):
		e.Code, e.Hint = "not_deployed", "run mintyx-deploy deploy first"
	case errors.Is(err, deploy.ErrPanelTooOld):
		e.Code, e.Hint = "panel_too_old", "run mintyx-deploy deploy first to update the panel program on the server; existing accounts and lines stay untouched"
	case errors.Is(err, deploy.ErrTooManyTokens):
		e.Code, e.Hint = "too_many_tokens", "open the panel and revoke unused API tokens under Settings, then try again"
	case errors.Is(err, deploy.ErrPanelServesTLS):
		e.Code, e.Hint = "panel_tls", "this panel serves HTTPS itself; in Myntra add it by its public address and an API token instead"
	case errors.Is(err, deploy.ErrPairingInProgress):
		e.Code, e.Hint = "pairing_in_progress", "another mintyx-deploy on this computer is pairing this server; it waits at most 90 seconds for Myntra"
	case errors.Is(err, deploy.ErrMyntraNotInstalled):
		e.Code, e.Hint = "myntra_not_installed", "install Myntra on this computer, then run mintyx-deploy myntra again"
	case errors.Is(err, deploy.ErrMyntraNotResponding):
		e.Code, e.Hint = "myntra_not_responding", "open Myntra on this computer and make sure it supports pairing, then try again"
	case errors.Is(err, deploy.ErrMyntraUnsupportedOS):
		e.Code, e.Hint = "myntra_unsupported_os", "Myntra desktop pairing is only available on Windows and macOS; use the share link or subscription instead"
	case errors.As(err, &myntraRej):
		e.Code, e.Hint = "myntra_rejected", "check Myntra for details and try again"
	case errors.As(err, &fwdErr):
		e.Code, e.Hint = "sshd_forwarding_disabled", "allow local TCP forwarding for mintyx-link in /etc/ssh/sshd_config (Match User mintyx-link / AllowTcpForwarding local), reload sshd, and try again"
	case errors.As(err, &verifyErr):
		e.Code, e.Hint = "link_verify_failed", "check sshd configuration on the server (e.g. AllowUsers/AllowGroups) and verify the panel service is running"
	case errors.As(err, &panelErr) && panelErr.Code == "certificate":
		// The panel could not get a certificate; its field names why, as certauto does.
		e.Code, e.Field, e.Hint = "certificate", panelErr.Field, certHints[panelErr.Field]
	case errors.As(err, &panelErr):
		e.Code = "panel"
	case errors.Is(err, context.DeadlineExceeded):
		e.Code = "timeout"
	case errors.Is(err, context.Canceled):
		e.Code = "canceled"
	}
	return e
}

// certHints is what to do about each reason the panel gives for not getting a certificate.
var certHints = map[string]string{
	"no_address":     "add a DNS record pointing the domain at the server, wait a few minutes, then make the lines in the panel",
	"elsewhere":      "point the domain at this server; with a CDN proxy such as Cloudflare's on, turn it off for this domain",
	"port80_busy":    "stop the program on the server that holds port 80, then make the lines in the panel",
	"unreachable":    "the server's firewall allows 80/tcp; allow it in the cloud provider's security group too",
	"wrong_answer":   "check whether the domain still points at another server or sits behind a CDN",
	"rate_limited":   "Let's Encrypt is turning requests for this domain away for now; try again in an hour or so",
	"ca_unreachable": "the server could not reach Let's Encrypt; try again later",
}

// reporter prints one command's outcome: as JSON for programs, as text for people.
type reporter struct {
	name string
	env  cliEnv
	json bool
}

func (r *reporter) progress(format string, a ...any) {
	fmt.Fprintf(r.env.stderr, format+"\n", a...)
}

func (r *reporter) writeJSON(v any) {
	data, err := json.Marshal(v)
	if err != nil {
		// Every value printed here is plain strings, numbers and booleans.
		panic(err)
	}
	_, _ = r.env.stdout.Write(append(data, '\n'))
}

// emit prints v and returns the exit status. text, which may be nil, prints v for people; it
// runs also when v carries an error, so a password the server already took is never lost.
func (r *reporter) emit(v outcome, text func(w io.Writer)) int {
	st := v.state()
	if r.json {
		r.writeJSON(v)
	} else {
		if text != nil {
			text(r.env.stdout)
		}
		if e := st.Error; e != nil {
			fmt.Fprintf(r.env.stderr, "mintyx-deploy %s: %s [%s]\n", r.name, e.Message, e.Code)
			if e.Hint != "" {
				fmt.Fprintf(r.env.stderr, "hint: %s\n", e.Hint)
			}
		}
	}
	switch {
	case st.OK:
		return 0
	case st.Error != nil && st.Error.Code == "usage":
		return exitUsage
	}
	return exitFailed
}

func (r *reporter) fail(e *cliError) int { return r.emit(&status{Error: e}, nil) }

func newFlagSet(env cliEnv, name, synopsis, about string) *flag.FlagSet {
	fs := flag.NewFlagSet(name, flag.ContinueOnError)
	fs.SetOutput(env.stderr)
	fs.Usage = func() {
		fmt.Fprintf(fs.Output(), "Usage: mintyx-deploy %s %s\n\n%s\n\nFlags:\n", name, synopsis, about)
		fs.PrintDefaults()
	}
	fs.Bool("json", false, "print the outcome as one line of JSON on stdout")
	return fs
}

// parse reads args into fs. When ok is false the command stops and returns exit.
func (r *reporter) parse(fs *flag.FlagSet, args []string) (exit int, ok bool) {
	r.json = wantsJSON(args)
	err := fs.Parse(args)
	switch {
	case errors.Is(err, flag.ErrHelp):
		return 0, false
	case err != nil:
		// The flag package has already told a person what is wrong, followed by the usage.
		if r.json {
			r.writeJSON(&status{Error: usageError("", "%v", err)})
		}
		return exitUsage, false
	case fs.NArg() > 0:
		return r.fail(usageError("", "unexpected argument %q; see mintyx-deploy %s -h", fs.Arg(0), r.name)), false
	}
	r.json = fs.Lookup("json").Value.String() == "true"
	return 0, true
}

// wantsJSON looks for -json before the flags are parsed, so a malformed command line is still
// answered in JSON.
func wantsJSON(args []string) bool {
	on := false
	for _, a := range args {
		if a == "--" {
			break
		}
		if !strings.HasPrefix(a, "-") {
			continue
		}
		name, value, hasValue := strings.Cut(strings.TrimLeft(a, "-"), "=")
		if name != "json" {
			continue
		}
		on = true
		if hasValue {
			on, _ = strconv.ParseBool(value)
		}
	}
	return on
}

// loginFlags are the flags of every command that logs in to the server.
type loginFlags struct {
	host          string
	port          int
	user          string
	key           string
	passwordStdin bool
	knownHosts    string
}

func (l *loginFlags) registerAddress(fs *flag.FlagSet) {
	fs.StringVar(&l.host, "host", "", "the server's IP address or domain name (required)")
	fs.IntVar(&l.port, "port", 22, "the server's SSH port")
	fs.StringVar(&l.knownHosts, "known-hosts", "", "the file of remembered host keys (default: the one the deployer page uses)")
}

func (l *loginFlags) register(fs *flag.FlagSet) {
	l.registerAddress(fs)
	fs.StringVar(&l.user, "user", "root", "the SSH user; anyone but root must be able to sudo")
	fs.StringVar(&l.key, "key", "", "log in with this private key file; its passphrase, if any, comes from $"+envSSHPassphrase)
	fs.BoolVar(&l.passwordStdin, "password-stdin", false, "read the SSH password from the first line of stdin instead of $"+envSSHPassword)
}

// addressArgs repeats -host, -port and -known-hosts for a follow-up command, so it acts on the
// same server and the same host key file.
func (l *loginFlags) addressArgs(t deploy.Target) string {
	s := "-host " + shellArg(t.Host)
	if t.Port != 22 {
		s += " -port " + strconv.Itoa(t.Port)
	}
	if l.knownHosts != "" {
		s += " -known-hosts " + shellArg(l.knownHosts)
	}
	return s
}

// args repeats the login flags for the follow-up commands a person is pointed to.
func (l *loginFlags) args(t deploy.Target) string {
	s := l.addressArgs(t)
	if t.User != "root" {
		s += " -user " + shellArg(t.User)
	}
	if l.key != "" {
		s += " -key " + shellArg(l.key)
	}
	return s
}

// shellArg quotes s for a suggested command line when it holds anything a shell would split
// or expand. Single quotes work alike in POSIX shells and PowerShell.
func shellArg(s string) string {
	plain := s != ""
	for _, r := range s {
		if !(r >= 'a' && r <= 'z' || r >= 'A' && r <= 'Z' || r >= '0' && r <= '9' || strings.ContainsRune("-_./:@+=,%~", r)) {
			plain = false
			break
		}
	}
	if plain {
		return s
	}
	return "'" + strings.ReplaceAll(s, "'", `'\''`) + "'"
}

func (l *loginFlags) address() (host string, port int, e *cliError) {
	host, ok := deploy.CleanHost(l.host)
	switch {
	case strings.TrimSpace(l.host) == "":
		return "", 0, usageError("host", "-host is required")
	case !ok:
		return "", 0, usageError("host", "-host %q is not an IP address or a domain name (the user goes in -user)", l.host)
	case l.port < 1 || l.port > 65535:
		return "", 0, usageError("port", "-port must be between 1 and 65535")
	}
	return host, l.port, nil
}

func (l *loginFlags) target(ctx context.Context, env cliEnv) (deploy.Target, *cliError) {
	host, port, e := l.address()
	if e != nil {
		return deploy.Target{}, e
	}
	t := deploy.Target{
		Host: host, Port: port, User: strings.TrimSpace(l.user),
		Password: env.getenv(envSSHPassword), Passphrase: env.getenv(envSSHPassphrase),
	}
	if t.User == "" {
		t.User = "root"
	}
	if l.passwordStdin {
		password, e := readLine(ctx, env.stdin)
		if e != nil {
			return deploy.Target{}, e
		}
		if t.Password = password; t.Password == "" {
			return deploy.Target{}, usageError("password-stdin", "-password-stdin was given, but stdin held no password")
		}
	}
	if l.key != "" {
		data, err := os.ReadFile(expandHome(l.key))
		if err != nil {
			return deploy.Target{}, usageError("key", "-key: %v", err)
		}
		t.PrivateKey = data
	}
	if t.Password == "" && len(t.PrivateKey) == 0 {
		return deploy.Target{}, usageError(envSSHPassword, "nothing to log in with: set $%s, pass -password-stdin, or pass -key", envSSHPassword)
	}
	return t, nil
}

// readLine reads the first line of stdin without its line ending. A stdin that stays open and
// silent cannot outlast ctx: Ctrl+C or -timeout still ends the command.
func readLine(ctx context.Context, stdin io.Reader) (string, *cliError) {
	type read struct {
		line string
		err  error
	}
	got := make(chan read, 1)
	go func() {
		line, err := bufio.NewReader(stdin).ReadString('\n')
		got <- read{line, err}
	}()
	select {
	case <-ctx.Done():
		e := classify(ctx.Err())
		e.Field, e.Message = "password-stdin", "stopped while waiting for the password on stdin"
		return "", e
	case r := <-got:
		if r.err != nil && !errors.Is(r.err, io.EOF) {
			return "", &cliError{Code: "error", Field: "password-stdin", Message: "read the password from stdin: " + r.err.Error()}
		}
		return strings.TrimRight(r.line, "\r\n"), nil
	}
}

func (l *loginFlags) store(env cliEnv) (*deploy.KnownHosts, *cliError) {
	path := l.knownHosts
	if path == "" {
		var err error
		if path, err = env.knownHosts(); err != nil {
			return nil, &cliError{Code: "error", Message: "find the known hosts file: " + err.Error()}
		}
	}
	return deploy.OpenKnownHosts(expandHome(path)), nil
}

// expandHome reads a leading ~ the way a shell would have, for paths passed in quotes.
func expandHome(path string) string {
	rest, ok := strings.CutPrefix(path, "~")
	if !ok || (rest != "" && rest[0] != '/' && rest[0] != filepath.Separator) {
		return path
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return path
	}
	return filepath.Join(home, rest)
}

// serverOut is the login a command used.
type serverOut struct {
	Host string `json:"host"`
	Port int    `json:"port"`
	User string `json:"user"`
	// Fingerprint is the host key's SHA256 fingerprint; FirstSeen is true when this run remembered it.
	Fingerprint string `json:"fingerprint"`
	FirstSeen   bool   `json:"firstSeen"`
	// Root is true when the user is root itself rather than going through sudo.
	Root bool `json:"root"`
}

// login connects, checks the host key, and works out how to act as root.
func (r *reporter) login(ctx context.Context, l *loginFlags) (*deploy.Client, *serverOut, *cliError) {
	t, e := l.target(ctx, r.env)
	if e != nil {
		return nil, nil, e
	}
	kh, e := l.store(r.env)
	if e != nil {
		return nil, nil, e
	}
	r.progress("connecting to %s@%s", t.User, t.Addr())
	ctx, cancel := context.WithTimeout(ctx, connectTimeout)
	defer cancel()
	client, err := deploy.Dial(ctx, t, deploy.Options{KnownHosts: kh})
	if err == nil {
		if err = client.EnsureRoot(ctx); err != nil {
			_ = client.Close()
		}
	}
	if err != nil {
		e := classify(err)
		if e.Code == "host_key_changed" {
			e.Hint = "if the server was reinstalled, run: mintyx-deploy forget-host " + l.addressArgs(t) + ", then try again; otherwise do not connect"
		}
		return nil, nil, e
	}
	srv := &serverOut{
		Host: t.Host, Port: t.Port, User: t.User,
		Fingerprint: client.Fingerprint(), FirstSeen: client.FirstSeen(), Root: client.IsRoot(),
	}
	note := ""
	if srv.FirstSeen {
		note = ", remembered on this first connection"
	}
	r.progress("connected; host key %s%s", srv.Fingerprint, note)
	return client, srv, nil
}

func nonNil(s []string) []string {
	if s == nil {
		return []string{}
	}
	return s
}

type checkOut struct {
	status
	Server *serverOut `json:"server,omitempty"`
	// OS and Machine are what uname printed; Arch is Machine as a supported Go architecture.
	OS      string `json:"os,omitempty"`
	Machine string `json:"machine,omitempty"`
	Arch    string `json:"arch,omitempty"`
	// Systemd is left out when the server could not be looked at.
	Systemd *bool `json:"systemd,omitempty"`
	// SSHDPasswords says whether the server's sshd accepts passwords: "on", "off" or "unknown".
	SSHDPasswords string `json:"sshdPasswords,omitempty"`
	// Payload lists the server CPUs this program carries a panel for.
	Payload []string `json:"payload"`
}

func cmdCheck(ctx context.Context, args []string, env cliEnv) int {
	r := &reporter{name: "check", env: env}
	fs := newFlagSet(env, "check", "-host HOST [flags]",
		"Logs in, makes sure the login can act as root, and reports whether Mintyx can be deployed to\n"+
			"the server. Changes nothing on the server; remembers its host key on the first connection.")
	var l loginFlags
	l.register(fs)
	panelBinary := fs.String("panel-binary", "", "check against this Linux build of the panel instead of the ones inside this program")
	releaseTag := fs.String("release-tag", "", "check against mintyx-linux-<arch> from this GitHub release tag when no panel is inside this program")
	releaseSHA256 := fs.String("release-sha256", "", "expected SHA-256 hex digest (or amd64=<hex>,arm64=<hex>) for -release-tag")
	releaseBase := fs.String("release-base", "", "release download root URL for -release-tag (default: "+deploy.DefaultPanelReleaseBase+")")
	if exit, ok := r.parse(fs, args); !ok {
		return exit
	}
	if _, _, e := l.address(); e != nil {
		return r.fail(e)
	}
	pl, cliErr := resolvePayload(env, *panelBinary, *releaseTag, *releaseSHA256, *releaseBase)
	if cliErr != nil {
		return r.fail(cliErr)
	}

	ctx, cancel := context.WithTimeout(ctx, checkTimeout)
	defer cancel()
	out := &checkOut{Payload: nonNil(pl.archs)}
	client, srv, e := r.login(ctx, &l)
	if e != nil {
		out.Error = e
		return r.emit(out, nil)
	}
	defer client.Close()
	out.Server = srv
	host, err := client.Inspect(ctx)
	if err != nil {
		out.Error = classify(err)
		return r.emit(out, nil)
	}
	out.OS, out.Machine, out.Arch, out.Systemd = host.OS, host.Machine, host.Arch, &host.Systemd
	out.SSHDPasswords = string(client.PasswordLogin(ctx))
	switch err := host.Supported(); {
	case err != nil:
		out.Error = classify(err)
	case !slices.Contains(pl.archs, host.Arch):
		out.Error = classify(fmt.Errorf("%w (linux/%s)", deploy.ErrNoPayload, host.Arch))
	default:
		out.OK = true
	}
	return r.emit(out, func(w io.Writer) {
		initSystem := "no systemd"
		if host.Systemd {
			initSystem = "systemd"
		}
		fmt.Fprintf(w, "System    %s %s, %s\n", out.OS, out.Machine, initSystem)
		fmt.Fprintf(w, "Passwords sshd password login is %s\n", out.SSHDPasswords)
		if out.OK {
			fmt.Fprintln(w, "Ready to deploy.")
		}
	})
}

type stepOut struct {
	ID deploy.StepID `json:"id"`
	// Status is "pending", "running", "done", "skipped" or "failed".
	Status string `json:"status"`
	Detail string `json:"detail,omitempty"`
}

type myntraDeployOut struct {
	OK            bool         `json:"ok"`
	Name          string       `json:"name,omitempty"`
	ServerID      string       `json:"serverId,omitempty"`
	ImportedLinks int          `json:"importedLinks"`
	PanelAddress  string       `json:"panelAddress,omitempty"`
	TokenName     string       `json:"tokenName,omitempty"`
	VisitorName   string       `json:"visitorName,omitempty"`
	Previous      *previousOut `json:"previous,omitempty"`
	Error         *cliError    `json:"error,omitempty"`
}

// previousOut is what became of the token and key this computer's earlier pairing with the
// server left there, once Myntra held the new ones.
type previousOut struct {
	TokenName    string `json:"tokenName"`
	TokenRevoked bool   `json:"tokenRevoked"`
	KeyRemoved   bool   `json:"keyRemoved"`
	Problem      string `json:"problem,omitempty"`
}

func newPreviousOut(p *deploy.PreviousPairing) *previousOut {
	if p == nil {
		return nil
	}
	return &previousOut{TokenName: p.TokenName, TokenRevoked: p.TokenRevoked, KeyRemoved: p.KeyRemoved, Problem: p.Problem}
}

func printPrevious(w io.Writer, p *previousOut) {
	if p == nil {
		return
	}
	if p.TokenRevoked {
		fmt.Fprintf(w, "Previous  revoked token %q of this computer's earlier pairing\n", p.TokenName)
	} else {
		fmt.Fprintf(w, "Previous  token %q of this computer's earlier pairing still works: revoke it in the panel under Settings → API tokens\n", p.TokenName)
	}
	if p.KeyRemoved {
		fmt.Fprintln(w, "          and removed that pairing's key")
	} else {
		fmt.Fprintf(w, "          that pairing's key is still in %s/.ssh/authorized_keys: delete its line\n", deploy.MyntraLinkHome)
	}
	if p.Problem != "" {
		fmt.Fprintf(w, "          (%s)\n", p.Problem)
	}
}

type deployOut struct {
	status
	Server *serverOut `json:"server,omitempty"`
	Steps  []stepOut  `json:"steps,omitempty"`
	// AlreadyDeployed means the panel was set up before; its account and lines were left alone.
	AlreadyDeployed bool   `json:"alreadyDeployed"`
	Arch            string `json:"arch,omitempty"`
	AdminUser       string `json:"adminUser,omitempty"`
	// AdminPassword is printed this once and kept nowhere, also when the deploy failed after setting it.
	AdminPassword string `json:"adminPassword,omitempty"`
	Link          string `json:"link,omitempty"`
	LineName      string `json:"lineName,omitempty"`
	Port          int    `json:"port,omitempty"`
	// Firewall is "ufw", "firewalld" or "none".
	Firewall string `json:"firewall,omitempty"`
	// LineSkipped means -no-line stopped the deploy after the admin: the panel has no line yet.
	LineSkipped bool `json:"lineSkipped,omitempty"`
	// Myntra holds the pairing outcome when -myntra was given; it never contains any private key or token.
	Myntra *myntraDeployOut `json:"myntra,omitempty"`
	// Domain is what came of -domain, when the deploy got that far.
	Domain *domainOut `json:"domain,omitempty"`
}

// domainOut is the Naive and Hysteria2 lines -domain asked for. Error does not fail the deploy.
type domainOut struct {
	OK            bool      `json:"ok"`
	Name          string    `json:"name"`
	NaivePort     int       `json:"naivePort,omitempty"`
	Hysteria2Port int       `json:"hysteria2Port,omitempty"`
	Error         *cliError `json:"error,omitempty"`
}

func validateLabel(field, value string) (string, *cliError) {
	v := strings.TrimSpace(value)
	if utf8.RuneCountInString(v) > maxClientName {
		return "", usageError(field, "-%s is longer than %d characters", field, maxClientName)
	}
	if strings.IndexFunc(v, unicode.IsControl) >= 0 {
		return "", usageError(field, "-%s contains control characters", field)
	}
	return v, nil
}

func cmdDeploy(ctx context.Context, args []string, env cliEnv) int {
	r := &reporter{name: "deploy", env: env}
	fs := newFlagSet(env, "deploy", "-host HOST [flags]",
		"Installs the panel and Xray on the server, runs them as a service, and creates the first REALITY\n"+
			"line and visitor. Prints the share link and the panel's admin password, which is shown only this\n"+
			"once. Running it again is safe: a panel that is already set up is reported and left alone.\n"+
			"If a run stops after the admin password was set, its output still carries the password: run\n"+
			"deploy again with it in $"+envAdminPassword+" to finish. Doing the same on a finished deploy\n"+
			"prints the link again, for the panel's first visitor unless -client-name names another; the\n"+
			"addresses set in the panel stay as they are.\n"+
			"With -no-line the deploy ends once the admin is created: no line, no visitor, no firewall\n"+
			"change. That is for moving over from 3x-ui, whose data mintyx import-3xui then writes into the\n"+
			"empty panel on the server; 3x-ui keeps running meanwhile. Give -no-line again when resuming.\n"+
			"With -domain, a domain already pointing at the server, it also makes a Naive line and a\n"+
			"Hysteria2 line for that domain, whose certificate the panel gets from Let's Encrypt and renews;\n"+
			"-myntra then pairs all three. Not getting the certificate leaves the deploy a success, with the\n"+
			"reason under \"domain\": the REALITY line works, and the panel can make the two lines later.")
	var l loginFlags
	l.register(fs)
	adminUser := fs.String("admin-user", deploy.AdminUser, "the panel admin a fresh server gets, and the one $"+envAdminPassword+" signs in as")
	region := fs.String("region", "", "where the server is, to pick a nearby cover site: "+strings.Join(deploy.Regions, ", ")+"; empty if unsure")
	clientName := fs.String("client-name", "", `the first visitor's name (default "Device 1")`)
	panelBinary := fs.String("panel-binary", "", "upload this Linux build of the panel instead of the one inside this program")
	releaseTag := fs.String("release-tag", "", "download mintyx-linux-<arch> on the server from this GitHub release tag (verified with SHA-256) when no panel is inside this program")
	releaseSHA256 := fs.String("release-sha256", "", "expected SHA-256 hex digest (or amd64=<hex>,arm64=<hex>) for -release-tag; otherwise verified against the release's SHA256SUMS.txt")
	releaseBase := fs.String("release-base", "", "release download root URL for -release-tag (default: "+deploy.DefaultPanelReleaseBase+")")
	geoDir := fs.String("geo-dir", "", "an absolute directory on the server whose geoip.dat and geosite.dat Xray reads instead of those beside it; never written to")
	updateGeo := fs.Bool("update-geo", false, "replace the geo files beside Xray with the release's; without it, files already there are kept")
	noLine := fs.Bool("no-line", false, "stop after creating the admin: no line, no visitor, no firewall change, for moving over from 3x-ui with mintyx import-3xui; -region and -client-name go unused")
	myntra := fs.Bool("myntra", false, "after deploying, pair this server with Myntra on this computer")
	displayName := fs.String("name", "", "display name for this server in Myntra, used with -myntra (default: the -host value)")
	domain := fs.String("domain", "", "a domain pointing at the server, for a Naive line and a Hysteria2 line besides the REALITY one; giving it accepts the Let's Encrypt Subscriber Agreement")
	timeout := fs.Duration("timeout", 20*time.Minute, "give up after this long")
	if exit, ok := r.parse(fs, args); !ok {
		return exit
	}
	if _, _, e := l.address(); e != nil {
		return r.fail(e)
	}
	var reg, name, pairName string
	if !*noLine {
		reg = strings.ToLower(strings.TrimSpace(*region))
		if reg == "unsure" {
			reg = ""
		}
		if reg != "" && !slices.Contains(deploy.Regions, reg) {
			return r.fail(usageError("region", "-region %q is not one of %s", *region, strings.Join(deploy.Regions, ", ")))
		}
		var e *cliError
		if name, e = validateLabel("client-name", *clientName); e != nil {
			return r.fail(e)
		}
	} else if *myntra {
		// Pairing creates a visitor, and mintyx import-3xui only goes into a panel without one.
		return r.fail(usageError("myntra", "-myntra does not go with -no-line: import from 3x-ui first, then run mintyx-deploy myntra"))
	}
	dom := strings.ToLower(strings.TrimSuffix(strings.TrimSpace(*domain), "."))
	if dom != "" && *noLine {
		return r.fail(usageError("domain", "-domain does not go with -no-line: make the Naive and Hysteria2 lines in the panel after the import"))
	}
	if dom != "" && !deploy.ValidDomain(dom) {
		return r.fail(usageError("domain", "-domain %q is not a domain name; give one such as naive.example.com, without https:// or a port", *domain))
	}
	if *myntra {
		var e *cliError
		if pairName, e = validateLabel("name", *displayName); e != nil {
			return r.fail(e)
		}
		if name == "" {
			name = deploy.DefaultMyntraClientName
		}
	}
	if *timeout <= 0 {
		return r.fail(usageError("timeout", "-timeout must be positive"))
	}
	if *geoDir != "" && !deploy.ValidGeoDir(*geoDir) {
		return r.fail(usageError("geo-dir", "-geo-dir %q must be an absolute path of letters, digits and ._-/", *geoDir))
	}
	admin := strings.TrimSpace(*adminUser)
	if admin == "" {
		return r.fail(usageError("admin-user", "-admin-user must not be empty"))
	}
	pl, cliErr := resolvePayload(env, *panelBinary, *releaseTag, *releaseSHA256, *releaseBase)
	if cliErr != nil {
		return r.fail(cliErr)
	}
	if len(pl.archs) == 0 {
		// Stop before logging in: there is nothing this build could upload.
		return r.fail(classify(deploy.ErrNoPayload))
	}

	ctx, cancel := context.WithTimeout(ctx, *timeout)
	defer cancel()
	out := &deployOut{}
	client, srv, e := r.login(ctx, &l)
	if e != nil {
		out.Error = e
		return r.emit(out, nil)
	}
	defer client.Close()
	out.Server = srv
	for _, id := range deploy.Steps {
		if id == deploy.StepDomain && dom == "" {
			continue
		}
		out.Steps = append(out.Steps, stepOut{ID: id, Status: "pending"})
	}
	if *myntra {
		out.Steps = append(out.Steps, stepOut{ID: deploy.StepMyntra, Status: "pending"})
	}
	// Deploy calls report on this goroutine, one step after another, so out needs no lock.
	report := func(id deploy.StepID, st deploy.StepStatus, detail string) {
		for i := range out.Steps {
			if out.Steps[i].ID == id {
				out.Steps[i].Status, out.Steps[i].Detail = string(st), detail
			}
		}
		// A failure's detail is the error, printed once at the end.
		if detail != "" && st != deploy.StatusFailed {
			r.progress("%s: %s (%s)", id, st, detail)
		} else {
			r.progress("%s: %s", id, st)
		}
	}
	earlier := env.getenv(envAdminPassword)
	res, err := client.Deploy(ctx, deploy.Request{
		Region: reg, ClientName: name, PanelBinary: pl.binary, PanelRelease: pl.release, Report: report, AdminPassword: earlier, AdminUser: admin,
		GeoDir: *geoDir, UpdateGeo: *updateGeo, SkipFirstLine: *noLine, Domain: dom,
	})
	if res != nil {
		out.AlreadyDeployed, out.Arch, out.AdminUser, out.AdminPassword = res.AlreadyDeployed, res.Arch, res.AdminUser, res.AdminPassword
		out.Link, out.LineName, out.Port, out.Firewall = res.Link, res.LineName, res.Port, res.Firewall
		out.LineSkipped = res.LineSkipped
		switch {
		case res.DomainError != nil:
			out.Domain = &domainOut{Name: dom, Error: classify(res.DomainError)}
		case res.DomainLines != "":
			out.Domain = &domainOut{OK: true, Name: res.DomainLines, NaivePort: res.NaivePort, Hysteria2Port: res.Hysteria2Port}
		}
	}
	t := client.Target()
	rerun := "deploy"
	if *noLine {
		rerun = "deploy -no-line"
	}
	var refused *deploy.PanelError
	switch {
	case err == nil && *myntra:
		report(deploy.StepMyntra, deploy.StatusRunning, "")
		opt := deploy.PairMyntraOptions{}
		if env.myntraOpts != nil {
			opt = env.myntraOpts()
		}
		opt.Name = pairName
		opt.ClientName = name
		opt.Report = func(stage string) { r.progress("myntra: %s", stage) }
		pairRes, pairErr := client.PairMyntra(ctx, opt)
		if pairErr != nil {
			report(deploy.StepMyntra, deploy.StatusFailed, pairErr.Error())
			pe := classify(pairErr)
			if pe.Code == "myntra_not_installed" || pe.Code == "myntra_not_responding" {
				pe.Hint = strings.TrimPrefix(pe.Hint+"; ", "; ") + "the server is deployed; run: mintyx-deploy myntra " + l.args(t)
			}
			out.Error = pe
			out.Myntra = &myntraDeployOut{OK: false, Error: pe}
		} else {
			report(deploy.StepMyntra, deploy.StatusDone, pairRes.DisplayName)
			out.OK = true
			out.Myntra = &myntraDeployOut{
				OK: true, Name: pairRes.DisplayName, ServerID: pairRes.ServerID,
				ImportedLinks: pairRes.ImportedLinks, PanelAddress: pairRes.PanelAddress,
				TokenName: pairRes.TokenName, VisitorName: pairRes.VisitorName, Previous: newPreviousOut(pairRes.Previous),
			}
		}
	case err == nil:
		out.OK = true
	case earlier != "" && errors.As(err, &refused) && refused.Status == 401:
		out.Error = classify(err)
		out.Error.Field = envAdminPassword
		out.Error.Hint = fmt.Sprintf("the panel refused $%s for the admin %q; mintyx-deploy reset-password %s prints the admin's name and a new password, and -admin-user takes the name",
			envAdminPassword, admin, l.args(t))
		out.AdminUser, out.AdminPassword = "", ""
	case out.AdminPassword != "":
		out.Error = classify(err)
		out.Error.Hint = strings.TrimPrefix(out.Error.Hint+"; ", "; ") +
			"the panel's admin password is already set and printed here as adminPassword: keep it, and run " + rerun + " again with it in $" + envAdminPassword + " to finish"
	case earlier != "":
		out.Error = classify(err)
		out.Error.Hint = strings.TrimPrefix(out.Error.Hint+"; ", "; ") + "run " + rerun + " again with the same $" + envAdminPassword + " to finish"
	default:
		out.Error = classify(err)
	}
	return r.emit(out, func(w io.Writer) {
		if out.AlreadyDeployed && (out.Myntra == nil || !out.Myntra.OK) {
			fmt.Fprintf(w, "Mintyx was already set up on %s; its admin account and lines were left as they were.\n", t.Host)
			fmt.Fprintf(w, "To get the link, run deploy again with the admin password in $%s.\n", envAdminPassword)
			fmt.Fprintf(w, "Lost the password? Run: mintyx-deploy reset-password %s\n", l.args(t))
			return
		}
		if out.AlreadyDeployed && out.Myntra != nil && out.Myntra.OK {
			fmt.Fprintf(w, "Mintyx was already set up on %s; its admin account and lines were left as they were.\n", t.Host)
		}
		if out.Myntra != nil && out.Myntra.OK {
			fmt.Fprintf(w, "Myntra    added %q (serverId %s, %d link(s) imported)\n", out.Myntra.Name, out.Myntra.ServerID, out.Myntra.ImportedLinks)
			printPrevious(w, out.Myntra.Previous)
		}
		if out.Link != "" {
			fmt.Fprintf(w, "Link      %s\n", out.Link)
			fmt.Fprintf(w, "Line      %s, port %d\n", out.LineName, out.Port)
		}
		if out.LineSkipped {
			fmt.Fprintln(w, "Line      none, as -no-line asked; the firewall was left as it was")
		}
		if out.Firewall != "" {
			fmt.Fprintf(w, "Firewall  %s\n", out.Firewall)
		}
		if d := out.Domain; d != nil && d.OK {
			fmt.Fprintf(w, "Domain    %s: Naive on TCP %d, Hysteria2 on UDP %d, certificate renewed by the panel\n", d.Name, d.NaivePort, d.Hysteria2Port)
			fmt.Fprintf(w, "          a cloud security group must allow TCP 80, TCP %d and UDP %d too\n", d.NaivePort, d.Hysteria2Port)
		} else if d != nil {
			fmt.Fprintf(w, "Domain    not all of the Naive and Hysteria2 lines for %s were made: %s\n", d.Name, d.Error.Message)
			if d.Error.Hint != "" {
				fmt.Fprintf(w, "          %s\n", d.Error.Hint)
			}
			fmt.Fprintln(w, "          the REALITY line works all the same")
		}
		if out.AdminPassword != "" {
			fmt.Fprintf(w, "Admin     %s\nPassword  %s\n", out.AdminUser, out.AdminPassword)
			fmt.Fprintln(w, "The admin password is printed only this once and saved nowhere: keep it now.")
		}
		if out.OK {
			fmt.Fprintf(w, "Open the panel with: mintyx-deploy tunnel %s\n", l.args(t))
		}
		if out.LineSkipped {
			// Two commands, not a script: the first is to be read before the second is run, and the
			// second stops 3x-ui only once the import worked.
			importCmd := "sudo mintyx import-3xui -db /etc/x-ui/x-ui.db -data " + deploy.DataDir
			fmt.Fprintln(w, "Next, on the server, see what would move over from 3x-ui (this writes nothing):")
			fmt.Fprintln(w, "  "+importCmd)
			fmt.Fprintln(w, "If that looks right, write it into the panel and switch over (docs/import-3xui.md has the details):")
			fmt.Fprintln(w, "  "+importCmd+" -apply && sudo systemctl stop x-ui && sudo systemctl restart mintyx")
		}
	})
}

type myntraOut struct {
	status
	Server        *serverOut `json:"server,omitempty"`
	Name          string     `json:"name,omitempty"`
	ServerID      string     `json:"serverId,omitempty"`
	ImportedLinks *int       `json:"importedLinks,omitempty"`
	PanelAddress  string     `json:"panelAddress,omitempty"`
	TokenName     string     `json:"tokenName,omitempty"`
	VisitorName   string     `json:"visitorName,omitempty"`
	// VisitorSkipped means -no-client paired the server alone: no visitor was created or reused,
	// and Myntra was handed no links.
	VisitorSkipped bool         `json:"visitorSkipped,omitempty"`
	Previous       *previousOut `json:"previous,omitempty"`
}

func cmdMyntra(ctx context.Context, args []string, env cliEnv) int {
	r := &reporter{name: "myntra", env: env}
	fs := newFlagSet(env, "myntra", "-host HOST [flags]",
		"Pairs an already deployed Mintyx server with Myntra on this computer. Sets up a restricted\n"+
			"SSH account (mintyx-link) that can only forward to the panel, creates an API token without\n"+
			"needing the admin password, verifies the tunnel end to end, and hands the bundle to Myntra\n"+
			"through the local pairing inbox. Private keys and tokens are never printed or logged.\n"+
			"Myntra imports the share links of the panel visitor named by -client-name, which is reused,\n"+
			"or created when there is none. With -no-client only the pairing is done: no visitor is created\n"+
			"or reused and Myntra gets no links, so the panel's visitors and Myntra's subscriptions stay as\n"+
			"they are. That is for a server whose nodes Myntra already gets from another subscription.")
	var l loginFlags
	l.register(fs)
	clientName := fs.String("client-name", deploy.DefaultMyntraClientName, "panel visitor to reuse or create for Myntra's links")
	noClient := fs.Bool("no-client", false, "pair only: no visitor is created or reused and no links are imported, for a server whose nodes Myntra gets from another subscription; -client-name goes unused")
	displayName := fs.String("name", "", "display name for this server in Myntra (default: the -host value)")
	timeout := fs.Duration("timeout", myntraTimeout, "give up after this long")
	if exit, ok := r.parse(fs, args); !ok {
		return exit
	}
	if _, _, e := l.address(); e != nil {
		return r.fail(e)
	}
	// With -no-client no visitor is named, so -client-name goes unused and unchecked.
	var visitor string
	if !*noClient {
		var e *cliError
		if visitor, e = validateLabel("client-name", *clientName); e != nil {
			return r.fail(e)
		}
		if visitor == "" {
			visitor = deploy.DefaultMyntraClientName
		}
	}
	pairName, e := validateLabel("name", *displayName)
	if e != nil {
		return r.fail(e)
	}
	if *timeout <= 0 {
		return r.fail(usageError("timeout", "-timeout must be positive"))
	}

	opt := deploy.PairMyntraOptions{}
	if env.myntraOpts != nil {
		opt = env.myntraOpts()
	}
	// Check local Myntra availability before opening an SSH connection, so unsupported OSes or
	// missing Myntra installs stop immediately without touching the server.
	if opt.CheckAvailable != nil {
		if err := opt.CheckAvailable(); err != nil {
			return r.fail(classify(err))
		}
	} else if opt.InboxDir == "" && opt.OpenPair == nil {
		if err := deploy.CheckMyntraAvailable(); err != nil {
			return r.fail(classify(err))
		}
	}

	ctx, cancel := context.WithTimeout(ctx, *timeout)
	defer cancel()
	out := &myntraOut{}
	client, srv, e := r.login(ctx, &l)
	if e != nil {
		out.Error = e
		return r.emit(out, nil)
	}
	defer client.Close()
	out.Server = srv

	opt.Name = pairName
	opt.ClientName = visitor
	opt.SkipVisitor = *noClient
	opt.Report = func(stage string) { r.progress("myntra: %s", stage) }
	res, err := client.PairMyntra(ctx, opt)
	if err != nil {
		out.Error = classify(err)
		return r.emit(out, nil)
	}
	imported := res.ImportedLinks
	out.OK = true
	out.Name = res.DisplayName
	out.ServerID = res.ServerID
	out.ImportedLinks = &imported
	out.PanelAddress = res.PanelAddress
	out.TokenName = res.TokenName
	out.VisitorName = res.VisitorName
	out.VisitorSkipped = opt.SkipVisitor
	out.Previous = newPreviousOut(res.Previous)
	return r.emit(out, func(w io.Writer) {
		fmt.Fprintf(w, "Myntra    added %q (serverId %s, %d link(s) imported)\n", out.Name, out.ServerID, *out.ImportedLinks)
		if out.VisitorSkipped {
			fmt.Fprintf(w, "Panel     %s (token %q)\n", out.PanelAddress, out.TokenName)
			fmt.Fprintln(w, "Visitor   none, as -no-client asked; Myntra was handed no links")
		} else {
			fmt.Fprintf(w, "Panel     %s (token %q, visitor %q)\n", out.PanelAddress, out.TokenName, out.VisitorName)
		}
		printPrevious(w, out.Previous)
	})
}

type passwordOut struct {
	status
	Server        *serverOut `json:"server,omitempty"`
	AdminUser     string     `json:"adminUser,omitempty"`
	AdminPassword string     `json:"adminPassword,omitempty"`
}

func cmdResetPassword(ctx context.Context, args []string, env cliEnv) int {
	r := &reporter{name: "reset-password", env: env}
	fs := newFlagSet(env, "reset-password", "-host HOST [flags]",
		"Gives the panel's admin account a new random password and prints it. Everyone signed in with\n"+
			"the old one is signed out; lines, visitors and traffic stay as they are.")
	var l loginFlags
	l.register(fs)
	if exit, ok := r.parse(fs, args); !ok {
		return exit
	}
	out := &passwordOut{}
	client, srv, e := r.login(ctx, &l)
	if e != nil {
		out.Error = e
		return r.emit(out, nil)
	}
	defer client.Close()
	out.Server = srv
	// Not cut short by Ctrl+C: once the server has a new password, it must be printed.
	resetCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), resetTimeout)
	defer cancel()
	user, password, err := client.ResetAdminPassword(resetCtx)
	if err != nil {
		out.Error = classify(err)
		if out.Error.Code == "error" {
			out.Error.Hint = "a panel older than this deployer may lack the reset; run deploy first, which updates the panel program and leaves the account alone"
		}
		return r.emit(out, nil)
	}
	out.OK, out.AdminUser, out.AdminPassword = true, user, password
	r.progress("the admin password was reset; everyone signed in with the old one is signed out")
	return r.emit(out, func(w io.Writer) {
		fmt.Fprintf(w, "username: %s\npassword: %s\n", user, password)
	})
}

type tunnelOut struct {
	status
	Server *serverOut `json:"server,omitempty"`
	// URL opens the panel through the tunnel; only programs on this computer can reach it.
	URL string `json:"url,omitempty"`
}

func cmdTunnel(ctx context.Context, args []string, env cliEnv) int {
	r := &reporter{name: "tunnel", env: env}
	fs := newFlagSet(env, "tunnel", "-host HOST [flags]",
		"Forwards a port on 127.0.0.1 of this computer to the panel, which listens only on the server's\n"+
			"own loopback, and prints its address. Runs until stopped with Ctrl+C or a signal.")
	var l loginFlags
	l.register(fs)
	if exit, ok := r.parse(fs, args); !ok {
		return exit
	}
	out := &tunnelOut{}
	client, srv, e := r.login(ctx, &l)
	if e != nil {
		out.Error = e
		return r.emit(out, nil)
	}
	defer client.Close()
	out.Server = srv
	f, err := client.Forward(deploy.PanelAddr)
	if err != nil {
		out.Error = classify(err)
		return r.emit(out, nil)
	}
	defer f.Close()
	out.OK, out.URL = true, "http://"+f.Addr()+"/"
	r.emit(out, func(w io.Writer) { fmt.Fprintf(w, "Panel     %s\n", out.URL) })
	r.progress("the tunnel stays open until this program is stopped")

	dropped := make(chan error, 1)
	go func() { dropped <- client.Wait() }()
	select {
	case <-ctx.Done():
		return 0
	case err := <-dropped:
		msg := "the SSH connection to the server closed"
		if err != nil {
			msg += ": " + err.Error()
		}
		return r.emit(&tunnelOut{status: status{Error: &cliError{Code: "disconnected", Message: msg, Hint: "run tunnel again"}}}, nil)
	}
}

type forgetOut struct {
	status
	// Forgot is the host:port whose key was dropped.
	Forgot string `json:"forgot,omitempty"`
}

func cmdForgetHost(_ context.Context, args []string, env cliEnv) int {
	r := &reporter{name: "forget-host", env: env}
	fs := newFlagSet(env, "forget-host", "-host HOST [-port PORT]",
		"Forgets the host key remembered for the server, so the next connection trusts whatever key it\n"+
			"presents. Only do this when you know why the key changed, for example after a reinstall.")
	var l loginFlags
	l.registerAddress(fs)
	if exit, ok := r.parse(fs, args); !ok {
		return exit
	}
	host, port, e := l.address()
	if e != nil {
		return r.fail(e)
	}
	kh, e := l.store(env)
	if e != nil {
		return r.fail(e)
	}
	addr := deploy.Target{Host: host, Port: port}.Addr()
	if err := kh.Forget(addr); err != nil {
		return r.fail(&cliError{Code: "error", Message: err.Error()})
	}
	out := &forgetOut{status: status{OK: true}, Forgot: addr}
	return r.emit(out, func(w io.Writer) {
		fmt.Fprintf(w, "Forgot the host key of %s; the next connection remembers the key it presents.\n", addr)
	})
}

type versionOut struct {
	status
	Version string `json:"version"`
	// Payload lists the server CPUs this program carries a panel for.
	Payload []string `json:"payload"`
}

func cmdVersion(_ context.Context, args []string, env cliEnv) int {
	r := &reporter{name: "version", env: env}
	fs := newFlagSet(env, "version", "[-json]", "Prints this program's version and the server CPUs it carries a panel for.")
	if exit, ok := r.parse(fs, args); !ok {
		return exit
	}
	pl, err := env.payload("")
	if err != nil {
		return r.fail(&cliError{Code: "error", Message: err.Error()})
	}
	out := &versionOut{status: status{OK: true}, Version: version, Payload: nonNil(pl.archs)}
	return r.emit(out, func(w io.Writer) {
		if len(out.Payload) == 0 {
			fmt.Fprintf(w, "mintyx-deploy %s, without a panel inside: pass -panel-binary or -release-tag to deploy\n", out.Version)
			return
		}
		fmt.Fprintf(w, "mintyx-deploy %s, deploys to linux/%s\n", out.Version, strings.Join(out.Payload, ", linux/"))
	})
}

func cmdHelp(_ context.Context, _ []string, env cliEnv) int {
	fmt.Fprint(env.stdout, helpText)
	return 0
}
