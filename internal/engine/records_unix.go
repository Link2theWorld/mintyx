//go:build unix

package engine

import (
	"net"
	"os"
	"syscall"
)

// openRecordSocket returns a connected pair of Unix datagram sockets: child for Xray's standard
// output, conn for the panel to read.
func openRecordSocket() (child *os.File, conn *net.UnixConn, err error) {
	syscall.ForkLock.RLock()
	fds, err := syscall.Socketpair(syscall.AF_UNIX, syscall.SOCK_DGRAM, 0)
	if err == nil {
		syscall.CloseOnExec(fds[0])
		syscall.CloseOnExec(fds[1])
	}
	syscall.ForkLock.RUnlock()
	if err != nil {
		return nil, nil, os.NewSyscallError("socketpair", err)
	}
	// Room for the longest record; macOS starts with 2 KiB.
	_ = syscall.SetsockoptInt(fds[1], syscall.SOL_SOCKET, syscall.SO_SNDBUF, recordBuffer)
	_ = syscall.SetsockoptInt(fds[0], syscall.SOL_SOCKET, syscall.SO_RCVBUF, recordBuffer)
	f := os.NewFile(uintptr(fds[0]), "xray output")
	c, err := net.FileConn(f)
	f.Close()
	if err != nil {
		syscall.Close(fds[1])
		return nil, nil, err
	}
	return os.NewFile(uintptr(fds[1]), "xray stdout"), c.(*net.UnixConn), nil
}
