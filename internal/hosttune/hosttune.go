// Package hosttune turns TCP BBR on and off for the host the panel runs on, now and at every boot,
// through one sysctl.d file of the panel's own.
package hosttune

import (
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"sync"
)

const (
	keyCongestion = "net.ipv4.tcp_congestion_control"
	keyQdisc      = "net.core.default_qdisc"
	bbr           = "bbr"
	// fq is the queue BBR's authors run it with.
	fq = "fq"

	fileName = "90-mintyx-bbr.conf"
	fileDir  = "/etc/sysctl.d"
	// wasPrefix starts the lines of the file that keep what a setting was before.
	wasPrefix = "# was: "
)

// File is the settings file Set writes and deletes.
const File = fileDir + "/" + fileName

// sysctlDirs are where systemd-sysctl reads settings at boot: a file in an earlier one hides those
// of the same name in the later ones, and the files then apply in the order of their names.
var sysctlDirs = []string{fileDir, "/run/sysctl.d", "/usr/local/lib/sysctl.d", "/usr/lib/sysctl.d", "/lib/sysctl.d"}

// State is what the kernel does now.
type State struct {
	// Supported says whether the kernel has BBR.
	Supported bool
	On        bool
	// Congestion is the congestion control of new connections and Qdisc the queue of network
	// interfaces brought up from now on; "" when the kernel does not say, as in a container.
	Congestion string
	Qdisc      string
}

// ErrUnsupported is a kernel without BBR.
var ErrUnsupported = errors.New("hosttune: this kernel has no BBR")

// ElsewhereError means settings that are not the panel's decide, so changing the panel's own would
// not last.
type ElsewhereError struct {
	// File is where they are, "" when no settings file has them.
	File string
}

func (e *ElsewhereError) Error() string {
	if e.File == "" {
		return "hosttune: BBR was turned on outside the panel"
	}
	return "hosttune: " + e.File + " sets the congestion control as well"
}

// Options are for tests; the zero value tunes the real host.
type Options struct {
	// Root is where the host's file system is found; "" is /.
	Root string
	// WriteKernel writes one of the files under /proc/sys; nil does it on this host.
	WriteKernel func(path string, data []byte) error
}

type Tuner struct {
	root        string
	writeKernel func(string, []byte) error
	// mu admits one Set at a time.
	mu sync.Mutex
}

func New(o Options) *Tuner {
	t := &Tuner{root: o.Root, writeKernel: o.WriteKernel}
	if t.root == "" {
		t.root = "/"
	}
	if t.writeKernel == nil {
		t.writeKernel = func(path string, data []byte) error { return os.WriteFile(path, data, 0o644) }
	}
	return t
}

func (t *Tuner) path(name string) string { return filepath.Join(t.root, name) }

func kernelFile(key string) string { return "/proc/sys/" + strings.ReplaceAll(key, ".", "/") }

func (t *Tuner) read(name string) string {
	data, _ := os.ReadFile(t.path(name))
	return strings.TrimSpace(string(data))
}

// State reads the kernel's settings.
func (t *Tuner) State() State {
	s := State{Congestion: t.read(kernelFile(keyCongestion)), Qdisc: t.read(kernelFile(keyQdisc))}
	s.On = s.Congestion == bbr
	s.Supported = s.On || t.hasBBR()
	return s
}

// hasBBR says whether BBR is loaded, or is a module the kernel loads once it is asked for.
func (t *Tuner) hasBBR() bool {
	if slices.Contains(strings.Fields(t.read("/proc/sys/net/ipv4/tcp_available_congestion_control")), bbr) {
		return true
	}
	release := t.read("/proc/sys/kernel/osrelease")
	if release == "" || strings.Contains(release, "/") {
		return false
	}
	for _, list := range []string{"modules.dep", "modules.builtin"} {
		if strings.Contains(t.read("/lib/modules/"+release+"/"+list), "/tcp_bbr.ko") {
			return true
		}
	}
	return false
}

// Set turns BBR on or off and returns the kernel's settings after that. When the kernel does not
// take a value, everything is put back as it was.
func (t *Tuner) Set(on bool) (State, error) {
	t.mu.Lock()
	defer t.mu.Unlock()
	var err error
	if on {
		err = t.turnOn()
	} else {
		err = t.turnOff()
	}
	return t.State(), err
}

func (t *Tuner) turnOn() error {
	s := t.State()
	switch {
	case !s.Supported:
		return ErrUnsupported
	case s.On:
		return nil
	}
	// A file that applies after the panel's would undo it at the next boot.
	if value, file := t.elsewhere(keyCongestion); value != "" && value != bbr && filepath.Base(file) > fileName {
		return &ElsewhereError{File: file}
	}
	was := map[string]string{keyCongestion: s.Congestion}
	want := map[string]string{keyCongestion: bbr}
	// Containers do not have this one; BBR paces by itself without fq.
	if s.Qdisc != "" {
		was[keyQdisc], want[keyQdisc] = s.Qdisc, fq
	}
	if err := t.writeFile(was, want); err != nil {
		return err
	}
	if err := t.apply(want, was); err != nil {
		return errors.Join(err, os.Remove(t.path(File)))
	}
	return nil
}

func (t *Tuner) turnOff() error {
	data, err := os.ReadFile(t.path(File))
	mine := err == nil
	if err != nil && !errors.Is(err, fs.ErrNotExist) {
		return err
	}
	s := t.State()
	if !mine && !s.On {
		return nil
	}
	if value, file := t.elsewhere(keyCongestion); value == bbr {
		return &ElsewhereError{File: file}
	}
	if !mine {
		return &ElsewhereError{}
	}
	now := map[string]string{keyCongestion: s.Congestion}
	want := map[string]string{keyCongestion: t.before(string(data), keyCongestion, "cubic")}
	if s.Qdisc != "" {
		now[keyQdisc], want[keyQdisc] = s.Qdisc, t.before(string(data), keyQdisc, s.Qdisc)
	}
	if err := t.apply(want, now); err != nil {
		return err
	}
	if err := os.Remove(t.path(File)); err != nil {
		return errors.Join(err, t.apply(now, want))
	}
	return nil
}

// apply gives the kernel values and reads them back; on failure it gives it back instead.
func (t *Tuner) apply(values, back map[string]string) error {
	for _, key := range []string{keyQdisc, keyCongestion} {
		value, ok := values[key]
		if !ok {
			continue
		}
		file := kernelFile(key)
		err := t.writeKernel(t.path(file), []byte(value+"\n"))
		if value == bbr && errors.Is(err, fs.ErrNotExist) {
			// The module is on disk, but this kernel does not load it.
			err = ErrUnsupported
		}
		if got := t.read(file); err == nil && got != value {
			err = fmt.Errorf("%s is %q after setting it to %q", key, got, value)
		}
		if err != nil {
			for key, value := range back {
				_ = t.writeKernel(t.path(kernelFile(key)), []byte(value+"\n"))
			}
			return fmt.Errorf("set %s: %w", key, err)
		}
	}
	return nil
}

// writeFile puts the settings file in place whole.
func (t *Tuner) writeFile(was, want map[string]string) error {
	var b strings.Builder
	b.WriteString("# Written by Mintyx to turn on TCP BBR. Turning it off in Mintyx deletes this file.\n")
	for _, key := range []string{keyQdisc, keyCongestion} {
		if was[key] != "" {
			b.WriteString(wasPrefix + key + " = " + was[key] + "\n")
		}
	}
	for _, key := range []string{keyQdisc, keyCongestion} {
		if want[key] != "" {
			b.WriteString(key + " = " + want[key] + "\n")
		}
	}
	dir := t.path(fileDir)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	// systemd-sysctl reads *.conf alone, so not this one if it is left behind.
	f, err := os.CreateTemp(dir, fileName+".*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	_, err = f.WriteString(b.String())
	if err == nil {
		err = f.Chmod(0o644)
	}
	if err == nil {
		err = f.Sync()
	}
	if cerr := f.Close(); err == nil {
		err = cerr
	}
	if err != nil {
		return err
	}
	return os.Rename(f.Name(), t.path(File))
}

// valuePattern is what the names of congestion controls and queues look like.
var valuePattern = regexp.MustCompile(`^[a-z0-9_]{1,32}$`)

// before is what key was when the panel's file text was written; without it, what the other
// settings files say, then fallback.
func (t *Tuner) before(text, key, fallback string) string {
	for line := range strings.Lines(text) {
		if rest, ok := strings.CutPrefix(line, wasPrefix); ok {
			if k, v, ok := setting(rest); ok && k == key && v != bbr && valuePattern.MatchString(v) {
				return v
			}
		}
	}
	if v, _ := t.elsewhere(key); valuePattern.MatchString(v) {
		return v
	}
	return fallback
}

// elsewhere is what the settings files other than the panel's leave key at after a boot, and the
// file that decides it.
func (t *Tuner) elsewhere(key string) (value, file string) {
	files := map[string]string{fileName: ""}
	for _, dir := range sysctlDirs {
		entries, err := os.ReadDir(t.path(dir))
		if err != nil {
			continue
		}
		for _, e := range entries {
			if _, hidden := files[e.Name()]; !hidden && strings.HasSuffix(e.Name(), ".conf") {
				files[e.Name()] = dir + "/" + e.Name()
			}
		}
	}
	names := make([]string, 0, len(files))
	for name := range files {
		names = append(names, name)
	}
	slices.Sort(names)
	for _, name := range names {
		if files[name] == "" {
			continue
		}
		for line := range strings.Lines(t.read(files[name])) {
			if k, v, ok := setting(line); ok && k == key {
				value, file = v, files[name]
			}
		}
	}
	return value, file
}

// setting reads a line of a settings file, "key = value". The key may be written with slashes, and
// a dash before it means that failing to set it does not matter.
func setting(line string) (key, value string, ok bool) {
	line = strings.TrimSpace(line)
	if line == "" || line[0] == '#' || line[0] == ';' {
		return "", "", false
	}
	key, value, ok = strings.Cut(strings.TrimPrefix(line, "-"), "=")
	return strings.ReplaceAll(strings.TrimSpace(key), "/", "."), strings.TrimSpace(value), ok
}
