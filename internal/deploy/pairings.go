package deploy

import (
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
	// KeyLine is the line the pairing added to mintyx-link's authorized_keys.
	KeyLine  string    `json:"keyLine"`
	PairedAt time.Time `json:"pairedAt"`
}

// PairingRecords is one JSON file of pairing records, shared by deployer processes like KnownHosts.
type PairingRecords struct {
	path string
	mu   sync.Mutex
}

type pairingRecordsFile struct {
	Servers map[string]PairingRecord `json:"servers"`
}

// DefaultPairingRecordsPath is mintyx/myntra_pairings.json under the user's config directory.
func DefaultPairingRecordsPath() (string, error) {
	dir, err := os.UserConfigDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "mintyx", "myntra_pairings.json"), nil
}

func OpenPairingRecords(path string) *PairingRecords { return &PairingRecords{path: path} }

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
