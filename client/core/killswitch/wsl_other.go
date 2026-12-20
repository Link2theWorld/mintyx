//go:build !windows

package killswitch

func removeWSLGuard() error { return nil }
