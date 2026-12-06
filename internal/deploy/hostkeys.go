package deploy

import (
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// KnownHost is the host key remembered from the first connection to an address.
type KnownHost struct {
	KeyType     string    `json:"keyType"`
	Fingerprint string    `json:"fingerprint"`
	AddedAt     time.Time `json:"addedAt"`
}

// KnownHosts is the trust-on-first-use store, one JSON file keyed by "host:port". Several
// deployer processes may share the file, for example a script deploying servers in parallel.
type KnownHosts struct {
	path string
	mu   sync.Mutex
}

const (
	// A process holds the lock for the milliseconds a read or a rewrite takes; one older than
	// lockStale was left by a process that died holding it.
	lockWait  = 10 * time.Second
	lockStale = 30 * time.Second
	lockRetry = 20 * time.Millisecond
)

// lock keeps other processes out of the file from reading it to replacing it, so no process
// writes back a copy that lacks another's new entry; k.mu does the same within this process.
func (k *KnownHosts) lock() (unlock func(), err error) { return lockFile(k.path, "known hosts file") }

func lockFile(path, what string) (unlock func(), err error) {
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return nil, err
	}
	name := path + ".lock"
	deadline := time.Now().Add(lockWait)
	for {
		f, err := os.OpenFile(name, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o600)
		if err == nil {
			f.Close()
			return func() { _ = os.Remove(name) }, nil
		}
		if !errors.Is(err, fs.ErrExist) {
			return nil, err
		}
		if info, statErr := os.Stat(name); statErr == nil && time.Since(info.ModTime()) > lockStale {
			_ = os.Remove(name)
			continue
		}
		if time.Now().After(deadline) {
			return nil, fmt.Errorf("%s %s is held by another process; if none is running, delete %s", what, path, name)
		}
		time.Sleep(lockRetry)
	}
}

type knownHostsFile struct {
	Hosts map[string]KnownHost `json:"hosts"`
}

// DefaultKnownHostsPath is mintyx/known_hosts.json under the user's config directory.
func DefaultKnownHostsPath() (string, error) {
	dir, err := os.UserConfigDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "mintyx", "known_hosts.json"), nil
}

func OpenKnownHosts(path string) *KnownHosts { return &KnownHosts{path: path} }

func (k *KnownHosts) load() (knownHostsFile, error) {
	f := knownHostsFile{Hosts: map[string]KnownHost{}}
	data, err := os.ReadFile(k.path)
	if errors.Is(err, fs.ErrNotExist) {
		return f, nil
	}
	if err != nil {
		return f, err
	}
	if err := json.Unmarshal(data, &f); err != nil {
		return f, fmt.Errorf("known hosts file %s is damaged: %w", k.path, err)
	}
	if f.Hosts == nil {
		f.Hosts = map[string]KnownHost{}
	}
	return f, nil
}

func (k *KnownHosts) save(f knownHostsFile) error { return writeJSONFile(k.path, f) }

// writeJSONFile replaces path through a rename so a crash never leaves half a file behind.
func writeJSONFile(path string, v any) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return err
	}
	data, err := json.MarshalIndent(v, "", "  ")
	if err != nil {
		return err
	}
	tmp, err := os.CreateTemp(filepath.Dir(path), "."+strings.TrimSuffix(filepath.Base(path), ".json")+"-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if err := tmp.Chmod(0o600); err != nil {
		tmp.Close()
		return err
	}
	if _, err := tmp.Write(append(data, '\n')); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), path)
}

func (k *KnownHosts) Lookup(addr string) (KnownHost, bool, error) {
	k.mu.Lock()
	defer k.mu.Unlock()
	// Locked too: on Windows an open reader would make another process's rename fail.
	unlock, err := k.lock()
	if err != nil {
		return KnownHost{}, false, err
	}
	defer unlock()
	f, err := k.load()
	if err != nil {
		return KnownHost{}, false, err
	}
	h, ok := f.Hosts[addr]
	return h, ok, nil
}

func (k *KnownHosts) Remember(addr string, h KnownHost) error {
	k.mu.Lock()
	defer k.mu.Unlock()
	unlock, err := k.lock()
	if err != nil {
		return err
	}
	defer unlock()
	f, err := k.load()
	if err != nil {
		return err
	}
	f.Hosts[addr] = h
	return k.save(f)
}

// Forget drops the remembered key so the next connection trusts whatever the host presents.
func (k *KnownHosts) Forget(addr string) error {
	k.mu.Lock()
	defer k.mu.Unlock()
	unlock, err := k.lock()
	if err != nil {
		return err
	}
	defer unlock()
	f, err := k.load()
	if err != nil {
		return err
	}
	if _, ok := f.Hosts[addr]; !ok {
		return nil
	}
	delete(f.Hosts, addr)
	return k.save(f)
}
