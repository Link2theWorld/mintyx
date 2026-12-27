//go:build (darwin || linux) && !android && !ios

package core

import (
	"fmt"
	"io/fs"
	"os"
	"syscall"
)

func isProcessElevated() bool {
	return os.Geteuid() == 0 && realUid != 0
}

func openValidatedHomeRoot(dir string, elevated bool) (*os.Root, error) {
	return openValidatedUnixHomeRoot(dir, elevated, realUid)
}

func openValidatedUnixHomeRoot(dir string, elevated bool, expectedUid int) (*os.Root, error) {
	linfo, err := os.Lstat(dir)
	if err != nil {
		return nil, err
	}
	if linfo.Mode()&fs.ModeSymlink != 0 {
		return nil, errSymlinkRejected
	}
	if !linfo.IsDir() {
		return nil, fmt.Errorf("home directory %q is not a directory", dir)
	}
	root, err := os.OpenRoot(dir)
	if err != nil {
		return nil, err
	}
	if !elevated {
		return root, nil
	}
	lstat, ok := linfo.Sys().(*syscall.Stat_t)
	if !ok {
		_ = root.Close()
		return nil, fmt.Errorf("home directory %q stat unavailable", dir)
	}
	rinfo, err := root.Stat(".")
	if err != nil {
		_ = root.Close()
		return nil, err
	}
	rstat, ok := rinfo.Sys().(*syscall.Stat_t)
	if !ok || !rinfo.IsDir() {
		_ = root.Close()
		return nil, fmt.Errorf("home directory %q root stat unavailable", dir)
	}
	if rstat.Dev != lstat.Dev || rstat.Ino != lstat.Ino {
		_ = root.Close()
		return nil, fmt.Errorf("home directory %q changed during open", dir)
	}
	if int(rstat.Uid) != expectedUid {
		_ = root.Close()
		return nil, fmt.Errorf("home directory %q is owned by uid %d, want %d", dir, rstat.Uid, expectedUid)
	}
	return root, nil
}

func checkReadFileFd(f *os.File) error {
	info, err := f.Stat()
	if err != nil {
		return err
	}
	if !info.Mode().IsRegular() {
		return fmt.Errorf("file %q is not regular", f.Name())
	}
	stat, ok := info.Sys().(*syscall.Stat_t)
	if !ok {
		return fmt.Errorf("file %q stat unavailable", f.Name())
	}
	if stat.Nlink != 1 {
		return errHardlinkRejected
	}
	return nil
}

func chownOpenFile(f *os.File) error {
	if !isProcessElevated() {
		return nil
	}
	return f.Chown(realUid, realGid)
}

func chownHomeDir(root *os.Root, rel string) error {
	if !isProcessElevated() {
		return nil
	}
	dir, err := root.Open(rel)
	if err != nil {
		return err
	}
	defer dir.Close()
	info, err := dir.Stat()
	if err != nil {
		return err
	}
	if !info.IsDir() {
		return errSymlinkRejected
	}
	return dir.Chown(realUid, realGid)
}
