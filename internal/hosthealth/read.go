package hosthealth

import (
	"os"
	"path/filepath"
	"runtime"
	"strings"
)

// Options say where the Reader looks. The panel sets DataDir only; tests replace the rest.
type Options struct {
	// ProcDir is where procfs is mounted; "" is /proc.
	ProcDir string
	// DataDir is the panel's data directory, absolute. Its filesystem is listed beside the root's
	// when it is another one.
	DataDir string
	// Statfs gives a filesystem's size and the bytes still free to ordinary writers; nil asks
	// statfs(2), which is read on Linux only.
	Statfs func(path string) (total, free uint64, err error)
	// Device identifies the filesystem holding path; nil asks stat(2), on Linux only.
	Device func(path string) (uint64, error)
	// MountID gives the id /proc/self/mountinfo lists for the mount path is reached through; nil
	// asks statx(2), on Linux 5.8 and later only.
	MountID func(path string) (uint64, error)
	// NumCPU is how many CPUs the panel may run on; nil is runtime.NumCPU.
	NumCPU func() int
}

// Reader takes a fresh Report each time it is asked; nothing is cached.
type Reader struct {
	proc    string
	dataDir string
	statfs  func(string) (uint64, uint64, error)
	device  func(string) (uint64, error)
	mountID func(string) (uint64, error)
	numCPU  func() int
}

func New(o Options) *Reader {
	r := &Reader{proc: o.ProcDir, dataDir: o.DataDir, statfs: o.Statfs, device: o.Device, mountID: o.MountID, numCPU: o.NumCPU}
	if r.proc == "" {
		r.proc = "/proc"
	}
	if r.statfs == nil {
		r.statfs = statfs
	}
	if r.device == nil {
		r.device = device
	}
	if r.mountID == nil {
		r.mountID = mountID
	}
	if r.numCPU == nil {
		r.numCPU = runtime.NumCPU
	}
	return r
}

// Read takes every reading it can. One it cannot take, such as memory in a container that hides
// /proc/meminfo, is left out of the report rather than failing it.
func (r *Reader) Read() Report {
	rep := Report{CPUs: r.numCPU()}
	if s, ok := r.file("uptime"); ok {
		if v, ok := parseUptime(s); ok {
			rep.UptimeSec = &v
		}
	}
	if s, ok := r.file("loadavg"); ok {
		rep.Load, _ = parseLoadavg(s)
	}
	if s, ok := r.file("meminfo"); ok {
		m := parseMeminfo(s)
		rep.MemTotal, rep.MemAvailable, rep.SwapTotal, rep.SwapFree = m.total, m.available, m.swapTotal, m.swapFree
	}
	rep.Disks = r.disks()
	rep.Evaluate()
	return rep
}

func (r *Reader) file(name string) (string, bool) {
	b, err := os.ReadFile(filepath.Join(r.proc, name))
	return string(b), err == nil
}

// disks lists the root filesystem and, when the data directory is on another one, that one under
// its mount point. Without device ids to tell them apart only the root is listed, and so it is
// when the mount table shows the data directory on the root's own block device.
func (r *Reader) disks() []Disk {
	var out []Disk
	if d, ok := r.disk("/"); ok {
		out = append(out, d)
	}
	if r.dataDir == "" {
		return out
	}
	root, err := r.device("/")
	if err != nil {
		return out
	}
	data, err := r.device(r.dataDir)
	if err != nil || data == root {
		return out
	}
	if len(out) > 0 && r.sharesRootSpace(r.dataDir) {
		return out
	}
	if d, ok := r.disk(r.mountOf(r.dataDir, data)); ok {
		out = append(out, d)
	}
	return out
}

// sharesRootSpace reports whether dir is reached through a mount of the block device the root
// comes from, as Btrfs subvolumes are: each has a device id of its own, yet they share their
// space, so listing both would show, and mail, one shortage twice. The mounts are those the
// kernel names for each path, not guessed from mount points, which a later mount on a parent
// hides. Without a mount table or mount ids it cannot tell, and both are listed.
func (r *Reader) sharesRootSpace(dir string) bool {
	rootID, err := r.mountID("/")
	if err != nil {
		return false
	}
	dirID, err := r.mountID(dir)
	if err != nil {
		return false
	}
	s, ok := r.file("self/mountinfo")
	if !ok {
		return false
	}
	mounts := parseMountinfo(s)
	root, ok := mounts[rootID]
	if !ok || !strings.HasPrefix(root.source, "/dev/") {
		return false
	}
	held, ok := mounts[dirID]
	return ok && held == root
}

func (r *Reader) disk(path string) (Disk, bool) {
	total, free, err := r.statfs(path)
	if err != nil || total == 0 {
		return Disk{}, false
	}
	return Disk{Mount: path, Total: total, Free: min(free, total)}, true
}

// mountOf walks up from dir while the parent is on the same filesystem: where it stops is that
// filesystem's mount point, found without reading the mount table.
func (r *Reader) mountOf(dir string, dev uint64) string {
	for {
		parent := filepath.Dir(dir)
		if parent == dir {
			return dir
		}
		if d, err := r.device(parent); err != nil || d != dev {
			return dir
		}
		dir = parent
	}
}
