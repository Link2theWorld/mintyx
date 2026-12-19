package hostapps

import (
	"context"
	"errors"
	"io/fs"
	"maps"
	"net/url"
	"os"
	"path"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"testing"
	"testing/synctest"
	"time"
)

// fakeHost answers the commands the manager runs from a small model of a Debian box.
type fakeHost struct {
	mu        sync.Mutex
	installed map[string]string   // package -> version
	leftover  map[string]bool     // package removed, config files still there
	deps      map[string][]string // package -> what apt installs with it, and removes it with
	active    map[string]bool     // unit -> running
	fail      map[string]error    // "apt-get install" -> error
	ran       []string
	gate      chan struct{} // when set, apt-get install waits for it

	// The files the AI agents' commands deal with.
	links     map[string]string // path -> target
	programs  map[string]string // path -> what it prints for --version
	files     map[string]string // any other file -> its content, e.g. the URL a script came from
	slow      map[string]bool   // program -> its --version is still running at the deadline
	failWrite error             // when set, writing a catalog file fails with it
	checks    int               // --version runs
	// makers do what a maker's installer or removal does, keyed by the script's URL or by the
	// whole command line; a command run as an account is keyed "as <account>: <command line>".
	makers map[string]func(h *fakeHost)

	// What Hermes Agent's side of the panel reads.
	root       string                       // FSRoot
	accounts   []Account                    // the regular accounts
	units      map[string]map[string]string // unit -> what systemctl show prints for it
	oldSystemd bool                         // systemctl show refuses --timestamp=unix
	journal    map[string]string            // unit -> its journal
	agentFail  map[string]string            // "as <account>: <command line>" -> what it prints as it fails
	asRan      []string                     // every runuser command line, whole
}

func newFakeHost() *fakeHost {
	return &fakeHost{
		installed: map[string]string{}, active: map[string]bool{}, fail: map[string]error{},
		links: map[string]string{}, programs: map[string]string{}, files: map[string]string{},
		slow: map[string]bool{}, makers: maps.Clone(makers),
		root: "/nonexistent/mintyx-test", units: map[string]map[string]string{}, journal: map[string]string{}, agentFail: map[string]string{},
	}
}

// makers stand in for the AI agents' installers and removals: what each leaves on disk, as
// their makers' documentation describes it.
var makers = map[string]func(h *fakeHost){
	"https://claude.ai/install.sh": func(h *fakeHost) {
		h.links["/root/.local/bin/claude"] = "/root/.local/share/claude/versions/2.1.211"
		h.programs["/root/.local/share/claude/versions/2.1.211"] = "2.1.211 (Claude Code)\n"
	},
	"npm install -g --engine-strict @openai/codex": func(h *fakeHost) {
		h.links["/usr/local/bin/codex"] = "/usr/local/lib/node_modules/@openai/codex/bin/codex.js"
		h.programs["/usr/local/lib/node_modules/@openai/codex/bin/codex.js"] = "codex-cli 0.175.0\n"
	},
	"npm uninstall -g @openai/codex": func(h *fakeHost) {
		h.remove("/usr/local/bin/codex", false)
		h.remove("/usr/local/lib/node_modules/@openai/codex", true)
	},
	"https://hermes-agent.nousresearch.com/install.sh": func(h *fakeHost) {
		h.links["/root/.local/bin/hermes"] = "/root/.hermes/hermes-agent/.hermes/bin/hermes"
		h.programs["/root/.hermes/hermes-agent/.hermes/bin/hermes"] = "Hermes Agent v0.21.5 (2026.9.24)\nPython: 3.14.0\n"
	},
	"/root/.local/bin/hermes uninstall --yes": func(h *fakeHost) {
		h.remove("/root/.local/bin/hermes", false)
		h.remove("/root/.hermes/hermes-agent", true)
	},
	"https://openclaw.ai/install-cli.sh": func(h *fakeHost) {
		h.programs["/opt/openclaw/bin/openclaw"] = "OpenClaw 2026.11.30 (3f2c1a9)\n"
		h.files["/opt/openclaw/tools/node-v24.22.1/bin/node"] = ""
	},
}

// commandDirs is root's default PATH, as the manager's commandPath.
var commandDirs = strings.Split(commandPath, ":")

// program follows file's links to the program they lead to.
func (h *fakeHost) program(file string) (string, bool) {
	for range 8 {
		if _, ok := h.programs[file]; ok {
			return file, true
		}
		target, ok := h.links[file]
		if !ok {
			break
		}
		file = target
	}
	return "", false
}

// version runs file --version: it answers if file leads, through links, to a program.
func (h *fakeHost) version(file string) ([]byte, error) {
	if p, ok := h.program(file); ok {
		return []byte(h.programs[p]), nil
	}
	return nil, errors.New("no such file or directory")
}

// fileID names the program file leads to as it is now: an update changes what it prints.
func (h *fakeHost) fileID(file string) (string, bool) {
	h.mu.Lock()
	defer h.mu.Unlock()
	p, ok := h.program(file)
	return p + " " + h.programs[p], ok
}

// remove deletes file and, with all, everything under it.
func (h *fakeHost) remove(file string, all bool) {
	for _, m := range []map[string]string{h.links, h.programs, h.files} {
		for p := range m {
			if p == file || all && strings.HasPrefix(p, file+"/") {
				delete(m, p)
			}
		}
	}
}

func (h *fakeHost) exec(ctx context.Context, name string, args ...string) ([]byte, error) {
	h.mu.Lock()
	gate := h.gate
	p, _ := h.program(name)
	slow := h.slow[p] && slices.Equal(args, []string{"--version"})
	h.mu.Unlock()
	if slow {
		<-ctx.Done()
		return nil, ctx.Err()
	}
	if gate != nil && name == "apt-get" && slices.Contains(args, "install") {
		<-gate
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	line := name + " " + strings.Join(args, " ")
	if name == "runuser" {
		return h.runAs(args)
	}
	// Checking where an AI agent's command is: not a change, so not recorded.
	if strings.HasPrefix(name, "/") && slices.Equal(args, []string{"--version"}) {
		h.checks++
		return h.version(name)
	}
	switch name {
	case "dpkg-query":
		if !slices.Contains(args, "-f=${db:Status-Status}\n${Version}") {
			return nil, errors.New("unexpected dpkg-query format")
		}
		pkg := args[len(args)-1]
		if h.leftover[pkg] {
			return []byte("config-files\n1.0-1"), nil
		}
		v, ok := h.installed[pkg]
		if !ok {
			return []byte("dpkg-query: no packages found"), errors.New("exit status 1")
		}
		return []byte("installed\n" + v), nil
	case "journalctl":
		return []byte(h.journal[args[1]]), nil
	case "systemctl":
		if args[0] == "show" {
			return h.show(args[1:])
		}
		if args[0] == "is-active" {
			if h.active[args[1]] {
				return []byte("active\n"), nil
			}
			return []byte("inactive\n"), errors.New("exit status 3")
		}
	}
	h.ran = append(h.ran, line)
	if err := h.fail[commandName(append([]string{name}, args...))]; err != nil {
		return []byte("(Reading database ... 5%\r(Reading database ... 100%\rE: something broke\r\n"), err
	}
	switch {
	case name == "apt-get" && slices.Contains(args, "install"):
		for _, p := range args[slices.Index(args, "-y")+1:] {
			h.installed[p] = "1.0-1"
			for _, d := range h.deps[p] {
				h.installed[d] = "1.0-1"
			}
		}
	case name == "apt-get" && slices.Contains(args, "remove"):
		for _, p := range args[slices.Index(args, "-y")+1:] {
			delete(h.installed, p)
			// apt takes away whatever depends on a package it removes, never what it depends on.
			for dependent, needs := range h.deps {
				if slices.Contains(needs, p) {
					delete(h.installed, dependent)
				}
			}
		}
	case name == "systemctl" && (args[0] == "enable" || args[0] == "disable"):
		for _, u := range args[2:] {
			h.active[u] = args[0] == "enable"
		}
	case slices.Equal(args, []string{"--version"}):
		for _, dir := range commandDirs {
			if out, err := h.version(dir + "/" + name); err == nil {
				return out, nil
			}
		}
		return nil, errors.New(name + ": executable file not found in $PATH")
	case name == "curl":
		src := args[slices.IndexFunc(args, func(a string) bool { return strings.HasPrefix(a, "https://") })]
		h.files[args[slices.Index(args, "-o")+1]] = src
	case name == "bash":
		src, ok := h.files[args[0]]
		if !ok {
			return []byte("bash: " + args[0] + ": No such file or directory\n"), errors.New("exit status 127")
		}
		if do := h.makers[src]; do != nil {
			do(h)
		}
	case name == "rm":
		for _, p := range args[1:] {
			h.remove(p, args[0] == "-rf")
		}
	case name == "ln" && args[0] == "-sfn":
		h.remove(args[2], false)
		h.links[args[2]] = args[1]
	case name == "find":
		// find DIR -maxdepth 1 -name NAME -lname TARGET -delete
		if p := args[0] + "/" + args[4]; h.links[p] == args[6] && args[7] == "-delete" {
			delete(h.links, p)
		}
	default:
		if _, err := h.version(name); strings.HasPrefix(name, "/") && err != nil {
			return nil, err
		}
		if do := h.makers[line]; do != nil {
			do(h)
		}
	}
	return nil, nil
}

// runAs is runuser -u ACCOUNT -- env -i NAME=VALUE... PROGRAM ARGS...: a version check answers
// as a check run by root does; any other command is recorded, and fails or acts as set up.
func (h *fakeHost) runAs(args []string) ([]byte, error) {
	h.asRan = append(h.asRan, "runuser "+strings.Join(args, " "))
	if len(args) < 6 || args[0] != "-u" || args[2] != "--" || args[3] != "env" || args[4] != "-i" {
		return nil, errors.New("unexpected runuser command")
	}
	i := 5
	for i < len(args) && strings.Contains(args[i], "=") && !strings.HasPrefix(args[i], "/") {
		i++
	}
	prog, rest := args[i], args[i+1:]
	if slices.Equal(rest, []string{"--version"}) {
		h.checks++
		return h.version(prog)
	}
	line := "as " + args[1] + ": " + prog + " " + strings.Join(rest, " ")
	h.ran = append(h.ran, line)
	if out, ok := h.agentFail[line]; ok {
		return []byte(out), errors.New("exit status 1")
	}
	if do := h.makers[line]; do != nil {
		do(h)
	}
	return nil, nil
}

// show is systemctl show -p ... [--timestamp=unix] UNIT...
func (h *fakeHost) show(args []string) ([]byte, error) {
	unix := slices.Contains(args, "--timestamp=unix")
	if unix && h.oldSystemd {
		return []byte("systemctl: unrecognized option '--timestamp=unix'\n"), errors.New("exit status 1")
	}
	var blocks []string
	for _, a := range args {
		if !strings.HasSuffix(a, ".service") || slices.Contains([]string{"-p"}, a) {
			continue
		}
		props := h.units[a]
		b := "Id=" + a + "\nDescription=" + props["Description"] + "\nActiveState=" + props["ActiveState"] + "\nUnitFileState=" + props["UnitFileState"] + "\n"
		if unix {
			b += "ActiveEnterTimestamp=" + props["ActiveEnterTimestamp"] + "\n"
		} else {
			b += "ActiveEnterTimestamp=Mon 2026-12-14 14:21:37 UTC\n"
		}
		blocks = append(blocks, b)
	}
	return []byte(strings.Join(blocks, "\n")), nil
}

// writeFile puts a catalog file in files, as the manager's own writeFile puts it on disk.
func (h *fakeHost) writeFile(path string, data []byte) error {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.ran = append(h.ran, "write "+path)
	if h.failWrite != nil {
		return h.failWrite
	}
	if _, ok := h.files[path]; ok {
		return &os.PathError{Op: "link", Path: path, Err: fs.ErrExist}
	}
	h.files[path] = string(data)
	return nil
}

func (h *fakeHost) commands() []string {
	h.mu.Lock()
	defer h.mu.Unlock()
	return slices.Clone(h.ran)
}

func newManager(h *fakeHost, busyPorts ...int) *Manager {
	return New(Options{
		Exec:        h.exec,
		FileID:      h.fileID,
		Unsupported: func() string { return "" },
		PortFree:    func(p int) bool { return !slices.Contains(busyPorts, p) },
		WriteFile:   h.writeFile,
		Accounts:    func() []Account { return h.accounts },
		FSRoot:      h.root,
	})
}

func stateOf(t *testing.T, m *Manager, id string) State {
	t.Helper()
	for _, s := range m.List(context.Background()) {
		if s.App.ID == id {
			return s
		}
	}
	t.Fatalf("no %s in the list", id)
	return State{}
}

func TestInstallThenRemove(t *testing.T) {
	h := newFakeHost()
	m := newManager(h)
	ctx := context.Background()

	var finished Job
	if err := m.Begin(ctx, "docker", ActionInstall, nil, func(j Job) { finished = j }); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	if finished.State != JobDone || finished.App != "docker" || finished.Action != ActionInstall {
		t.Fatalf("finished job = %+v", finished)
	}
	want := []string{
		"dpkg --configure -a",
		"apt-get -o DPkg::Lock::Timeout=120 update",
		"apt-get -o DPkg::Lock::Timeout=120 install --no-remove -y docker.io",
		"systemctl enable --now docker.service docker.socket",
	}
	if got := h.commands(); !slices.Equal(got, want) {
		t.Fatalf("install ran\n%q\nwant\n%q", got, want)
	}
	if s := stateOf(t, m, "docker"); !s.Installed || s.Version != "1.0-1" || s.Service != ServiceRunning {
		t.Fatalf("after install: %+v", s)
	}

	if err := m.Begin(ctx, "docker", ActionStop, nil, nil); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	if s := stateOf(t, m, "docker"); s.Service != ServiceStopped {
		t.Fatalf("after stop: %+v", s)
	}

	if err := m.Begin(ctx, "docker", ActionRemove, nil, nil); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	if s := stateOf(t, m, "docker"); s.Installed || s.Service != ServiceNone {
		t.Fatalf("after remove: %+v", s)
	}
}

// Before Debian 13 and Ubuntu 24.04 "nginx" is an empty package that only depends on the real
// ones. Removing it alone left the server installed while the page said it was gone.
func TestRemoveTakesTheProgramBehindAMetapackage(t *testing.T) {
	h := newFakeHost()
	h.deps = map[string][]string{"nginx": {"nginx-core", "nginx-common"}, "nginx-core": {"nginx-common"}}
	m := newManager(h)
	ctx := context.Background()
	if err := m.Begin(ctx, "nginx", ActionInstall, nil, nil); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	if len(h.installed) != 3 {
		t.Fatalf("after install: %v, want nginx, nginx-core and nginx-common", h.installed)
	}
	if err := m.Begin(ctx, "nginx", ActionRemove, nil, nil); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	if j := m.Job(); j.State != JobDone {
		t.Fatalf("remove job = %+v", j)
	}
	if len(h.installed) != 0 {
		t.Fatalf("after remove these are still installed: %v", h.installed)
	}
}

func TestRemovedWithConfigLeftIsNotInstalled(t *testing.T) {
	h := newFakeHost()
	h.leftover = map[string]bool{"nginx": true}
	m := newManager(h)
	if s := stateOf(t, m, "nginx"); s.Installed || s.Version != "" {
		t.Fatalf("nginx with only its config left: %+v", s)
	}
	if err := m.Begin(context.Background(), "nginx", ActionInstall, nil, nil); err != nil {
		t.Fatalf("install over leftover config: %v", err)
	}
	m.Wait()
}

func TestBeginRefusals(t *testing.T) {
	ctx := context.Background()
	h := newFakeHost()
	h.installed["htop"] = "3.4"
	m := newManager(h, 80)

	for _, tc := range []struct {
		name, app, action string
		want              error
	}{
		{"unknown app", "rm -rf /", ActionInstall, ErrUnknownApp},
		{"unknown action", "nginx", "purge", ErrUnknownVerb},
		{"already installed", "htop", ActionInstall, ErrState},
		{"remove what is absent", "nginx", ActionRemove, ErrState},
		{"start what is absent", "nginx", ActionStart, ErrState},
		{"start a plain tool", "htop", ActionStart, ErrState},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if err := m.Begin(ctx, tc.app, tc.action, nil, nil); !errors.Is(err, tc.want) {
				t.Fatalf("err = %v, want %v", err, tc.want)
			}
		})
	}

	var pe *PortError
	if err := m.Begin(ctx, "nginx", ActionInstall, nil, nil); !errors.As(err, &pe) || pe.Port != 80 {
		t.Fatalf("install on a taken port: err = %v", err)
	}
	if ran := h.commands(); len(ran) != 0 {
		t.Fatalf("a refused action still ran %q", ran)
	}
}

func TestOneJobAtATime(t *testing.T) {
	h := newFakeHost()
	h.gate = make(chan struct{})
	m := newManager(h)
	ctx := context.Background()
	if err := m.Begin(ctx, "htop", ActionInstall, nil, nil); err != nil {
		t.Fatal(err)
	}
	if err := m.Begin(ctx, "iperf3", ActionInstall, nil, nil); !errors.Is(err, ErrBusy) {
		t.Fatalf("second job: err = %v, want ErrBusy", err)
	}
	if j := m.Job(); j == nil || j.State != JobRunning || j.App != "htop" {
		t.Fatalf("job while running = %+v", j)
	}
	close(h.gate)
	m.Wait()
	if err := m.Begin(ctx, "iperf3", ActionInstall, nil, nil); err != nil {
		t.Fatal(err)
	}
	m.Wait()
}

func TestBeginWaitsForAcceptanceBeforeRunningAction(t *testing.T) {
	for _, action := range []string{ActionInstall, ActionRemove} {
		t.Run(action, func(t *testing.T) {
			synctest.Test(t, func(t *testing.T) {
				h := newFakeHost()
				if action == ActionRemove {
					h.installed["htop"] = "1.0-1"
				}
				h.fail["apt-get "+action] = errors.New("exit status 100")
				m := newManager(h)
				accepting, accepted := make(chan struct{}), make(chan struct{})
				result, finished := make(chan error, 1), make(chan Job, 1)
				go func() {
					result <- m.Begin(t.Context(), "htop", action, func() {
						close(accepting)
						<-accepted
					}, func(job Job) { finished <- job })
				}()

				select {
				case <-accepting:
				case err := <-result:
					t.Fatalf("Begin returned before acceptance: %v", err)
				}
				synctest.Wait()
				if commands := h.commands(); len(commands) != 0 {
					t.Errorf("ran commands before acceptance: %q", commands)
				}
				if len(finished) != 0 {
					t.Error("completion callback ran before acceptance")
				}
				if m.mu.TryLock() {
					m.mu.Unlock()
				} else {
					t.Error("manager lock held during acceptance callback")
				}
				close(accepted)
				if err := <-result; err != nil {
					t.Fatal(err)
				}
				if job := <-finished; job.State != JobFailed {
					t.Fatalf("finished job = %+v, want failure", job)
				}
				m.Wait()
			})
		})
	}
}

func TestFailedInstallKeepsTheOutput(t *testing.T) {
	h := newFakeHost()
	// A failing `apt-get update` alone must not stop the install.
	h.fail["apt-get update"] = errors.New("exit status 100")
	h.fail["apt-get install"] = errors.New("exit status 100")
	m := newManager(h)
	var finished Job
	if err := m.Begin(context.Background(), "vnstat", ActionInstall, nil, func(j Job) { finished = j }); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	if finished.State != JobFailed || finished.Error != "apt-get install: exit status 100" {
		t.Fatalf("finished job = %+v", finished)
	}
	if !slices.Contains(finished.Log, "E: something broke") {
		t.Fatalf("log lost the command output: %q", finished.Log)
	}
	if ran := h.commands(); slices.ContainsFunc(ran, func(c string) bool { return strings.HasPrefix(c, "systemctl enable") }) {
		t.Fatalf("service was enabled after a failed install: %q", ran)
	}
	if s := stateOf(t, m, "vnstat"); s.Installed {
		t.Fatalf("vnstat reported installed: %+v", s)
	}
}

func TestUnsupportedHostRunsNothing(t *testing.T) {
	h := newFakeHost()
	m := New(Options{Exec: h.exec, Unsupported: func() string { return ReasonRoot }})
	if got := m.List(context.Background()); len(got) != len(Catalog) {
		t.Fatalf("list has %d entries, want the whole catalog (%d)", len(got), len(Catalog))
	}
	if err := m.Begin(context.Background(), "htop", ActionInstall, nil, nil); !errors.Is(err, ErrUnsupported) {
		t.Fatalf("err = %v, want ErrUnsupported", err)
	}
	if ran := h.commands(); len(ran) != 0 {
		t.Fatalf("commands ran on an unsupported host: %q", ran)
	}
}

// fail2ban's settings go in before the package, whose own start then reads them, and stay
// with python3-systemd when it is removed.
func TestFail2banInstallThenRemove(t *testing.T) {
	h := newFakeHost()
	m := newManager(h)
	ctx := context.Background()
	const jail = "/etc/fail2ban/jail.d/mintyx.local"

	if err := m.Begin(ctx, "fail2ban", ActionInstall, nil, nil); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	if j := m.Job(); j.State != JobDone || !slices.Contains(j.Log, "$ write "+jail) {
		t.Fatalf("install job = %+v", j)
	}
	want := []string{
		"write " + jail,
		"dpkg --configure -a",
		"apt-get -o DPkg::Lock::Timeout=120 update",
		"apt-get -o DPkg::Lock::Timeout=120 install --no-remove -y fail2ban python3-systemd iptables",
		"systemctl enable --now fail2ban.service",
	}
	if got := h.commands(); !slices.Equal(got, want) {
		t.Fatalf("install ran\n%q\nwant\n%q", got, want)
	}
	// The ban runs iptables, which the install brought along.
	text := h.files[jail]
	for _, line := range []string{"\n[sshd]\nenabled = true\n", "\nbackend = systemd\n", "\nbanaction = iptables-multiport\n"} {
		if !strings.Contains(text, line) {
			t.Fatalf("%s holds %q, without %q", jail, text, line)
		}
	}
	if s := stateOf(t, m, "fail2ban"); !s.Installed || s.Service != ServiceRunning {
		t.Fatalf("after install: %+v", s)
	}

	h.ran = nil
	if err := m.Begin(ctx, "fail2ban", ActionRemove, nil, nil); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	want = []string{
		"systemctl disable --now fail2ban.service",
		"apt-get -o DPkg::Lock::Timeout=120 remove -y fail2ban",
	}
	if got := h.commands(); !slices.Equal(got, want) {
		t.Fatalf("remove ran\n%q\nwant\n%q", got, want)
	}
	for _, p := range []string{"python3-systemd", "iptables"} {
		if _, ok := h.installed[p]; !ok {
			t.Errorf("the removal took %s, which something else may use", p)
		}
	}
	if _, ok := h.files[jail]; !ok {
		t.Errorf("the removal took %s; apt leaves a package's settings", jail)
	}
}

// The settings an earlier install left, which the user may have changed since, outlast removing
// fail2ban and installing it again.
func TestReinstallKeepsTheSettingsFile(t *testing.T) {
	h := newFakeHost()
	m := newManager(h)
	ctx := context.Background()
	const jail = "/etc/fail2ban/jail.d/mintyx.local"
	edited := "[sshd]\nenabled = true\nbackend = systemd\nbanaction = iptables-multiport\nport = 2222\n"
	h.files[jail] = edited

	if err := m.Begin(ctx, "fail2ban", ActionInstall, nil, nil); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	j := m.Job()
	if j.State != JobDone || !slices.Contains(j.Log, "- "+jail+" is already there, so it is kept") || slices.Contains(j.Log, "$ write "+jail) {
		t.Fatalf("install job = %+v", j)
	}
	if h.files[jail] != edited {
		t.Fatalf("%s now holds %q", jail, h.files[jail])
	}
	if s := stateOf(t, m, "fail2ban"); !s.Installed || s.Service != ServiceRunning {
		t.Fatalf("after install: %+v", s)
	}
}

// A file that cannot be written stops the install before apt runs, and the job says which.
func TestFailedWriteStopsTheInstall(t *testing.T) {
	h := newFakeHost()
	h.failWrite = errors.New("read-only file system")
	m := newManager(h)
	if err := m.Begin(context.Background(), "fail2ban", ActionInstall, nil, nil); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	j := m.Job()
	if j.State != JobFailed || j.Error != "write /etc/fail2ban/jail.d/mintyx.local: read-only file system" {
		t.Fatalf("job = %+v", j)
	}
	if got := h.commands(); len(got) != 1 {
		t.Fatalf("ran %q after the write failed", got)
	}
	if s := stateOf(t, m, "fail2ban"); s.Installed {
		t.Fatalf("state = %+v", s)
	}
}

func TestWriteFile(t *testing.T) {
	dir := t.TempDir()
	file := filepath.Join(dir, "jail.d", "mintyx.local")
	const text = "[sshd]\nbackend = systemd\n"
	if err := writeFile(file, []byte(text)); err != nil {
		t.Fatal(err)
	}
	// A second write finds the first and leaves it.
	if err := writeFile(file, []byte("[sshd]\n")); !errors.Is(err, fs.ErrExist) {
		t.Fatalf("writing over it: %v, want fs.ErrExist", err)
	}
	if got, err := os.ReadFile(file); err != nil || string(got) != text {
		t.Fatalf("read back %q, %v; want %q", got, err, text)
	}
	if fi, err := os.Stat(file); err != nil || fi.Mode().Perm() != 0o644 {
		t.Fatalf("mode = %v, %v", fi.Mode(), err)
	}
	// Nothing is left beside it, where fail2ban might read it.
	if entries, _ := os.ReadDir(filepath.Dir(file)); len(entries) != 1 {
		t.Fatalf("jail.d holds %v", entries)
	}
}

func TestCatalogIsWellFormed(t *testing.T) {
	seen := map[string]bool{}
	unsafe := func(s string) bool { return strings.HasPrefix(s, "-") || strings.ContainsAny(s, " \t\n;&|$`'\"\\/") }
	for _, a := range Catalog {
		// An app comes either from apt or from its maker, never both.
		if a.ID == "" || seen[a.ID] || (len(a.Packages) == 0) == (a.Vendor == nil) {
			t.Errorf("bad catalog entry %+v", a)
		}
		seen[a.ID] = true
		// These strings become arguments of commands run as root.
		for _, s := range slices.Concat(a.Packages, a.RemoveToo, a.With, a.Units) {
			if unsafe(s) {
				t.Errorf("%s: unsafe package or unit name %q", a.ID, s)
			}
		}
		for _, f := range a.Files {
			// Settings, under /etc, each a whole file of lines.
			if !path.IsAbs(f.Path) || path.Clean(f.Path) != f.Path || !strings.HasPrefix(f.Path, "/etc/") || !strings.HasSuffix(f.Text, "\n") {
				t.Errorf("%s: bad file %+v", a.ID, f)
			}
		}
		// The terminal runs it in a shell: a plain command and its arguments.
		if a.Terminal != "" && (strings.HasPrefix(a.Terminal, "-") || strings.ContainsAny(a.Terminal, "\t\n;&|$`'\"\\<>(){}*?")) {
			t.Errorf("%s: unsafe terminal command %q", a.ID, a.Terminal)
		}
		v := a.Vendor
		if v == nil {
			continue
		}
		if a.Category != CategoryAI || len(a.Units) > 0 || len(a.Ports) > 0 || len(a.With) > 0 || len(a.Files) > 0 || a.Terminal != "" ||
			len(v.Install) == 0 || len(v.Remove) == 0 ||
			v.Command == "" || unsafe(v.Command) || v.NeedsFor != "" && unsafe(v.NeedsFor) {
			t.Errorf("%s: an AI agent is a tool with its own install and removal: %+v", a.ID, v)
		}
		for _, s := range v.Needs {
			if unsafe(s) {
				t.Errorf("%s: unsafe package name %q", a.ID, s)
			}
		}
		for _, p := range v.places() {
			if !path.IsAbs(p) || path.Clean(p) != p || path.Base(p) != v.Command {
				t.Errorf("%s: %q is not a clean absolute path to %s", a.ID, p, v.Command)
			}
		}
		for _, argv := range slices.Concat(v.Install, v.Remove) {
			for _, s := range argv {
				if s == "" || strings.ContainsAny(s, "\n\r") {
					t.Errorf("%s: bad argument %q in %q", a.ID, s, argv)
				}
				// Everything the panel downloads comes over HTTPS from a fixed address.
				if u, err := url.Parse(s); err == nil && u.Scheme != "" && (u.Scheme != "https" || u.Host == "") {
					t.Errorf("%s: %q is not an https address", a.ID, s)
				}
			}
		}
	}
}

// aiAgents are the commands each AI agent's install and removal run, and what it leaves.
var aiAgents = []struct {
	id, command, version string
	install, remove      []string
	// setting is a file of the agent's own that a removal leaves alone.
	setting string
}{
	{
		id: "claude-code", command: "claude", version: "2.1.211",
		install: []string{
			"dpkg --configure -a",
			"apt-get -o DPkg::Lock::Timeout=120 update",
			"apt-get -o DPkg::Lock::Timeout=120 install --no-remove -y curl ca-certificates",
			"curl -fsSL --proto =https --tlsv1.2 https://claude.ai/install.sh --create-dirs -o /var/cache/mintyx/claude-code.sh",
			"bash /var/cache/mintyx/claude-code.sh",
			"rm -f /var/cache/mintyx/claude-code.sh",
			"ln -sfn /root/.local/bin/claude /usr/local/bin/claude",
			"claude --version",
		},
		remove: []string{
			"rm -f /root/.local/bin/claude",
			"rm -rf /root/.local/share/claude",
			"find /usr/local/bin -maxdepth 1 -name claude -lname /root/.local/bin/claude -delete",
		},
		setting: "/root/.claude.json",
	},
	{
		id: "codex", command: "codex", version: "0.175.0",
		install: []string{
			"dpkg --configure -a",
			"apt-get -o DPkg::Lock::Timeout=120 update",
			"npm --version",
			"apt-get -o DPkg::Lock::Timeout=120 install --no-remove -y nodejs npm",
			"npm install -g --engine-strict @openai/codex",
			"codex --version",
		},
		remove:  []string{"npm uninstall -g @openai/codex"},
		setting: "/root/.codex/config.toml",
	},
	{
		id: "hermes-agent", command: "hermes", version: "0.21.5",
		install: []string{
			"dpkg --configure -a",
			"apt-get -o DPkg::Lock::Timeout=120 update",
			"apt-get -o DPkg::Lock::Timeout=120 install --no-remove -y git curl ca-certificates libatomic1",
			"curl -fsSL --proto =https --tlsv1.2 https://hermes-agent.nousresearch.com/install.sh --create-dirs -o /var/cache/mintyx/hermes-agent.sh",
			"bash /var/cache/mintyx/hermes-agent.sh --non-interactive",
			"rm -f /var/cache/mintyx/hermes-agent.sh",
			"ln -sfn /root/.local/bin/hermes /usr/local/bin/hermes",
			"hermes --version",
		},
		remove: []string{
			"/root/.local/bin/hermes uninstall --yes",
			"find /usr/local/bin -maxdepth 1 -name hermes -lname /root/.local/bin/hermes -delete",
		},
		setting: "/root/.hermes/config.yaml",
	},
	{
		id: "openclaw", command: "openclaw", version: "2026.11.30",
		install: []string{
			"dpkg --configure -a",
			"apt-get -o DPkg::Lock::Timeout=120 update",
			"apt-get -o DPkg::Lock::Timeout=120 install --no-remove -y git curl ca-certificates",
			"curl -fsSL --proto =https --tlsv1.2 https://openclaw.ai/install-cli.sh --create-dirs -o /var/cache/mintyx/openclaw.sh",
			"bash /var/cache/mintyx/openclaw.sh --prefix /opt/openclaw --no-onboard",
			"rm -f /var/cache/mintyx/openclaw.sh",
			"ln -sfn /opt/openclaw/bin/openclaw /usr/local/bin/openclaw",
			"openclaw --version",
		},
		remove: []string{
			"rm -rf /opt/openclaw",
			"find /usr/local/bin -maxdepth 1 -name openclaw -lname /opt/openclaw/bin/openclaw -delete",
		},
		setting: "/root/.openclaw/openclaw.json",
	},
}

func TestAIAgentInstallThenRemove(t *testing.T) {
	for _, tc := range aiAgents {
		t.Run(tc.id, func(t *testing.T) {
			h := newFakeHost()
			h.files[tc.setting] = "signed in"
			m := newManager(h)
			ctx := context.Background()
			if s := stateOf(t, m, tc.id); s.Installed || s.Version != "" || s.Service != ServiceNone || s.App.Category != CategoryAI {
				t.Fatalf("before install: %+v", s)
			}

			var finished Job
			if err := m.Begin(ctx, tc.id, ActionInstall, nil, func(j Job) { finished = j }); err != nil {
				t.Fatal(err)
			}
			m.Wait()
			if finished.State != JobDone {
				t.Fatalf("install job = %+v", finished)
			}
			if got := h.commands(); !slices.Equal(got, tc.install) {
				t.Fatalf("install ran\n%q\nwant\n%q", got, tc.install)
			}
			// What root's shell runs.
			if out, err := h.version("/usr/local/bin/" + tc.command); err != nil {
				t.Fatalf("%s is not on root's PATH after the install: %v", tc.command, err)
			} else if first, _, _ := strings.Cut(string(out), "\n"); !slices.Contains(finished.Log, first) {
				t.Fatalf("log lacks what the version check printed: %q", finished.Log)
			}
			if s := stateOf(t, m, tc.id); !s.Installed || s.Version != tc.version || s.Service != ServiceNone {
				t.Fatalf("after install: %+v", s)
			}
			for f := range h.files {
				if strings.HasPrefix(f, scriptDir+"/") {
					t.Errorf("installer script %s left behind", f)
				}
			}

			h.mu.Lock()
			h.ran = nil
			h.mu.Unlock()
			if err := m.Begin(ctx, tc.id, ActionRemove, nil, func(j Job) { finished = j }); err != nil {
				t.Fatal(err)
			}
			m.Wait()
			if finished.State != JobDone {
				t.Fatalf("remove job = %+v", finished)
			}
			if got := h.commands(); !slices.Equal(got, tc.remove) {
				t.Fatalf("remove ran\n%q\nwant\n%q", got, tc.remove)
			}
			if s := stateOf(t, m, tc.id); s.Installed || s.Version != "" {
				t.Fatalf("after remove: %+v", s)
			}
			if _, ok := h.links["/usr/local/bin/"+tc.command]; ok {
				t.Errorf("/usr/local/bin/%s is still there", tc.command)
			}
			if h.files[tc.setting] != "signed in" {
				t.Errorf("the removal took %s", tc.setting)
			}
			// Like an apt removal, it leaves what came with the app.
			a, _ := find(tc.id)
			for _, p := range a.Vendor.Needs {
				if _, ok := h.installed[p]; !ok {
					t.Errorf("the removal took %s", p)
				}
			}
		})
	}
}

// What the user installs by hand, the documented way, shows; removing a copy put somewhere the
// panel's removal does not touch fails and says where it is.
func TestAIAgentInstalledByHand(t *testing.T) {
	h := newFakeHost()
	// Claude Code's own installer, run over SSH: no link in /usr/local/bin.
	h.links["/root/.local/bin/claude"] = "/root/.local/share/claude/versions/2.1.300"
	h.programs["/root/.local/share/claude/versions/2.1.300"] = "2.1.300 (Claude Code)\n"
	// Codex's install script rather than npm.
	h.links["/root/.local/bin/codex"] = "/root/.codex/packages/standalone/current/codex"
	h.programs["/root/.codex/packages/standalone/current/codex"] = "codex-cli 0.180.0\n"
	m := newManager(h)
	ctx := context.Background()

	if s := stateOf(t, m, "claude-code"); !s.Installed || s.Version != "2.1.300" {
		t.Fatalf("claude installed by hand: %+v", s)
	}
	if s := stateOf(t, m, "codex"); !s.Installed || s.Version != "0.180.0" {
		t.Fatalf("codex installed by hand: %+v", s)
	}
	if err := m.Begin(ctx, "claude-code", ActionInstall, nil, nil); !errors.Is(err, ErrState) {
		t.Fatalf("installing over it: err = %v, want ErrState", err)
	}

	// Claude Code's documented removal is the one for its own installer.
	if err := m.Begin(ctx, "claude-code", ActionRemove, nil, nil); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	if j := m.Job(); j.State != JobDone {
		t.Fatalf("removing claude: %+v", j)
	}
	if s := stateOf(t, m, "claude-code"); s.Installed {
		t.Fatalf("claude after remove: %+v", s)
	}

	var finished Job
	if err := m.Begin(ctx, "codex", ActionRemove, nil, func(j Job) { finished = j }); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	if finished.State != JobFailed || finished.Error != "codex: still installed at /root/.local/bin/codex" {
		t.Fatalf("removing a codex that npm did not install: %+v", finished)
	}
	if !slices.ContainsFunc(finished.Log, func(l string) bool { return strings.HasPrefix(l, "! /root/.local/bin/codex still runs") }) {
		t.Fatalf("log does not say why: %q", finished.Log)
	}
	if s := stateOf(t, m, "codex"); !s.Installed {
		t.Fatalf("codex the panel did not install was taken: %+v", s)
	}
}

// Listing the apps does not start every agent each time: an answer to --version stands while
// the command's file is unchanged, for a while.
func TestAIAgentVersionIsReused(t *testing.T) {
	h := newFakeHost()
	h.links["/root/.local/bin/claude"] = "/root/.local/share/claude/versions/2.1.300"
	h.programs["/root/.local/share/claude/versions/2.1.300"] = "2.1.300 (Claude Code)\n"
	now := time.Date(2026, 12, 9, 12, 0, 0, 0, time.UTC)
	m := newManager(h)
	m.now = func() time.Time { return now }
	expect := func(installed bool, version string, checks int) {
		t.Helper()
		if s := stateOf(t, m, "claude-code"); s.Installed != installed || s.Version != version {
			t.Fatalf("state = %+v, want installed %v, version %q", s, installed, version)
		}
		if h.checks != checks {
			t.Fatalf("--version ran %d times, want %d", h.checks, checks)
		}
	}

	expect(true, "2.1.300", 1)
	expect(true, "2.1.300", 1)
	// Claude Code updates itself into a new file.
	h.links["/root/.local/bin/claude"] = "/root/.local/share/claude/versions/2.1.301"
	h.programs["/root/.local/share/claude/versions/2.1.301"] = "2.1.301 (Claude Code)\n"
	expect(true, "2.1.301", 2)
	now = now.Add(versionReuse - time.Second)
	expect(true, "2.1.301", 2)
	// Past the limit an unchanged file is asked again, for an update that kept it.
	now = now.Add(time.Second)
	expect(true, "2.1.301", 3)
	// Removed over SSH: it shows at once.
	delete(h.links, "/root/.local/bin/claude")
	expect(false, "", 3)
}

// A command still running at the deadline, as Hermes Agent's --version can be while it checks
// for updates on a slow network, is installed; only its version is not known, and it is asked
// again next time.
func TestAIAgentSlowToAnswerIsInstalled(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		h := newFakeHost()
		program := "/root/.hermes/hermes-agent/.hermes/bin/hermes"
		h.links["/root/.local/bin/hermes"] = program
		h.programs[program] = "Hermes Agent v0.21.5 (2026.9.24)\n"
		h.slow[program] = true
		m := newManager(h)

		start := time.Now()
		if s := stateOf(t, m, "hermes-agent"); !s.Installed || s.Version != "" {
			t.Fatalf("slow to answer: %+v", s)
		}
		if waited := time.Since(start); waited != versionTimeout {
			t.Fatalf("waited %v, want %v", waited, versionTimeout)
		}
		h.slow[program] = false
		if s := stateOf(t, m, "hermes-agent"); !s.Installed || s.Version != "0.21.5" {
			t.Fatalf("answering again: %+v", s)
		}
	})
}

// On disk a program keeps its name until it is replaced or rewritten.
func TestFileID(t *testing.T) {
	dir := t.TempDir()
	write := func(name, content string, mode os.FileMode) string {
		t.Helper()
		p := filepath.Join(dir, name)
		if err := os.WriteFile(p, []byte(content), mode); err != nil {
			t.Fatal(err)
		}
		return p
	}
	link := filepath.Join(dir, "claude")
	if err := os.Symlink(write("2.1.300", "#!/bin/sh\necho 2.1.300\n", 0o755), link); err != nil {
		t.Fatal(err)
	}
	first, ok := fileID(link)
	if again, _ := fileID(link); !ok || again != first {
		t.Fatalf("fileID = %q, %v, then %q", first, ok, again)
	}
	// An update leaves a new file and moves the link.
	if err := os.Remove(link); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(write("2.1.301", "#!/bin/sh\necho 2.1.301\n", 0o755), link); err != nil {
		t.Fatal(err)
	}
	moved, _ := fileID(link)
	if moved == first {
		t.Fatalf("a new file kept the name %q", first)
	}
	write("2.1.301", "#!/bin/sh\necho 2.1.301-patched\n", 0o755)
	if rewritten, _ := fileID(link); rewritten == moved {
		t.Fatalf("a rewritten file kept the name %q", moved)
	}
	for _, p := range []string{write("notes", "", 0o644), dir, filepath.Join(dir, "missing")} {
		if id, ok := fileID(p); ok {
			t.Errorf("%s counts as a program: %q", p, id)
		}
	}
}

// Debian's npm conflicts with NodeSource's Node.js, which brings its own: apt may not try.
func TestAIAgentUsesTheNPMThatIsThere(t *testing.T) {
	h := newFakeHost()
	h.installed["nodejs"] = "22.24.0-1nodesource1"
	h.programs["/usr/bin/npm"] = "10.9.4\n"
	m := newManager(h)
	var finished Job
	if err := m.Begin(context.Background(), "codex", ActionInstall, nil, func(j Job) { finished = j }); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	if finished.State != JobDone {
		t.Fatalf("install job = %+v", finished)
	}
	want := []string{
		"dpkg --configure -a",
		"apt-get -o DPkg::Lock::Timeout=120 update",
		"npm --version",
		"npm install -g --engine-strict @openai/codex",
		"codex --version",
	}
	if got := h.commands(); !slices.Equal(got, want) {
		t.Fatalf("install ran\n%q\nwant\n%q", got, want)
	}
	if !slices.Contains(finished.Log, "- npm is already there, so this is skipped: apt-get -o DPkg::Lock::Timeout=120 install --no-remove -y nodejs npm") {
		t.Fatalf("log does not say apt was left alone: %q", finished.Log)
	}
	if h.installed["nodejs"] != "22.24.0-1nodesource1" || h.installed["npm"] != "" {
		t.Fatalf("apt touched Node.js: %v", h.installed)
	}
}

func TestAIAgentFailedInstall(t *testing.T) {
	t.Run("download", func(t *testing.T) {
		h := newFakeHost()
		h.fail["curl https://claude.ai/install.sh"] = errors.New("exit status 6")
		m := newManager(h)
		var finished Job
		if err := m.Begin(context.Background(), "claude-code", ActionInstall, nil, func(j Job) { finished = j }); err != nil {
			t.Fatal(err)
		}
		m.Wait()
		if finished.State != JobFailed || finished.Error != "curl https://claude.ai/install.sh: exit status 6" {
			t.Fatalf("finished job = %+v", finished)
		}
		if !slices.Contains(finished.Log, "E: something broke") {
			t.Fatalf("log lost the command output: %q", finished.Log)
		}
		if ran := h.commands(); slices.ContainsFunc(ran, func(c string) bool { return strings.HasPrefix(c, "bash ") || strings.HasPrefix(c, "ln ") }) {
			t.Fatalf("went on after the download failed: %q", ran)
		}
		if s := stateOf(t, m, "claude-code"); s.Installed {
			t.Fatalf("reported installed: %+v", s)
		}
	})
	t.Run("installer leaves nothing that runs", func(t *testing.T) {
		h := newFakeHost()
		h.makers["https://openclaw.ai/install-cli.sh"] = func(*fakeHost) {}
		m := newManager(h)
		var finished Job
		if err := m.Begin(context.Background(), "openclaw", ActionInstall, nil, func(j Job) { finished = j }); err != nil {
			t.Fatal(err)
		}
		m.Wait()
		if finished.State != JobFailed || !strings.HasPrefix(finished.Error, "openclaw --version: ") {
			t.Fatalf("finished job = %+v", finished)
		}
		if s := stateOf(t, m, "openclaw"); s.Installed {
			t.Fatalf("reported installed: %+v", s)
		}
	})
	t.Run("node too old", func(t *testing.T) {
		h := newFakeHost()
		h.fail["npm install"] = errors.New("exit status 1")
		m := newManager(h)
		var finished Job
		if err := m.Begin(context.Background(), "codex", ActionInstall, nil, func(j Job) { finished = j }); err != nil {
			t.Fatal(err)
		}
		m.Wait()
		if finished.State != JobFailed || finished.Error != "npm install: exit status 1" {
			t.Fatalf("finished job = %+v", finished)
		}
		if s := stateOf(t, m, "codex"); s.Installed {
			t.Fatalf("reported installed: %+v", s)
		}
	})
}

func TestAIAgentsOnlyInstallAndRemove(t *testing.T) {
	h := newFakeHost()
	h.programs["/usr/local/bin/hermes"] = "Hermes Agent v0.21.5\n"
	m := newManager(h)
	for _, action := range []string{ActionStart, ActionStop, ActionRestart} {
		if err := m.Begin(context.Background(), "hermes-agent", action, nil, nil); !errors.Is(err, ErrState) {
			t.Errorf("%s: err = %v, want ErrState", action, err)
		}
	}
	if err := m.Begin(context.Background(), "openclaw", ActionRemove, nil, nil); !errors.Is(err, ErrState) {
		t.Errorf("removing what is absent: err = %v, want ErrState", err)
	}
	if ran := h.commands(); len(ran) != 0 {
		t.Fatalf("a refused action still ran %q", ran)
	}
}

func TestParseVersion(t *testing.T) {
	for out, want := range map[string]string{
		"2.1.211 (Claude Code)\n":                          "2.1.211",
		"codex-cli 0.175.0\n":                              "0.175.0",
		"codex-cli 0.176.0-alpha.3\n":                      "0.176.0-alpha.3",
		"Hermes Agent v0.21.5 (2026.9.24)\nPython: 3.14\n": "0.21.5",
		"\x1b[1mOpenClaw\x1b[0m 2026.11.30 (3f2c1a9)\n":    "2026.11.30",
		"\n  nightly build\n":                              "nightly build",
		"":                                                 "",
	} {
		if got := parseVersion([]byte(out)); got != want {
			t.Errorf("parseVersion(%q) = %q, want %q", out, got, want)
		}
	}
}
