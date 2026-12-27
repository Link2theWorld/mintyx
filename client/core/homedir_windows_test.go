//go:build windows

package core

import (
	"strings"
	"testing"

	"golang.org/x/sys/windows"
)

func TestIsServiceAccountSID(t *testing.T) {
	if isServiceAccountSID(nil) {
		t.Fatal("nil SID reported as service account")
	}
	for _, kind := range []windows.WELL_KNOWN_SID_TYPE{
		windows.WinLocalSystemSid,
		windows.WinLocalServiceSid,
		windows.WinNetworkServiceSid,
	} {
		sid, err := windows.CreateWellKnownSid(kind)
		if err != nil {
			t.Fatalf("CreateWellKnownSid(%v): %v", kind, err)
		}
		if !isServiceAccountSID(sid) {
			t.Errorf("well-known service SID %v was not recognized", kind)
		}
	}
	for _, kind := range []windows.WELL_KNOWN_SID_TYPE{
		windows.WinBuiltinAdministratorsSid,
		windows.WinWorldSid,
	} {
		sid, err := windows.CreateWellKnownSid(kind)
		if err != nil {
			t.Fatalf("CreateWellKnownSid(%v): %v", kind, err)
		}
		if isServiceAccountSID(sid) {
			t.Errorf("non-service SID %v was misclassified as service account", kind)
		}
	}
}

func TestOpenValidatedHomeRootServiceAndInteractiveElevation(t *testing.T) {
	prevIdentity := windowsProcessIdentity
	t.Cleanup(func() {
		windowsProcessIdentity = prevIdentity
	})

	dir := t.TempDir()

	t.Run("service account without env fails closed", func(t *testing.T) {
		t.Setenv("MYNTRA_HOME_OWNER_SID", "")
		windowsProcessIdentity = func() (string, bool, error) {
			return "S-1-5-18", true, nil
		}
		root, err := openValidatedHomeRoot(dir, true)
		if root != nil {
			_ = root.Close()
		}
		if err == nil || !strings.Contains(err.Error(), "MYNTRA_HOME_OWNER_SID is required when running as a service") {
			t.Fatalf("openValidatedHomeRoot(service, unset) = %v, want service SID requirement", err)
		}
	})

	t.Run("interactive elevated user validates against own token SID when env is unset", func(t *testing.T) {
		t.Setenv("MYNTRA_HOME_OWNER_SID", "")
		windowsProcessIdentity = currentWindowsProcessIdentity
		_, isService, err := currentWindowsProcessIdentity()
		if err != nil {
			t.Fatalf("currentWindowsProcessIdentity: %v", err)
		}
		if isService {
			t.Skip("test runner itself runs under a Windows service account")
		}
		root, err := openValidatedHomeRoot(dir, true)
		if err != nil {
			t.Fatalf("openValidatedHomeRoot(interactive, unset): %v", err)
		}
		_ = root.Close()
	})

	t.Run("invalid env SID is still rejected for interactive elevated user", func(t *testing.T) {
		t.Setenv("MYNTRA_HOME_OWNER_SID", "S-1-5-18")
		windowsProcessIdentity = currentWindowsProcessIdentity
		root, err := openValidatedHomeRoot(dir, true)
		if root != nil {
			_ = root.Close()
		}
		if err == nil {
			t.Fatal("openValidatedHomeRoot accepted invalid MYNTRA_HOME_OWNER_SID")
		}
	})
}
