//go:build linux

package hosthealth

import "syscall"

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
