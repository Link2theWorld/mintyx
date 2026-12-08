package hosthealth

import "errors"

var errNoBlocks = errors.New("hosthealth: the filesystem reports no size")

// blockCounts is what statfs(2) says about a filesystem's size, in the filesystem's own units.
// The system call's struct differs from one system and CPU to another; this one does not, so the
// arithmetic is tested wherever the tests run.
type blockCounts struct {
	// Blocks is the filesystem's size. Bfree counts the blocks not in use and Bavail those an
	// ordinary writer may still use: Bfree less the blocks kept back for root, by default 5% of
	// an ext4 filesystem.
	Blocks, Bfree, Bavail uint64
	// Frsize is the unit the counts are in; kernels that leave it 0 mean Bsize.
	Frsize, Bsize int64
}

// bytes gives the filesystem's size and the space still free, as df shows them: the blocks kept
// back for root do not count as free, so a disk ordinary programs can no longer write to reads
// as full rather than as a few per cent short of it.
func (c blockCounts) bytes() (total, free uint64, err error) {
	size := c.Frsize
	if size <= 0 {
		size = c.Bsize
	}
	// Some container filesystems report no blocks at all: that is no reading, not a full disk.
	if size <= 0 || c.Blocks == 0 {
		return 0, 0, errNoBlocks
	}
	return c.Blocks * uint64(size), c.Bavail * uint64(size), nil
}
