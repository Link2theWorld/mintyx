package panel

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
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
