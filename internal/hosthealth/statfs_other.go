//go:build !linux

package hosthealth

import "errors"

// The panel runs on Linux. Elsewhere, as in tests on a Mac, no disk is listed.
var errUnsupported = errors.New("hosthealth: disks are read on Linux only")

func statfs(string) (uint64, uint64, error) { return 0, 0, errUnsupported }

func device(string) (uint64, error) { return 0, errUnsupported }

func mountID(string) (uint64, error) { return 0, errUnsupported }
