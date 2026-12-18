//go:build darwin

package deploy

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

func pairingInboxDir(e myntraEdition) (string, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(home, "Library", "Application Support", e.Folder, "pairing"), nil
}

func pairingRecordsDir() (string, error) { return os.UserConfigDir() }

func checkMyntraAvailable() error {
	return nil
}

// myntraMayHandle is always true on macOS: open finds out whether an app takes the URL.
func myntraMayHandle(myntraEdition) bool { return true }

func openMyntraPair(ctx context.Context, e myntraEdition) error {
	url := e.pairURL()
	out, err := exec.CommandContext(ctx, "open", url).CombinedOutput()
	if err != nil {
		msg := strings.TrimSpace(string(out))
		if strings.Contains(msg, "-10814") ||
			strings.Contains(msg, "kLSApplicationNotFoundErr") ||
			strings.Contains(msg, "No application knows how to open") {
			return ErrMyntraNotInstalled
		}
		if msg != "" {
			return fmt.Errorf("open %s: %w (%s)", url, err, msg)
		}
		return fmt.Errorf("open %s: %w", url, err)
	}
	return nil
}
