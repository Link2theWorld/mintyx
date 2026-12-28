//go:build !linux

package pathrtt

func waysOut() ([]string, error) { return nil, ErrUnsupported }

func attach(string) (program, error) { return nil, ErrUnsupported }

func sweep() {}

func changes(<-chan struct{}) <-chan struct{} { return nil }
