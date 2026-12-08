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

// parseMountinfo maps each mount point in /proc/self/mountinfo to its filesystem type and source.
// A mount point listed twice keeps its later line, the mount on top.
func parseMountinfo(s string) map[string]mount {
	out := map[string]mount{}
	for line := range strings.Lines(s) {
		pre, post, ok := strings.Cut(line, " - ")
		if !ok {
			continue
		}
		f, g := strings.Fields(pre), strings.Fields(post)
		if len(f) < 5 || len(g) < 2 {
			continue
		}
		out[unescapeMount(f[4])] = mount{fstype: g[0], source: unescapeMount(g[1])}
	}
	return out
}

// unescapeMount undoes the kernel's octal escapes, such as \040 for a space.
func unescapeMount(s string) string {
	if !strings.Contains(s, `\`) {
		return s
	}
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		if s[i] == '\\' && i+4 <= len(s) {
			if c, err := strconv.ParseUint(s[i+1:i+4], 8, 8); err == nil {
				b.WriteByte(byte(c))
				i += 3
				continue
			}
		}
		b.WriteByte(s[i])
	}
	return b.String()
}
