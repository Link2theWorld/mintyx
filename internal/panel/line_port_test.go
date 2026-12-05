package panel

import (
	"net"
	"net/http"
	"os"
	"runtime"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func TestLineListenAddressDeterminesPortAvailability(t *testing.T) {
	busy, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer busy.Close()
	port := busy.Addr().(*net.TCPAddr).Port
	free, err := net.ListenTCP("tcp6", &net.TCPAddr{IP: net.IPv6loopback, Port: port})
	if err != nil {
		t.Skipf("need an available IPv6 loopback listener: %v", err)
	}
	free.Close()
	t.Run("create on a separate address", func(t *testing.T) {
		f := newFixture(t, nil)
		f.srv.localAddr, f.srv.portFree = hostHasAddr, hostPortFree
		c := f.setup()
		body := xhttpLine("separate address", port)
		body["listen"] = "::1"
		expectStatus(t, f.do("POST", "/api/lines", body, withCookie(c)), http.StatusCreated)
	})
	t.Run("move to an occupied address", func(t *testing.T) {
		f := newFixture(t, nil)
		f.srv.localAddr = hostHasAddr
		c := f.setup()
		body := xhttpLine("moves", port)
		body["listen"] = "::1"
		line := decodeBody[lineDTO](t, f.do("POST", "/api/lines", body, withCookie(c)))
		f.srv.portFree = hostPortFree
		body["listen"] = "127.0.0.1"
		expectError(t, f.do("PUT", "/api/lines/"+itoa(line.ID), body, withCookie(c)), http.StatusConflict, codeConflict, "port")
	})
	t.Run("wildcard conflicts with a specific listener", func(t *testing.T) {
		f := newFixture(t, nil)
		f.srv.portFree = hostPortFree
		c := f.setup()
		expectError(t, f.do("POST", "/api/lines", xhttpLine("wildcard", port), withCookie(c)), http.StatusConflict, codeConflict, "port")
	})
}

func TestLineCanChangeBetweenWildcardAndSpecificAddress(t *testing.T) {
	if runtime.GOOS != "linux" {
		t.Skip("checking engine socket ownership requires Linux")
	}
	f := newFixture(t, nil)
	f.srv.localAddr = hostHasAddr
	f.eng.pid = os.Getpid()
	c := f.setup()
	busy, err := net.Listen("tcp", ":0")
	if err != nil {
		t.Fatal(err)
	}
	defer busy.Close()
	port := busy.Addr().(*net.TCPAddr).Port
	body := xhttpLine("moves", port)
	line := decodeBody[lineDTO](t, f.do("POST", "/api/lines", body, withCookie(c)))
	path := "/api/lines/" + itoa(line.ID)
	f.srv.portFree = hostPortFree
	body["listen"] = "127.0.0.1"
	expectStatus(t, f.do("PUT", path, body, withCookie(c)), http.StatusOK)
	busy.Close()

	specific, err := net.ListenTCP("tcp4", &net.TCPAddr{IP: net.IPv4(127, 0, 0, 1), Port: port})
	if err != nil {
		t.Fatal(err)
	}
	defer specific.Close()
	body["listen"] = ""
	other, err := net.ListenTCP("tcp4", &net.TCPAddr{IP: net.IPv4(127, 0, 0, 2), Port: port})
	if err != nil {
		t.Skipf("need a second loopback address: %v", err)
	}
	defer other.Close()
	expectError(t, f.do("PUT", path, body, withCookie(c)), http.StatusConflict, codeConflict, "port")
	if got, err := f.st.GetLine(t.Context(), line.ID); err != nil || got.Listen != "127.0.0.1" {
		t.Fatalf("rejected update changed listen to %q, err=%v", got.Listen, err)
	}
	other.Close()
	expectStatus(t, f.do("PUT", path, body, withCookie(c)), http.StatusOK)
}

func TestUDPWildcardPortProbeChecksBothAddressFamilies(t *testing.T) {
	for _, specific := range []string{"127.0.0.1", "::1"} {
		t.Run(specific, func(t *testing.T) {
			busy, err := net.ListenPacket("udp", net.JoinHostPort(specific, "0"))
			if err != nil && specific == "::1" {
				t.Skipf("need an IPv6 loopback socket: %v", err)
			}
			if err != nil {
				t.Fatal(err)
			}
			defer busy.Close()
			port := busy.LocalAddr().(*net.UDPAddr).Port
			for _, addr := range []string{"", "0.0.0.0", "::", specific} {
				if hostPortFree(addr, port, model.UDP) {
					t.Errorf("UDP port %d on %q reported free while %s was held", port, addr, specific)
				}
			}
		})
	}
}

func TestFrontedNaiveChecksItsEffectiveListenAddress(t *testing.T) {
	f := withCaddy(newFixture(t, nil))
	c := f.setup()
	created := decodeBody[lineDTO](t, f.do("POST", "/api/lines", naiveLine("naive", 18443), withCookie(c)))
	expectStatus(t, f.do("POST", "/api/lines", frontLine("front", created.ID, "n.example.com"), withCookie(c)), http.StatusCreated)
	f.srv.portFree = func(listen string, port int, network model.Network) bool {
		return listen == "127.0.0.1" && port == 18444 && network == model.TCP
	}
	path := "/api/lines/" + itoa(created.ID)
	moved := naiveLine("naive", 18444)
	expectStatus(t, f.do("PUT", path, moved, withCookie(c)), http.StatusOK)
	moved["listen"] = "192.0.2.10"
	expectError(t, f.do("PUT", path, moved, withCookie(c)), http.StatusConflict, codeConflict, "port")
}
