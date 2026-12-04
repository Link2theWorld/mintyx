package e2e

import (
	"bytes"
	"errors"
	"io"
	"net"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// echoTCP answers every connection with what it reads, until the test ends.
func echoTCP(t *testing.T) int {
	t.Helper()
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { l.Close() })
	go func() {
		for {
			c, err := l.Accept()
			if err != nil {
				return
			}
			go func() {
				defer c.Close()
				_, _ = io.Copy(c, c)
			}()
		}
	}()
	return l.Addr().(*net.TCPAddr).Port
}

func echoUDP(t *testing.T) int {
	t.Helper()
	c, err := net.ListenPacket("udp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { c.Close() })
	go func() {
		buf := make([]byte, 2048)
		for {
			n, from, err := c.ReadFrom(buf)
			if err != nil {
				return
			}
			_, _ = c.WriteTo(buf[:n], from)
		}
	}()
	return c.LocalAddr().(*net.UDPAddr).Port
}

func forwardTo(id int64, port int, network model.Network, target int, sources ...string) model.Line {
	if sources == nil {
		sources = []string{}
	}
	return model.Line{ID: id, Name: "forward " + strconv.Itoa(port), Protocol: model.Forward, Port: port, Listen: "127.0.0.1", Enabled: true,
		Forward: &model.ForwardParams{Host: "127.0.0.1", Port: target, Network: network, Sources: sources}}
}

// roundTrip sends msg over network to addr and returns what comes back, if anything.
func roundTrip(network, addr string, msg []byte) ([]byte, error) {
	c, err := net.DialTimeout(network, addr, 2*time.Second)
	if err != nil {
		return nil, err
	}
	defer c.Close()
	_ = c.SetDeadline(time.Now().Add(2 * time.Second))
	if _, err := c.Write(msg); err != nil {
		return nil, err
	}
	buf := make([]byte, len(msg))
	if _, err := io.ReadFull(c, buf); err != nil {
		return nil, err
	}
	return buf, nil
}

// TestForwardLines runs forward lines through real Xray: their target is reached, even on the
// server's own loopback, which the private-address block would otherwise stop, and a line that
// lets in only some sources drops everyone else.
func TestForwardLines(t *testing.T) {
	tcpTarget, udpTarget := echoTCP(t), echoUDP(t)
	open, kept, mine, udp := freeTCPPort(t), freeTCPPort(t), freeTCPPort(t), freeUDPPort(t)
	lines := []model.Line{
		forwardTo(1, open, model.TCP, tcpTarget),
		forwardTo(2, kept, model.TCP, tcpTarget, "192.0.2.0/24"),
		forwardTo(3, mine, model.TCP, tcpTarget, "192.0.2.1", "127.0.0.1"),
		forwardTo(4, udp, model.UDP, udpTarget),
	}
	s := startServerWith(t, lines, nil, nil)
	addr := func(port int) string { return net.JoinHostPort("127.0.0.1", strconv.Itoa(port)) }
	for _, port := range []int{open, kept, mine} {
		waitTCP(t, addr(port), "forward line", func() string { return strings.Join(s.sup.Logs(), "\n") })
	}

	msg := []byte("hello through the forward line")
	for _, port := range []int{open, mine} {
		got, err := roundTrip("tcp", addr(port), msg)
		if err != nil || !bytes.Equal(got, msg) {
			t.Errorf("tcp via %d: got %q, %v; want the echo", port, got, err)
		}
	}
	if got, err := roundTrip("tcp", addr(kept), msg); err == nil {
		t.Errorf("tcp via %d from a source it does not let in: got %q, want nothing", kept, got)
	}

	// UDP has no handshake: the first datagram may beat the inbound's setup, so try a few times.
	var lastErr error
	for range 5 {
		got, err := roundTrip("udp", addr(udp), msg)
		if err == nil && bytes.Equal(got, msg) {
			lastErr = nil
			break
		}
		if err == nil {
			err = errors.New("wrong echo " + strconv.Quote(string(got)))
		}
		lastErr = err
	}
	if lastErr != nil {
		t.Errorf("udp via %d: %v", udp, lastErr)
	}
}
