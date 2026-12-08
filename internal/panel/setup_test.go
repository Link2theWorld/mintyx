package panel

import (
	"context"
	"errors"
	"io/fs"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// rebound is a request from a page on another site whose name the attacker pointed at
// 127.0.0.1 (DNS rebinding) while the admin's computer forwarded that address to the panel
// through an SSH tunnel. The browser sends the page's own name as the Host and the Origin, so
// the page counts as same-origin and may set X-Mintyx.
func rebound(r *http.Request) {
	r.Host = "rebind.attacker.example:8088"
	r.Header.Set("Origin", "http://rebind.attacker.example:8088")
	r.RemoteAddr = "127.0.0.1:50123"
}

// throughTunnel is the admin's own browser on the panel through the same tunnel.
func throughTunnel(r *http.Request) {
	r.Host = "127.0.0.1:8088"
	r.Header.Set("Origin", "http://127.0.0.1:8088")
	r.RemoteAddr = "127.0.0.1:50124"
}

func (f *fixture) needsSetup() bool {
	f.t.Helper()
	_, found, err := f.st.GetSetting(context.Background(), settingAdminHash)
	if err != nil {
		f.t.Fatal(err)
	}
	return !found
}

func TestRebindingPageCannotSetUpThePanel(t *testing.T) {
	f := newFixture(t, nil)
	w := f.do("POST", "/api/setup", map[string]string{"username": "rebound", "password": "chosen by the page"}, rebound)
	if w.Code == http.StatusNoContent {
		// What the page does next: a token keeps working once the tab is closed.
		w = f.do("POST", "/api/tokens", map[string]string{"name": "rebound", "scope": "write", "password": "chosen by the page"},
			withCookie(sessionCookieOf(t, w)), rebound)
		t.Fatalf("a rebound page set the panel up, then asked for a token: %d %s", w.Code, w.Body)
	}
	expectError(t, w, http.StatusForbidden, codeForbidden, "host")
	if sessionCookieIn(w) != nil {
		t.Fatal("a rebound page was signed in")
	}
	if !f.needsSetup() {
		t.Fatal("a rebound page created the admin")
	}
	// Not even with the key, which the page cannot know: the name alone stops it.
	w = f.do("POST", "/api/setup", f.setupBody("rebound", "chosen by the page"), rebound)
	expectError(t, w, http.StatusForbidden, codeForbidden, "host")
}

// Before setup the panel answers whoever reaches it first: another user on the server racing
// the deployer to 127.0.0.1:8088, or anyone at all when it was started on a public address.
func TestSetupNeedsMoreThanReachingThePanel(t *testing.T) {
	f := newFixture(t, nil)
	local := func(r *http.Request) {
		r.Host = "127.0.0.1:8088"
		r.RemoteAddr = "127.0.0.1:50125"
	}
	w := f.do("POST", "/api/setup", map[string]string{"username": "first", "password": "whoever came first"}, local)
	if w.Code == http.StatusNoContent || !f.needsSetup() {
		t.Fatalf("setup = %d %s for someone who only reached the panel", w.Code, strings.TrimSpace(w.Body.String()))
	}
	expectError(t, w, http.StatusBadRequest, codeInvalid, "setupKey")
}

func TestSetupNeedsTheSetupKey(t *testing.T) {
	f := newFixture(t, nil)
	key := f.setupKey()
	if !validSetupKey(key) {
		t.Fatalf("setup key %q is not 26 or more base32 characters", key)
	}
	for _, wrong := range []string{"", "AAAAAAAAAAAAAAAAAAAAAAAAAA", key[1:], key + "A"} {
		w := f.do("POST", "/api/setup", map[string]string{"username": testUser, "password": testPassword, "setupKey": wrong})
		expectError(t, w, http.StatusBadRequest, codeInvalid, "setupKey")
	}
	// The key is checked before the rest: without it, nothing about the form is told.
	w := f.do("POST", "/api/setup", map[string]string{"username": "", "password": "short", "setupKey": "wrong"})
	expectError(t, w, http.StatusBadRequest, codeInvalid, "setupKey")
	if !f.needsSetup() {
		t.Fatal("setup went through without the key")
	}

	// Typed by hand, in lowercase and with a stray space, it still counts.
	w = f.do("POST", "/api/setup", map[string]string{"username": testUser, "password": testPassword, "setupKey": " " + strings.ToLower(key) + "\n"})
	expectStatus(t, w, http.StatusNoContent)
	sessionCookieOf(t, w)
	if f.setupKey() != "" {
		t.Fatal("the setup key outlived the setup")
	}
	w = f.do("POST", "/api/setup", map[string]string{"username": "other", "password": "another long password", "setupKey": key})
	expectError(t, w, http.StatusConflict, codeConflict, "")
}

func TestSetupKeyFile(t *testing.T) {
	file := filepath.Join(t.TempDir(), SetupKeyFileName)
	f := newFixture(t, func(c *Config) { c.SetupKeyFile = file })
	start := func() *Server {
		t.Helper()
		srv, err := New(Config{Store: f.st, Engine: f.eng, Keys: &fakeKeys{}, SetupKeyFile: file})
		if err != nil {
			t.Fatal(err)
		}
		return srv
	}
	read := func() string {
		t.Helper()
		raw, err := os.ReadFile(file)
		if err != nil {
			t.Fatal(err)
		}
		return strings.TrimSpace(string(raw))
	}

	key := read()
	if key != f.setupKey() {
		t.Fatalf("file holds %q, setup asks for %q", key, f.setupKey())
	}
	if fi, err := os.Stat(file); err != nil || fi.Mode().Perm() != 0o600 {
		t.Fatalf("key file: %v, %v; want mode 0600", fi.Mode(), err)
	}
	// A restart before setup keeps the key that whoever sets the panel up may have read already.
	if srv := start(); srv.setupKey != key || read() != key {
		t.Fatalf("after a restart the key is %q, the file %q; want both %q", srv.setupKey, read(), key)
	}
	// A file that holds no key gets one.
	if err := os.WriteFile(file, []byte("not a key\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	srv := start()
	if !validSetupKey(srv.setupKey) || read() != srv.setupKey {
		t.Fatalf("over a broken file the key is %q, the file %q", srv.setupKey, read())
	}
	if fi, err := os.Stat(file); err != nil || fi.Mode().Perm() != 0o600 {
		t.Fatalf("rewritten key file: %v, %v; want mode 0600", fi.Mode(), err)
	}

	f.srv = srv
	f.setup()
	if _, err := os.Stat(file); !errors.Is(err, fs.ErrNotExist) {
		t.Fatalf("the key file is still there after setup: %v", err)
	}
	// A panel with its admin makes no key, and removes one left behind, say by a stop between
	// storing the admin and removing the file.
	if srv := start(); srv.setupKey != "" {
		t.Fatalf("a panel with its admin has setup key %q", srv.setupKey)
	}
	if err := os.WriteFile(file, []byte(key+"\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	start()
	if _, err := os.Stat(file); !errors.Is(err, fs.ErrNotExist) {
		t.Fatalf("a key file left behind survived a start: %v", err)
	}
}

func TestPanelThatCannotWriteItsSetupKeyDoesNotStart(t *testing.T) {
	f := newFixture(t, nil)
	_, err := New(Config{Store: f.st, Engine: f.eng, Keys: &fakeKeys{},
		SetupKeyFile: filepath.Join(t.TempDir(), "missing", SetupKeyFileName)})
	if err == nil {
		t.Fatal("the panel started though nobody could read its setup key")
	}
}

// The tunnel brings the admin and a rebound page from the same address, so failed sign-ins the
// page makes would lock the admin out.
func TestRebindingPageCannotLockTheAdminOut(t *testing.T) {
	f := newFixture(t, nil)
	f.setup()
	for range loginMaxFailures {
		w := f.do("POST", "/api/login", map[string]string{"username": testUser, "password": "guessed by the page"}, rebound)
		expectError(t, w, http.StatusForbidden, codeForbidden, "host")
	}
	w := f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}, throughTunnel)
	expectStatus(t, w, http.StatusNoContent)
}
