package panel

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os/user"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"
)

func terminalURL(ts *httptest.Server, query string) string {
	u, _ := url.Parse(strings.Replace(ts.URL, "http://", "ws://", 1) + "/api/terminal")
	u.RawQuery = query
	return u.String()
}

func TestTerminalRunsACommandInAPty(t *testing.T) {
	f := newFixture(t, nil)
	cookie := f.setup()
	ts := httptest.NewServer(f.srv)
	defer ts.Close()

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	header := http.Header{"Cookie": []string{cookie.String()}}
	conn, resp, err := websocket.Dial(ctx, terminalURL(ts, "command=printf%20mintyx-terminal-ready"), &websocket.DialOptions{HTTPHeader: header})
	if err != nil {
		t.Fatalf("dial: %v, response: %+v", err, resp)
	}
	defer conn.CloseNow()

	var out strings.Builder
	var exit struct {
		Type string `json:"type"`
		Code int    `json:"code"`
	}
	for exit.Type == "" {
		typ, buf, err := conn.Read(ctx)
		if err != nil {
			t.Fatalf("read: %v; output %q", err, out.String())
		}
		if typ == websocket.MessageBinary {
			out.Write(buf)
			continue
		}
		if err := json.Unmarshal(buf, &exit); err != nil {
			t.Fatalf("control frame %q: %v", buf, err)
		}
	}
	if !strings.Contains(out.String(), "mintyx-terminal-ready") {
		t.Fatalf("output %q", out.String())
	}
	if exit.Type != "exit" || exit.Code != 0 {
		t.Fatalf("exit control: %+v", exit)
	}
	entries, err := f.st.ListAudit(context.Background(), 20, 0)
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, e := range entries {
		found = found || e.Action == "terminal.open"
	}
	if !found {
		t.Fatalf("no terminal.open in audit: %+v", entries)
	}
}

func TestTerminalRefusesAReadOnlyToken(t *testing.T) {
	f := newFixture(t, nil)
	cookie := f.setup()
	created := decodeBody[tokenDTO](t, f.do("POST", "/api/tokens", map[string]string{"name": "reader", "scope": "read", "password": testPassword}, withCookie(cookie)))
	ts := httptest.NewServer(f.srv)
	defer ts.Close()

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	header := http.Header{"Authorization": []string{"Bearer " + created.Token}}
	conn, resp, err := websocket.Dial(ctx, terminalURL(ts, ""), &websocket.DialOptions{HTTPHeader: header})
	if conn != nil {
		conn.CloseNow()
	}
	if err == nil {
		t.Fatal("read-only token connected")
	}
	if resp == nil || resp.StatusCode != http.StatusForbidden {
		t.Fatalf("status = %+v, err %v", resp, err)
	}
}

// A write token is how Myntra opens the terminal, and its calls run through the token's
// status recorder, which must still hand the connection over to the WebSocket.
func TestTerminalAcceptsAWriteToken(t *testing.T) {
	f := newFixture(t, nil)
	cookie := f.setup()
	created := decodeBody[tokenDTO](t, f.do("POST", "/api/tokens", map[string]string{"name": "Myntra", "scope": "write", "password": testPassword}, withCookie(cookie)))
	ts := httptest.NewServer(f.srv)
	defer ts.Close()

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	header := http.Header{"Authorization": []string{"Bearer " + created.Token}}
	conn, resp, err := websocket.Dial(ctx, terminalURL(ts, "command=printf%20mintyx-token-terminal"), &websocket.DialOptions{HTTPHeader: header})
	if err != nil {
		t.Fatalf("dial: %v, response: %+v", err, resp)
	}
	defer conn.CloseNow()

	var out strings.Builder
	for !strings.Contains(out.String(), "mintyx-token-terminal") {
		typ, buf, err := conn.Read(ctx)
		if err != nil {
			t.Fatalf("read: %v; output %q", err, out.String())
		}
		if typ == websocket.MessageBinary {
			out.Write(buf)
		}
	}
}

func TestTerminalEnvSuitsAShell(t *testing.T) {
	home := t.TempDir()
	base := []string{"PATH=/usr/bin:/bin", "LANG=", "TERM=dumb", "INVOCATION_ID=abc", "JOURNAL_STREAM=8:1", "MEMORY_PRESSURE_WATCH=/x"}
	env, dir := terminalEnv(base, &user.User{Username: "root", HomeDir: home}, "/bin/bash")
	want := []string{"COLORTERM=truecolor", "HOME=" + home, "LANG=C.UTF-8", "LOGNAME=root", "PATH=/usr/bin:/bin", "SHELL=/bin/bash", "TERM=xterm-256color", "USER=root"}
	if !slices.Equal(env, want) {
		t.Fatalf("env = %q\nwant %q", env, want)
	}
	if dir != home {
		t.Fatalf("dir = %q, want %q", dir, home)
	}

	env, dir = terminalEnv([]string{"HOME=/nowhere/at/all", "LANG=de_DE.UTF-8"}, nil, "/bin/sh")
	if dir != "/" || !slices.Contains(env, "LANG=de_DE.UTF-8") || !slices.Contains(env, "HOME=/nowhere/at/all") {
		t.Fatalf("env %q, dir %q", env, dir)
	}
}

func TestTerminalTakesALargePaste(t *testing.T) {
	f := newFixture(t, nil)
	cookie := f.setup()
	ts := httptest.NewServer(f.srv)
	defer ts.Close()

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	header := http.Header{"Cookie": []string{cookie.String()}}
	conn, resp, err := websocket.Dial(ctx, terminalURL(ts, "command=wc%20-c"), &websocket.DialOptions{HTTPHeader: header})
	if err != nil {
		t.Fatalf("dial: %v, response: %+v", err, resp)
	}
	defer conn.CloseNow()
	// One frame of 128 KiB, in lines short enough for the PTY's line editing, all echoed back.
	paste := strings.Repeat(strings.Repeat("x", 63)+"\n", 2048)
	if err := conn.Write(ctx, websocket.MessageBinary, []byte(paste)); err != nil {
		t.Fatal(err)
	}
	// End of input: wc prints the count and exits.
	if err := conn.Write(ctx, websocket.MessageBinary, []byte("\x04")); err != nil {
		t.Fatal(err)
	}
	var out strings.Builder
	for {
		typ, buf, err := conn.Read(ctx)
		if err != nil {
			t.Fatalf("read: %v; %d bytes out", err, out.Len())
		}
		if typ == websocket.MessageBinary {
			out.Write(buf)
			continue
		}
		if strings.Contains(string(buf), `"exit"`) {
			if !strings.Contains(string(buf), `"code":0`) || !strings.Contains(out.String(), "131072") {
				t.Fatalf("exit %s; output ends %q", buf, out.String()[max(0, out.Len()-200):])
			}
			return
		}
	}
}
