package hosthealth

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"reflect"
	"runtime"
	"testing"
)

const (
	gib = uint64(1) << 30
	mib = uint64(1) << 20
)

// host fakes the disks: space is each mount's total and free bytes, dev the filesystem of each
// path a lookup may ask about. Anything not listed cannot be read.
type host struct {
	space map[string][2]uint64
	dev   map[string]uint64
	mnt   map[string]uint64
}

func (h host) statfs(path string) (uint64, uint64, error) {
	s, ok := h.space[path]
	if !ok {
		return 0, 0, errors.New("statfs: no such filesystem")
	}
	return s[0], s[1], nil
}

func (h host) device(path string) (uint64, error) {
	d, ok := h.dev[path]
	if !ok {
		return 0, errors.New("stat: no such file")
	}
	return d, nil
}

func (h host) mountID(path string) (uint64, error) {
	id, ok := h.mnt[path]
	if !ok {
		return 0, errors.New("statx: no mount id")
	}
	return id, nil
}

func (h host) reader(proc, dataDir string) *Reader {
	return New(Options{
		ProcDir: proc, DataDir: dataDir, Statfs: h.statfs, Device: h.device, MountID: h.mountID,
		NumCPU: func() int { return 2 },
	})
}

var oneDisk = host{
	space: map[string][2]uint64{"/": {20 * gib, 10 * gib}},
	dev:   map[string]uint64{"/": 1, "/var/lib/mintyx": 1, "/var/lib": 1, "/var": 1},
}

func encode(t *testing.T, r Report) string {
	t.Helper()
	b, err := json.Marshal(r)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

func TestReadFromProcFiles(t *testing.T) {
	for _, tc := range []struct {
		name, proc string
		want       string
	}{
		{"everything readable", "testdata/full",
			`{"uptimeSec":1234567,"load":[0.12,0.08,0.05],"cpus":2,"memTotal":2062204928,"memAvailable":915570688,` +
				`"swapTotal":1073737728,"swapFree":1020260352,"disks":[{"mount":"/","total":21474836480,"free":10737418240}],` +
				`"level":"ok","issues":[]}`},
		// Some containers hide /proc/meminfo: the memory fields go, the rest stays.
		{"no meminfo", "testdata/no-meminfo",
			`{"uptimeSec":1234567,"load":[0.12,0.08,0.05],"cpus":2,"disks":[{"mount":"/","total":21474836480,"free":10737418240}],` +
				`"level":"ok","issues":[]}`},
		// Kernels before 3.14 have no MemAvailable, so memory is not judged; a server without swap
		// still says so with zeros.
		{"old kernel without MemAvailable or swap", "testdata/old-kernel",
			`{"uptimeSec":86399,"load":[3.91,2.47,1.1],"cpus":2,"memTotal":1073741824,"swapTotal":0,"swapFree":0,` +
				`"disks":[{"mount":"/","total":21474836480,"free":10737418240}],"level":"ok","issues":[]}`},
		{"nothing readable", "testdata/empty",
			`{"cpus":2,"disks":[{"mount":"/","total":21474836480,"free":10737418240}],"level":"ok","issues":[]}`},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := encode(t, oneDisk.reader(tc.proc, "/var/lib/mintyx").Read()); got != tc.want {
				t.Errorf("report = %s\nwant     %s", got, tc.want)
			}
		})
	}
}

func TestReadWithoutAnyDisk(t *testing.T) {
	r := host{}.reader("testdata/empty", "/var/lib/mintyx").Read()
	if got, want := encode(t, r), `{"cpus":2,"level":"ok","issues":[]}`; got != want {
		t.Errorf("report = %s, want %s", got, want)
	}
}

func TestParseLoadavg(t *testing.T) {
	for in, want := range map[string][]float64{
		"0.12 0.08 0.05 1/123 4567\n": {0.12, 0.08, 0.05},
		"12.50 8.00 4.25":             {12.5, 8, 4.25},
		"0.12 0.08":                   nil,
		"0.12 abc 0.05 1/1 1":         nil,
		"-1 0 0 1/1 1":                nil,
		"NaN 0 0 1/1 1":               nil,
		"":                            nil,
	} {
		got, ok := parseLoadavg(in)
		if !reflect.DeepEqual(got, want) || ok != (want != nil) {
			t.Errorf("parseLoadavg(%q) = %v, %v; want %v", in, got, ok, want)
		}
	}
}

func TestParseUptime(t *testing.T) {
	for in, want := range map[string]int64{"1234567.89 2345678.90\n": 1234567, "59.99 1.00": 59, "0.00 0.00": 0} {
		if got, ok := parseUptime(in); !ok || got != want {
			t.Errorf("parseUptime(%q) = %d, %v; want %d", in, got, ok, want)
		}
	}
	for _, in := range []string{"", "soon", "-5 1", "Inf 1", "NaN 1"} {
		if got, ok := parseUptime(in); ok {
			t.Errorf("parseUptime(%q) = %d, want no reading", in, got)
		}
	}
}

func TestParseMeminfoSkipsWhatItCannotRead(t *testing.T) {
	m := parseMeminfo("MemTotal:  1000 kB\nMemAvailable: lots kB\nSwapTotal: 5 MB\nSwapFree:\nnot a line\nHugePages_Total: 0\n")
	if m.total == nil || *m.total != 1000*1024 {
		t.Errorf("MemTotal = %v, want 1024000 bytes", m.total)
	}
	if m.available != nil || m.swapTotal != nil || m.swapFree != nil {
		t.Errorf("unreadable lines became readings: %+v", m)
	}
}

func TestDisks(t *testing.T) {
	const data = "/srv/data/mintyx"
	for _, tc := range []struct {
		name string
		h    host
		want []Disk
	}{
		{"data on the root filesystem is listed once",
			host{space: map[string][2]uint64{"/": {20 * gib, 8 * gib}}, dev: map[string]uint64{"/": 7, data: 7}},
			[]Disk{{Mount: "/", Total: 20 * gib, Free: 8 * gib}}},
		{"data on its own filesystem is listed under its mount point",
			host{
				space: map[string][2]uint64{"/": {20 * gib, 8 * gib}, "/srv/data": {100 * gib, 60 * gib}},
				dev:   map[string]uint64{"/": 7, "/srv": 7, "/srv/data": 9, data: 9},
			},
			[]Disk{{Mount: "/", Total: 20 * gib, Free: 8 * gib}, {Mount: "/srv/data", Total: 100 * gib, Free: 60 * gib}}},
		{"without device ids the data filesystem cannot be told apart, so only the root shows",
			host{space: map[string][2]uint64{"/": {20 * gib, 8 * gib}, data: {100 * gib, 60 * gib}}},
			[]Disk{{Mount: "/", Total: 20 * gib, Free: 8 * gib}}},
		{"an unreadable root still lets the data filesystem show",
			host{space: map[string][2]uint64{"/srv/data": {100 * gib, 60 * gib}}, dev: map[string]uint64{"/": 7, "/srv": 7, "/srv/data": 9, data: 9}},
			[]Disk{{Mount: "/srv/data", Total: 100 * gib, Free: 60 * gib}}},
		{"a filesystem reporting no size is no reading",
			host{space: map[string][2]uint64{"/": {0, 0}}, dev: map[string]uint64{"/": 7, data: 7}},
			nil},
		{"free space beyond the size is capped",
			host{space: map[string][2]uint64{"/": {20 * gib, 30 * gib}}, dev: map[string]uint64{"/": 7, data: 7}},
			[]Disk{{Mount: "/", Total: 20 * gib, Free: 20 * gib}}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := tc.h.reader("testdata/empty", data).Read().Disks; !reflect.DeepEqual(got, tc.want) {
				t.Errorf("disks = %+v, want %+v", got, tc.want)
			}
		})
	}
}

// procWithMounts is a procfs holding only the given /proc/self/mountinfo.
func procWithMounts(t *testing.T, mountinfo string) string {
	t.Helper()
	proc := t.TempDir()
	if err := os.MkdirAll(filepath.Join(proc, "self"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(proc, "self", "mountinfo"), []byte(mountinfo), 0o644); err != nil {
		t.Fatal(err)
	}
	return proc
}

// Btrfs gives each subvolume a device id of its own, though all of them share the space of one
// filesystem. The mount the kernel names for each path tells them apart from a disk of their own.
func TestDisksOnBtrfsSubvolumes(t *testing.T) {
	const (
		data      = "/var/lib/mintyx"
		rootBtrfs = "29 1 0:26 /@ / rw,relatime shared:1 - btrfs /dev/vda2 rw,space_cache=v2,subvolid=256,subvol=/@\n"
		varBtrfs  = "30 29 0:27 /@var /var rw,relatime shared:2 - btrfs /dev/vda2 rw,space_cache=v2,subvolid=257,subvol=/@var\n"
		dataBtrfs = "32 29 0:28 /@mintyx /var/lib/mintyx rw,relatime shared:4 - btrfs /dev/vda2 rw,subvolid=258,subvol=/@mintyx\n"
		ownDisk   = "31 29 252:17 / /var/lib rw,relatime shared:3 - ext4 /dev/vdb1 rw\n"
	)
	shared := [2]uint64{20 * gib, 300 * mib}
	own := [2]uint64{100 * gib, 60 * gib}
	root := Disk{Mount: "/", Total: 20 * gib, Free: 300 * mib}
	ownVarLib := Disk{Mount: "/var/lib", Total: 100 * gib, Free: 60 * gib}
	for _, tc := range []struct {
		name, mountinfo string
		h               host
		want            []Disk
	}{
		{"a mounted subvolume of the root's filesystem is the root's disk", rootBtrfs + varBtrfs,
			host{
				space: map[string][2]uint64{"/": shared, "/var": shared},
				dev:   map[string]uint64{"/": 7, "/var": 8, "/var/lib": 8, data: 8},
				mnt:   map[string]uint64{"/": 29, data: 30},
			},
			[]Disk{root}},
		{"so is a subvolume nobody mounted", rootBtrfs,
			host{
				space: map[string][2]uint64{"/": shared, data: shared},
				dev:   map[string]uint64{"/": 7, "/var": 7, "/var/lib": 7, data: 9},
				mnt:   map[string]uint64{"/": 29, data: 29},
			},
			[]Disk{root}},
		{"a disk of its own is still listed", rootBtrfs + ownDisk,
			host{
				space: map[string][2]uint64{"/": shared, "/var/lib": own},
				dev:   map[string]uint64{"/": 7, "/var": 7, "/var/lib": 9, data: 9},
				mnt:   map[string]uint64{"/": 29, data: 31},
			},
			[]Disk{root, ownVarLib}},
		{"so is one mounted over a parent of a subvolume it hides", rootBtrfs + dataBtrfs + ownDisk,
			host{
				space: map[string][2]uint64{"/": shared, "/var/lib": own},
				dev:   map[string]uint64{"/": 7, "/var": 7, "/var/lib": 9, data: 9},
				mnt:   map[string]uint64{"/": 29, data: 31},
			},
			[]Disk{root, ownVarLib}},
		{"a root that is no block device, as in a container, tells nothing",
			"20 1 0:40 / / rw - overlay overlay rw,lowerdir=/l,upperdir=/u\n21 20 0:41 / /var/lib rw - overlay overlay rw\n",
			host{
				space: map[string][2]uint64{"/": shared, "/var/lib": shared},
				dev:   map[string]uint64{"/": 7, "/var": 7, "/var/lib": 8, data: 8},
				mnt:   map[string]uint64{"/": 20, data: 21},
			},
			[]Disk{root, {Mount: "/var/lib", Total: 20 * gib, Free: 300 * mib}}},
		{"a kernel without mount ids tells nothing either", rootBtrfs + varBtrfs,
			host{
				space: map[string][2]uint64{"/": shared, "/var": shared},
				dev:   map[string]uint64{"/": 7, "/var": 8, "/var/lib": 8, data: 8},
			},
			[]Disk{root, {Mount: "/var", Total: 20 * gib, Free: 300 * mib}}},
		{"an unreadable root leaves the subvolume to stand for it", rootBtrfs + varBtrfs,
			host{
				space: map[string][2]uint64{"/var": shared},
				dev:   map[string]uint64{"/": 7, "/var": 8, "/var/lib": 8, data: 8},
				mnt:   map[string]uint64{"/": 29, data: 30},
			},
			[]Disk{{Mount: "/var", Total: 20 * gib, Free: 300 * mib}}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := tc.h.reader(procWithMounts(t, tc.mountinfo), data).Read().Disks; !reflect.DeepEqual(got, tc.want) {
				t.Errorf("disks = %+v, want %+v", got, tc.want)
			}
		})
	}
}

func TestParseMountinfo(t *testing.T) {
	got := parseMountinfo("22 1 8:1 / / rw shared:1 master:2 - ext4 /dev/sda1 rw\n" +
		"40 22 8:17 / /srv/数据\u3000盘 rw - xfs /dev/disk/by-label/数据\u3000盘 rw\n" +
		"41 22 0:50 / /srv/my\\040data rw - tmpfs tmpfs rw\n" +
		"not a mountinfo line\n42 22 0:51 / /short rw\nx 22 0:52 / /odd rw - tmpfs tmpfs rw\n")
	want := map[uint64]mount{
		22: {fstype: "ext4", source: "/dev/sda1"},
		40: {fstype: "xfs", source: "/dev/disk/by-label/数据\u3000盘"},
		41: {fstype: "tmpfs", source: "tmpfs"},
	}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("parseMountinfo = %+v, want %+v", got, want)
	}
}

func TestBelowIsExactAtAnySize(t *testing.T) {
	for _, tc := range []struct {
		part, whole, percent uint64
		want                 bool
	}{
		{15, 100, 15, false},
		{14, 100, 15, true},
		{0, 100, 5, true},
		{0, 0, 5, false},
		// Products past 64 bits: 15% of 2^63 is 1383505805528216371.2.
		{1383505805528216371, 1 << 63, 15, true},
		{1383505805528216372, 1 << 63, 15, false},
	} {
		if got := below(tc.part, tc.whole, tc.percent); got != tc.want {
			t.Errorf("below(%d, %d, %d) = %v, want %v", tc.part, tc.whole, tc.percent, got, tc.want)
		}
	}
}

func TestDiskThresholds(t *testing.T) {
	for _, tc := range []struct {
		name        string
		total, free uint64
		want        Level
	}{
		{"plenty", 100 * gib, 50 * gib, OK},
		{"exactly 15% is fine", 100 * gib, 15 * gib, OK},
		{"just under 15%", 100 * gib, 15*gib - 1, Warn},
		{"exactly 5% still only warns", 100 * gib, 5 * gib, Warn},
		{"just under 5%", 100 * gib, 5*gib - 1, Danger},
		// On a small disk the bytes left decide first.
		{"20% of 10 GB is exactly 2 GB", 10 * gib, 2 * gib, OK},
		{"just under 2 GB", 10 * gib, 2*gib - 1, Warn},
		{"6% of 8 GB, exactly 500 MB", 8 * gib, 500 * mib, Warn},
		{"just under 500 MB though over 5%", 8 * gib, 500*mib - 1, Danger},
		{"4% of a 20 GB root", 20 * gib, 20 * gib / 25, Danger},
		{"full", 20 * gib, 0, Danger},
	} {
		if got := diskLevel(Disk{Mount: "/", Total: tc.total, Free: tc.free}); got != tc.want {
			t.Errorf("%s: level = %s, want %s", tc.name, got, tc.want)
		}
	}
}

func TestMemoryThresholds(t *testing.T) {
	const total = 2000 * mib
	for _, tc := range []struct {
		available uint64
		want      Level
	}{
		{1000 * mib, OK},
		{300 * mib, OK}, // exactly 15%
		{300*mib - 1, Warn},
		{100 * mib, Warn}, // exactly 5%
		{100*mib - 1, Danger},
		{0, Danger},
	} {
		if got := memoryLevel(total, tc.available); got != tc.want {
			t.Errorf("available %d of %d: level = %s, want %s", tc.available, uint64(total), got, tc.want)
		}
	}
	if got := memoryLevel(0, 0); got != OK {
		t.Errorf("no total: level = %s, want ok", got)
	}
}

func TestLoadThresholds(t *testing.T) {
	for _, tc := range []struct {
		load []float64
		cpus int
		want Level
	}{
		{[]float64{0.5, 0.4, 0.3}, 2, OK},
		{[]float64{9, 9, 4}, 2, OK}, // exactly twice the CPUs
		{[]float64{9, 9, 4.01}, 2, Warn},
		{[]float64{90, 90, 90}, 1, Warn}, // never worse than a warning
		{[]float64{30, 2, 1}, 1, OK},     // a short burst does not count
	} {
		r := Report{Load: tc.load, CPUs: tc.cpus}
		r.Evaluate()
		if r.Level != tc.want {
			t.Errorf("load %v on %d CPUs: level = %s, want %s", tc.load, tc.cpus, r.Level, tc.want)
		}
	}
}

func TestEvaluateTakesTheWorstLevel(t *testing.T) {
	total, low := 2000*mib, 50*mib
	r := Report{
		Load: []float64{5, 5, 5}, CPUs: 2,
		MemTotal: &total, MemAvailable: &low,
		Disks: []Disk{{Mount: "/", Total: 100 * gib, Free: 10 * gib}, {Mount: "/data", Total: 100 * gib, Free: 90 * gib}},
	}
	r.Evaluate()
	want := []Issue{{Kind: KindDisk, Level: Warn, Target: "/"}, {Kind: KindMemory, Level: Danger}, {Kind: KindLoad, Level: Warn}}
	if r.Level != Danger || !reflect.DeepEqual(r.Issues, want) {
		t.Errorf("level %s, issues %+v; want danger and %+v", r.Level, r.Issues, want)
	}
	if got := encode(t, Report{Issues: []Issue{{Kind: KindMemory, Level: Danger}}}); got != `{"cpus":0,"level":"","issues":[{"kind":"memory","level":"danger"}]}` {
		t.Errorf("an issue without a target encodes as %s", got)
	}
}

// The real system calls, where the panel runs.
func TestReadsTheRealRootOnLinux(t *testing.T) {
	r := New(Options{ProcDir: "testdata/empty", DataDir: t.TempDir()}).Read()
	if runtime.GOOS != "linux" {
		if len(r.Disks) != 0 {
			t.Errorf("disks = %+v; disks are read on Linux only", r.Disks)
		}
		return
	}
	if len(r.Disks) == 0 || r.Disks[0].Mount != "/" || r.Disks[0].Total == 0 || r.Disks[0].Free > r.Disks[0].Total {
		t.Errorf("disks = %+v, want the root filesystem first", r.Disks)
	}
	if r.CPUs < 1 {
		t.Errorf("cpus = %d", r.CPUs)
	}
}
