package deploy

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io/fs"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"
)

// PairingRecord is what this computer remembers of its latest Myntra pairing with a server, so
// the next pairing can take back the credentials Myntra then drops. It holds no secret.
type PairingRecord struct {
	// HostKey is the SHA-256 fingerprint of the server's host key when it was paired.
	HostKey   string `json:"hostKey"`
	TokenName string `json:"tokenName"`
	// TokenSHA256 is the panel's own hash of the API token: it names the token and cannot be used as one.
	TokenSHA256 string `json:"tokenSha256"`
	// PublicKey is the key the pairing authorized for mintyx-link, as "ssh-ed25519 AAAA…": the
	// options and comment of its authorized_keys line may be edited later, the key itself not.
	PublicKey string    `json:"publicKey"`
	PairedAt  time.Time `json:"pairedAt"`
}

// PairingRecords is one JSON file of pairing records, shared by deployer processes like KnownHosts.
type PairingRecords struct {
	path string
	mu   sync.Mutex
}

type pairingRecordsFile struct {
	Servers map[string]PairingRecord `json:"servers"`
}

// DefaultPairingRecordsPath is mintyx/myntra_pairings.json in a directory that never leaves this
// computer, since a record that roamed to another computer would have that one take back the
// credentials this one's Myntra still uses.
func DefaultPairingRecordsPath() (string, error) {
	dir, err := pairingRecordsDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "mintyx", "myntra_pairings.json"), nil
}

func OpenPairingRecords(path string) *PairingRecords { return &PairingRecords{path: path} }

// lockPairing keeps a pairing of the server named key to this process until unlock: two pairings
// of one server could otherwise read Myntra's receipts in another order than Myntra took their
// bundles, and the record would name the bundle Myntra dropped. A second pairing gets
// ErrPairingInProgress at once. The operating system lets go of the lock when a process ends.
func lockPairing(recordsPath, key string) (unlock func(), err error) {
	dir := filepath.Dir(recordsPath)
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return nil, err
	}
	sum := sha256.Sum256([]byte(key))
	f, err := os.OpenFile(filepath.Join(dir, "myntra_pairing-"+hex.EncodeToString(sum[:8])+".lock"), os.O_RDWR|os.O_CREATE, 0o600)
	if err != nil {
		return nil, err
	}
	held, err := tryLockFile(f)
	if !held {
		_ = f.Close()
		if err == nil {
			err = ErrPairingInProgress
		}
		return nil, err
	}
	return func() {
		unlockFile(f)
		_ = f.Close()
	}, nil
}

// pairingKey names a server the way Myntra tells servers apart: SSH host, in lower case, and port.
func pairingKey(host string, port int) string {
	return net.JoinHostPort(strings.ToLower(host), strconv.Itoa(port))
}

// Swap records r as the latest pairing with key and returns the record it replaced.
func (p *PairingRecords) Swap(key string, r PairingRecord) (PairingRecord, bool, error) {
	p.mu.Lock()
	defer p.mu.Unlock()
	unlock, err := lockFile(p.path, "pairing records file")
	if err != nil {
		return PairingRecord{}, false, err
	}
	defer unlock()
	f := pairingRecordsFile{Servers: map[string]PairingRecord{}}
	data, err := os.ReadFile(p.path)
	switch {
	case errors.Is(err, fs.ErrNotExist):
	case err != nil:
		return PairingRecord{}, false, err
	// A damaged file only costs the cleanup of earlier pairings, so it is replaced, not refused.
	case json.Unmarshal(data, &f) != nil || f.Servers == nil:
		f.Servers = map[string]PairingRecord{}
	}
	prev, found := f.Servers[key]
	f.Servers[key] = r
	if err := writeJSONFile(p.path, f); err != nil {
		return PairingRecord{}, false, err
	}
	return prev, found, nil
}
