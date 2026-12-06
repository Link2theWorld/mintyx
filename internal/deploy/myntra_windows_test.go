//go:build windows

package deploy

import (
	"errors"
	"path/filepath"
	"strings"
	"testing"
)

func TestWindowsPairingInboxAndURLDetection(t *testing.T) {
	t.Setenv("LOCALAPPDATA", `C:\Users\example\AppData\Local`)
	dir, err := defaultPairingInboxDir()
	if err != nil {
		t.Fatal(err)
	}
	want := filepath.Join(`C:\Users\example\AppData\Local`, "Myntra", "pairing")
	if dir != want {
		t.Fatalf("inbox dir = %q, want %q", dir, want)
	}
	if hasWindowsURLHandler("mintyx-test-unregistered-scheme-9b98") {
		t.Fatal("reported a nonexistent URL scheme as installed")
	}
	// Verify CheckMyntraAvailable returns either nil (if Myntra is installed on this PC) or ErrMyntraNotInstalled.
	if err := CheckMyntraAvailable(); err != nil && !errors.Is(err, ErrMyntraNotInstalled) {
		t.Fatalf("CheckMyntraAvailable = %v, want nil or ErrMyntraNotInstalled", err)
	}
	if !strings.HasPrefix(myntraPairURL, "myntra://pair") || strings.ContainsAny(myntraPairURL, "?#") {
		t.Fatalf("myntraPairURL = %q, must have no query or fragment", myntraPairURL)
	}
}
