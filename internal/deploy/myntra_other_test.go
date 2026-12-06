//go:build !windows && !darwin

package deploy

import (
	"context"
	"errors"
	"testing"
)

func TestLinuxMyntraUnsupportedOS(t *testing.T) {
	if err := CheckMyntraAvailable(); !errors.Is(err, ErrMyntraUnsupportedOS) {
		t.Fatalf("CheckMyntraAvailable = %v, want ErrMyntraUnsupportedOS", err)
	}
	if _, err := DefaultPairingInboxDir(); !errors.Is(err, ErrMyntraUnsupportedOS) {
		t.Fatalf("DefaultPairingInboxDir = %v, want ErrMyntraUnsupportedOS", err)
	}
	if err := openMyntraPair(context.Background()); !errors.Is(err, ErrMyntraUnsupportedOS) {
		t.Fatalf("openMyntraPair = %v, want ErrMyntraUnsupportedOS", err)
	}
}
