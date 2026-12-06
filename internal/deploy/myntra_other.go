//go:build !windows && !darwin

package deploy

import "context"

func defaultPairingInboxDir() (string, error) {
	return "", ErrMyntraUnsupportedOS
}

func checkMyntraAvailable() error {
	return ErrMyntraUnsupportedOS
}

func openMyntraPair(context.Context) error {
	return ErrMyntraUnsupportedOS
}
