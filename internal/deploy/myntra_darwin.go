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

func defaultPairingInboxDir() (string, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(home, "Library", "Application Support", "Myntra", "pairing"), nil
}

func pairingRecordsDir() (string, error) { return os.UserConfigDir() }

func checkMyntraAvailable() error {
	return nil
}

func openMyntraPair(ctx context.Context) error {
	out, err := exec.CommandContext(ctx, "open", myntraPairURL).CombinedOutput()
	if err != nil {
		msg := strings.TrimSpace(string(out))
		if strings.Contains(msg, "-10814") ||
			strings.Contains(msg, "kLSApplicationNotFoundErr") ||
			strings.Contains(msg, "No application knows how to open") {
			return ErrMyntraNotInstalled
		}
		if msg != "" {
			return fmt.Errorf("open %s: %w (%s)", myntraPairURL, err, msg)
		}
		return fmt.Errorf("open %s: %w", myntraPairURL, err)
	}
	return nil
}
