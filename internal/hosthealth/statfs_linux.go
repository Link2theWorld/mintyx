//go:build linux

package hosthealth

import (
	"errors"
	"syscall"

	"golang.org/x/sys/unix"
)

var errNoMountID = errors.New("hosthealth: the kernel gives no mount id, which takes Linux 5.8")

func statfs(path string) (total, free uint64, err error) {
	var st syscall.Statfs_t
	if err := syscall.Statfs(path, &st); err != nil {
		return 0, 0, err
	}
	// The counts are 64 bits wide everywhere, the units only on some CPUs.
	return blockCounts{
		Blocks: st.Blocks, Bfree: st.Bfree, Bavail: st.Bavail,
		Frsize: int64(st.Frsize), Bsize: int64(st.Bsize),
	}.bytes()
}

func device(path string) (uint64, error) {
	var st syscall.Stat_t
	if err := syscall.Stat(path, &st); err != nil {
		return 0, err
	}
	return uint64(st.Dev), nil
}

func mountID(path string) (uint64, error) {
	var st unix.Statx_t
	if err := unix.Statx(unix.AT_FDCWD, path, 0, unix.STATX_MNT_ID, &st); err != nil {
		return 0, err
	}
	if st.Mask&unix.STATX_MNT_ID == 0 {
		return 0, errNoMountID
	}
	return st.Mnt_id, nil
}
