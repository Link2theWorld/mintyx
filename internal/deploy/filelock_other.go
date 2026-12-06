//go:build !(darwin || dragonfly || freebsd || illumos || linux || netbsd || openbsd || windows)

package deploy

import (
	"errors"
	"os"
)

func tryLockFile(*os.File) (bool, error) { return false, errors.ErrUnsupported }

func unlockFile(*os.File) {}
