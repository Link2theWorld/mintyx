package hosttune

import (
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"testing"
)

type fakeHost struct {
	t    *testing.T
	root string
	// refuse are values the kernel does not take: writing one fails, or with silent set changes nothing.
	refuse string
	silent bool
}

// newFakeHost is a Debian 13 with a stock kernel, where tcp_bbr is a module nothing has asked for.
func newFakeHost(t *testing.T) *fakeHost {
	h := &fakeHost{t: t, root: t.TempDir()}
	h.write("/proc/sys/net/ipv4/tcp_congestion_control", "cubic\n")
	h.write("/proc/sys/net/ipv4/tcp_available_congestion_control", "reno cubic\n")
	h.write("/proc/sys/net/core/default_qdisc", "fq_codel\n")
	h.write("/proc/sys/kernel/osrelease", "6.12.48+deb13-cloud-amd64\n")
	h.write("/lib/modules/6.12.48+deb13-cloud-amd64/modules.dep", "kernel/net/ipv4/tcp_bbr.ko.xz:\nkernel/net/sched/sch_fq.ko.xz:\n")
	h.write("/usr/lib/sysctl.d/50-default.conf", "-net.ipv4.conf.all.rp_filter\n\n-net.core.default_qdisc = fq_codel\n")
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

func (h *fakeHost) tuner() *Tuner {
	return New(Options{Root: h.root, WriteKernel: func(path string, data []byte) error {
		if h.refuse != "" && strings.TrimSpace(string(data)) == h.refuse {
			if h.silent {
				return nil
			}
			return &fs.PathError{Op: "write", Path: path, Err: errors.New("no such file or directory")}
		}
		return os.WriteFile(path, data, 0o644)
	}})
}

func (h *fakeHost) file() string {
	data, err := os.ReadFile(filepath.Join(h.root, File))
	if errors.Is(err, fs.ErrNotExist) {
		return ""
	}
	if err != nil {
		h.t.Fatal(err)
	}
	return string(data)
}

var (
	off = State{Supported: true, Congestion: "cubic", Qdisc: "fq_codel"}
	on  = State{Supported: true, On: true, Congestion: "bbr", Qdisc: "fq"}
)

func TestOnAndOff(t *testing.T) {
	h := newFakeHost(t)
	tu := h.tuner()
	if s := tu.State(); s != off {
		t.Fatalf("State = %+v", s)
	}
	if s, err := tu.Set(true); err != nil || s != on {
		t.Fatalf("Set(true) = %+v, %v", s, err)
	}
	want := `# Written by Mintyx to turn on TCP BBR. Turning it off in Mintyx deletes this file.
# was: net.core.default_qdisc = fq_codel
# was: net.ipv4.tcp_congestion_control = cubic
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
`
	if got := h.file(); got != want {
		t.Fatalf("file = %s", got)
	}
	// Again changes nothing, so what was before is not lost.
	if s, err := tu.Set(true); err != nil || s != on || h.file() != want {
		t.Fatalf("Set(true) again = %+v, %v\n%s", s, err, h.file())
	}
	if s, err := tu.Set(false); err != nil || s != off || h.file() != "" {
		t.Fatalf("Set(false) = %+v, %v\n%s", s, err, h.file())
	}
	if s, err := tu.Set(false); err != nil || s != off {
		t.Fatalf("Set(false) again = %+v, %v", s, err)
	}
}

func TestSupported(t *testing.T) {
	const modules = "/lib/modules/6.12.48+deb13-cloud-amd64/"
	for _, tc := range []struct {
		name  string
		files map[string]string
		want  bool
	}{
		{"neither loaded nor a module", nil, false},
		{"loaded", map[string]string{"/proc/sys/net/ipv4/tcp_available_congestion_control": "reno cubic bbr\n"}, true},
		{"built in", map[string]string{modules + "modules.builtin": "kernel/net/ipv4/tcp_bbr.ko\n"}, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			h := newFakeHost(t)
			h.write(modules+"modules.dep", "kernel/net/ipv4/tcp_vegas.ko.xz:\n")
			for name, text := range tc.files {
				h.write(name, text)
			}
			if got := h.tuner().State().Supported; got != tc.want {
				t.Fatalf("Supported = %v", got)
			}
			if _, err := h.tuner().Set(true); errors.Is(err, ErrUnsupported) == tc.want {
				t.Fatalf("Set = %v", err)
			}
		})
	}
	if s := New(Options{Root: t.TempDir()}).State(); s != (State{}) {
		t.Fatalf("without /proc/sys: %+v", s)
	}
}

func TestKernelRefuses(t *testing.T) {
	for _, silent := range []bool{false, true} {
		h := newFakeHost(t)
		h.refuse, h.silent = "bbr", silent
		if s, err := h.tuner().Set(true); err == nil || s != off || h.file() != "" {
			t.Fatalf("silent %v: Set(true) = %+v, %v\n%s", silent, s, err, h.file())
		}
		h.refuse = ""
		if _, err := h.tuner().Set(true); err != nil {
			t.Fatal(err)
		}
		h.refuse = "cubic"
		if s, err := h.tuner().Set(false); err == nil || s != on || h.file() == "" {
			t.Fatalf("silent %v: Set(false) = %+v, %v\n%s", silent, s, err, h.file())
		}
	}
}

// The module is on disk, but the kernel answers ENOENT: loading it is off, or it is for another build.
func TestModuleThatDoesNotLoad(t *testing.T) {
	h := newFakeHost(t)
	tu := New(Options{Root: h.root, WriteKernel: func(path string, data []byte) error {
		if string(data) == "bbr\n" {
			return &fs.PathError{Op: "write", Path: path, Err: syscall.ENOENT}
		}
		return os.WriteFile(path, data, 0o644)
	}})
	if _, err := tu.Set(true); !errors.Is(err, ErrUnsupported) {
		t.Fatalf("Set = %v", err)
	}
	if s := tu.State(); s != off || h.file() != "" {
		t.Fatalf("left %+v, %q", s, h.file())
	}
}

func TestContainerWithoutQdisc(t *testing.T) {
	h := newFakeHost(t)
	if err := os.Remove(filepath.Join(h.root, "/proc/sys/net/core/default_qdisc")); err != nil {
		t.Fatal(err)
	}
	s, err := h.tuner().Set(true)
	if err != nil || !s.On || s.Qdisc != "" || strings.Contains(h.file(), "qdisc") {
		t.Fatalf("Set(true) = %+v, %v\n%s", s, err, h.file())
	}
	if s, err = h.tuner().Set(false); err != nil || s.On || s.Congestion != "cubic" || h.file() != "" {
		t.Fatalf("Set(false) = %+v, %v", s, err)
	}
}

func TestOnElsewhere(t *testing.T) {
	const theirs = "/etc/sysctl.d/99-sysctl.conf"
	elsewhere := func(t *testing.T, err error, file string) {
		t.Helper()
		var e *ElsewhereError
		if !errors.As(err, &e) || e.File != file {
			t.Fatalf("err = %v, want one naming %q", err, file)
		}
	}
	t.Run("a script put it in another file", func(t *testing.T) {
		h := newFakeHost(t)
		h.write(theirs, "net.core.default_qdisc=fq\nnet.ipv4.tcp_congestion_control=bbr\n")
		h.write(kernelFile(keyCongestion), "bbr\n")
		h.write(kernelFile(keyQdisc), "fq\n")
		if s, err := h.tuner().Set(true); err != nil || s != on || h.file() != "" {
			t.Fatalf("Set(true) = %+v, %v\n%s", s, err, h.file())
		}
		s, err := h.tuner().Set(false)
		elsewhere(t, err, theirs)
		if s != on {
			t.Fatalf("state = %+v", s)
		}
	})
	t.Run("in no file at all", func(t *testing.T) {
		h := newFakeHost(t)
		h.write(kernelFile(keyCongestion), "bbr\n")
		_, err := h.tuner().Set(false)
		elsewhere(t, err, "")
	})
	t.Run("in both", func(t *testing.T) {
		h := newFakeHost(t)
		if _, err := h.tuner().Set(true); err != nil {
			t.Fatal(err)
		}
		h.write(theirs, "net/ipv4/tcp_congestion_control = bbr\n")
		s, err := h.tuner().Set(false)
		elsewhere(t, err, theirs)
		if s != on || h.file() == "" {
			t.Fatalf("state = %+v\n%s", s, h.file())
		}
	})
	t.Run("a later file sets another one", func(t *testing.T) {
		h := newFakeHost(t)
		h.write(theirs, "# mine\nnet.ipv4.tcp_congestion_control = cubic\n")
		_, err := h.tuner().Set(true)
		elsewhere(t, err, theirs)
		if h.file() != "" {
			t.Fatal("wrote the file all the same")
		}
	})
	t.Run("an earlier file does not matter, nor a hidden one", func(t *testing.T) {
		h := newFakeHost(t)
		h.write("/etc/sysctl.d/10-net.conf", "net.ipv4.tcp_congestion_control = reno\n")
		h.write("/etc/sysctl.d/99-hidden.conf", "")
		h.write("/usr/lib/sysctl.d/99-hidden.conf", "net.ipv4.tcp_congestion_control = reno\n")
		if s, err := h.tuner().Set(true); err != nil || s != on {
			t.Fatalf("Set(true) = %+v, %v", s, err)
		}
	})
}

// TestEditedFile: without the lines on what was before, the other files decide.
func TestEditedFile(t *testing.T) {
	h := newFakeHost(t)
	h.write(File, "net.core.default_qdisc = fq\nnet.ipv4.tcp_congestion_control = bbr\n# was: net.ipv4.tcp_congestion_control = ../x\n")
	h.write(kernelFile(keyCongestion), "bbr\n")
	h.write(kernelFile(keyQdisc), "fq\n")
	if s, err := h.tuner().Set(false); err != nil || s != off || h.file() != "" {
		t.Fatalf("Set(false) = %+v, %v", s, err)
	}
}
