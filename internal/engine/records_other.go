//go:build !unix

package engine

import (
	"errors"
	"net"
	"os"
)

// openRecordSocket has nothing to offer where there are no Unix datagram sockets; the panel only
// runs on Linux.
func openRecordSocket() (*os.File, *net.UnixConn, error) {
	return nil, nil, errors.ErrUnsupported
}
