//go:build !android

package main

import (
	"core"
	"core/killswitch"
	"errors"
	"fmt"
	"os"
	"runtime"
	"time"
)

// The Windows uninstaller runs this once the Core is gone, since its filters
// outlive it and would otherwise block the machine until a reboot. It takes
// strict mode with them.
const releaseKillSwitchFlag = "--release-kill-switch"

const removeWSLGuardFlag = "--remove-wsl-guard"

// The setuid bit gives any admin-group process root's euid on macOS, so these
// also want a real uid of 0 there; on Windows the stores' ACLs refuse the rest.
var adminActions = map[string]func() error{
	releaseKillSwitchFlag: func() error { return errors.Join(killswitch.Release(), killswitch.DisableStrict()) },
	"--allow-direct":      func() error { return killswitch.AllowDirect(time.Now()) },
	"--strict-off":        killswitch.DisableStrict,
}

func main() {
	core.ScrubElevatedEnv()
	args := os.Args
	if len(args) <= 1 {
		fmt.Fprintln(os.Stderr, "Arguments error")
		os.Exit(1)
	}
	if action, ok := adminActions[args[1]]; ok {
		if runtime.GOOS == "darwin" && os.Getuid() != 0 {
			fmt.Fprintln(os.Stderr, args[1], "needs an administrator")
			os.Exit(1)
		}
		if err := action(); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
		return
	}
	if args[1] == removeWSLGuardFlag {
		if err := killswitch.RemoveWSLGuard(); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
		return
	}
	if err := killswitch.JoinCoreGroup(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	go core.ExitOnTermination()
	core.StartServer(args[1])
}
