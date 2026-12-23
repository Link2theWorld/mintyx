//go:build !linux

package hostfiles

import (
	"io/fs"
	"os"
	"path"
	"path/filepath"
)

func realPath(_ *os.File, name string) (string, error) { return filepath.EvalSymlinks(name) }

func renameNew(f *Files, a *spot, from string, b *spot, to string) error {
	if _, err := b.root.Lstat(to); err == nil {
		return fs.ErrExist
	}
	return os.Rename(f.host(path.Join(a.real, from)), f.host(path.Join(b.real, to)))
}

func syncDisk(*os.File) error { return nil }

func freeSpace(*os.File) (uint64, bool) { return 0, false }

func copyAttrs(_, _ *os.File) {}
