//go:build linux

package hosthealth

import (
	"errors"
	"os"
	"strconv"
	"strings"
	"testing"
)

// The mount id statx(2) gives must be the one /proc/self/mountinfo lists for the mount itself.
func TestMountIDIsTheMountTablesID(t *testing.T) {
	b, err := os.ReadFile("/proc/self/mountinfo")
	if err != nil {
		t.Skipf("no mount table: %v", err)
	}
	points := map[uint64]string{}
	for line := range strings.Lines(string(b)) {
		f := strings.Split(line, " ")
		if len(f) < 5 {
			continue
		}
		if id, err := strconv.ParseUint(f[0], 10, 64); err == nil {
			points[id] = f[4]
		}
	}
	for path, want := range map[string]string{"/": "/", "/proc/self": "/proc"} {
		id, err := mountID(path)
		if errors.Is(err, errNoMountID) {
			t.Skip(err)
		}
		if err != nil {
			t.Fatal(err)
		}
		if got, ok := points[id]; !ok || got != want {
			t.Errorf("mountID(%q) = %d, which the mount table lists at %q, want %q", path, id, got, want)
		}
	}
	tmp, err := mountID(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	if _, ok := parseMountinfo(string(b))[tmp]; !ok {
		t.Error("the mount holding a temporary directory is not in the parsed mount table")
	}
}
