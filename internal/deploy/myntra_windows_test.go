//go:build windows

package deploy

import (
	"errors"
	"path/filepath"
	"testing"
)

func TestWindowsPairingInboxAndURLDetection(t *testing.T) {
	t.Setenv("LOCALAPPDATA", `C:\Users\example\AppData\Local`)
	for e, folder := range map[myntraEdition]string{standardMyntra: "Myntra", concordMyntra: "Myntra Concord"} {
		dir, err := pairingInboxDir(e)
		if err != nil {
			t.Fatal(err)
		}
		if want := filepath.Join(`C:\Users\example\AppData\Local`, folder, "pairing"); dir != want {
			t.Fatalf("inbox dir = %q, want %q", dir, want)
		}
	}
	if hasWindowsURLHandler("mintyx-test-unregistered-scheme-9b98") {
		t.Fatal("reported a nonexistent URL scheme as installed")
	}
	// Verify CheckMyntraAvailable returns either nil (if Myntra is installed on this PC) or ErrMyntraNotInstalled.
	if err := CheckMyntraAvailable(); err != nil && !errors.Is(err, ErrMyntraNotInstalled) {
		t.Fatalf("CheckMyntraAvailable = %v, want nil or ErrMyntraNotInstalled", err)
	}
}
