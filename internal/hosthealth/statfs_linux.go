//go:build linux

package hosthealth

import (
	"errors"
	"syscall"
)

var errNoBlocks = errors.New("hosthealth: the filesystem reports no size")

func statfs(path string) (total, free uint64, err error) {
	var st syscall.Statfs_t
	if err := syscall.Statfs(path, &st); err != nil {
		return 0, 0, err
	}
	// f_blocks and f_bavail count f_frsize units; kernels that leave it 0 mean f_bsize.
	var size uint64
	switch {
	case st.Frsize > 0:
		size = uint64(st.Frsize)
	case st.Bsize > 0:
		size = uint64(st.Bsize)
	}
	// Some container filesystems report no blocks at all: that is no reading, not a full disk.
	if size == 0 || st.Blocks == 0 {
		return 0, 0, errNoBlocks
	}
	return st.Blocks * size, st.Bavail * size, nil
}

func device(path string) (uint64, error) {
	var st syscall.Stat_t
	if err := syscall.Stat(path, &st); err != nil {
		return 0, err
	}
	return uint64(st.Dev), nil
}
