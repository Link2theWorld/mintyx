//go:build windows

package deploy

import (
	"strings"
	"testing"
)

// Two computers of a domain user can share a redirected %APPDATA%; each keeps its own
// %LOCALAPPDATA%, and with it its own record of what it paired.
func TestPairingRecordsStayOnThisComputer(t *testing.T) {
	shared := t.TempDir()
	t.Setenv("APPDATA", shared)
	key := pairingKey("vps.example", 22)
	for i, token := range []string{"Myntra", "Myntra 2"} {
		t.Setenv("LOCALAPPDATA", t.TempDir())
		path, err := DefaultPairingRecordsPath()
		if err != nil {
			t.Fatal(err)
		}
		if strings.HasPrefix(path, shared) {
			t.Fatalf("records at %s, in the shared %%APPDATA%%", path)
		}
		if _, found, err := OpenPairingRecords(path).Swap(key, PairingRecord{TokenName: token}); err != nil || found {
			t.Fatalf("computer %d found a record it did not write: found %v, err %v", i+1, found, err)
		}
	}
}
