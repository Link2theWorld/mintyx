package hostapps

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Actions a caller may ask for.
const (
	ActionInstall = "install"
	ActionRemove  = "remove"
	ActionStart   = "start"
	ActionStop    = "stop"
	ActionRestart = "restart"
)

// Service states; ServiceNone is an app without a service, or one that is not installed.
const (
	ServiceNone    = ""
	ServiceRunning = "running"
	ServiceStopped = "stopped"
	ServiceFailed  = "failed"
)

// Job states.
const (
	JobRunning = "running"
	JobDone    = "done"
	JobFailed  = "failed"
)

// Reasons the host cannot be managed, as returned by Manager.Unsupported.
const (
	ReasonOS      = "os"
	ReasonRoot    = "root"
	ReasonSystemd = "systemd"
	ReasonApt     = "apt"
)

var (
	ErrUnknownApp  = errors.New("hostapps: no such app")
	ErrUnknownVerb = errors.New("hostapps: no such action")
	ErrBusy        = errors.New("hostapps: another job is still running")
	ErrUnsupported = errors.New("hostapps: this server cannot be managed")
	// ErrState means the action does not fit the app as it is now, e.g. removing what is not installed.
	ErrState = errors.New("hostapps: the app is not in a state that allows this")
)

// PortError reports a port the service would need that something else already holds.
type PortError struct{ Port int }

func (e *PortError) Error() string {
	return "hostapps: port " + strconv.Itoa(e.Port) + " is already in use"
}

// Exec runs one command and returns its combined output.
type Exec func(ctx context.Context, name string, args ...string) ([]byte, error)

type Options struct {
	// Exec replaces real command execution; nil runs the commands on this host.
	Exec Exec
	// Run replaces the execution of the commands whose output is parsed; nil runs them on this host.
	Run Run
	// FileID names the program a path leads to, through its links, as it is now: one put in its
	// place or rewritten gets a new name. ok is false when no program is there. nil reads the disk.
	FileID func(path string) (id string, ok bool)
	// Unsupported says why this host cannot be managed, "" when it can; nil inspects the real host.
	Unsupported func() string
	// PortFree says whether a TCP port can still be bound; nil tries to bind it.
	PortFree func(port int) bool
	// WriteFile puts a catalog file in place unless one is already there, when it returns an
	// error matching fs.ErrExist and changes nothing; nil writes it on this host.
	WriteFile func(path string, data []byte) error
	// Accounts lists the regular accounts other than root; nil reads /etc/passwd.
	Accounts func() []Account
	// FSRoot is where the host's file system is found; "" is /. Tests point it at a directory.
	FSRoot string
	Now    func() time.Time
}

// State is one catalog entry as found on this host. Installed is root's copy, the one the panel
// installs and removes; Others are copies other accounts installed for themselves.
type State struct {
	App       App
	Installed bool
	Version   string
	Service   string
	Others    []Copy
}

// Copy is an AI agent an account other than root installed into its own home.
type Copy struct {
	Account string
	Path    string
	Version string
}

// Job is the one install/remove/service action in flight, or the last one that finished.
type Job struct {
	App    string
	Action string
	// Target is what the action was for within the app, e.g. a Hermes Agent gateway's unit; ""
	// for the app itself.
	Target    string
	State     string
	StartedAt time.Time
	EndedAt   time.Time
	// Error names the step that failed; the commands' own output is in Log.
	Error string
	Log   []string
}

const (
	jobTimeout = 15 * time.Minute
	// vendorJobTimeout is longer: the AI agents' installers fetch, and some build, far more than
	// one apt package.
	vendorJobTimeout = 30 * time.Minute
	maxLogLines      = 200
	maxLineLen       = 400
	// versionTimeout bounds one `--version` check, so a program that hangs cannot hold up the list.
	versionTimeout = 10 * time.Second
	// versionReuse is how long a command's answer to --version stands while its file is unchanged.
	// Listing the apps would otherwise start every agent each time, and Hermes Agent's --version
	// runs git and may check for updates over the network.
	versionReuse = 10 * time.Minute
)

// Manager runs at most one job at a time: apt holds a system-wide lock anyway.
type Manager struct {
	exec        Exec
	runTool     Run
	fileID      func(string) (string, bool)
	unsupported func() string
	portFree    func(int) bool
	writeFile   func(string, []byte) error
	accounts    func() []Account
	fsRoot      string
	now         func() time.Time

	mu   sync.Mutex
	job  *Job
	idle chan struct{}

	versions   versions
	dockerDisk dockerDisk
}

func New(opts Options) *Manager {
	m := &Manager{exec: opts.Exec, runTool: opts.Run, fileID: opts.FileID, unsupported: opts.Unsupported, portFree: opts.PortFree, writeFile: opts.WriteFile, accounts: opts.Accounts, fsRoot: opts.FSRoot, now: opts.Now}
	if m.fsRoot == "" {
		m.fsRoot = "/"
	}
	if m.accounts == nil {
		m.accounts = func() []Account { return readAccounts(m.fsRoot) }
	}
	if m.exec == nil {
		m.exec = runCommand
	}
	if m.runTool == nil {
		m.runTool = runSeparate
	}
	if m.fileID == nil {
		m.fileID = fileID
	}
	if m.unsupported == nil {
		m.unsupported = sync.OnceValue(inspectHost)
	}
	if m.portFree == nil {
		m.portFree = canBind
	}
	if m.writeFile == nil {
		m.writeFile = writeFile
	}
	if m.now == nil {
		m.now = time.Now
	}
	return m
}

// Unsupported is "" when apps can be managed here, otherwise one of the Reason constants.
func (m *Manager) Unsupported() string { return m.unsupported() }

// List reports every catalog entry. On an unsupported host nothing is inspected.
func (m *Manager) List(ctx context.Context) []State {
	supported := m.Unsupported() == ""
	out := make([]State, 0, len(Catalog))
	for _, a := range Catalog {
		st := State{App: a}
		if supported {
			st = m.inspect(ctx, a)
		}
		out = append(out, st)
	}
	return out
}

// Get reports the catalog entry id as List would, and false for an id not in the catalog.
func (m *Manager) Get(ctx context.Context, id string) (State, bool) {
	for _, a := range Catalog {
		if a.ID != id {
			continue
		}
		if m.Unsupported() != "" {
			return State{App: a}, true
		}
		return m.inspect(ctx, a), true
	}
	return State{}, false
}

// Job returns a copy of the running or most recently finished job, nil when there was none.
func (m *Manager) Job() *Job {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.job == nil {
		return nil
	}
	j := *m.job
	j.Log = append([]string(nil), m.job.Log...)
	return &j
}

// Wait blocks until no job is running.
func (m *Manager) Wait() {
	m.mu.Lock()
	idle := m.idle
	m.mu.Unlock()
	if idle != nil {
		<-idle
	}
}

func (m *Manager) inspect(ctx context.Context, a App) State {
	st := State{App: a}
	if a.Vendor != nil {
		_, st.Version, st.Installed = m.locate(ctx, a.Vendor)
		st.Others = m.copies(ctx, a.Vendor)
		return st
	}
	// Only what is on disk counts: a package removed with its config left behind reports
	// "config-files", and one held back with apt-mark is still "installed".
	out, err := m.exec(ctx, "dpkg-query", "-W", "-f=${db:Status-Status}\n${Version}", "--", a.Packages[0])
	status, version, _ := strings.Cut(string(out), "\n")
	if err != nil || strings.TrimSpace(status) != "installed" {
		return st
	}
	st.Installed = true
	st.Version = strings.TrimSpace(version)
	if len(a.Units) > 0 {
		// is-active exits non-zero for anything but "active"; the word it prints is the answer.
		out, _ := m.exec(ctx, "systemctl", "is-active", a.Units[0])
		switch strings.TrimSpace(string(out)) {
		case "active", "activating", "reloading":
			st.Service = ServiceRunning
		case "failed":
			st.Service = ServiceFailed
		default:
			st.Service = ServiceStopped
		}
	}
	return st
}

// locate finds the first of the app's places that holds its command, however it got there, and
// what the command answers to --version. One that fails to answer counts as not installed:
// installing again repairs it. One still running at the deadline, as Hermes Agent can be while
// it checks for updates on a slow network, is installed; its version is not known.
func (m *Manager) locate(ctx context.Context, v *Vendor) (path, version string, ok bool) {
	for _, p := range v.places() {
		file, ok := m.fileID(p)
		if !ok {
			continue
		}
		if version, ok := m.versionOf(ctx, p, file, []string{p, "--version"}); ok {
			return p, version, true
		}
	}
	return "", "", false
}

// copies finds the agent in the homes of the other accounts, asking each copy for its version as
// the account that owns it. The accounts are asked side by side: one agent's --version can take
// all of versionTimeout.
func (m *Manager) copies(ctx context.Context, v *Vendor) []Copy {
	if len(v.InHome) == 0 {
		return nil
	}
	accounts := m.accounts()
	found := make([]*Copy, len(accounts))
	var wg sync.WaitGroup
	for i, acct := range accounts {
		wg.Go(func() {
			for _, rel := range v.InHome {
				p := acct.Home + "/" + rel
				file, ok := m.fileID(p)
				if !ok {
					continue
				}
				if version, ok := m.versionOf(ctx, p, file, asAccount(acct, nil, p, "--version")); ok {
					found[i] = &Copy{Account: acct.Name, Path: p, Version: version}
					return
				}
			}
		})
	}
	wg.Wait()
	var out []Copy
	for _, c := range found {
		if c != nil {
			out = append(out, *c)
		}
	}
	return out
}

// versionOf runs argv, which asks the program at path for its version. One that fails to answer
// is not there; one still running at the deadline is, its version unknown.
func (m *Manager) versionOf(ctx context.Context, path, file string, argv []string) (string, bool) {
	if version, ok := m.versions.recall(path, file, m.now()); ok {
		return version, true
	}
	check, cancel := context.WithTimeout(ctx, versionTimeout)
	out, err := m.exec(check, argv[0], argv[1:]...)
	slow := errors.Is(check.Err(), context.DeadlineExceeded) && ctx.Err() == nil
	cancel()
	switch {
	case err == nil:
		version := parseVersion(out)
		m.versions.remember(path, file, version, m.now())
		return version, true
	case slow:
		return "", true
	}
	return "", false
}

// versions remembers what each command answered to --version, and from which file. It has a
// lock of its own: reserve inspects the app while it holds the manager's.
type versions struct {
	mu   sync.Mutex
	seen map[string]answer // path -> its last answer
}

type answer struct {
	file, version string
	at            time.Time
}

func (v *versions) recall(path, file string, now time.Time) (string, bool) {
	v.mu.Lock()
	defer v.mu.Unlock()
	a, ok := v.seen[path]
	if !ok || a.file != file || now.Sub(a.at) >= versionReuse {
		return "", false
	}
	return a.version, true
}

func (v *versions) remember(path, file, version string, now time.Time) {
	v.mu.Lock()
	defer v.mu.Unlock()
	if v.seen == nil {
		v.seen = map[string]answer{}
	}
	v.seen[path] = answer{file: file, version: version, at: now}
}

// succeeds runs a quick check such as `npm --version`.
func (m *Manager) succeeds(ctx context.Context, argv []string) bool {
	ctx, cancel := context.WithTimeout(ctx, versionTimeout)
	defer cancel()
	_, err := m.exec(ctx, argv[0], argv[1:]...)
	return err == nil
}

// versionPattern finds the version in what a program prints for --version, e.g.
// "2.1.211 (Claude Code)", "codex-cli 0.175.0", "Hermes Agent v0.21.5 (2026.9.24)".
var versionPattern = regexp.MustCompile(`\d+(?:\.\d+)+(?:[-+][0-9A-Za-z.]+)*`)

// parseVersion takes the first thing that looks like a version. Failing that it keeps the
// first line, cut short, rather than show nothing.
func parseVersion(out []byte) string {
	first := ""
	for line := range strings.Lines(string(out)) {
		if v := versionPattern.FindString(line); v != "" {
			return v
		}
		if first == "" {
			first = strings.TrimSpace(line)
		}
	}
	if r := []rune(first); len(r) > 40 {
		first = string(r[:40]) + "…"
	}
	return first
}

type step struct {
	argv []string
	// file, when set instead of argv, is written in place.
	file *File
	// optional steps only prepare the ground; their failure is logged and the job goes on.
	optional bool
	// unless is a check: when it succeeds, the step is not needed and is skipped.
	unless []string
}

var aptLockWait = []string{"-o", "DPkg::Lock::Timeout=120"}

func apt(args ...string) []string {
	return append(append([]string{"apt-get"}, aptLockWait...), args...)
}

// aptInstall installs packages from the sources the server already has.
func aptInstall(packages []string) []step {
	return []step{
		// Finishes an install that an earlier panel restart cut short, which would block apt.
		{argv: []string{"dpkg", "--configure", "-a"}, optional: true},
		// One broken third-party source should not stop an install the existing lists can serve.
		{argv: apt("update"), optional: true},
		// --no-remove: apt may not take a conflicting package away to make room, e.g. a
		// running Docker CE for docker.io. The install fails and says so instead.
		{argv: apt(append([]string{"install", "--no-remove", "-y"}, packages...)...)},
	}
}

func plan(a App, action string) []step {
	if a.Vendor != nil {
		return vendorPlan(a.Vendor, action)
	}
	enable := append([]string{"systemctl", "enable", "--now"}, a.Units...)
	disable := append([]string{"systemctl", "disable", "--now"}, a.Units...)
	switch action {
	case ActionInstall:
		var steps []step
		for _, f := range a.Files {
			steps = append(steps, step{file: &f})
		}
		steps = append(steps, aptInstall(slices.Concat(a.Packages, a.With))...)
		if len(a.Units) > 0 {
			steps = append(steps, step{argv: enable})
		}
		return steps
	case ActionRemove:
		var steps []step
		if len(a.Units) > 0 {
			steps = append(steps, step{argv: disable, optional: true})
		}
		return append(steps, step{argv: apt(append(append([]string{"remove", "-y"}, a.Packages...), a.RemoveToo...)...)})
	case ActionStart:
		return []step{{argv: enable}}
	case ActionStop:
		return []step{{argv: disable}}
	case ActionRestart:
		return []step{{argv: []string{"systemctl", "restart", a.Units[0]}}}
	}
	return nil
}

// vendorPlan runs the maker's own commands. Only install and remove reach it: an app without
// units cannot be started or stopped.
func vendorPlan(v *Vendor, action string) []step {
	var steps []step
	link := linkDir + "/" + v.Command
	switch action {
	case ActionInstall:
		steps = aptInstall(v.Needs)
		if v.NeedsFor != "" {
			steps[len(steps)-1].unless = []string{v.NeedsFor, "--version"}
		}
		for _, argv := range v.Install {
			steps = append(steps, step{argv: argv})
		}
		if v.Home != "" {
			steps = append(steps, step{argv: []string{"ln", "-sfn", v.Home, link}})
		}
		// The check the makers' pages end with. An installer can finish without leaving a program
		// that runs, and the command is looked up on commandPath, which is root's default PATH.
		steps = append(steps, step{argv: []string{v.Command, "--version"}})
	case ActionRemove:
		for _, argv := range v.Remove {
			steps = append(steps, step{argv: argv})
		}
		if v.Home != "" {
			// Only the link the install made: a command put there some other way is not the panel's.
			steps = append(steps, step{argv: []string{"find", linkDir, "-maxdepth", "1", "-name", v.Command, "-lname", v.Home, "-delete"}})
		}
	}
	return steps
}

// Begin reserves the job, calls accepted if set, then starts the action in the background.
// Neither callback runs under the manager lock. done receives the finished job.
func (m *Manager) Begin(ctx context.Context, appID, action string, accepted func(), done func(Job)) error {
	run, err := m.reserve(ctx, appID, action, done)
	if err != nil {
		return err
	}
	if accepted != nil {
		accepted()
	}
	go run()
	return nil
}

func (m *Manager) reserve(ctx context.Context, appID, action string, done func(Job)) (func(), error) {
	a, ok := find(appID)
	if !ok {
		return nil, ErrUnknownApp
	}
	switch action {
	case ActionInstall, ActionRemove, ActionStart, ActionStop, ActionRestart:
	default:
		return nil, ErrUnknownVerb
	}
	if m.Unsupported() != "" {
		return nil, ErrUnsupported
	}

	m.mu.Lock()
	defer m.mu.Unlock()
	if m.job != nil && m.job.State == JobRunning {
		return nil, ErrBusy
	}
	st := m.inspect(ctx, a)
	switch action {
	case ActionInstall:
		if st.Installed {
			return nil, ErrState
		}
		for _, p := range a.Ports {
			if !m.portFree(p) {
				return nil, &PortError{Port: p}
			}
		}
	case ActionRemove:
		if !st.Installed {
			return nil, ErrState
		}
	default:
		if !st.Installed || len(a.Units) == 0 {
			return nil, ErrState
		}
	}

	job := &Job{App: a.ID, Action: action, State: JobRunning, StartedAt: m.now()}
	idle := make(chan struct{})
	m.job, m.idle = job, idle
	return func() { m.run(job, a, plan(a, action), idle, done) }, nil
}

// run is detached from the request that started it: closing the browser tab must not kill apt.
func (m *Manager) run(job *Job, a App, steps []step, idle chan struct{}, done func(Job)) {
	timeout := jobTimeout
	if a.Vendor != nil {
		timeout = vendorJobTimeout
	}
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	failed := ""
	for _, s := range steps {
		if s.unless != nil && m.succeeds(ctx, s.unless) {
			m.mu.Lock()
			job.Log = appendLog(job.Log, "- "+s.unless[0]+" is already there, so this is skipped: "+strings.Join(s.argv, " "))
			m.mu.Unlock()
			continue
		}
		argv := s.argv
		var out []byte
		var err error
		if s.file != nil {
			argv = []string{"write", s.file.Path}
			err = m.writeFile(s.file.Path, []byte(s.file.Text))
			if errors.Is(err, fs.ErrExist) {
				// Left by an earlier install and perhaps edited since: the user's now.
				m.mu.Lock()
				job.Log = appendLog(job.Log, "- "+s.file.Path+" is already there, so it is kept")
				m.mu.Unlock()
				continue
			}
		} else {
			out, err = m.exec(ctx, argv[0], argv[1:]...)
		}
		m.mu.Lock()
		job.Log = appendLog(job.Log, "$ "+strings.Join(argv, " "))
		for line := range strings.Lines(string(out)) {
			// dpkg redraws its progress with carriage returns; only what ends up on screen is kept.
			line = strings.TrimRight(line, "\r\n")
			if i := strings.LastIndexByte(line, '\r'); i >= 0 {
				line = line[i+1:]
			}
			if strings.TrimSpace(line) != "" {
				job.Log = appendLog(job.Log, line)
			}
		}
		if err != nil {
			job.Log = appendLog(job.Log, "! "+err.Error())
		}
		m.mu.Unlock()
		if err != nil && !s.optional {
			failed = fmt.Sprintf("%s: %v", commandName(argv), err)
			break
		}
	}
	// The maker's removal only takes the copy its own installer made. One that still answers
	// was put somewhere else, by hand, and is left for the user to remove the way it came.
	if failed == "" && job.Action == ActionRemove && a.Vendor != nil {
		if path, _, ok := m.locate(ctx, a.Vendor); ok {
			m.mu.Lock()
			job.Log = appendLog(job.Log, "! "+path+" still runs: it was installed some other way; remove it the way it was installed")
			m.mu.Unlock()
			failed = a.Vendor.Command + ": still installed at " + path
		}
	}

	m.mu.Lock()
	job.EndedAt = m.now()
	job.State = JobDone
	if failed != "" {
		job.State, job.Error = JobFailed, failed
	}
	final := *job
	final.Log = append([]string(nil), job.Log...)
	m.mu.Unlock()
	if done != nil {
		done(final)
	}
	close(idle)
}

// commandName is the command and its verb without options, e.g. "apt-get install". A command
// with options alone keeps them, e.g. "claude --version".
func commandName(argv []string) string {
	for _, a := range argv[1:] {
		if !strings.HasPrefix(a, "-") && !strings.Contains(a, "=") {
			return argv[0] + " " + a
		}
	}
	return strings.Join(argv, " ")
}

func appendLog(log []string, line string) []string {
	if len(line) > maxLineLen {
		line = line[:maxLineLen] + "…"
	}
	log = append(log, line)
	if len(log) > maxLogLines {
		log = log[len(log)-maxLogLines:]
	}
	return log
}

// A service's PATH often lacks the sbin directories dpkg's maintainer scripts expect.
const commandPath = "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

func commandEnv() []string {
	return append(os.Environ(),
		"PATH="+commandPath,
		// systemd gives a service without User= no HOME. The makers' installers put the AI
		// agents in the home of the user running them, which has to be root's, where root's
		// shell and the catalog look for them.
		"HOME="+rootHome,
		// Package scripts must never wait for an answer nobody can give.
		"DEBIAN_FRONTEND=noninteractive",
		"NEEDRESTART_MODE=a",
		"LC_ALL=C",
	)
}

func runCommand(ctx context.Context, name string, args ...string) ([]byte, error) {
	// Resolve against the PATH the command itself will get, not the service's.
	path, err := lookPath(name)
	if err != nil {
		return nil, fmt.Errorf("%s: %w", name, err)
	}
	cmd := exec.CommandContext(ctx, path, args...)
	cmd.Env = commandEnv()
	return cmd.CombinedOutput()
}

// lookPath finds name on commandPath. A name with a slash is a path and is taken as it is.
// writeFile puts data at path whole, readable by all, unless something is there already: a
// service starting at that moment reads either no file or all of it, and an existing file,
// whoever wrote it, is never replaced.
func writeFile(path string, data []byte) error {
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	f, err := os.CreateTemp(dir, "."+filepath.Base(path)+".*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	if _, err := f.Write(data); err != nil {
		f.Close()
		return err
	}
	if err := f.Chmod(0o644); err != nil {
		f.Close()
		return err
	}
	if err := f.Close(); err != nil {
		return err
	}
	// Unlike a rename, a link fails rather than replace what is at path.
	return os.Link(f.Name(), path)
}

func lookPath(name string) (string, error) {
	if strings.Contains(name, "/") {
		if !isExecutable(name) {
			return "", os.ErrNotExist
		}
		return name, nil
	}
	for dir := range strings.SplitSeq(commandPath, ":") {
		if p := dir + "/" + name; isExecutable(p) {
			return p, nil
		}
	}
	return "", exec.ErrNotFound
}

func isExecutable(path string) bool {
	fi, err := os.Stat(path)
	return err == nil && !fi.IsDir() && fi.Mode()&0o111 != 0
}

// fileID names the program path leads to by where it is, its size and its last change.
func fileID(path string) (string, bool) {
	real, err := filepath.EvalSymlinks(path)
	if err != nil {
		return "", false
	}
	fi, err := os.Stat(real)
	if err != nil || fi.IsDir() || fi.Mode()&0o111 == 0 {
		return "", false
	}
	return fmt.Sprintf("%s %d %d", real, fi.Size(), fi.ModTime().UnixNano()), true
}

func inspectHost() string {
	if runtime.GOOS != "linux" {
		return ReasonOS
	}
	if os.Geteuid() != 0 {
		return ReasonRoot
	}
	if fi, err := os.Stat("/run/systemd/system"); err != nil || !fi.IsDir() {
		return ReasonSystemd
	}
	for _, bin := range []string{"apt-get", "dpkg-query", "systemctl"} {
		if _, err := lookPath(bin); err != nil {
			if bin == "systemctl" {
				return ReasonSystemd
			}
			return ReasonApt
		}
	}
	return ""
}

func canBind(port int) bool {
	l, err := net.Listen("tcp", ":"+strconv.Itoa(port))
	if err != nil {
		return false
	}
	_ = l.Close()
	return true
}
