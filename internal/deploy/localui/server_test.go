package localui

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/certauto"
	"github.com/Link2theWorld/mintyx/internal/deploy"
	"github.com/Link2theWorld/mintyx/internal/deploy/deploytest"
)

type fixture struct {
	t   *testing.T
	srv *Server
	hs  *httptest.Server
	kh  *deploy.KnownHosts
}

func newFixture(t *testing.T) *fixture {
	return newFixtureWith(t, nil)
}

func newFixtureWith(t *testing.T, customize func(*Config)) *fixture {
	t.Helper()
	kh := deploy.OpenKnownHosts(filepath.Join(t.TempDir(), "known_hosts.json"))
	hs := httptest.NewUnstartedServer(nil)
	cfg := Config{
		KnownHosts:   kh,
		KeyDir:       filepath.Join(t.TempDir(), ".ssh"),
		PanelBinary:  func(string) ([]byte, error) { return []byte("pretend panel"), nil },
		PayloadArchs: []string{"amd64", "arm64"},
	}
	if customize != nil {
		customize(&cfg)
	}
	srv, err := New(cfg, hs.Listener.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	hs.Config.Handler = srv
	hs.Start()
	t.Cleanup(func() { srv.Close(); hs.Close() })
	return &fixture{t: t, srv: srv, hs: hs, kh: kh}
}

type reqOpt func(*http.Request)

func noToken() reqOpt            { return func(r *http.Request) { r.Header.Del(TokenHeader) } }
func token(v string) reqOpt      { return func(r *http.Request) { r.Header.Set(TokenHeader, v) } }
func hostHeader(v string) reqOpt { return func(r *http.Request) { r.Host = v } }
func origin(v string) reqOpt     { return func(r *http.Request) { r.Header.Set("Origin", v) } }

func (f *fixture) do(method, path string, body any, opts ...reqOpt) *http.Response {
	f.t.Helper()
	var buf bytes.Buffer
	if body != nil {
		if err := json.NewEncoder(&buf).Encode(body); err != nil {
			f.t.Fatal(err)
		}
	}
	req, err := http.NewRequest(method, f.hs.URL+path, &buf)
	if err != nil {
		f.t.Fatal(err)
	}
	req.Header.Set(TokenHeader, f.srv.token)
	for _, o := range opts {
		o(req)
	}
	resp, err := (&http.Client{Transport: &http.Transport{Proxy: nil}, Timeout: 30 * time.Second}).Do(req)
	if err != nil {
		f.t.Fatal(err)
	}
	f.t.Cleanup(func() { resp.Body.Close() })
	return resp
}

func decodeBody[T any](t *testing.T, resp *http.Response) T {
	t.Helper()
	var v T
	data, _ := io.ReadAll(resp.Body)
	if err := json.Unmarshal(data, &v); err != nil {
		t.Fatalf("decode %q: %v", data, err)
	}
	return v
}

func expectError(t *testing.T, resp *http.Response, status int, code string) apiError {
	t.Helper()
	body := decodeBody[map[string]apiError](t, resp)
	if resp.StatusCode != status || body["error"].Code != code {
		t.Fatalf("got %d %+v, want %d with code %q", resp.StatusCode, body["error"], status, code)
	}
	return body["error"]
}

func TestGuard(t *testing.T) {
	f := newFixture(t)
	tests := []struct {
		name   string
		method string
		path   string
		opts   []reqOpt
		status int
		code   string
	}{
		{"API without the token", "GET", "/api/state", []reqOpt{noToken()}, 401, "unauthorized"},
		{"API with a wrong token", "GET", "/api/state", []reqOpt{token("guess")}, 403, "forbidden"},
		{"mutation without the token", "POST", "/api/disconnect", []reqOpt{noToken()}, 401, "unauthorized"},
		{"foreign Host, as in DNS rebinding", "GET", "/api/state", []reqOpt{hostHeader("evil.example:80")}, 403, "forbidden"},
		{"localhost is not the address served", "GET", "/api/state", []reqOpt{hostHeader("localhost:1")}, 403, "forbidden"},
		{"page under a foreign Host", "GET", "/", []reqOpt{hostHeader("evil.example"), noToken()}, 403, "forbidden"},
		{"request from another site that somehow has the token", "POST", "/api/disconnect", []reqOpt{origin("https://evil.example")}, 403, "forbidden"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			resp := f.do(tt.method, tt.path, nil, tt.opts...)
			expectError(t, resp, tt.status, tt.code)
			if got := resp.Header.Get("Access-Control-Allow-Origin"); got != "" {
				t.Fatalf("Access-Control-Allow-Origin = %q, want no CORS at all", got)
			}
		})
	}

	t.Run("the right token and Host get through", func(t *testing.T) {
		resp := f.do("GET", "/api/state", nil, origin(f.hs.URL))
		st := decodeBody[stateDTO](t, resp)
		if resp.StatusCode != 200 || st.Connection != nil || !slices.Equal(st.Payload, []string{"amd64", "arm64"}) {
			t.Fatalf("status %d, state %+v; want 200, no connection, both payloads", resp.StatusCode, st)
		}
	})

	t.Run("a preflight gets no permission", func(t *testing.T) {
		resp := f.do("OPTIONS", "/api/connect", nil, noToken(), origin("https://evil.example"))
		if resp.StatusCode != 401 || resp.Header.Get("Access-Control-Allow-Headers") != "" {
			t.Fatalf("OPTIONS = %d with Allow-Headers %q, want 401 and none", resp.StatusCode, resp.Header.Get("Access-Control-Allow-Headers"))
		}
	})
}

func TestURLCarriesTheTokenInTheFragment(t *testing.T) {
	f := newFixture(t)
	u, err := url.Parse(f.srv.URL())
	if err != nil {
		t.Fatal(err)
	}
	if u.Host != f.hs.Listener.Addr().String() || u.Fragment != "t="+f.srv.token || u.RawQuery != "" || len(f.srv.token) != 43 {
		t.Fatalf("URL = %q, want http://<listener>/#t=<43-character token>", f.srv.URL())
	}
}

var urlPattern = regexp.MustCompile(`(?i)(https?:)?//[a-z0-9][^\s"'<>)]*`)

// The page must work offline and must not make the browser contact anyone: the only
// addresses in it are the owner's three guides, and those are plain links the user clicks.
func TestPageIsSelfContained(t *testing.T) {
	f := newFixture(t)
	resp := f.do("GET", "/", nil, noToken())
	data, _ := io.ReadAll(resp.Body)
	page := string(data)
	if resp.StatusCode != 200 {
		t.Fatalf("GET / = %d", resp.StatusCode)
	}

	csp := resp.Header.Get("Content-Security-Policy")
	nonce := regexp.MustCompile(`script-src 'nonce-([A-Za-z0-9_-]+)'`).FindStringSubmatch(csp)
	if nonce == nil || !strings.HasPrefix(csp, "default-src 'none';") || !strings.Contains(csp, "connect-src 'self'") {
		t.Fatalf("CSP = %q, want default-src 'none', a script nonce and connect-src 'self'", csp)
	}
	if !strings.Contains(page, `<script nonce="`+nonce[1]+`">`) || strings.Contains(page, noncePattern) {
		t.Fatal("the page's script does not carry the nonce from the CSP header")
	}

	var urls []string
	for _, u := range urlPattern.FindAllString(page, -1) {
		if !slices.Contains(urls, u) {
			urls = append(urls, u)
		}
	}
	slices.Sort(urls)
	want := []string{"https://fand.dev/go/mintyx-clients", "https://fand.dev/go/mintyx-security", "https://fand.dev/go/mintyx-ssh-key"}
	if !slices.Equal(urls, want) {
		t.Fatalf("addresses in the page = %q\nwant only %q", urls, want)
	}
	for _, u := range want {
		if n := strings.Count(page, u); n != 1 {
			t.Errorf("%s appears %d times, want it defined in one place", u, n)
		}
	}
	for _, loader := range []string{"<link", "<script src", "<img src=\"http", "<iframe", "@import", "sendBeacon", "new WebSocket", "EventSource("} {
		if strings.Contains(page, loader) {
			t.Errorf("the page contains %q, which loads or contacts something", loader)
		}
	}
	// The only things it loads are the two fonts, from this same program.
	if !strings.Contains(csp, "font-src 'self';") {
		t.Errorf("CSP = %q, want font-src 'self'", csp)
	}
	for _, m := range regexp.MustCompile(`url\(([^)]*)\)`).FindAllStringSubmatch(page, -1) {
		if !pageFonts[strings.Trim(m[1], `"'`)] {
			t.Errorf("the page loads %s; only the fonts this program serves are allowed", m[0])
		}
	}
	if !strings.Contains(page, `src="`+pageLogo+`"`) || !strings.Contains(csp, "img-src 'self' data:;") {
		t.Errorf("want the header logo from %s and CSP img-src 'self' data:, CSP = %q", pageLogo, csp)
	}
	logo := f.do("GET", pageLogo, nil, noToken())
	if logoData, _ := io.ReadAll(logo.Body); logo.StatusCode != 200 || logo.Header.Get("Content-Type") != "image/png" || !bytes.HasPrefix(logoData, []byte("\x89PNG")) {
		t.Errorf("GET %s = %d %q, want the PNG mark", pageLogo, logo.StatusCode, logo.Header.Get("Content-Type"))
	}
	for path := range pageFonts {
		resp := f.do("GET", path, nil, noToken())
		data, _ := io.ReadAll(resp.Body)
		if resp.StatusCode != 200 || resp.Header.Get("Content-Type") != "font/woff2" || !bytes.HasPrefix(data, []byte("wOF2")) {
			t.Errorf("GET %s = %d %q (%d bytes), want a WOFF2 font", path, resp.StatusCode, resp.Header.Get("Content-Type"), len(data))
		}
	}
	if resp := f.do("GET", "/fonts/charset-hand.txt", nil, noToken()); resp.StatusCode != 404 {
		t.Errorf("GET /fonts/charset-hand.txt = %d, want 404: only the two fonts are served", resp.StatusCode)
	}
	if strings.Contains(page, f.srv.token) {
		t.Fatal("the token is baked into the page; it must only travel in the URL fragment")
	}
}

func connectBody(v *deploytest.VPS) map[string]any {
	return map[string]any{"host": "127.0.0.1", "port": v.SSH.Port(), "user": deploytest.User, "password": deploytest.Password}
}

func (f *fixture) waitForDeploy() *jobState {
	f.t.Helper()
	deadline := time.Now().Add(20 * time.Second)
	for time.Now().Before(deadline) {
		st := decodeBody[stateDTO](f.t, f.do("GET", "/api/state", nil))
		if st.Deploy != nil && !st.Deploy.Running {
			return st.Deploy
		}
		time.Sleep(20 * time.Millisecond)
	}
	f.t.Fatal("deploy did not finish")
	return nil
}

func TestConnectErrorsHaveDistinctCodes(t *testing.T) {
	f := newFixture(t)
	v := deploytest.New(t)

	wrong := connectBody(v)
	wrong["password"] = "nope"
	expectError(t, f.do("POST", "/api/connect", wrong), 401, "auth")

	expectError(t, f.do("POST", "/api/connect", map[string]any{"host": "", "password": "x"}), 400, "invalid")
	expectError(t, f.do("POST", "/api/deploy", map[string]any{"region": "jp"}), 409, "not_connected")

	v.Set(func(v *deploytest.VPS) { v.SudoPassword = "" })
	expectError(t, f.do("POST", "/api/connect", connectBody(v)), 403, "needs_root")
	v.Set(func(v *deploytest.VPS) { v.SudoPassword = deploytest.Password })

	known := v.SSH.HostKeyFingerprint()
	v.SSH.RotateHostKey()
	e := expectError(t, f.do("POST", "/api/connect", connectBody(v)), 409, "host_key_changed")
	if e.Known != known || e.Presented != v.SSH.HostKeyFingerprint() {
		t.Fatalf("fingerprints = known %q presented %q, want %q and %q", e.Known, e.Presented, known, v.SSH.HostKeyFingerprint())
	}

	if resp := f.do("POST", "/api/forget-host", connectBody(v)); resp.StatusCode != 204 {
		t.Fatalf("forget-host = %d, want 204", resp.StatusCode)
	}
	resp := f.do("POST", "/api/connect", connectBody(v))
	conn := decodeBody[connectionDTO](t, resp)
	if resp.StatusCode != 200 || !conn.FirstSeen || conn.Fingerprint != v.SSH.HostKeyFingerprint() || conn.Root {
		t.Fatalf("connect after forgetting = %d %+v, want 200, first seen, the new fingerprint, not root", resp.StatusCode, conn)
	}
}

// The browser's whole journey over HTTP: connect, deploy, save the password, open the panel, key login.
func TestFlowThroughTheAPI(t *testing.T) {
	f := newFixture(t)
	v := deploytest.New(t)

	if resp := f.do("POST", "/api/connect", connectBody(v)); resp.StatusCode != 200 {
		t.Fatalf("connect = %d", resp.StatusCode)
	}
	if resp := f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "clientName": "我的设备"}); resp.StatusCode != 202 {
		t.Fatalf("deploy = %d", resp.StatusCode)
	}
	job := f.waitForDeploy()
	if job.Error != nil || job.Result == nil {
		t.Fatalf("job = %+v, error %+v", job, job.Error)
	}
	res := job.Result
	if !strings.HasPrefix(res.Link, "vless://") || !strings.Contains(res.Link, "@127.0.0.1:443?") || !strings.Contains(res.Link, "security=reality") {
		t.Fatalf("link = %q, want a vless REALITY link to 127.0.0.1:443", res.Link)
	}
	if !strings.HasPrefix(res.QRSVG, `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 `) || strings.Count(res.QRSVG, "h1v1h-1z") < 400 {
		t.Fatalf("QR code is not a drawn SVG: %.80q…", res.QRSVG)
	}
	if len(res.AdminPassword) != 24 || res.AdminUser != "admin" {
		t.Fatalf("admin = %q / %d-character password", res.AdminUser, len(res.AdminPassword))
	}
	for _, s := range job.Steps {
		if s.Status != deploy.StatusDone {
			t.Fatalf("step %s is %q, want done; steps %+v", s.ID, s.Status, job.Steps)
		}
	}

	t.Run("the password is forgotten once the user has saved it", func(t *testing.T) {
		if resp := f.do("POST", "/api/password-saved", nil); resp.StatusCode != 204 {
			t.Fatalf("password-saved = %d", resp.StatusCode)
		}
		st := decodeBody[stateDTO](t, f.do("GET", "/api/state", nil))
		if st.Deploy.Result.AdminPassword != "" || st.Deploy.Result.Link != res.Link {
			t.Fatalf("after saving: password %q, link %q; want no password and the same link", st.Deploy.Result.AdminPassword, st.Deploy.Result.Link)
		}
	})

	t.Run("open panel starts a tunnel to the server's loopback", func(t *testing.T) {
		out := decodeBody[map[string]string](t, f.do("POST", "/api/tunnel", nil))
		resp, err := (&http.Client{Transport: &http.Transport{Proxy: nil, DisableKeepAlives: true}, Timeout: 10 * time.Second}).Get(out["url"] + "api/session")
		if err != nil {
			t.Fatal(err)
		}
		defer resp.Body.Close()
		body, _ := io.ReadAll(resp.Body)
		if want := `{"needsSetup":false,"username":null}`; strings.TrimSpace(string(body)) != want {
			t.Fatalf("panel through the tunnel answered %q, want %q", body, want)
		}
		again := decodeBody[map[string]string](t, f.do("POST", "/api/tunnel", nil))
		if again["url"] != out["url"] {
			t.Fatalf("a second click opened another tunnel: %q then %q", out["url"], again["url"])
		}
	})

	t.Run("key login turns passwords off", func(t *testing.T) {
		out := decodeBody[keyLoginDTO](t, f.do("POST", "/api/key-login", nil))
		if out.Outcome != "done" || !out.PasswordOff || filepath.Base(out.KeyPath) != "mintyx_127.0.0.1_ed25519" {
			t.Fatalf("key login = %+v, want done with passwords off", out)
		}
		if !v.SSH.PasswordDisabled() {
			t.Fatal("the server still accepts passwords")
		}
	})

	t.Run("disconnect drops everything", func(t *testing.T) {
		f.do("POST", "/api/disconnect", nil)
		st := decodeBody[stateDTO](t, f.do("GET", "/api/state", nil))
		if st.Connection != nil || st.Deploy != nil || st.TunnelURL != "" || st.KeyLogin != nil {
			t.Fatalf("state after disconnect = %+v, want empty", st)
		}
	})
}

func TestKeyLoginOutcomesReachThePage(t *testing.T) {
	tests := []struct {
		name    string
		setup   func(*deploytest.VPS)
		outcome string
		hasKey  bool
	}{
		{"key never worked", func(v *deploytest.VPS) { v.IgnoreAuthorizedKeys = true }, "never-worked", false},
		{"rolled back", func(v *deploytest.VPS) { v.BreakKeysWithPasswords = true }, "rolled-back", true},
		{"another config keeps passwords", func(v *deploytest.VPS) { v.OtherConfigKeepsPasswords = true }, "still-on", true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			f := newFixture(t)
			v := deploytest.New(t)
			tt.setup(v)
			if resp := f.do("POST", "/api/connect", connectBody(v)); resp.StatusCode != 200 {
				t.Fatalf("connect = %d", resp.StatusCode)
			}
			out := decodeBody[keyLoginDTO](t, f.do("POST", "/api/key-login", nil))
			if out.Outcome != tt.outcome || out.PasswordOff || (out.KeyPath != "") != tt.hasKey {
				t.Fatalf("key login = %+v, want outcome %q, passwords still on, key saved: %v", out, tt.outcome, tt.hasKey)
			}
			if v.SSH.PasswordDisabled() {
				t.Fatal("password login is off although the outcome says it is not")
			}
		})
	}
}

// A deploy that set the password and then failed must keep it through the retry,
// and the page must not be able to drop it by disconnecting.
func TestRetryKeepsTheUnsavedPassword(t *testing.T) {
	f := newFixture(t)
	v := deploytest.New(t)
	v.CoverSite = ""
	if resp := f.do("POST", "/api/connect", connectBody(v)); resp.StatusCode != 200 {
		t.Fatalf("connect = %d", resp.StatusCode)
	}
	f.do("POST", "/api/deploy", map[string]any{"region": "unsure"})
	first := f.waitForDeploy()
	if first.Error == nil || first.Result == nil || len(first.Result.AdminPassword) != 24 {
		t.Fatalf("first run = %+v / %+v, want an error with the password", first.Error, first.Result)
	}
	password := first.Result.AdminPassword

	if resp := f.do("POST", "/api/disconnect", nil); resp.StatusCode != http.StatusConflict {
		t.Fatalf("disconnect with an unsaved password = %d, want 409", resp.StatusCode)
	}

	v.Set(func(v *deploytest.VPS) { v.CoverSite = "www.campus.example" })
	f.do("POST", "/api/deploy", map[string]any{"region": "unsure"})
	retry := f.waitForDeploy()
	if retry.Error != nil || retry.Result == nil {
		t.Fatalf("retry = %+v / %+v", retry.Error, retry.Result)
	}
	if retry.Result.AlreadyDeployed || retry.Result.AdminPassword != password || !strings.HasPrefix(retry.Result.Link, "vless://") {
		t.Fatalf("retry result = %+v, want the first password and a link", retry.Result)
	}

	f.do("POST", "/api/password-saved", nil)
	if resp := f.do("POST", "/api/disconnect", nil); resp.StatusCode != http.StatusNoContent {
		t.Fatalf("disconnect after saving = %d, want 204", resp.StatusCode)
	}
}

// expectNoLine checks a finished "Moving from 3x-ui" deploy: done up to the admin, the line and
// firewall skipped, the password in the result, and nothing about a line.
func expectNoLine(t *testing.T, job *jobState, v *deploytest.VPS) {
	t.Helper()
	if job.Error != nil || job.Result == nil {
		t.Fatalf("job error %+v, result %+v", job.Error, job.Result)
	}
	for _, s := range job.Steps {
		want := deploy.StatusDone
		if s.ID == deploy.StepLine || s.ID == deploy.StepFirewall {
			want = deploy.StatusSkipped
		}
		if s.Status != want {
			t.Fatalf("step %s is %q, want %q; steps %+v", s.ID, s.Status, want, job.Steps)
		}
	}
	res := job.Result
	if !res.LineSkipped || res.AlreadyDeployed || res.Link != "" || res.QRSVG != "" || res.Port != 0 || res.Firewall != "" {
		t.Fatalf("result = %+v, want the line skipped and nothing about a line", res)
	}
	if res.AdminUser != deploy.AdminUser || len(res.AdminPassword) != 24 {
		t.Fatalf("admin = %q / %d-character password", res.AdminUser, len(res.AdminPassword))
	}
	if slices.Contains(v.RanNames(), "firewall") || len(v.OpenedPorts()) != 0 {
		t.Fatalf("scripts run %v, opened ports %v; want the firewall left alone", v.RanNames(), v.OpenedPorts())
	}
}

// The page's "Moving from 3x-ui" reaches the deploy, also on a retry that finishes with an
// unsaved password.
func TestMovingFromXUISkipsTheLine(t *testing.T) {
	f := newFixture(t)
	v := deploytest.New(t)
	v.Firewall = "ufw"
	if resp := f.do("POST", "/api/connect", connectBody(v)); resp.StatusCode != 200 {
		t.Fatalf("connect = %d", resp.StatusCode)
	}
	if resp := f.do("POST", "/api/deploy", map[string]any{"region": "jp", "clientName": "我的设备", "skipFirstLine": true}); resp.StatusCode != 202 {
		t.Fatalf("deploy = %d", resp.StatusCode)
	}
	job := f.waitForDeploy()
	expectNoLine(t, job, v)
	if got := f.panelLogin(deploy.AdminUser, job.Result.AdminPassword); got != http.StatusNoContent {
		t.Fatalf("login with the shown password = %d, want 204", got)
	}

	t.Run("a retry after the line failed", func(t *testing.T) {
		f := newFixture(t)
		v := deploytest.New(t)
		v.CoverSite = ""
		if resp := f.do("POST", "/api/connect", connectBody(v)); resp.StatusCode != 200 {
			t.Fatalf("connect = %d", resp.StatusCode)
		}
		f.do("POST", "/api/deploy", map[string]any{"region": "unsure"})
		first := f.waitForDeploy()
		if first.Error == nil || first.Result == nil || first.Result.AdminPassword == "" {
			t.Fatalf("first run = %+v / %+v, want an error with the password", first.Error, first.Result)
		}
		f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "skipFirstLine": true})
		retry := f.waitForDeploy()
		expectNoLine(t, retry, v)
		if retry.Result.AdminPassword != first.Result.AdminPassword {
			t.Fatal("the retry did not carry on with the first run's password")
		}
	})
}

// panelLogin signs in to the panel through the deployer's tunnel and reports the status.
func (f *fixture) panelLogin(user, password string) int {
	f.t.Helper()
	tunnel := decodeBody[map[string]string](f.t, f.do("POST", "/api/tunnel", nil))
	body, _ := json.Marshal(map[string]string{"username": user, "password": password})
	req, err := http.NewRequest("POST", tunnel["url"]+"api/login", bytes.NewReader(body))
	if err != nil {
		f.t.Fatal(err)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-Mintyx", "1")
	resp, err := (&http.Client{Transport: &http.Transport{Proxy: nil, DisableKeepAlives: true}, Timeout: 10 * time.Second}).Do(req)
	if err != nil {
		f.t.Fatal(err)
	}
	resp.Body.Close()
	return resp.StatusCode
}

// The case this exists for: the user saved nothing, comes back, finds the server "already
// deployed", and needs a way into the panel again.
func TestResetPasswordForAnAlreadyDeployedPanel(t *testing.T) {
	f := newFixture(t)
	v := deploytest.New(t)
	if resp := f.do("POST", "/api/connect", connectBody(v)); resp.StatusCode != 200 {
		t.Fatalf("connect = %d", resp.StatusCode)
	}
	expectError(t, f.do("POST", "/api/reset-password", nil), http.StatusConflict, "deploy_first")

	f.do("POST", "/api/deploy", map[string]any{"region": "unsure"})
	first := f.waitForDeploy()
	if first.Error != nil || first.Result == nil || first.Result.AdminPassword == "" {
		t.Fatalf("first deploy = %+v / %+v", first.Error, first.Result)
	}
	lost := first.Result.AdminPassword
	f.do("POST", "/api/password-saved", nil)
	f.do("POST", "/api/disconnect", nil)

	if resp := f.do("POST", "/api/connect", connectBody(v)); resp.StatusCode != 200 {
		t.Fatalf("reconnect = %d", resp.StatusCode)
	}
	expectError(t, f.do("POST", "/api/reset-password", nil), http.StatusConflict, "deploy_first")
	f.do("POST", "/api/deploy", map[string]any{"region": "unsure"})
	again := f.waitForDeploy()
	if again.Error != nil || again.Result == nil || !again.Result.AlreadyDeployed || again.Result.AdminPassword != "" {
		t.Fatalf("second deploy = %+v / %+v, want already deployed and no password", again.Error, again.Result)
	}

	if resp := f.do("POST", "/api/reset-password", nil); resp.StatusCode != http.StatusNoContent {
		t.Fatalf("reset = %d", resp.StatusCode)
	}
	st := decodeBody[stateDTO](t, f.do("GET", "/api/state", nil))
	res := st.Deploy.Result
	if res.AdminUser != deploy.AdminUser || res.AdminPassword == "" || res.AdminPassword == lost || !res.AlreadyDeployed {
		t.Fatalf("after reset: %+v, want a new password for %q on the already-deployed result", res, deploy.AdminUser)
	}
	if got := f.panelLogin(deploy.AdminUser, lost); got != http.StatusUnauthorized {
		t.Fatalf("login with the lost password = %d, want 401", got)
	}
	if got := f.panelLogin(deploy.AdminUser, res.AdminPassword); got != http.StatusNoContent {
		t.Fatalf("login with the new password = %d, want 204", got)
	}

	// Held like a fresh deploy's password: the page may not drop it before it is saved.
	if resp := f.do("POST", "/api/disconnect", nil); resp.StatusCode != http.StatusConflict {
		t.Fatalf("disconnect with the new password unsaved = %d, want 409", resp.StatusCode)
	}
	f.do("POST", "/api/password-saved", nil)
	if st := decodeBody[stateDTO](t, f.do("GET", "/api/state", nil)); st.Deploy.Result.AdminPassword != "" {
		t.Fatal("the new password is still held after the user saved it")
	}
}

// The key login card is advice for servers that may still take passwords, so the page needs
// to know what sshd itself says, not only how this user logged in.
func TestConnectionReportsWhetherSSHDTakesPasswords(t *testing.T) {
	f := newFixture(t)
	v := deploytest.New(t)
	conn := decodeBody[connectionDTO](t, f.do("POST", "/api/connect", connectBody(v)))
	if conn.SSHDPasswords != "on" || !conn.PasswordLogin {
		t.Fatalf("connection = %+v, want sshd taking passwords", conn)
	}

	key := decodeBody[keyLoginDTO](t, f.do("POST", "/api/key-login", nil))
	if key.Outcome != "done" {
		t.Fatalf("key login = %+v", key)
	}
	if st := decodeBody[stateDTO](t, f.do("GET", "/api/state", nil)); st.Connection.SSHDPasswords != "off" {
		t.Fatalf("after key login sshd passwords = %q, want off", st.Connection.SSHDPasswords)
	}

	// Coming back later with that key: nothing left to recommend.
	f.do("POST", "/api/disconnect", nil)
	privateKey, err := os.ReadFile(key.KeyPath)
	if err != nil {
		t.Fatal(err)
	}
	body := map[string]any{"host": "127.0.0.1", "port": v.SSH.Port(), "user": deploytest.User, "privateKey": string(privateKey)}
	v.Set(func(v *deploytest.VPS) { v.SudoNoPassword = true })
	conn = decodeBody[connectionDTO](t, f.do("POST", "/api/connect", body))
	if conn.SSHDPasswords != "off" || conn.PasswordLogin {
		t.Fatalf("connection with the key = %+v, want sshd refusing passwords", conn)
	}

	f.do("POST", "/api/disconnect", nil)
	v.Set(func(v *deploytest.VPS) { v.SSHDSilent = true })
	conn = decodeBody[connectionDTO](t, f.do("POST", "/api/connect", body))
	if conn.SSHDPasswords != "unknown" {
		t.Fatalf("connection while sshd -T fails = %+v, want unknown", conn)
	}
}

func fakeMyntraInbox(t *testing.T, capture func(deploy.PairingBundle)) deploy.PairMyntraOptions {
	t.Helper()
	inbox := t.TempDir()
	return deploy.PairMyntraOptions{
		InboxDir:     inbox,
		WaitTimeout:  5 * time.Second,
		PollInterval: 10 * time.Millisecond,
		OpenPair: func(context.Context) error {
			entries, err := os.ReadDir(inbox)
			if err != nil {
				return err
			}
			for _, e := range entries {
				if !strings.HasSuffix(e.Name(), ".json") || strings.HasSuffix(e.Name(), ".result.json") {
					continue
				}
				p := filepath.Join(inbox, e.Name())
				data, err := os.ReadFile(p)
				if err != nil {
					return err
				}
				_ = os.Remove(p)
				var b deploy.PairingBundle
				if err := json.Unmarshal(data, &b); err != nil {
					return err
				}
				if capture != nil {
					capture(b)
				}
				resData, _ := json.Marshal(deploy.PairingResult{
					Version: 1, ID: b.ID, OK: true, ServerID: "srv-ui", ImportedLinks: len(b.Links),
				})
				resPath := filepath.Join(inbox, b.ID+".result.json")
				if err := os.WriteFile(resPath+".tmp", resData, 0o600); err != nil {
					return err
				}
				if err := os.Rename(resPath+".tmp", resPath); err != nil {
					return err
				}
			}
			return nil
		},
	}
}

func TestDeployWithMyntraPairing(t *testing.T) {
	var captured deploy.PairingBundle
	f := newFixtureWith(t, func(cfg *Config) {
		cfg.Myntra = func() deploy.PairMyntraOptions {
			return fakeMyntraInbox(t, func(b deploy.PairingBundle) { captured = b })
		}
	})
	v := deploytest.New(t)
	if resp := f.do("POST", "/api/connect", connectBody(v)); resp.StatusCode != 200 {
		t.Fatalf("connect = %d", resp.StatusCode)
	}
	if resp := f.do("POST", "/api/deploy", map[string]any{"region": "jp", "clientName": "Myntra", "pairMyntra": true}); resp.StatusCode != 202 {
		t.Fatalf("deploy = %d", resp.StatusCode)
	}
	job := f.waitForDeploy()
	if job.Error != nil || job.Result == nil || job.Result.Myntra == nil || !job.Result.Myntra.OK {
		t.Fatalf("job = %+v, result = %+v", job, job.Result)
	}
	if job.Result.Myntra.ServerID != "srv-ui" || job.Result.Myntra.ImportedLinks != 1 {
		t.Fatalf("myntra = %+v", job.Result.Myntra)
	}
	if last := job.Steps[len(job.Steps)-1]; last.ID != deploy.StepMyntra || last.Status != deploy.StatusDone {
		t.Fatalf("last step = %+v, want myntra done", last)
	}
	// State JSON served to the browser must never contain the private key or API token.
	resp := f.do("GET", "/api/state", nil)
	raw, _ := io.ReadAll(resp.Body)
	for _, secret := range []string{captured.SSH.PrivateKey, captured.Panel.Token, "BEGIN OPENSSH PRIVATE KEY", "mtx_"} {
		if secret != "" && strings.Contains(string(raw), secret) {
			t.Fatalf("/api/state leaked secret %q", secret)
		}
	}
}

func TestDeployWithMyntraFallbackAndRetry(t *testing.T) {
	installed := false
	records := filepath.Join(t.TempDir(), "myntra_pairings.json")
	f := newFixtureWith(t, func(cfg *Config) {
		cfg.Myntra = func() deploy.PairMyntraOptions {
			if !installed {
				return deploy.PairMyntraOptions{
					CheckAvailable: func() error { return deploy.ErrMyntraNotInstalled },
				}
			}
			opt := fakeMyntraInbox(t, nil)
			opt.RecordsPath = records
			return opt
		}
	})
	v := deploytest.New(t)
	if resp := f.do("POST", "/api/connect", connectBody(v)); resp.StatusCode != 200 {
		t.Fatalf("connect = %d", resp.StatusCode)
	}
	if resp := f.do("POST", "/api/deploy", map[string]any{"region": "jp", "pairMyntra": true}); resp.StatusCode != 202 {
		t.Fatalf("deploy = %d", resp.StatusCode)
	}
	job := f.waitForDeploy()
	// Deploy itself succeeded, so job.Error stays nil and the share link/QR remain available as fallback.
	if job.Error != nil || job.Result == nil || job.Result.Myntra == nil || job.Result.Myntra.OK {
		t.Fatalf("job = %+v, result = %+v", job, job.Result)
	}
	if job.Result.Myntra.Error == nil || job.Result.Myntra.Error.Code != "myntra_not_installed" {
		t.Fatalf("myntra error = %+v, want myntra_not_installed", job.Result.Myntra.Error)
	}
	if !strings.HasPrefix(job.Result.Link, "vless://") || job.Result.QRSVG == "" || job.Result.AdminPassword == "" {
		t.Fatalf("fallback link/QR/password missing: %+v", job.Result)
	}

	// The server was not deployed when the page connected, so there is nothing to re-pair.
	expectError(t, f.do("POST", "/api/pair-myntra", map[string]any{"clientName": "Myntra", "skipVisitor": true}), http.StatusConflict, "not_deployed")

	// Installing Myntra and retrying pairing succeeds without redeploying.
	installed = true
	resp := f.do("POST", "/api/pair-myntra", map[string]any{"clientName": "Myntra"})
	if resp.StatusCode != 200 {
		t.Fatalf("pair-myntra = %d", resp.StatusCode)
	}
	paired := decodeBody[myntraResultDTO](t, resp)
	if !paired.OK || paired.ServerID != "srv-ui" || paired.ImportedLinks != 1 || paired.Previous != nil || paired.VisitorSkipped {
		t.Fatalf("paired = %+v", paired)
	}
	st := decodeBody[stateDTO](t, f.do("GET", "/api/state", nil))
	if st.Deploy.Result.Myntra == nil || !st.Deploy.Result.Myntra.OK {
		t.Fatalf("state after retry = %+v", st.Deploy.Result.Myntra)
	}

	// Pairing once more takes back the token and key of the pairing it replaces.
	again := decodeBody[myntraResultDTO](t, f.do("POST", "/api/pair-myntra", map[string]any{"clientName": "Myntra"}))
	if p := again.Previous; !again.OK || p == nil || p.TokenName != "Myntra" || !p.TokenRevoked || !p.KeyRemoved {
		t.Fatalf("pairing again = %+v, previous %+v", again, again.Previous)
	}
	if names := v.APITokenNames(); len(names) != 1 {
		t.Fatalf("tokens after pairing again = %v, want only the latest", names)
	}
}

func TestConnectDetectsExistingPanel(t *testing.T) {
	for _, tc := range []struct {
		name, listen string
		deployed     bool
	}{
		{name: "default", listen: deploy.PanelAddr, deployed: true},
		{name: "custom", listen: "127.0.0.1:9090", deployed: true},
		{name: "absent"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			v := deploytest.New(t)
			if tc.deployed {
				newFixture(t).reconnectDeployed(v)
				v.SetPanelListenAddr(tc.listen)
			}

			f := newFixture(t)
			resp := f.do("POST", "/api/connect", connectBody(v))
			conn := decodeBody[connectionDTO](t, resp)
			t.Logf("listen=%q: POST /api/connect = HTTP %d, deployed=%t", tc.listen, resp.StatusCode, conn.Deployed)
			if resp.StatusCode != http.StatusOK || conn.Deployed != tc.deployed {
				t.Fatalf("want HTTP 200 and deployed=%t", tc.deployed)
			}
		})
	}
}

func TestRepairOnlyResetTargetsRunningPanel(t *testing.T) {
	for _, tc := range []struct {
		name, listen, data, openData, wantData string
		want                                   int
	}{
		{"default", deploy.PanelAddr, deploy.DataDir, deploy.DataDir, deploy.DataDir, http.StatusNoContent},
		{"custom", "127.0.0.1:9090", "/srv/./current", "/srv/current", "/srv/current", http.StatusNoContent},
		{"different store", "127.0.0.1:9090", deploy.DataDir, "/srv/current", deploy.DataDir, http.StatusBadGateway},
	} {
		t.Run(tc.name, func(t *testing.T) {
			v := deploytest.New(t)
			newFixture(t).reconnectDeployed(v)
			v.SetPanelListenAddr(tc.listen)
			unit, _ := v.File(deploy.UnitPath)
			v.WriteFile(deploy.UnitPath, bytes.Replace(unit, []byte("-data "+deploy.DataDir), []byte("-data "+tc.data), 1))
			f := newFixtureWith(t, func(cfg *Config) {
				cfg.Myntra = func() deploy.PairMyntraOptions { return fakeMyntraInbox(t, nil) }
			})
			if conn := decodeBody[connectionDTO](t, f.do("POST", "/api/connect", connectBody(v))); !conn.Deployed {
				t.Fatal("existing panel was not detected on first connect")
			}
			resp := f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "pairMyntra": true, "skipVisitor": true})
			if resp.StatusCode != http.StatusAccepted {
				t.Fatalf("re-pair = HTTP %d", resp.StatusCode)
			}
			expectMyntra(t, f.waitForDeploy(), true, 0)
			v.Set(func(v *deploytest.VPS) {
				v.OnResetPassword = func(data string, verify bool) bool { return !verify || data == tc.openData }
			})
			resp = f.do("POST", "/api/reset-password", nil)
			if tc.want == http.StatusBadGateway && resp.StatusCode == tc.want {
				expectError(t, resp, tc.want, "panel_store_unverified")
			}
			var data string
			var verified bool
			for _, cmd := range v.Ran() {
				if cmd.Name == "reset-password" {
					data, verified = cmd.Vars["DATA"], cmd.Vars["PROC"] != ""
				}
			}
			t.Logf("POST /api/reset-password = HTTP %d, requested store %q, verification required=%t", resp.StatusCode, data, verified)
			if resp.StatusCode != tc.want || data != tc.wantData || !verified {
				t.Fatalf("want HTTP %d and verification of %q", tc.want, tc.wantData)
			}
		})
	}
}

// reconnectDeployed deploys v with a visitor of its own and then connects to it afresh, as the
// page finds a server its owner deployed on another day.
func (f *fixture) reconnectDeployed(v *deploytest.VPS) connectionDTO {
	f.t.Helper()
	if conn := decodeBody[connectionDTO](f.t, f.do("POST", "/api/connect", connectBody(v))); conn.Deployed {
		f.t.Fatalf("connection to a bare server = %+v, want it not deployed", conn)
	}
	f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "clientName": "我的设备"})
	if job := f.waitForDeploy(); job.Error != nil {
		f.t.Fatalf("first deploy failed: %+v", job.Error)
	}
	f.do("POST", "/api/password-saved", nil)
	f.do("POST", "/api/disconnect", nil)
	return decodeBody[connectionDTO](f.t, f.do("POST", "/api/connect", connectBody(v)))
}

// expectMyntra checks a finished deploy that paired with Myntra on a server deployed before.
func expectMyntra(t *testing.T, job *jobState, skipped bool, links int) {
	t.Helper()
	if job.Error != nil || job.Result == nil || !job.Result.AlreadyDeployed || job.Result.Link != "" {
		t.Fatalf("job error %+v, result %+v; want the server left as it was", job.Error, job.Result)
	}
	m := job.Result.Myntra
	if m == nil || !m.OK || m.VisitorSkipped != skipped || m.ImportedLinks != links {
		t.Fatalf("myntra = %+v, want paired with visitorSkipped %v and %d link(s)", m, skipped, links)
	}
	if last := job.Steps[len(job.Steps)-1]; last.ID != deploy.StepMyntra || last.Status != deploy.StatusDone {
		t.Fatalf("last step = %+v, want myntra done", last)
	}
}

// "Re-pair only" pairs a server deployed before the page connected the way mintyx-deploy myntra
// -no-client does: no visitor is reused or created and Myntra gets no links. Unticked, the deploy
// pairs as it always has.
func TestRepairOnly(t *testing.T) {
	var bundles []deploy.PairingBundle
	f := newFixtureWith(t, func(cfg *Config) {
		cfg.Myntra = func() deploy.PairMyntraOptions {
			return fakeMyntraInbox(t, func(b deploy.PairingBundle) { bundles = append(bundles, b) })
		}
	})
	v := deploytest.New(t)
	if conn := f.reconnectDeployed(v); !conn.Deployed {
		t.Fatalf("connection to a deployed server = %+v, want it deployed", conn)
	}
	visitors := v.ClientNames()
	if !slices.Equal(visitors, []string{"我的设备"}) {
		t.Fatalf("visitors = %v", visitors)
	}

	t.Run("refused without Myntra", func(t *testing.T) {
		for _, body := range []map[string]any{
			{"region": "unsure", "skipVisitor": true},
			{"region": "unsure", "pairMyntra": true, "skipFirstLine": true, "skipVisitor": true},
		} {
			if e := expectError(t, f.do("POST", "/api/deploy", body), http.StatusBadRequest, "invalid"); e.Field != "skipVisitor" {
				t.Fatalf("%v: error field = %q, want skipVisitor", body, e.Field)
			}
		}
	})

	t.Run("ticked", func(t *testing.T) {
		unit, ok := v.File(deploy.UnitPath)
		if !ok {
			t.Fatal("deployed server has no service unit")
		}
		unit = bytes.Replace(unit, []byte(" -xray "), []byte(" -geo-dir /opt/custom-geo -xray "), 1)
		v.WriteFile(deploy.UnitPath, unit)
		ran := len(v.Ran())

		resp := f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "clientName": "Myntra", "pairMyntra": true, "skipVisitor": true})
		if resp.StatusCode != http.StatusAccepted {
			t.Fatalf("deploy = %d", resp.StatusCode)
		}
		expectMyntra(t, f.waitForDeploy(), true, 0)
		if got, _ := v.File(deploy.UnitPath); !bytes.Equal(got, unit) {
			t.Fatal("re-pair only overwrote the customized service unit")
		}
		for _, name := range v.RanNames()[ran:] {
			switch name {
			case "inspect", "xray-install", "caddy-install", "service":
				t.Errorf("re-pair only ran the deployment script %q", name)
			}
		}
		if b := bundles[len(bundles)-1]; b.Links == nil || len(b.Links) != 0 {
			t.Fatalf("bundle links = %#v, want an empty array", b.Links)
		}
		if after := v.ClientNames(); !slices.Equal(after, visitors) {
			t.Fatalf("visitors = %v, want %v as they were", after, visitors)
		}
	})

	t.Run("unticked", func(t *testing.T) {
		resp := f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "clientName": "Myntra", "pairMyntra": true})
		if resp.StatusCode != http.StatusAccepted {
			t.Fatalf("deploy = %d", resp.StatusCode)
		}
		expectMyntra(t, f.waitForDeploy(), false, 1)
		if b := bundles[len(bundles)-1]; len(b.Links) != 1 {
			t.Fatalf("bundle links = %q, want the Myntra visitor's link", b.Links)
		}
		if after := v.ClientNames(); !slices.Equal(after, append(visitors, deploy.DefaultMyntraClientName)) {
			t.Fatalf("visitors = %v, want the Myntra visitor added", after)
		}
	})

	t.Run("refused for a server not deployed when connected", func(t *testing.T) {
		f := newFixture(t)
		v := deploytest.New(t)
		f.do("POST", "/api/connect", connectBody(v))
		ran := len(v.Ran())
		expectError(t, f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "pairMyntra": true, "skipVisitor": true}), http.StatusConflict, "not_deployed")
		if st := decodeBody[stateDTO](t, f.do("GET", "/api/state", nil)); st.Deploy != nil || len(v.Ran()) != ran {
			t.Fatalf("deploy %+v, scripts run %v; want nothing started", st.Deploy, v.RanNames())
		}
	})

	// A deploy that set the password and then failed would be finished, line and visitor included,
	// by a run given that password, so re-pair only waits until the password is saved.
	t.Run("refused while a password from this session is unsaved", func(t *testing.T) {
		f := newFixtureWith(t, func(cfg *Config) {
			cfg.Myntra = func() deploy.PairMyntraOptions { return fakeMyntraInbox(t, nil) }
		})
		v := deploytest.New(t)
		v.CoverSite = ""
		f.do("POST", "/api/connect", connectBody(v))
		f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "pairMyntra": true})
		if first := f.waitForDeploy(); first.Error == nil || first.Result == nil || first.Result.AdminPassword == "" {
			t.Fatalf("first run = %+v / %+v, want an error with the password", first.Error, first.Result)
		}
		if conn := decodeBody[connectionDTO](t, f.do("POST", "/api/connect", connectBody(v))); !conn.Deployed {
			t.Fatalf("reconnection = %+v, want the panel's admin seen", conn)
		}
		body := map[string]any{"region": "unsure", "clientName": "Myntra", "pairMyntra": true, "skipVisitor": true}
		expectError(t, f.do("POST", "/api/deploy", body), http.StatusConflict, "password_unsaved")

		f.do("POST", "/api/password-saved", nil)
		if resp := f.do("POST", "/api/deploy", body); resp.StatusCode != http.StatusAccepted {
			t.Fatalf("deploy = %d", resp.StatusCode)
		}
		expectMyntra(t, f.waitForDeploy(), true, 0)
		if names := v.ClientNames(); len(names) != 0 {
			t.Fatalf("visitors = %v, want none created", names)
		}
	})
}

// Retrying a failed "Re-pair only" keeps the choice: the page sends it back with the retry.
func TestRepairOnlyRetry(t *testing.T) {
	installed := false
	f := newFixtureWith(t, func(cfg *Config) {
		cfg.Myntra = func() deploy.PairMyntraOptions {
			if !installed {
				return deploy.PairMyntraOptions{CheckAvailable: func() error { return deploy.ErrMyntraNotInstalled }}
			}
			return fakeMyntraInbox(t, nil)
		}
	})
	v := deploytest.New(t)
	f.reconnectDeployed(v)
	visitors := v.ClientNames()

	f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "clientName": "Myntra", "pairMyntra": true, "skipVisitor": true})
	job := f.waitForDeploy()
	if m := job.Result.Myntra; job.Error != nil || m == nil || m.OK || !m.VisitorSkipped || m.Error == nil || m.Error.Code != "myntra_not_installed" {
		t.Fatalf("job error %+v, myntra %+v; want a failed re-pair only", job.Error, job.Result.Myntra)
	}

	installed = true
	paired := decodeBody[myntraResultDTO](t, f.do("POST", "/api/pair-myntra", map[string]any{"clientName": "Myntra", "skipVisitor": true}))
	if !paired.OK || !paired.VisitorSkipped || paired.ImportedLinks != 0 {
		t.Fatalf("paired = %+v, want re-paired without links", paired)
	}
	st := decodeBody[stateDTO](t, f.do("GET", "/api/state", nil))
	if m := st.Deploy.Result.Myntra; m == nil || !m.OK || !m.VisitorSkipped {
		t.Fatalf("state after the retry = %+v", m)
	}
	if after := v.ClientNames(); !slices.Equal(after, visitors) {
		t.Fatalf("visitors = %v, want %v as they were", after, visitors)
	}
}

// A domain, given with Myntra on a fresh server, adds the Naive and Hysteria2 lines, and Myntra
// gets all three links; without it the page shows no domain step at all.
func TestDeployWithADomain(t *testing.T) {
	var bundles []deploy.PairingBundle
	f := newFixtureWith(t, func(cfg *Config) {
		cfg.Myntra = func() deploy.PairMyntraOptions {
			return fakeMyntraInbox(t, func(b deploy.PairingBundle) { bundles = append(bundles, b) })
		}
	})
	v := deploytest.New(t)
	f.do("POST", "/api/connect", connectBody(v))
	ran := len(v.Ran())

	for name, body := range map[string]map[string]any{
		"without Myntra":  {"region": "unsure", "domain": "naive.example.com"},
		"from 3x-ui":      {"region": "unsure", "pairMyntra": true, "skipFirstLine": true, "domain": "naive.example.com"},
		"not a domain":    {"region": "unsure", "pairMyntra": true, "domain": "https://naive.example.com"},
		"an IP address":   {"region": "unsure", "pairMyntra": true, "domain": "203.0.113.7"},
		"with a port too": {"region": "unsure", "pairMyntra": true, "domain": "naive.example.com:443"},
	} {
		if e := expectError(t, f.do("POST", "/api/deploy", body), http.StatusBadRequest, "invalid"); e.Field != "domain" {
			t.Fatalf("%s: error field = %q, want domain", name, e.Field)
		}
	}
	if len(v.Ran()) != ran {
		t.Fatalf("scripts ran for refused deploys: %v", v.RanNames())
	}

	resp := f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "clientName": "Myntra", "pairMyntra": true, "domain": "Naive.Example.com"})
	if resp.StatusCode != http.StatusAccepted {
		t.Fatalf("deploy = %d", resp.StatusCode)
	}
	job := f.waitForDeploy()
	res := job.Result
	if job.Error != nil || res == nil || res.Domain != "naive.example.com" || res.DomainError != nil || res.NaivePort == 0 || res.Hysteria2Port == 0 {
		t.Fatalf("job error %+v, result %+v; want both lines for naive.example.com", job.Error, res)
	}
	var ids []deploy.StepID
	for _, s := range job.Steps {
		ids = append(ids, s.ID)
		if s.ID == deploy.StepDomain && (s.Status != deploy.StatusDone || s.Detail != "naive.example.com") {
			t.Fatalf("domain step = %+v, want done for the domain", s)
		}
	}
	if want := append(slices.Clone(deploy.Steps), deploy.StepMyntra); !slices.Equal(ids, want) {
		t.Fatalf("steps = %v, want %v", ids, want)
	}
	if res.Myntra == nil || !res.Myntra.OK || res.Myntra.ImportedLinks != 3 {
		t.Fatalf("myntra = %+v, want three links imported", res.Myntra)
	}
	var schemes []string
	for _, l := range bundles[len(bundles)-1].Links {
		schemes = append(schemes, strings.SplitN(l, "://", 2)[0])
	}
	slices.Sort(schemes)
	if !slices.Equal(schemes, []string{"hysteria2", "naive+https", "vless"}) {
		t.Fatalf("Myntra got links %q, want REALITY, Naive and Hysteria2", bundles[len(bundles)-1].Links)
	}

	t.Run("refused for a server deployed when connected", func(t *testing.T) {
		f.do("POST", "/api/password-saved", nil)
		f.do("POST", "/api/disconnect", nil)
		if conn := decodeBody[connectionDTO](t, f.do("POST", "/api/connect", connectBody(v))); !conn.Deployed {
			t.Fatalf("connection = %+v, want deployed", conn)
		}
		body := map[string]any{"region": "unsure", "pairMyntra": true, "domain": "other.example.com"}
		if e := expectError(t, f.do("POST", "/api/deploy", body), http.StatusConflict, "invalid"); e.Field != "domain" {
			t.Fatalf("error field = %q, want domain", e.Field)
		}
	})
}

// The panel's reason for not getting the certificate reaches the page, and the deploy, the
// REALITY line and the pairing stand.
func TestDeployDomainFailureIsNotADeployFailure(t *testing.T) {
	f := newFixtureWith(t, func(cfg *Config) {
		cfg.Myntra = func() deploy.PairMyntraOptions { return fakeMyntraInbox(t, func(deploy.PairingBundle) {}) }
	})
	v := deploytest.New(t)
	v.Set(func(v *deploytest.VPS) { v.CertProblem = certauto.Port80Busy })
	f.do("POST", "/api/connect", connectBody(v))
	f.do("POST", "/api/deploy", map[string]any{"region": "unsure", "clientName": "Myntra", "pairMyntra": true, "domain": "naive.example.com"})
	job := f.waitForDeploy()
	res := job.Result
	if job.Error != nil || res == nil || res.Link == "" {
		t.Fatalf("job error %+v, result %+v; want the deploy done with its REALITY link", job.Error, res)
	}
	if e := res.DomainError; e == nil || e.Code != "certificate" || e.Field != string(certauto.Port80Busy) || res.Domain != "naive.example.com" {
		t.Fatalf("domain %q, error %+v; want the certificate error naming port80_busy", res.Domain, e)
	}
	if res.Myntra == nil || !res.Myntra.OK || res.Myntra.ImportedLinks != 1 {
		t.Fatalf("myntra = %+v, want paired with the REALITY link", res.Myntra)
	}
}
