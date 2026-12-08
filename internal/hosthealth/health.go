// Package hosthealth reads how the server the panel runs on is doing: uptime, load, memory and
// the disks the panel writes to, and judges each against fixed thresholds. It reads procfs and
// statfs only: no network, no other programs.
package hosthealth

import "math/bits"

// Level is how close a reading is to trouble.
type Level string

const (
	OK     Level = "ok"
	Warn   Level = "warn"
	Danger Level = "danger"
)

func (l Level) rank() int {
	switch l {
	case Warn:
		return 1
	case Danger:
		return 2
	}
	return 0
}

// Kind is what an issue is about.
type Kind string

const (
	KindDisk   Kind = "disk"
	KindMemory Kind = "memory"
	KindLoad   Kind = "load"
)

// Disk is one filesystem: the root, or the one holding the panel's data when that is another.
type Disk struct {
	Mount string `json:"mount"`
	// Total is the filesystem's size and Free what an ordinary writer may still use, in bytes, as
	// df shows them: blocks kept back for root do not count as free.
	Total uint64 `json:"total"`
	Free  uint64 `json:"free"`
}

// Issue is a reading past a threshold. Target is the disk's mount point, empty for memory and load.
type Issue struct {
	Kind   Kind   `json:"kind"`
	Level  Level  `json:"level"`
	Target string `json:"target,omitempty"`
}

// Report is what GET /api/host/health answers. A reading that could not be taken is left out, while
// a real zero, such as a server without swap, still shows. Issues is never nil.
type Report struct {
	UptimeSec *int64 `json:"uptimeSec,omitempty"`
	// Load is the 1, 5 and 15 minute load averages.
	Load []float64 `json:"load,omitempty"`
	CPUs int       `json:"cpus"`
	// Memory in bytes, from /proc/meminfo.
	MemTotal     *uint64 `json:"memTotal,omitempty"`
	MemAvailable *uint64 `json:"memAvailable,omitempty"`
	SwapTotal    *uint64 `json:"swapTotal,omitempty"`
	SwapFree     *uint64 `json:"swapFree,omitempty"`
	Disks        []Disk  `json:"disks,omitempty"`
	// Level is the worst issue's, ok when there is none.
	Level  Level   `json:"level"`
	Issues []Issue `json:"issues"`
}

// The thresholds are fixed, not settings. Disk space counts in binary units, as the API's bytes do.
const (
	diskWarnPercent   = 15
	diskWarnFree      = 2 << 30 // 2 GiB
	diskDangerPercent = 5
	diskDangerFree    = 500 << 20 // 500 MiB
	memWarnPercent    = 15
	memDangerPercent  = 5
	// A loaded server is slow, not yet broken, so load is never worse than a warning.
	loadWarnPerCPU = 2
)

// below reports whether part is less than percent per cent of whole, exactly, at any size.
func below(part, whole, percent uint64) bool {
	hi, lo := bits.Mul64(part, 100)
	limHi, limLo := bits.Mul64(whole, percent)
	return hi < limHi || (hi == limHi && lo < limLo)
}

// diskLevel judges a filesystem by the space left, as a share of its size and in bytes: either
// one past a threshold is enough, so small disks warn early and large ones before the last few GB.
func diskLevel(d Disk) Level {
	switch {
	case below(d.Free, d.Total, diskDangerPercent) || d.Free < diskDangerFree:
		return Danger
	case below(d.Free, d.Total, diskWarnPercent) || d.Free < diskWarnFree:
		return Warn
	}
	return OK
}

// memoryLevel judges MemAvailable, the kernel's estimate of what can be used without swapping.
func memoryLevel(total, available uint64) Level {
	switch {
	case total == 0:
		return OK
	case below(available, total, memDangerPercent):
		return Danger
	case below(available, total, memWarnPercent):
		return Warn
	}
	return OK
}

// loadLevel looks at the 15 minute average, so a short burst does not count.
func loadLevel(load15 float64, cpus int) Level {
	if cpus > 0 && load15 > loadWarnPerCPU*float64(cpus) {
		return Warn
	}
	return OK
}

// Evaluate sets Level and Issues from the readings: disks first, in their order, then memory,
// then load. Memory is judged only when MemAvailable was read; swap is not judged.
func (r *Report) Evaluate() {
	r.Issues = []Issue{}
	add := func(kind Kind, level Level, target string) {
		if level != OK {
			r.Issues = append(r.Issues, Issue{Kind: kind, Level: level, Target: target})
		}
	}
	for _, d := range r.Disks {
		add(KindDisk, diskLevel(d), d.Mount)
	}
	if r.MemTotal != nil && r.MemAvailable != nil {
		add(KindMemory, memoryLevel(*r.MemTotal, *r.MemAvailable), "")
	}
	if len(r.Load) == 3 {
		add(KindLoad, loadLevel(r.Load[2], r.CPUs), "")
	}
	r.Level = OK
	for _, i := range r.Issues {
		if i.Level.rank() > r.Level.rank() {
			r.Level = i.Level
		}
	}
}
