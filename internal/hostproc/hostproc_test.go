package hostproc

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"syscall"
	"testing"
	"time"
)

// sshdStat is /proc/<pid>/stat of sshd on Debian 13, with its name, flags, times and start left out.
const sshdStat = "%d (%s) %s 1 3988 3988 0 -1 %d 736 38 0 0 %d %d 0 0 20 0 1 0 %d 11816960 %d 18446744073709551615 187650918907904 187650919465036 281474246216560 0 0 0 0 4096 81925 1 0 0 17 0 0 0 0 0 0 187650919552048 187650919563824 187651912781824 281474246217437 281474246217455 281474246217455 281474246217705 0\n"

type fakeProcess struct {
	pid          int
	comm, exe    string
	argv         []string
	state        string // "" is S
	flags        uint64
	utime, stime uint64
	started      uint64
	pages        uint64
	uid          int
}

// fakeHost is a /proc of its own with a clock that Sleep moves on.
type fakeHost struct {
	t    *testing.T
	root string
	now  time.Time
	// slept runs while List waits between its two readings.
	slept   func()
	waits   []time.Duration
	signals []string
}

func newFakeHost(t *testing.T, ps ...fakeProcess) *fakeHost {
	h := &fakeHost{t: t, root: t.TempDir(), now: time.Unix(1_800_000_000, 0)}
	h.write("etc/passwd", "root:x:0:0:root:/root:/bin/bash\nwww-data:x:33:33:www-data:/var/www:/usr/sbin/nologin\n")
	h.write("proc/uptime", "1 1\n")
	for _, p := range ps {
		h.put(p)
	}
	return h
}

func (h *fakeHost) write(name, text string) {
	h.t.Helper()
	p := filepath.Join(h.root, name)
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		h.t.Fatal(err)
	}
	if err := os.WriteFile(p, []byte(text), 0o644); err != nil {
		h.t.Fatal(err)
	}
}

func (h *fakeHost) put(p fakeProcess) {
	h.t.Helper()
	dir := fmt.Sprintf("proc/%d/", p.pid)
	if err := os.RemoveAll(filepath.Join(h.root, dir)); err != nil {
		h.t.Fatal(err)
	}
	if p.state == "" {
		p.state = "S"
	}
	h.write(dir+"stat", fmt.Sprintf(sshdStat, p.pid, p.comm, p.state, p.flags, p.utime, p.stime, p.started, p.pages))
	h.write(dir+"status", fmt.Sprintf("Name:\t%s\nUmask:\t0022\nUid:\t0\t%d\t0\t0\nGid:\t0\t0\t0\t0\n", p.comm, p.uid))
	cmdline := ""
	for _, a := range p.argv {
		cmdline += a + "\x00"
	}
	h.write(dir+"cmdline", cmdline)
	if p.exe != "" {
		if err := os.Symlink(p.exe, filepath.Join(h.root, dir, "exe")); err != nil {
			h.t.Fatal(err)
		}
	}
}

type fakeHandle struct {
	h   *fakeHost
	pid int
}

func (f fakeHandle) Signal(s os.Signal) error {
	f.h.signals = append(f.h.signals, fmt.Sprintf("%d %s", f.pid, s))
	return nil
}
func (fakeHandle) Release() error { return nil }

func (h *fakeHost) reader() *Reader {
	return New(Options{Root: h.root, Self: 500,
		Now: func() time.Time { return h.now },
		Sleep: func(_ context.Context, d time.Duration) error {
			h.waits = append(h.waits, d)
			h.now = h.now.Add(d)
			if h.slept != nil {
				h.slept()
			}
			return nil
		},
		Open: func(pid int) (Handle, error) { return fakeHandle{h, pid}, nil },
	})
}

func byPID(ps []Process, pid int) *Process {
	if i := slices.IndexFunc(ps, func(p Process) bool { return p.PID == pid }); i >= 0 {
		return &ps[i]
	}
	return nil
}

func TestListMeasuresCPU(t *testing.T) {
	busy := fakeProcess{pid: 700, comm: "ffmpeg", exe: "/usr/bin/ffmpeg", argv: []string{"ffmpeg", "-i", "a b.mp4"}, utime: 1000, stime: 100, started: 9000, pages: 256, uid: 33}
	idle := fakeProcess{pid: 701, comm: "vnstatd", exe: "/usr/sbin/vnstatd", argv: []string{"/usr/sbin/vnstatd", "--nodaemon"}, utime: 5, started: 9001, pages: 512, uid: 100}
	h := newFakeHost(t, busy, idle)
	h.slept = func() {
		busy.utime, busy.stime = 1050, 110 // 60 ticks in 0.4 s: a core and a half
		h.put(busy)
		// Started meanwhile.
		h.put(fakeProcess{pid: 702, comm: "gzip", exe: "/usr/bin/gzip", utime: 10, started: 9100, pages: 1})
	}
	r := h.reader()
	got, err := r.List(t.Context(), Own{})
	if err != nil {
		t.Fatal(err)
	}
	page := uint64(os.Getpagesize())
	if p := got[0]; p.PID != 700 || p.CPU != 150 || p.Memory != 256*page || p.User != "www-data" || p.Command != "ffmpeg -i a b.mp4" || p.Started != 9000 {
		t.Errorf("busiest = %+v", p)
	}
	if p := byPID(got, 702); p == nil || p.CPU != 25 {
		t.Errorf("the one that started between the readings = %+v", p)
	}
	// Uid 100 is in no /etc/passwd here.
	if p := byPID(got, 701); p == nil || p.CPU != 0 || p.User != "100" || p.Name != "vnstatd" {
		t.Errorf("idle = %+v", p)
	}

	// A list 2 s later is measured against this one, without waiting.
	h.now = h.now.Add(2 * time.Second)
	busy.utime += 20
	h.put(busy)
	if got, err = r.List(t.Context(), Own{}); err != nil || got[0].PID != 700 || got[0].CPU != 10 {
		t.Fatalf("second list = %+v, %v", got[0], err)
	}
	if !slices.Equal(h.waits, []time.Duration{firstGap}) {
		t.Fatalf("waited %v", h.waits)
	}
	// One long after is not.
	h.now = h.now.Add(time.Minute)
	if _, err = r.List(t.Context(), Own{}); err != nil || len(h.waits) != 2 {
		t.Fatalf("waited %v, %v", h.waits, err)
	}
}

func TestListLeavesOutTheDead(t *testing.T) {
	h := newFakeHost(t,
		fakeProcess{pid: 700, comm: "sh", exe: "/usr/bin/dash"},
		fakeProcess{pid: 701, comm: "sh", state: "Z"})
	got, err := h.reader().List(t.Context(), Own{})
	if err != nil || len(got) != 1 || got[0].PID != 700 {
		t.Fatalf("List = %+v, %v", got, err)
	}
}

func TestListWithoutProc(t *testing.T) {
	if _, err := New(Options{Root: t.TempDir()}).List(t.Context(), Own{}); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("err = %v", err)
	}
}

func TestNames(t *testing.T) {
	h := newFakeHost(t,
		fakeProcess{pid: 700, comm: "containerd-shim", exe: "/usr/bin/containerd-shim-runc-v2", argv: []string{"/usr/bin/containerd-shim-runc-v2", "-namespace", "moby"}},
		fakeProcess{pid: 701, comm: "a) R 1 (b", exe: "/opt/a", argv: []string{"/opt/a", strings.Repeat("x", 3000)}, started: 77},
		fakeProcess{pid: 702, comm: "odd\nname", exe: "/opt/b"})
	got, err := h.reader().List(t.Context(), Own{})
	if err != nil {
		t.Fatal(err)
	}
	if p := byPID(got, 700); p.Name != "containerd-shim-runc-v2" {
		t.Errorf("long name = %q", p.Name)
	}
	if p := byPID(got, 701); p.Name != "a) R 1 (b" || p.Started != 77 || len([]rune(p.Command)) != maxCommand+1 {
		t.Errorf("name with parentheses = %+v", p)
	}
	if p := byPID(got, 702); p.Name != "odd name" || p.Command != "" {
		t.Errorf("name with a line break = %+v", p)
	}
}

func TestRolesAreNotEnded(t *testing.T) {
	ps := []struct {
		fakeProcess
		role string
	}{
		{fakeProcess{pid: 1, comm: "systemd", exe: "/usr/lib/systemd/systemd"}, RoleSystem},
		{fakeProcess{pid: 35, comm: "kworker/0:1", flags: 0x04208060}, RoleSystem},
		{fakeProcess{pid: 123, comm: "systemd-journal", exe: "/usr/lib/systemd/systemd-journald"}, RoleSystem},
		{fakeProcess{pid: 163, comm: "dbus-daemon", exe: "/usr/bin/dbus-daemon"}, RoleSystem},
		{fakeProcess{pid: 170, comm: "dhclient", exe: "/usr/sbin/dhclient"}, RoleSystem},
		{fakeProcess{pid: 500, comm: "mintyx", exe: "/usr/local/bin/mintyx"}, RolePanel},
		{fakeProcess{pid: 510, comm: "xray", exe: "/usr/local/bin/xray"}, RoleXray},
		{fakeProcess{pid: 511, comm: "caddy", exe: "/usr/local/bin/caddy"}, RoleCaddy},
		{fakeProcess{pid: 600, comm: "sshd", exe: "/usr/sbin/sshd (deleted)"}, RoleSSH},
		{fakeProcess{pid: 601, comm: "sshd-session", exe: "/usr/lib/openssh/sshd-session"}, RoleSSH},
		// Neither the site's own Caddy nor a program that only calls itself sshd or systemd.
		{fakeProcess{pid: 700, comm: "caddy", exe: "/usr/bin/caddy"}, RoleNone},
		{fakeProcess{pid: 701, comm: "sshd", exe: "/tmp/.x/sshd"}, RoleNone},
		{fakeProcess{pid: 702, comm: "systemd-logind", exe: "/var/tmp/miner"}, RoleNone},
		// A shell opened in the panel's terminal.
		{fakeProcess{pid: 703, comm: "bash", exe: "/usr/bin/bash"}, RoleNone},
		// Its program cannot be seen.
		{fakeProcess{pid: 704, comm: "sshd"}, RoleSSH},
	}
	h := newFakeHost(t)
	for _, p := range ps {
		p.started = 9000
		h.put(p.fakeProcess)
	}
	own := Own{Xray: 510, Caddy: 511}
	r := h.reader()
	got, err := r.List(t.Context(), own)
	if err != nil {
		t.Fatal(err)
	}
	for _, p := range ps {
		if g := byPID(got, p.pid); g == nil || g.Role != p.role {
			t.Errorf("%d %s: %+v, want role %q", p.pid, p.comm, g, p.role)
		}
		h.signals = nil
		_, err := r.End(p.pid, 9000, true, own)
		if p.role == RoleNone && (err != nil || len(h.signals) != 1) || p.role != RoleNone && (!errors.Is(err, ErrProtected) || len(h.signals) != 0) {
			t.Errorf("End(%d %s) = %v, signals %q", p.pid, p.comm, err, h.signals)
		}
	}
}

func TestEnd(t *testing.T) {
	h := newFakeHost(t, fakeProcess{pid: 700, comm: "ffmpeg", exe: "/usr/bin/ffmpeg", started: 9000})
	r := h.reader()
	if _, err := r.End(700, 8999, false, Own{}); !errors.Is(err, ErrOther) {
		t.Errorf("another start = %v", err)
	}
	for _, pid := range []int{701, 0, -700} {
		if _, err := r.End(pid, 9000, false, Own{}); !errors.Is(err, ErrNotFound) {
			t.Errorf("End(%d) = %v", pid, err)
		}
	}
	if len(h.signals) != 0 {
		t.Fatalf("signals = %q", h.signals)
	}
	for _, force := range []bool{false, true} {
		if name, err := r.End(700, 9000, force, Own{}); err != nil || name != "ffmpeg" {
			t.Fatalf("End = %q, %v", name, err)
		}
	}
	if want := []string{"700 " + syscall.SIGTERM.String(), "700 " + syscall.SIGKILL.String()}; !slices.Equal(h.signals, want) {
		t.Fatalf("signals = %q", h.signals)
	}
}
