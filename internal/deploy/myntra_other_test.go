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
	if _, err := pairingInboxDir(concordMyntra); !errors.Is(err, ErrMyntraUnsupportedOS) {
		t.Fatalf("pairingInboxDir = %v, want ErrMyntraUnsupportedOS", err)
	}
	if _, err := (PairMyntraOptions{}).pairTargets(); !errors.Is(err, ErrMyntraUnsupportedOS) {
		t.Fatalf("pairTargets = %v, want ErrMyntraUnsupportedOS", err)
	}
	if err := openMyntraPair(context.Background(), concordMyntra); !errors.Is(err, ErrMyntraUnsupportedOS) {
		t.Fatalf("openMyntraPair = %v, want ErrMyntraUnsupportedOS", err)
	}
}
