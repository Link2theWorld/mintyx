//go:build !android && !windows && !darwin

package core

import "net"

func verifyHost(net.Conn) error {
	return nil
}
