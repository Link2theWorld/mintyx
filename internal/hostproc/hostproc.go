// Package hostproc lists the processes of the host the panel runs on, from /proc alone, and ends
// one of them.
package hostproc

import (
	"context"
	"errors"
	"io/fs"
	"math"
	"os"
	"path"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
	"unicode"
)

// Roles are the processes End refuses: without them the server, the panel or the way into the
// server is gone.
const (
	RoleNone = ""
	// RoleSystem is process 1, a kernel thread, a program of systemd's own, D-Bus, which systemctl
	// needs, or what holds the server's address on the network.
	RoleSystem = "system"
	RolePanel  = "panel"
	RoleXray   = "xray"
	RoleCaddy  = "caddy"
	RoleSSH    = "ssh"
)

// Process is one process as it was when the list was taken.
type Process struct {
	PID int
	// Started is when it started, in clock ticks since boot. With the PID it names one process: a
	// PID is given out again once its process is gone.
	Started uint64
	Name    string
	Command string
	User    string
	// CPU is the share of one core it used since the reading before, in percent; a process with
	// several threads can use more than 100.
	CPU float64
	// Memory is what it holds in RAM, in bytes, libraries it shares with others included.
	Memory uint64
	Role   string
}

// Own are the PIDs of the panel's own programs, 0 for one that is not running.
type Own struct{ Xray, Caddy int }

var (
	ErrNotFound = errors.New("hostproc: no such process")
	// ErrProtected is a process with a role.
	ErrProtected = errors.New("hostproc: this process may not be ended")
	// ErrOther means the PID now belongs to another process than the one that was listed.
	ErrOther = errors.New("hostproc: another process has this pid now")
)

const (
	// ticksPerSecond is USER_HZ, the unit of the times in /proc, 100 on every architecture the
	// panel is built for whatever the kernel's own tick.
	ticksPerSecond = 100
	// firstGap is how long a list without a usable reading before it waits to take a second one.
	firstGap = 400 * time.Millisecond
	// A reading of between these ages serves as the one before.
	minGap     = time.Second
	maxGap     = 15 * time.Second
	maxCommand = 1000
	// kernelThread is PF_KTHREAD of the flags in /proc/<pid>/stat.
	kernelThread = 0x00200000
)

// Handle holds on to one process, so that a signal cannot reach a later one with the same PID.
type Handle interface {
	Signal(os.Signal) error
	Release() error
}

// Options are for tests; the zero value looks at the real host.
type Options struct {
	// Root is where the host's file system is found; "" is /.
	Root string
	// Self is the panel's own PID; 0 is this process.
	Self int
	Now  func() time.Time
	// Sleep waits for d or until ctx is done.
	Sleep func(ctx context.Context, d time.Duration) error
	// Open takes hold of a process; nil uses os.FindProcess, which holds a pidfd where the kernel
	// has them (Linux 5.4).
	Open func(pid int) (Handle, error)
}

type Reader struct {
	root  string
	self  int
	now   func() time.Time
	sleep func(context.Context, time.Duration) error
	open  func(int) (Handle, error)

	mu   sync.Mutex
	last reading
}

// reading is the CPU time each process had used at one moment.
type reading struct {
	at    time.Time
	ticks map[process]uint64
}

type process struct {
	pid     int
	started uint64
}

func New(o Options) *Reader {
	r := &Reader{root: o.Root, self: o.Self, now: o.Now, sleep: o.Sleep, open: o.Open}
	if r.root == "" {
		r.root = "/"
	}
	if r.self == 0 {
		r.self = os.Getpid()
	}
	if r.now == nil {
		r.now = time.Now
	}
	if r.sleep == nil {
		r.sleep = sleep
	}
	if r.open == nil {
		r.open = func(pid int) (Handle, error) { return os.FindProcess(pid) }
	}
	return r
}

func sleep(ctx context.Context, d time.Duration) error {
	t := time.NewTimer(d)
	defer t.Stop()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-t.C:
		return nil
	}
}

// List reports every process, the busiest first. CPU is measured against the last list when that
// was a moment ago, as it is while a window refreshes; otherwise List waits and reads twice.
func (r *Reader) List(ctx context.Context, own Own) ([]Process, error) {
	r.mu.Lock()
	before := r.last
	r.mu.Unlock()
	if age := r.now().Sub(before.at); before.ticks == nil || age < minGap || age > maxGap {
		stats, at, err := r.stats()
		if err != nil {
			return nil, err
		}
		before = readingOf(stats, at)
		if err := r.sleep(ctx, firstGap); err != nil {
			return nil, err
		}
	}
	stats, at, err := r.stats()
	if err != nil {
		return nil, err
	}
	r.mu.Lock()
	r.last = readingOf(stats, at)
	r.mu.Unlock()

	users := r.users()
	seconds := at.Sub(before.at).Seconds()
	out := make([]Process, 0, len(stats))
	for _, s := range stats {
		p := r.describe(s, own, users)
		// One that is not in the reading before started since, and used all its time since.
		if used := s.ticks - min(before.ticks[process{s.pid, s.started}], s.ticks); seconds > 0 {
			p.CPU = math.Round(float64(used)/ticksPerSecond/seconds*1000) / 10
		}
		out = append(out, p)
	}
	slices.SortFunc(out, func(a, b Process) int {
		switch {
		case a.CPU != b.CPU:
			if a.CPU > b.CPU {
				return -1
			}
			return 1
		case a.Memory != b.Memory:
			if a.Memory > b.Memory {
				return -1
			}
			return 1
		}
		return a.PID - b.PID
	})
	return out, nil
}

func readingOf(stats []stat, at time.Time) reading {
	r := reading{at: at, ticks: make(map[process]uint64, len(stats))}
	for _, s := range stats {
		r.ticks[process{s.pid, s.started}] = s.ticks
	}
	return r
}

// End asks process pid to stop, or kills it when force is set, and returns its name. started says
// which process is meant.
func (r *Reader) End(pid int, started uint64, force bool, own Own) (string, error) {
	if pid <= 0 {
		return "", ErrNotFound
	}
	// Taken before the checks, so what they look at is what gets the signal.
	h, err := r.open(pid)
	if err != nil {
		return "", err
	}
	defer h.Release()
	s, ok := r.stat(pid)
	if !ok {
		return "", ErrNotFound
	}
	p := r.describe(s, own, nil)
	switch {
	case s.started != started:
		return p.Name, ErrOther
	case p.Role != RoleNone:
		return p.Name, ErrProtected
	}
	sig := syscall.SIGTERM
	if force {
		sig = syscall.SIGKILL
	}
	if err := h.Signal(sig); errors.Is(err, os.ErrProcessDone) {
		return p.Name, ErrNotFound
	} else if err != nil {
		return p.Name, err
	}
	return p.Name, nil
}

// stat is what the panel reads of /proc/<pid>/stat.
type stat struct {
	pid     int
	comm    string
	flags   uint64
	ticks   uint64
	started uint64
	pages   uint64
}

func (r *Reader) proc(pid int, name string) string {
	return filepath.Join(r.root, "proc", strconv.Itoa(pid), name)
}

func (r *Reader) stats() ([]stat, time.Time, error) {
	entries, err := os.ReadDir(filepath.Join(r.root, "proc"))
	if err != nil {
		return nil, time.Time{}, err
	}
	at := r.now()
	var out []stat
	for _, e := range entries {
		pid, err := strconv.Atoi(e.Name())
		if err != nil || pid <= 0 {
			continue
		}
		// One that ended since the directory was read is gone.
		if s, ok := r.stat(pid); ok {
			out = append(out, s)
		}
	}
	if len(out) == 0 {
		return nil, time.Time{}, fs.ErrNotExist
	}
	return out, at, nil
}

func (r *Reader) stat(pid int) (stat, bool) {
	data, err := os.ReadFile(r.proc(pid, "stat"))
	if err != nil {
		return stat{}, false
	}
	s, ok := parseStat(string(data))
	s.pid = pid
	return s, ok
}

// parseStat reads "1234 (name) S 1 …", see proc_pid_stat(5). The name may hold spaces and
// parentheses itself. A process that has ended and only waits for its parent to notice counts as
// gone: it uses nothing and no signal reaches it.
func parseStat(text string) (stat, bool) {
	open, end := strings.IndexByte(text, '('), strings.LastIndexByte(text, ')')
	if open < 0 || end < open {
		return stat{}, false
	}
	// f[0] is field 3 of the manual page.
	f := strings.Fields(text[end+1:])
	if len(f) < 22 || f[0] == "Z" || f[0] == "X" {
		return stat{}, false
	}
	s := stat{comm: text[open+1 : end]}
	var utime, stime uint64
	for i, dst := range map[int]*uint64{9: &s.flags, 14: &utime, 15: &stime, 22: &s.started, 24: &s.pages} {
		v, err := strconv.ParseUint(f[i-3], 10, 64)
		if err != nil {
			return stat{}, false
		}
		*dst = v
	}
	s.ticks = utime + stime
	return s, true
}

func (r *Reader) describe(s stat, own Own, users map[string]string) Process {
	p := Process{PID: s.pid, Started: s.started, Name: clean(s.comm), Memory: s.pages * uint64(os.Getpagesize())}
	data, _ := os.ReadFile(r.proc(s.pid, "cmdline"))
	argv := strings.Split(strings.TrimRight(string(data), "\x00"), "\x00")
	p.Command = clean(strings.Join(argv, " "))
	if c := []rune(p.Command); len(c) > maxCommand {
		p.Command = string(c[:maxCommand]) + "…"
	}
	// The kernel cuts a name to 15 bytes; the command line has the rest of it.
	if base := path.Base(argv[0]); len(s.comm) == 15 && strings.HasPrefix(base, s.comm) {
		p.Name = clean(base)
	}
	if users != nil {
		p.User = r.user(s.pid, users)
	}
	p.Role = r.role(s, own)
	return p
}

// role goes by the program a process runs, not by its name, which any program can give itself: a
// miner that calls itself sshd can be ended.
func (r *Reader) role(s stat, own Own) string {
	switch {
	case s.pid == r.self:
		return RolePanel
	case s.pid == own.Xray:
		return RoleXray
	case s.pid == own.Caddy:
		return RoleCaddy
	case s.pid == 1 || s.flags&kernelThread != 0:
		return RoleSystem
	}
	exe, err := os.Readlink(r.proc(s.pid, "exe"))
	if err != nil {
		// Only root may look at every process's program. Without it, take the name's word: it can
		// only protect too much.
		exe = "/usr/bin/" + s.comm
		if s.comm == "systemd" || s.comm == "(sd-pam)" || strings.HasPrefix(s.comm, "systemd-") {
			return RoleSystem
		}
	}
	// A program replaced by an update while it runs.
	exe = strings.TrimSuffix(exe, " (deleted)")
	dir, base := path.Split(exe)
	switch {
	case !strings.HasPrefix(dir, "/usr/") && !strings.HasPrefix(dir, "/bin/") && !strings.HasPrefix(dir, "/sbin/") && !strings.HasPrefix(dir, "/lib/"):
		return RoleNone
	case dir == "/usr/lib/systemd/" || dir == "/lib/systemd/":
		return RoleSystem
	}
	switch base {
	case "dbus-daemon", "dbus-broker", "dbus-broker-launch",
		// Nothing starts these again, and once the lease runs out the server is off the network.
		"dhclient", "dhcpcd", "NetworkManager":
		return RoleSystem
	case "sshd", "sshd-session", "sshd-auth", "dropbear":
		return RoleSSH
	}
	return RoleNone
}

// user is the account the process acts as; one that /etc/passwd does not name, such as a
// container's, is given by its number.
func (r *Reader) user(pid int, users map[string]string) string {
	data, err := os.ReadFile(r.proc(pid, "status"))
	if err != nil {
		return ""
	}
	for line := range strings.Lines(string(data)) {
		// Uid: real, effective, saved, file system.
		if v, ok := strings.CutPrefix(line, "Uid:"); ok {
			if f := strings.Fields(v); len(f) > 1 {
				if name := users[f[1]]; name != "" {
					return name
				}
				return f[1]
			}
		}
	}
	return ""
}

func (r *Reader) users() map[string]string {
	out := map[string]string{}
	data, _ := os.ReadFile(filepath.Join(r.root, "etc/passwd"))
	for line := range strings.Lines(string(data)) {
		if f := strings.Split(line, ":"); len(f) > 2 && out[f[2]] == "" {
			out[f[2]] = f[0]
		}
	}
	return out
}

// clean makes what a process says of itself fit to show on one line.
func clean(s string) string {
	return strings.Map(func(c rune) rune {
		if unicode.IsControl(c) {
			return ' '
		}
		return c
	}, strings.ToValidUTF8(s, "\uFFFD"))
}
