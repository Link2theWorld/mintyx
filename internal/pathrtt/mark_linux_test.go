package pathrtt

import (
	"errors"
	"time"

	"golang.org/x/sys/unix"
)

// What Mintyx's build of Xray does with a connection to a website, for those tests here that do
// without Xray; see build/xray/trip.patch.

// setTrip marks a socket with how far away its visitor is.
func setTrip(fd int, trip time.Duration) error {
	return unix.SetsockoptInt(fd, unix.SOL_SOCKET, unix.SO_MARK, 0x52540000|int(min(trip, maxTrip)/(100*time.Microsecond)))
}

// widen gives a marked socket, once it has connected, a larger window to begin with.
func widen(fd int) error {
	const window = 1 << 20
	return errors.Join(
		unix.SetsockoptInt(fd, unix.SOL_SOCKET, unix.SO_RCVBUFFORCE, window),
		unix.SetsockoptInt(fd, unix.IPPROTO_TCP, unix.TCP_WINDOW_CLAMP, window),
		unix.SetsockoptInt(fd, unix.SOL_SOCKET, unix.SO_BUF_LOCK, 0),
	)
}
