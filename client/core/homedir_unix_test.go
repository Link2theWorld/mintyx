//go:build (darwin || linux) && !android && !ios

package core

import (
	"os"
	"path/filepath"
	"syscall"
	"testing"
)

func TestOpenValidatedUnixHomeRootChecksOwnerWhenElevated(t *testing.T) {
	dir := t.TempDir()
	uid := os.Getuid()

	root, err := openValidatedUnixHomeRoot(dir, true, uid)
	if err != nil {
		t.Fatalf("matching owner rejected: %v", err)
	}
	_ = root.Close()

	if bad, err := openValidatedUnixHomeRoot(dir, true, uid+1); err == nil {
		_ = bad.Close()
		t.Fatal("mismatched owner accepted when elevated")
	}
}

func TestReclaimEntryInRootSkipsSymlinksHardlinksAndFifos(t *testing.T) {
	dir := t.TempDir()
	outside := filepath.Join(t.TempDir(), "outside")
	if err := os.WriteFile(outside, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	file := filepath.Join(dir, "file")
	if err := os.WriteFile(file, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.Link(file, filepath.Join(dir, "hardlink")); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(outside, filepath.Join(dir, "symlink")); err != nil {
		t.Fatal(err)
	}
	if err := syscall.Mkfifo(filepath.Join(dir, "fifo"), 0o600); err != nil {
		t.Fatal(err)
	}

	root, err := os.OpenRoot(dir)
	if err != nil {
		t.Fatal(err)
	}
	defer root.Close()

	foreign := os.Getuid() + 1
	gid := os.Getgid()
	for _, name := range []string{"hardlink", "symlink", "fifo"} {
		if ok, err := reclaimEntryInRoot(root, name, foreign, gid); ok || err != nil {
			t.Errorf("reclaimEntryInRoot(%q) = (%v, %v), want skipped", name, ok, err)
		}
	}
}
