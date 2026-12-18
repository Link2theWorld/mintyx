//go:build !windows && !darwin

package deploy

import (
	"context"
	"os"
)

func pairingInboxDir(myntraEdition) (string, error) {
	return "", ErrMyntraUnsupportedOS
}

func pairingRecordsDir() (string, error) { return os.UserConfigDir() }

func checkMyntraAvailable() error {
	return ErrMyntraUnsupportedOS
}

// myntraMayHandle leaves the refusal to pairingInboxDir.
func myntraMayHandle(myntraEdition) bool { return true }

func openMyntraPair(context.Context, myntraEdition) error {
	return ErrMyntraUnsupportedOS
}
