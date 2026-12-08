package hosthealth

import (
	"errors"
	"reflect"
	"testing"
)

// fourK is 20 GiB in 4 KiB blocks.
const fourK = 5 << 20

func TestBlockCountsInBytes(t *testing.T) {
	for _, tc := range []struct {
		name        string
		c           blockCounts
		total, free uint64
		err         error
	}{
		{"blocks of the fragment size",
			blockCounts{Blocks: fourK, Bfree: fourK / 2, Bavail: fourK / 2, Frsize: 4096, Bsize: 4096}, 20 * gib, 10 * gib, nil},
		{"the fragment size is the unit, not the block size",
			blockCounts{Blocks: 4 * fourK, Bfree: 2 * fourK, Bavail: 2 * fourK, Frsize: 1024, Bsize: 4096}, 20 * gib, 10 * gib, nil},
		{"no fragment size means the block size",
			blockCounts{Blocks: fourK, Bfree: fourK / 2, Bavail: fourK / 2, Bsize: 4096}, 20 * gib, 10 * gib, nil},
		{"a nonsense fragment size means the block size too",
			blockCounts{Blocks: fourK, Bfree: fourK / 2, Bavail: fourK / 2, Frsize: -1, Bsize: 4096}, 20 * gib, 10 * gib, nil},
		{"no unit at all is no reading",
			blockCounts{Blocks: fourK, Bfree: fourK / 2, Bavail: fourK / 2}, 0, 0, errNoBlocks},
		{"no blocks, as some containers report, is no reading rather than a full disk",
			blockCounts{Frsize: 4096, Bsize: 4096}, 0, 0, errNoBlocks},
		{"full to the last block",
			blockCounts{Blocks: fourK, Frsize: 4096, Bsize: 4096}, 20 * gib, 0, nil},
	} {
		total, free, err := tc.c.bytes()
		if total != tc.total || free != tc.free || !errors.Is(err, tc.err) {
			t.Errorf("%s: %d, %d, %v; want %d, %d, %v", tc.name, total, free, err, tc.total, tc.free, tc.err)
		}
	}
}

// ext4 keeps 5% of a filesystem back for root unless told otherwise. A root disk filled until df
// shows 4% left still has about 9% of its blocks unused, which alone would only warn; it counts as
// the 4% ordinary writers can still use, and is in danger.
func TestSpaceKeptForRootIsNotFree(t *testing.T) {
	c := blockCounts{Blocks: fourK, Bfree: fourK * 9 / 100, Bavail: fourK * 4 / 100, Frsize: 4096, Bsize: 4096}
	if _, free, err := c.bytes(); err != nil || free != c.Bavail*4096 {
		t.Fatalf("free = %d, %v; want the %d bytes ordinary writers may use", free, err, c.Bavail*4096)
	}
	r := New(Options{ProcDir: "testdata/empty", Statfs: func(string) (uint64, uint64, error) { return c.bytes() }}).Read()
	want := []Issue{{Kind: KindDisk, Level: Danger, Target: "/"}}
	if r.Level != Danger || !reflect.DeepEqual(r.Issues, want) {
		t.Errorf("level %s, issues %+v; want the root disk in danger", r.Level, r.Issues)
	}
}
