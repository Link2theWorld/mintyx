package deploy

import (
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"testing"
	"time"
)

func sameRecord(a, b PairingRecord) bool {
	return a.HostKey == b.HostKey && a.TokenName == b.TokenName && a.TokenSHA256 == b.TokenSHA256 &&
		a.PublicKey == b.PublicKey && a.PairedAt.Equal(b.PairedAt)
}

func TestPairingRecordsSwap(t *testing.T) {
	path := filepath.Join(t.TempDir(), "mintyx", "myntra_pairings.json")
	records := OpenPairingRecords(path)
	at := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)
	first := PairingRecord{HostKey: "SHA256:a", TokenName: "Myntra", TokenSHA256: "11", PublicKey: "ssh-ed25519 AAAAone", PairedAt: at}
	second := PairingRecord{HostKey: "SHA256:a", TokenName: "Myntra 2", TokenSHA256: "22", PublicKey: "ssh-ed25519 AAAAtwo", PairedAt: at.Add(time.Hour)}

	if _, found, err := records.Swap(pairingKey("VPS.Example", 22), first); err != nil || found {
		t.Fatalf("first swap: found %v, err %v", found, err)
	}
	// Myntra matches the host without regard to case, so the records do too.
	prev, found, err := records.Swap(pairingKey("vps.example", 22), second)
	if err != nil || !found || !sameRecord(prev, first) {
		t.Fatalf("second swap = %+v, %v, %v; want the first record", prev, found, err)
	}
	if _, found, _ := OpenPairingRecords(path).Swap(pairingKey("vps.example", 2222), first); found {
		t.Fatal("another port shared a record")
	}
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	if runtime.GOOS != "windows" && info.Mode().Perm() != 0o600 {
		t.Fatalf("records file mode = %v, want 0600", info.Mode().Perm())
	}
	if _, err := os.Stat(path + ".lock"); !os.IsNotExist(err) {
		t.Fatalf("lock left behind: %v", err)
	}
}

func TestPairingRecordsReplaceDamagedFile(t *testing.T) {
	path := filepath.Join(t.TempDir(), "myntra_pairings.json")
	if err := os.WriteFile(path, []byte("{not json"), 0o600); err != nil {
		t.Fatal(err)
	}
	r := PairingRecord{HostKey: "SHA256:a", TokenName: "Myntra"}
	if _, found, err := OpenPairingRecords(path).Swap("vps.example:22", r); err != nil || found {
		t.Fatalf("swap over a damaged file: found %v, err %v", found, err)
	}
	if prev, found, err := OpenPairingRecords(path).Swap("vps.example:22", r); err != nil || !found || !sameRecord(prev, r) {
		t.Fatalf("record after the damaged file = %+v, %v, %v", prev, found, err)
	}
}

func TestLockPairing(t *testing.T) {
	path := filepath.Join(t.TempDir(), "mintyx", "myntra_pairings.json")
	unlock, err := lockPairing(path, pairingKey("vps.example", 22))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := lockPairing(path, pairingKey("vps.example", 22)); !errors.Is(err, ErrPairingInProgress) {
		t.Fatalf("second hold of the same server: err = %v, want ErrPairingInProgress", err)
	}
	other, err := lockPairing(path, pairingKey("vps.example", 2222))
	if err != nil {
		t.Fatalf("another server waited for this one: %v", err)
	}
	other()
	unlock()
	again, err := lockPairing(path, pairingKey("vps.example", 22))
	if err != nil {
		t.Fatalf("hold after unlock: %v", err)
	}
	again()
}
