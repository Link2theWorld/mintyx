//go:build unix

package panel

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostfiles"
)

// filesFixture is a panel whose server holds a home directory with one text in it.
func filesFixture(t *testing.T) (f *fixture, home string, c *http.Cookie) {
	t.Helper()
	root := t.TempDir()
	home = filepath.Join(root, "home/me")
	for _, d := range []string{home, filepath.Join(root, "etc"), filepath.Join(root, "var/lib/mintyx")} {
		if err := os.MkdirAll(d, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	if err := os.WriteFile(filepath.Join(home, "说明 1.txt"), []byte("<你好>\n"), 0o640); err != nil {
		t.Fatal(err)
	}
	f = newFixture(t, func(cfg *Config) {
		cfg.Files = hostfiles.New(hostfiles.Options{FSRoot: root, Keep: []string{"/var/lib/mintyx"}})
	})
	return f, home, f.setup()
}

func fileURL(endpoint, p string, more ...string) string {
	return endpoint + "?path=" + url.QueryEscape(p) + strings.Join(more, "")
}

func dirNames(t *testing.T, dir string) []string {
	t.Helper()
	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	var out []string
	for _, e := range entries {
		out = append(out, e.Name())
	}
	return out
}

func TestFilesNeedASignInThatMayWrite(t *testing.T) {
	f, _, c := filesFixture(t)
	read := bearer(writeToken(t, f, c, "read"))
	for _, call := range []struct {
		method, path string
		body         any
	}{
		{"GET", "/api/files?path=/", nil},
		{"GET", fileURL("/api/files/text", "/home/me/说明 1.txt"), nil},
		{"GET", fileURL("/api/files/content", "/home/me/说明 1.txt"), nil},
		{"PUT", "/api/files/text", map[string]string{"path": "/home/me/new"}},
		{"PUT", "/api/files/content?path=/home/me/new", "x"},
		{"POST", "/api/files/folder", map[string]string{"path": "/home/me/new"}},
		{"POST", "/api/files/move", map[string]string{"from": "/home/me", "to": "/home/you"}},
		{"DELETE", "/api/files?path=/home/me&recursive=1", nil},
	} {
		expectStatus(t, f.do(call.method, call.path, call.body), http.StatusUnauthorized)
		field := "scope"
		if call.method != "GET" {
			field = "" // refused before the endpoint is asked
		}
		expectError(t, f.do(call.method, call.path, call.body, read), http.StatusForbidden, codeForbidden, field)
	}
}

func TestFilesListAndText(t *testing.T) {
	f, home, c := filesFixture(t)
	const p = "/home/me/说明 1.txt"
	list := decodeBody[struct {
		Path      string         `json:"path"`
		Entries   []fileEntryDTO `json:"entries"`
		Truncated bool           `json:"truncated"`
		Free      *uint64        `json:"free"`
	}](t, f.do("GET", "/api/files?path=/home/you/../me/", nil, withCookie(c)))
	if list.Path != "/home/me" || list.Truncated || len(list.Entries) != 1 {
		t.Fatalf("list = %+v", list)
	}
	if e := list.Entries[0]; e.Name != "说明 1.txt" || e.Kind != "file" || e.Size != 9 || e.Mode != "0640" || e.ModifiedAt.IsZero() {
		t.Errorf("entry = %+v", e)
	}

	// Only Linux tells how much room there is.
	if (list.Free != nil) != (runtime.GOOS == "linux") || (list.Free != nil && *list.Free == 0) {
		t.Errorf("free = %v", list.Free)
	}

	type textBody struct{ Text, Revision string }
	got := decodeBody[textBody](t, f.do("GET", fileURL("/api/files/text", p), nil, withCookie(c)))
	if got.Text != "<你好>\n" {
		t.Fatalf("text = %q", got.Text)
	}
	// The largest text there is, all of it characters JSON writes with an escape.
	long := strings.Repeat("\x01", hostfiles.MaxText)
	save := func(text, revision string) *httptest.ResponseRecorder {
		return f.do("PUT", "/api/files/text", map[string]string{"path": p, "text": text, "revision": revision}, withCookie(c))
	}
	w := save(long, got.Revision)
	expectStatus(t, w, http.StatusOK)
	if data, _ := os.ReadFile(filepath.Join(home, "说明 1.txt")); string(data) != long {
		t.Errorf("%d bytes saved", len(data))
	}
	expectError(t, save("x", got.Revision), http.StatusConflict, codeConflict, "revision")
	expectError(t, save(long+"x", decodeBody[textBody](t, w).Revision), http.StatusBadRequest, codeInvalid, "text")
	expectError(t, f.do("GET", "/api/files/text?path=/home/me", nil, withCookie(c)), http.StatusConflict, codeConflict, "state")
	expectError(t, f.do("GET", "/api/files/text?path=/home/me/none", nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")
	expectError(t, f.do("GET", "/api/files?path=etc", nil, withCookie(c)), http.StatusBadRequest, codeInvalid, "path")
	if got := f.loggedTargets("file.save"); !slices.Equal(got, []string{p}) {
		t.Errorf("saves logged: %q", got)
	}

	// The room is for these two requests alone.
	big := map[string]string{"path": "/home/me/new", "text": strings.Repeat("x", maxBodyBytes)}
	expectError(t, f.do("POST", "/api/files/folder", big, withCookie(c)), http.StatusBadRequest, codeInvalid, "")
	expectError(t, f.do("PUT", "/api/settings", big, withCookie(c)), http.StatusBadRequest, codeInvalid, "")
}

func TestFilesChange(t *testing.T) {
	f, home, c := filesFixture(t)
	put := func(p, body string, more ...string) *httptest.ResponseRecorder {
		return f.do("PUT", fileURL("/api/files/content", p, more...), body, withCookie(c))
	}
	expectStatus(t, put("/home/me/a+b.bin", strings.Repeat("x", 3*maxBodyBytes)), http.StatusCreated)
	expectError(t, put("/home/me/a+b.bin", "new"), http.StatusConflict, codeConflict, "exists")
	expectStatus(t, put("/home/me/a+b.bin", "new", "&overwrite=1"), http.StatusCreated)
	if data, _ := os.ReadFile(filepath.Join(home, "a+b.bin")); string(data) != "new" {
		t.Errorf("content = %q", data)
	}
	tooLong := func(r *http.Request) { r.ContentLength = hostfiles.MaxUpload + 1 }
	expectError(t, f.do("PUT", "/api/files/content?path=/home/me/big", "x", withCookie(c), tooLong), http.StatusBadRequest, codeInvalid, "size")

	folder := func(p string) *httptest.ResponseRecorder {
		return f.do("POST", "/api/files/folder", map[string]string{"path": p}, withCookie(c))
	}
	expectStatus(t, folder("/home/me/照片"), http.StatusCreated)
	expectError(t, folder("/home/me/照片"), http.StatusConflict, codeConflict, "exists")
	move := func(from, to string) *httptest.ResponseRecorder {
		return f.do("POST", "/api/files/move", map[string]string{"from": from, "to": to}, withCookie(c))
	}
	expectStatus(t, move("/home/me/a+b.bin", "/home/me/照片/c"), http.StatusNoContent)
	if e := f.lastAudit(); e.Action != "file.move" || e.Target != "/home/me/a+b.bin" || e.Detail != "/home/me/照片/c" {
		t.Errorf("audit = %+v", e)
	}
	expectError(t, move("/home/me/照片/c", "/home/me/说明 1.txt"), http.StatusConflict, codeConflict, "exists")
	expectError(t, move("/home/me", "/home/me/in"), http.StatusBadRequest, codeInvalid, "to")
	expectError(t, move("me", "/home/you"), http.StatusBadRequest, codeInvalid, "from")
	expectError(t, move("/etc", "/home/me/etc"), http.StatusForbidden, codeForbidden, "path")

	remove := func(p string, more ...string) *httptest.ResponseRecorder {
		return f.do("DELETE", fileURL("/api/files", p, more...), nil, withCookie(c))
	}
	expectError(t, remove("/home/me/照片"), http.StatusConflict, codeConflict, "notEmpty")
	expectError(t, remove("/home/me/../../var/lib/mintyx", "&recursive=1"), http.StatusForbidden, codeForbidden, "path")
	expectStatus(t, remove("/home/me/照片", "&recursive=1"), http.StatusNoContent)
	if got := dirNames(t, home); !slices.Equal(got, []string{"说明 1.txt"}) {
		t.Errorf("left: %q", got)
	}
	for action, want := range map[string]int{"file.upload": 2, "file.folder": 1, "file.move": 1, "file.delete": 1} {
		if n := f.timesLogged(action); n != want {
			t.Errorf("%s logged %d times, want %d", action, n, want)
		}
	}
}

func TestFileDownload(t *testing.T) {
	f, home, c := filesFixture(t)
	page := "<script>alert(1)</script>" + strings.Repeat("x", 100<<10)
	if err := os.WriteFile(filepath.Join(home, "页 面.html"), []byte(page), 0o644); err != nil {
		t.Fatal(err)
	}
	w := f.do("GET", fileURL("/api/files/content", "/home/me/页 面.html"), nil, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	h := w.Header()
	if w.Body.String() != page || h.Get("Content-Length") != fmt.Sprint(len(page)) {
		t.Errorf("%d bytes, Content-Length %s", w.Body.Len(), h.Get("Content-Length"))
	}
	if h.Get("Content-Type") != "application/octet-stream" || h.Get("Content-Disposition") != "attachment; filename*=utf-8''%E9%A1%B5%20%E9%9D%A2.html" {
		t.Errorf("headers = %v", h)
	}
	w = f.do("GET", fileURL("/api/files/content", "/home/me/页 面.html"), nil, withCookie(c), withHeader("Range", "bytes=8-12"))
	if w.Code != http.StatusPartialContent || w.Body.String() != "alert" {
		t.Errorf("range: %d %q", w.Code, w.Body)
	}
	if got := f.loggedTargets("file.download"); len(got) == 0 || got[0] != "/home/me/页 面.html" {
		t.Errorf("downloads logged: %q", got)
	}
	expectError(t, f.do("GET", "/api/files/content?path=/home/me", nil, withCookie(c)), http.StatusConflict, codeConflict, "state")
}

// startUpload sends the head and the first bytes of an upload of 1 MiB to a real listener.
func startUpload(t *testing.T, ts *httptest.Server, c *http.Cookie, home string) net.Conn {
	t.Helper()
	conn, err := net.Dial("tcp", ts.Listener.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { conn.Close() })
	fmt.Fprintf(conn, "PUT /api/files/content?path=/home/me/big HTTP/1.1\r\nHost: %s\r\nX-Mintyx: 1\r\nCookie: %s=%s\r\nContent-Length: %d\r\n\r\nhalf",
		testHost, c.Name, c.Value, 1<<20)
	waitFor(t, "the upload to begin", func() bool { return len(dirNames(t, home)) == 2 })
	return conn
}

func waitFor(t *testing.T, what string, ok func() bool) {
	t.Helper()
	for end := time.Now().Add(5 * time.Second); !ok(); time.Sleep(5 * time.Millisecond) {
		if time.Now().After(end) {
			t.Fatal("timed out waiting for " + what)
		}
	}
}

func TestBrokenUploadLeavesNothing(t *testing.T) {
	for name, end := range map[string]func(*fixture, net.Conn){
		"the client is gone": func(_ *fixture, conn net.Conn) { conn.Close() },
		"the panel stops":    func(f *fixture, _ net.Conn) { f.srv.Close() },
	} {
		t.Run(name, func(t *testing.T) {
			f, home, c := filesFixture(t)
			ts := httptest.NewServer(f.srv)
			defer ts.Close()
			conn := startUpload(t, ts, c, home)
			end(f, conn)
			waitFor(t, "the half file to go", func() bool { return len(dirNames(t, home)) == 1 })
			if n := f.timesLogged("file.upload"); n != 0 {
				t.Errorf("%d uploads logged", n)
			}
		})
	}
}

// The deadlines of a transfer must not outlive it on a connection that serves further requests.
func TestTransfersOverHTTP2AndKeepAlive(t *testing.T) {
	for _, h2 := range []bool{false, true} {
		t.Run(fmt.Sprintf("h2=%v", h2), func(t *testing.T) {
			f, home, c := filesFixture(t)
			ts := httptest.NewUnstartedServer(f.srv)
			ts.EnableHTTP2 = h2
			ts.StartTLS()
			defer ts.Close()
			data := bytes.Repeat([]byte("0123456789abcdef"), 256<<10)
			call := func(method string, body io.Reader, want int) []byte {
				t.Helper()
				r, err := http.NewRequest(method, ts.URL+"/api/files/content?path=/home/me/big&overwrite=1", body)
				if err != nil {
					t.Fatal(err)
				}
				r.Header.Set("X-Mintyx", "1")
				r.AddCookie(c)
				res, err := ts.Client().Do(r)
				if err != nil {
					t.Fatal(err)
				}
				defer res.Body.Close()
				got, err := io.ReadAll(res.Body)
				if err != nil || res.StatusCode != want || res.ProtoMajor == 2 != h2 {
					t.Fatalf("%s: %s %s %v", method, res.Proto, res.Status, err)
				}
				return got
			}
			for range 3 {
				call("PUT", bytes.NewReader(data), http.StatusCreated)
				if got := call("GET", nil, http.StatusOK); !bytes.Equal(got, data) {
					t.Fatalf("%d bytes came back", len(got))
				}
			}
			if got := dirNames(t, home); len(got) != 2 {
				t.Errorf("left: %q", got)
			}
		})
	}
}

func TestPacedBody(t *testing.T) {
	var set []time.Time
	b := &pacedBody{body: strings.NewReader("abc"), extend: func(at time.Time) error { set = append(set, at); return nil }}
	if _, err := io.ReadAll(b); err != nil || b.err != nil {
		t.Fatal(err, b.err)
	}
	if len(set) != 2 || time.Until(set[0]) < fileStall-time.Second || !set[1].IsZero() {
		t.Errorf("deadlines = %v", set)
	}
	b.close()
	if _, err := b.Read(make([]byte, 1)); !errors.Is(err, errClosing) || !errors.Is(b.err, errClosing) {
		t.Errorf("read after close: %v", err)
	}
}

func TestFileErrorBodies(t *testing.T) {
	f := newFixture(t, nil)
	for _, c := range []struct {
		err         error
		status      int
		code, field string
	}{
		{hostfiles.ErrSpace, http.StatusConflict, codeConflict, "space"},
		{hostfiles.ErrDenied, http.StatusForbidden, codeForbidden, "denied"},
		{fmt.Errorf("%w: %w", hostfiles.ErrPartial, hostfiles.ErrNotEmpty), http.StatusConflict, codeConflict, "notEmpty"},
		{errors.New("x"), http.StatusInternalServerError, codeInternal, ""},
	} {
		w := httptest.NewRecorder()
		f.srv.writeFileFail(w, c.err)
		expectError(t, w, c.status, c.code, c.field)
		if !json.Valid(w.Body.Bytes()) {
			t.Error("not JSON")
		}
	}
}
