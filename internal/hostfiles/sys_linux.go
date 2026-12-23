package hostfiles

import (
	"errors"
	"io/fs"
	"os"
	"strconv"
	"strings"

	"golang.org/x/sys/unix"
)

// realPath is where the kernel has the open directory, whatever its path leads to by now.
func realPath(dir *os.File, _ string) (string, error) {
	return os.Readlink("/proc/self/fd/" + strconv.Itoa(int(dir.Fd())))
}

// renameNew renames without replacing anything.
func renameNew(_ *Files, a *spot, from string, b *spot, to string) error {
	err := unix.Renameat2(int(a.dir.Fd()), from, int(b.dir.Fd()), to, unix.RENAME_NOREPLACE)
	// The kernel or the file system does not know the flag. EINVAL has other reasons too, which the
	// plain rename then gives.
	if errors.Is(err, unix.ENOSYS) || errors.Is(err, unix.EINVAL) {
		if _, err := b.root.Lstat(to); err == nil {
			return fs.ErrExist
		}
		err = unix.Renameat(int(a.dir.Fd()), from, int(b.dir.Fd()), to)
	}
	return err
}

func syncDisk(dir *os.File) error { return unix.Syncfs(int(dir.Fd())) }

// freeSpace is what root may still use on the disk dir is on.
func freeSpace(dir *os.File) (uint64, bool) {
	var st unix.Statfs_t
	if err := unix.Fstatfs(int(dir.Fd()), &st); err != nil || st.Blocks == 0 {
		return 0, false
	}
	size := uint64(st.Bsize)
	if st.Frsize > 0 {
		size = uint64(st.Frsize)
	}
	return st.Bfree * size, true
}

// copyAttrs copies what a file has besides its content, owner and mode: access lists, SELinux's
// label. File capabilities are left out, as they are when the kernel sees a file written to.
func copyAttrs(from, to *os.File) {
	names := make([]byte, 16<<10)
	n, err := unix.Flistxattr(int(from.Fd()), names)
	if err != nil {
		return
	}
	value := make([]byte, 64<<10)
	for name := range strings.SplitSeq(string(names[:n]), "\x00") {
		if name == "" || name == "security.capability" {
			continue
		}
		if n, err := unix.Fgetxattr(int(from.Fd()), name, value); err == nil {
			_ = unix.Fsetxattr(int(to.Fd()), name, value[:n], 0)
		}
	}
}
