package engine

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"os"
	"strconv"
	"sync/atomic"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// TestPrivateAddressesStayClosedWithRealXray runs Xray on built configs and tries to reach a
// server on loopback through a SOCKS5 line and a forward line. The routing rule that blocks
// private addresses looks at the name a visitor asked for, or with sniffing the name in the
// request, and resolves it apart from the dial: a visitor who asks for a name pointing at
// loopback and sends a request naming somewhere else gets past it. Only a check where the
// outbound dials stops them. The DNS hosts stand in for names an attacker controls.
// XRAY_BIN=/path/to/xray go test ./internal/engine/ -run TestPrivateAddressesStayClosedWithRealXray
func TestPrivateAddressesStayClosedWithRealXray(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	var hits atomic.Int32
	inside := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		hits.Add(1)
		_, _ = io.WriteString(w, "inside")
	}))
	t.Cleanup(inside.Close)
	insidePort := mustPort(t, inside.Listener.Addr().String())

	// Any rule has routing resolve names on demand, and then it resolves the sniffed name even
	// when the visitor asked for an address.
	someRule := model.Rule{ID: 1, Enabled: true, Domains: []string{"full:elsewhere.test"}, Action: model.RuleBlock}
	for _, tc := range []struct {
		name    string
		rules   []model.Rule
		targets []string
	}{
		{"no rules", nil, []string{"inner.test"}},
		{"a rule", []model.Rule{someRule}, []string{"inner.test", "127.0.0.1"}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			client := model.Client{ID: 1, Secret: NewUUID()}
			socks := model.Line{ID: 1, Protocol: model.SOCKS, Listen: "127.0.0.1", Port: freeLoopbackPort(t),
				Enabled: true, SOCKS: &model.SOCKSParams{}}
			// The panel turns loopback away as a forward target, but not a name that resolves there.
			forward := model.Line{ID: 2, Protocol: model.Forward, Listen: "127.0.0.1", Port: freeLoopbackPort(t),
				Enabled: true, Forward: &model.ForwardParams{Host: "inner.test", Port: insidePort, Network: model.TCP}}
			opt := Options{
				APIPort: freeLoopbackPort(t),
				// IPv4Only has Xray resolve every name itself, so through the hosts below.
				Policy: model.TrafficPolicy{IPv4Only: true, DNSServers: []string{"127.0.0.1"}},
				Rules:  tc.rules,
			}
			cfg, err := BuildConfig([]model.Line{socks, forward}, []model.Client{client}, nil, opt)
			if err != nil {
				t.Fatal(err)
			}
			cfg = withDNSHosts(t, cfg, map[string]string{"inner.test": "127.0.0.1", "outer.test": "203.0.113.7"})
			socksAddr := net.JoinHostPort("127.0.0.1", strconv.Itoa(socks.Port))
			forwardAddr := net.JoinHostPort("127.0.0.1", strconv.Itoa(forward.Port))
			startXray(t, bin, cfg, socksAddr, forwardAddr)

			for _, target := range tc.targets {
				conn := socksConnect(t, socksAddr, client.StatsTag(), client.SOCKSPassword(), target, insidePort)
				if reached, answer := askInside(t, conn, &hits); reached {
					t.Errorf("a SOCKS5 visitor reached loopback by asking for %s: %q", target, answer)
				}
			}
			conn, err := net.Dial("tcp", forwardAddr)
			if err != nil {
				t.Fatal(err)
			}
			if reached, answer := askInside(t, conn, &hits); reached {
				t.Errorf("the forward line reached loopback: %q", answer)
			}
		})
	}
}

// withDNSHosts adds hosts to the DNS section of config, which IPv4Only adds.
func withDNSHosts(t *testing.T, config []byte, hosts map[string]string) []byte {
	t.Helper()
	var cfg map[string]any
	if err := json.Unmarshal(config, &cfg); err != nil {
		t.Fatal(err)
	}
	dns, ok := cfg["dns"].(map[string]any)
	if !ok {
		t.Fatal("the config has no dns section")
	}
	dns["hosts"] = hosts
	out, err := json.Marshal(cfg)
	if err != nil {
		t.Fatal(err)
	}
	return out
}

// askInside sends a request for outer.test down conn, closes it, and says whether the server on
// loopback got the request, with what came back.
func askInside(t *testing.T, conn net.Conn, hits *atomic.Int32) (bool, string) {
	t.Helper()
	defer conn.Close()
	before := hits.Load()
	if _, err := io.WriteString(conn, "GET / HTTP/1.1\r\nHost: outer.test\r\nConnection: close\r\n\r\n"); err != nil {
		t.Fatal(err)
	}
	// A blocked connection is held open without an answer, so wait no longer than a real answer
	// would take.
	_ = conn.SetReadDeadline(time.Now().Add(1500 * time.Millisecond))
	answer, _ := io.ReadAll(conn)
	return hits.Load() != before || bytes.Contains(answer, []byte("inside")), string(answer)
}

// socksConnect signs in to the SOCKS5 server at proxy and has it connect to host:port.
func socksConnect(t *testing.T, proxy, user, pass, host string, port int) net.Conn {
	t.Helper()
	conn, err := net.DialTimeout("tcp", proxy, 5*time.Second)
	if err != nil {
		t.Fatal(err)
	}
	_ = conn.SetDeadline(time.Now().Add(5 * time.Second))
	step := func(name string, send []byte, want ...byte) {
		t.Helper()
		got := make([]byte, len(want))
		if _, err := conn.Write(send); err != nil {
			conn.Close()
			t.Fatalf("SOCKS5 %s: %v", name, err)
		}
		if _, err := io.ReadFull(conn, got); err != nil || !bytes.Equal(got, want) {
			conn.Close()
			t.Fatalf("SOCKS5 %s: got % x (%v), want % x", name, got, err, want)
		}
	}
	step("greeting", []byte{5, 1, 2}, 5, 2)
	auth := append([]byte{1, byte(len(user))}, user...)
	auth = append(append(auth, byte(len(pass))), pass...)
	step("sign-in", auth, 1, 0)
	req := []byte{5, 1, 0}
	if a, err := netip.ParseAddr(host); err == nil && a.Is4() {
		req = append(append(req, 1), a.AsSlice()...)
	} else {
		req = append(append(req, 3, byte(len(host))), host...)
	}
	req = binary.BigEndian.AppendUint16(req, uint16(port))
	step("connect", req, 5, 0, 0)
	// The reply ends with the address the server bound: IPv4, a name or IPv6, then a port.
	kind := make([]byte, 1)
	if _, err := io.ReadFull(conn, kind); err != nil {
		t.Fatal(err)
	}
	size := map[byte]int{1: 4, 4: 16}[kind[0]]
	if kind[0] == 3 {
		if _, err := io.ReadFull(conn, kind); err != nil {
			t.Fatal(err)
		}
		size = int(kind[0])
	}
	if _, err := io.ReadFull(conn, make([]byte, size+2)); err != nil {
		t.Fatal(err)
	}
	_ = conn.SetDeadline(time.Time{})
	return conn
}
