package naive

import (
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"testing"

	C "github.com/metacubex/mihomo/constant"
)

const testCA = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----\n"

func TestTrustedRootsReadsOnlyInsideTheHomeDirectory(t *testing.T) {
	home := t.TempDir()
	previous := C.Path.HomeDir()
	C.SetHomeDir(home)
	t.Cleanup(func() { C.SetHomeDir(previous) })
	if err := os.WriteFile(filepath.Join(home, "ca.pem"), []byte(testCA), 0o600); err != nil {
		t.Fatal(err)
	}
	outside := filepath.Join(t.TempDir(), "secret")
	if err := os.WriteFile(outside, []byte("secret"), 0o600); err != nil {
		t.Fatal(err)
	}

	for _, ca := range []string{"ca.pem", filepath.Join(home, "ca.pem")} {
		if got, err := (Option{CA: ca}).trustedRoots(); err != nil || got != testCA {
			t.Errorf("ca %q = %q, %v; want the file", ca, got, err)
		}
	}
	if got, err := (Option{CA: outside, CAStr: testCA}).trustedRoots(); err != nil || got != testCA {
		t.Errorf("ca-str = %q, %v; want it over ca", got, err)
	}

	escapes := []string{outside, filepath.Join("..", filepath.Base(filepath.Dir(outside)), "secret")}
	if runtime.GOOS == "windows" {
		escapes = append(escapes, `\\localhost\c$\Windows\win.ini`)
	}
	for _, ca := range escapes {
		got, err := (Option{CA: ca}).trustedRoots()
		var notSafe C.ErrNotSafePath
		if !errors.As(err, &notSafe) || got != "" {
			t.Errorf("ca %q outside the home directory = %q, %v; want it refused unread", ca, got, err)
		}
	}
}
