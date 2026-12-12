package panel

import (
	"context"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"
)

// echoListener answers every connection with what it reads, and records the ports asked for.
func echoListener(t *testing.T) (dial func(context.Context, int) (net.Conn, error), ports chan int) {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = ln.Close() })
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go func() {
				defer c.Close()
				_, _ = io.Copy(c, c)
			}()
		}
	}()
	ports = make(chan int, 8)
	return func(ctx context.Context, port int) (net.Conn, error) {
		ports <- port
		var d net.Dialer
		return d.DialContext(ctx, "tcp", ln.Addr().String())
	}, ports
}

func tunnelURL(ts *httptest.Server, id string) string {
	return strings.Replace(ts.URL, "http://", "ws://", 1) + "/api/apps/" + id + "/tunnel"
}

func writeToken(t *testing.T, f *fixture, c *http.Cookie, scope string) string {
	t.Helper()
	created := decodeBody[tokenDTO](t, f.do("POST", "/api/tokens", map[string]string{"name": "Myntra " + scope, "scope": scope, "password": testPassword}, withCookie(c)))
	return created.Token
}

func TestAppTunnelCarriesTheWebAppsPort(t *testing.T) {
	f, _, c := appsFixture(t, &fakeApt{installed: map[string]bool{"nginx": true}})
	dial, ports := echoListener(t)
	f.srv.appDial = dial
	ts := httptest.NewServer(f.srv)
	defer ts.Close()

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	header := http.Header{"Authorization": []string{"Bearer " + writeToken(t, f, c, "write")}}
	conn, resp, err := websocket.Dial(ctx, tunnelURL(ts, "nginx"), &websocket.DialOptions{HTTPHeader: header})
	if err != nil {
		t.Fatalf("dial: %v, response: %+v", err, resp)
	}
	defer conn.CloseNow()
	stream := websocket.NetConn(ctx, conn, websocket.MessageBinary)
	if _, err := stream.Write([]byte("GET / HTTP/1.1\r\n\r\n")); err != nil {
		t.Fatal(err)
	}
	buf := make([]byte, 18)
	if _, err := io.ReadFull(stream, buf); err != nil || string(buf) != "GET / HTTP/1.1\r\n\r\n" {
		t.Fatalf("echo = %q, %v", buf, err)
	}
	if port := <-ports; port != 80 {
		t.Fatalf("dialed port %d, want nginx's 80", port)
	}
}

func TestAppTunnelRefuses(t *testing.T) {
	f, _, c := appsFixture(t, &fakeApt{installed: map[string]bool{"htop": true}})
	dial, ports := echoListener(t)
	f.srv.appDial = dial
	write := writeToken(t, f, c, "write")
	read := writeToken(t, f, c, "read")
	ts := httptest.NewServer(f.srv)
	defer ts.Close()

	for _, tc := range []struct {
		name, app, token string
		status           int
	}{
		{"a read-only token", "nginx", read, http.StatusForbidden},
		{"an app not in the catalog", "sshd", write, http.StatusNotFound},
		{"a web app not installed", "nginx", write, http.StatusConflict},
		{"an app with no web page", "htop", write, http.StatusConflict},
	} {
		t.Run(tc.name, func(t *testing.T) {
			ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
			defer cancel()
			header := http.Header{"Authorization": []string{"Bearer " + tc.token}}
			conn, resp, err := websocket.Dial(ctx, tunnelURL(ts, tc.app), &websocket.DialOptions{HTTPHeader: header})
			if conn != nil {
				conn.CloseNow()
			}
			if err == nil || resp == nil || resp.StatusCode != tc.status {
				t.Fatalf("response %+v, err %v; want %d", resp, err, tc.status)
			}
		})
	}
	select {
	case port := <-ports:
		t.Fatalf("dialed port %d for a refused tunnel", port)
	default:
	}
}

func TestAppTunnelClosesWhenTheAppDoesNotAnswer(t *testing.T) {
	f, _, c := appsFixture(t, &fakeApt{installed: map[string]bool{"nginx": true}})
	ts := httptest.NewServer(f.srv)
	defer ts.Close()

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	header := http.Header{"Authorization": []string{"Bearer " + writeToken(t, f, c, "write")}}
	conn, _, err := websocket.Dial(ctx, tunnelURL(ts, "nginx"), &websocket.DialOptions{HTTPHeader: header})
	if err != nil {
		t.Fatal(err)
	}
	defer conn.CloseNow()
	_, _, err = conn.Read(ctx)
	if websocket.CloseStatus(err) != websocket.StatusTryAgainLater {
		t.Fatalf("read err = %v, want close %d", err, websocket.StatusTryAgainLater)
	}
}
