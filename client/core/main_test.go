package core

import (
	"os"
	"testing"
)

// The inherited tests describe the core without Myntra's lockdown; the
// lockdown has its own tests, which turn it on.
func TestMain(m *testing.M) {
	setLockdown(false)
	os.Exit(m.Run())
}
