package core

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestHostPathsOffTheLocalDiskAreNeverOpened(t *testing.T) {
	for _, path := range []string{
		`\\server\share\Myntra.exe`,
		`\\host@8080\DavWWWRoot\Myntra.exe`,
		`\\?\UNC\server\share\Myntra.exe`,
		`\\.\C:\Myntra.exe`,
		`\??\C:\Myntra.exe`,
		`C:Myntra.exe`,
		`Myntra.exe`,
		`1:\Myntra.exe`,
		``,
	} {
		if _, ok := localHostPath(path); ok {
			t.Errorf("%q counts as a local path", path)
		}
	}
	for _, path := range []string{`C:\Program Files\Myntra\Myntra.exe`, `\\?\D:\Myntra\Myntra.exe`} {
		if _, ok := localHostPath(path); !ok {
			t.Errorf("%q does not count as a local path", path)
		}
	}
}

func TestHostPathsMatchAsWindowsComparesThem(t *testing.T) {
	dir := t.TempDir()
	host := filepath.Join(dir, hostName)
	if err := os.WriteFile(host, nil, 0o755); err != nil {
		t.Fatal(err)
	}
	link := filepath.Join(dir, "Alias.exe")
	if err := os.Link(host, link); err != nil {
		t.Fatal(err)
	}

	for _, path := range []string{strings.ToUpper(host), `\\?\` + host, link} {
		if err := matchHostIn(dir, path); err != nil {
			t.Errorf("host %s refused: %v", path, err)
		}
	}
}

func TestHostPathsFoldOnlyWhereWindowsDoes(t *testing.T) {
	for _, c := range []struct {
		path, want string
		same       bool
	}{
		{`C:\USERS\` + "\u00c9" + `MILE\MYNTRA.EXE`, `C:\Users\` + "\u00e9" + `mile\Myntra.exe`, true},
		{`D:\Kit` + "\u017f" + `\Myntra.exe`, `D:\Kits\Myntra.exe`, false},
		{`D:\` + "\u212a" + `its\Myntra.exe`, `D:\Kits\Myntra.exe`, false},
	} {
		if sameHostPath(c.path, c.want) != c.same {
			t.Errorf("sameHostPath(%+q, %q) = %v", c.path, c.want, !c.same)
		}
	}
}
