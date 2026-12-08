package hosthealth

import (
	"math"
	"strconv"
	"strings"
)

// parseLoadavg reads /proc/loadavg, "0.12 0.08 0.05 1/123 4567": the 1, 5 and 15 minute averages first.
func parseLoadavg(s string) ([]float64, bool) {
	f := strings.Fields(s)
	if len(f) < 3 {
		return nil, false
	}
	out := make([]float64, 3)
	for i := range out {
		v, err := strconv.ParseFloat(f[i], 64)
		if err != nil || !(v >= 0) || math.IsInf(v, 0) {
			return nil, false
		}
		out[i] = v
	}
	return out, true
}

// parseUptime reads /proc/uptime, "1234567.89 2345678.90": seconds since boot, then idle time.
func parseUptime(s string) (int64, bool) {
	f := strings.Fields(s)
	if len(f) == 0 {
		return 0, false
	}
	v, err := strconv.ParseFloat(f[0], 64)
	if err != nil || !(v >= 0) || v >= 1<<62 {
		return 0, false
	}
	return int64(v), true
}

type meminfo struct {
	total, available, swapTotal, swapFree *uint64
}

// parseMeminfo reads the lines of /proc/meminfo it needs, such as "MemTotal:  2048000 kB", whose
// unit is KiB whatever its name. A line it cannot read counts as missing. MemAvailable is missing
// on kernels before 3.14 and in some containers.
func parseMeminfo(s string) meminfo {
	var m meminfo
	for line := range strings.Lines(s) {
		key, value, ok := strings.Cut(line, ":")
		if !ok {
			continue
		}
		var dst **uint64
		switch key {
		case "MemTotal":
			dst = &m.total
		case "MemAvailable":
			dst = &m.available
		case "SwapTotal":
			dst = &m.swapTotal
		case "SwapFree":
			dst = &m.swapFree
		default:
			continue
		}
		f := strings.Fields(value)
		if len(f) != 2 || f[1] != "kB" {
			continue
		}
		kib, err := strconv.ParseUint(f[0], 10, 64)
		if err != nil || kib > math.MaxUint64>>10 {
			continue
		}
		b := kib << 10
		*dst = &b
	}
	return m
}

// mount is where a line of /proc/self/mountinfo says a mounted filesystem comes from.
type mount struct{ fstype, source string }

// parseMountinfo maps each mount id in /proc/self/mountinfo to its filesystem type and source,
// left as the kernel escapes them. Fields are split on the ASCII space alone: the kernel escapes
// that one in a path and leaves any other, such as U+3000, as it is.
func parseMountinfo(s string) map[uint64]mount {
	out := map[uint64]mount{}
	space := func(r rune) bool { return r == ' ' || r == '\n' }
	for line := range strings.Lines(s) {
		pre, post, ok := strings.Cut(line, " - ")
		if !ok {
			continue
		}
		f, g := strings.FieldsFunc(pre, space), strings.FieldsFunc(post, space)
		if len(f) < 5 || len(g) < 2 {
			continue
		}
		id, err := strconv.ParseUint(f[0], 10, 64)
		if err != nil {
			continue
		}
		out[id] = mount{fstype: g[0], source: g[1]}
	}
	return out
}
