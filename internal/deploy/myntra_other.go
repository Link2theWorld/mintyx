//go:build !windows && !darwin

package deploy

import (
	"context"
	"os"
)

func defaultPairingInboxDir() (string, error) {
	return "", ErrMyntraUnsupportedOS
}

func pairingRecordsDir() (string, error) { return os.UserConfigDir() }

func checkMyntraAvailable() error {
	return ErrMyntraUnsupportedOS
}

func openMyntraPair(context.Context) error {
	return ErrMyntraUnsupportedOS
}
