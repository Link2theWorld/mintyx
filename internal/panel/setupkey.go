package panel

import (
	"context"
	"crypto/rand"
	"crypto/subtle"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
)

// The setup key keeps a new panel from going to whoever reaches it first: anyone at all when it
// was started on a public address, another user of the server racing the deployer to
// 127.0.0.1, a page in the admin's browser. Until the admin exists, the panel keeps the key in a
// file of its data directory that only the server's root can read, and setup asks for it. The
// deployer reads the file over SSH as root; whoever installs the panel by hand reads it there.

// SetupKeyFileName is the setup key's file in the panel's data directory.
const SetupKeyFileName = "setup-key"

// normalSetupKey is a key as typed: base32 does not care about case or surrounding space.
func normalSetupKey(v string) string { return strings.ToUpper(strings.TrimSpace(v)) }

// validSetupKey is whether v is a key rand.Text could have made: at least 26 characters of the
// base32 alphabet.
func validSetupKey(v string) bool {
	if len(v) < 26 || len(v) > 64 {
		return false
	}
	return strings.Trim(v, "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567") == ""
}

// prepareSetupKey gives a panel without an admin its setup key, keeping the one its file holds
// so that a restart does not change it, and removes a file a panel with an admin left behind.
func (s *Server) prepareSetupKey(ctx context.Context) error {
	_, _, exists, err := s.admin(ctx)
	if err != nil {
		return err
	}
	if exists {
		s.removeSetupKeyFile()
		return nil
	}
	key := ""
	if s.setupKeyFile != "" {
		if b, err := os.ReadFile(s.setupKeyFile); err == nil {
			key = normalSetupKey(string(b))
		}
	}
	if !validSetupKey(key) {
		key = rand.Text()
	}
	if s.setupKeyFile != "" {
		if err := writePrivateFile(s.setupKeyFile, key+"\n"); err != nil {
			return fmt.Errorf("panel: write the setup key: %w", err)
		}
		s.log.Info("the panel has no admin yet; setting it up asks for the setup key in " + s.setupKeyFile)
	}
	s.setupKey = key
	return nil
}

// setupKeyMatches is whether v is the setup key. Called with s.mu held.
func (s *Server) setupKeyMatches(v string) bool {
	return s.setupKey != "" && subtle.ConstantTimeCompare([]byte(normalSetupKey(v)), []byte(s.setupKey)) == 1
}

// dropSetupKey forgets the key once the admin exists. Called with s.mu held.
func (s *Server) dropSetupKey() {
	s.setupKey = ""
	s.removeSetupKeyFile()
}

func (s *Server) removeSetupKeyFile() {
	if s.setupKeyFile == "" {
		return
	}
	if err := os.Remove(s.setupKeyFile); err != nil && !errors.Is(err, fs.ErrNotExist) {
		s.log.Error("panel: the setup key file could not be removed; delete it by hand", "file", s.setupKeyFile, "err", err)
	}
}

// writePrivateFile replaces path with a file of mode 0600 holding content. The file is written
// under another name first, so path never holds part of it, nor a file someone else made.
func writePrivateFile(path, content string) error {
	f, err := os.CreateTemp(filepath.Dir(path), "."+filepath.Base(path)+".*")
	if err != nil {
		return err
	}
	tmp := f.Name()
	defer os.Remove(tmp)
	if _, err := f.WriteString(content); err != nil {
		f.Close()
		return err
	}
	if err := f.Close(); err != nil {
		return err
	}
	return os.Rename(tmp, path)
}
