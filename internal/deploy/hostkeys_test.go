package deploy

import (
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"sync"
	"testing"
	"time"
)

// Each store stands for a separate deployer process, as when a script deploys several servers
// at once: none may write back a copy of the file that lacks another's new entry.
func TestKnownHostsKeepsEveryWriter(t *testing.T) {
	path := filepath.Join(t.TempDir(), "mintyx", "known_hosts.json")
	const writers = 12
	var wg sync.WaitGroup
	for i := range writers {
		wg.Go(func() {
			kh := OpenKnownHosts(path)
			if err := kh.Remember(fmt.Sprintf("192.0.2.%d:22", i), KnownHost{KeyType: "ssh-ed25519", Fingerprint: fmt.Sprintf("SHA256:%d", i)}); err != nil {
				t.Error(err)
			}
		})
	}
	wg.Wait()

	kh := OpenKnownHosts(path)
	for i := range writers {
		h, ok, err := kh.Lookup(fmt.Sprintf("192.0.2.%d:22", i))
		if err != nil || !ok || h.Fingerprint != fmt.Sprintf("SHA256:%d", i) {
			t.Fatalf("host %d: %+v, %v, %v; want it remembered", i, h, ok, err)
		}
	}
	if _, err := os.Stat(path + ".lock"); !errors.Is(err, fs.ErrNotExist) {
		t.Fatalf("the lock file was left behind: %v", err)
	}
}

// A process that died holding the lock must not lock everyone out for good.
func TestKnownHostsBreaksAStaleLock(t *testing.T) {
	path := filepath.Join(t.TempDir(), "known_hosts.json")
	lock := path + ".lock"
	if err := os.WriteFile(lock, nil, 0o600); err != nil {
		t.Fatal(err)
	}
	old := time.Now().Add(-time.Hour)
	if err := os.Chtimes(lock, old, old); err != nil {
		t.Fatal(err)
	}
	kh := OpenKnownHosts(path)
	if err := kh.Remember("192.0.2.1:22", KnownHost{KeyType: "ssh-ed25519", Fingerprint: "SHA256:x"}); err != nil {
		t.Fatal(err)
	}
	if _, ok, err := kh.Lookup("192.0.2.1:22"); err != nil || !ok {
		t.Fatalf("lookup = %v, %v", ok, err)
	}
}
