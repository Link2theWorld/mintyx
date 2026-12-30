package deploy

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/certauto"
	"github.com/Link2theWorld/mintyx/internal/deploy/deploytest"
)

var fakePanelBinary = []byte("\x7fELF pretend panel build")

func fakePayload(arch string) ([]byte, error) { return fakePanelBinary, nil }

type stepLog struct{ events []string }

func (l *stepLog) report(step StepID, status StepStatus, _ string) {
	l.events = append(l.events, string(step)+":"+string(status))
}

// The whole story against a real panel: fresh server in, working share link out, and a second
// run that recognises the server instead of touching its account.
func TestDeployEndToEnd(t *testing.T) {
	v := deploytest.New(t)
	v.Firewall = "ufw"
	kh := testKnownHosts(t)
	target := vpsTarget(v)
	target.Host = "localhost"
	c, err := Dial(testContext(t), target, Options{KnownHosts: kh})
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()

	var log stepLog
	res, err := c.Deploy(testContext(t), Request{Region: "jp", PanelBinary: fakePayload, Report: log.report})
	if err != nil {
		t.Fatalf("Deploy: %v", err)
	}

	wantEvents := []string{
		"inspect:running", "inspect:done", "panel:running", "panel:done", "xray:running", "xray:done",
		"service:running", "service:done", "setup:running", "setup:done", "line:running", "line:done",
		"firewall:running", "firewall:done",
	}
	if !slices.Equal(log.events, wantEvents) {
		t.Fatalf("progress = %v\nwant %v", log.events, wantEvents)
	}

	u, err := url.Parse(res.Link)
	if err != nil {
		t.Fatalf("link %q: %v", res.Link, err)
	}
	if u.Scheme != "vless" || u.Hostname() != "localhost" || u.Port() != fmt.Sprint(res.Port) || u.Query().Get("security") != "reality" {
		t.Fatalf("link = %q, want vless://…@localhost:%d with security=reality", res.Link, res.Port)
	}
	if u.Query().Get("sni") != "www.campus.example" || u.Query().Get("pbk") == "" {
		t.Fatalf("link = %q, want the draft's cover site as sni and a public key", res.Link)
	}
	if res.Port != 443 || res.Arch != "amd64" || res.AlreadyDeployed {
		t.Fatalf("result = %+v, want port 443 on amd64, not already deployed", res)
	}
	if res.AdminUser != AdminUser || len(res.AdminPassword) != 24 {
		t.Fatalf("admin = %q with a %d-character password, want %q and 24", res.AdminUser, len(res.AdminPassword), AdminUser)
	}

	if got, _ := v.File(PanelBinaryPath); !bytes.Equal(got, fakePanelBinary) {
		t.Fatalf("installed panel binary = %q, want the payload", got)
	}
	unit, _ := v.File(UnitPath)
	if !strings.Contains(string(unit), "ExecStart=/usr/local/bin/mintyx -data /var/lib/mintyx -listen 127.0.0.1:8088 -xray /usr/local/lib/mintyx/xray\n") {
		t.Fatalf("unit file does not start the panel on loopback:\n%s", unit)
	}
	if got := unitValues(string(unit), "Service", "KillMode"); !slices.Equal(got, []string{"mixed"}) {
		t.Fatalf("unit file has KillMode %q, want mixed so a stop reaches the panel before Xray:\n%s", got, unit)
	}
	if want := xrayAssets["amd64"].sha256; v.Xray() != want {
		t.Fatalf("installed Xray %q, want the pinned amd64 build %q", v.Xray(), want)
	}
	readKey := false
	for _, r := range v.Ran() {
		readKey = readKey || r.Name == "setup-key" && r.AsRoot && r.Vars["DATA"] == DataDir
	}
	if !readKey {
		t.Fatalf("scripts run = %v, want the setup key read as root from %s", v.RanNames(), DataDir)
	}
	if key := v.SetupKey(); key != "" {
		t.Fatalf("the panel still keeps setup key %q once set up", key)
	}
	if got := v.OpenedPorts(); !slices.Equal(got, []string{"443/tcp"}) {
		t.Fatalf("firewall opened %v, want only the line's port 443/tcp", got)
	}

	// The password in the result must be the one the panel really has.
	p := c.panel()
	defer p.close()
	if err := p.do(testContext(t), http.MethodPost, "/api/login", map[string]string{"username": res.AdminUser, "password": res.AdminPassword}, nil); err != nil {
		t.Fatalf("login with the returned password: %v", err)
	}
	var settings struct{ PublicHost string }
	if err := p.do(testContext(t), http.MethodGet, "/api/settings", nil, &settings); err != nil || settings.PublicHost != "localhost" {
		t.Fatalf("publicHost = %q (err %v), want the address the user typed", settings.PublicHost, err)
	}

	t.Run("second run reports already deployed and changes nothing", func(t *testing.T) {
		var log stepLog
		again, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, Report: log.report})
		if err != nil {
			t.Fatalf("Deploy: %v", err)
		}
		if !again.AlreadyDeployed || again.AdminPassword != "" || again.Link != "" {
			t.Fatalf("result = %+v, want only AlreadyDeployed", again)
		}
		wantTail := []string{"service:done", "setup:skipped", "line:skipped", "firewall:skipped"}
		if n := len(log.events); n < 4 || !slices.Equal(log.events[n-4:], wantTail) {
			t.Fatalf("progress = %v, want it to end with %v", log.events, wantTail)
		}
		if v.Uploads() != 1 {
			t.Fatalf("the panel binary was uploaded %d times, want once", v.Uploads())
		}
		if got := v.OpenedPorts(); len(got) != 1 {
			t.Fatalf("firewall rules after the second run: %v, want still one", got)
		}
	})
}

// postSetup sets the panel at panelURL up the way anyone who reaches it could, and reports
// whether the panel took it.
func postSetup(t *testing.T, panelURL string, body map[string]string) bool {
	t.Helper()
	raw, _ := json.Marshal(body)
	req, err := http.NewRequestWithContext(t.Context(), http.MethodPost, panelURL+"/api/setup", bytes.NewReader(raw))
	if err != nil {
		t.Error(err)
		return false
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-Mintyx", "1")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Error(err)
		return false
	}
	resp.Body.Close()
	return resp.StatusCode == http.StatusNoContent
}

// A panel the deployer has just installed has no admin until the deployer makes one. If one
// is there anyway, someone else on the server got to the panel first; the deployer must say
// so instead of reporting a server that was deployed earlier.
func TestDeployDoesNotHandOverAPanelSomeoneElseSetUp(t *testing.T) {
	v := deploytest.New(t)
	tookIt := false
	v.OnFirstStart = func(panelURL string) {
		// Someone who can read what root can: the setup key does not stop them.
		tookIt = postSetup(t, panelURL, map[string]string{"username": "first", "password": "set before the deployer", "setupKey": v.SetupKey()})
	}
	c := dialVPS(t, v, testKnownHosts(t))
	var log stepLog
	res, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, Report: log.report})
	if !tookIt {
		t.Fatal("the test's setup did not reach the panel")
	}
	if !errors.Is(err, ErrPanelTaken) || res.AlreadyDeployed || res.AdminPassword != "" {
		t.Fatalf("Deploy = %+v, %v; want ErrPanelTaken, not a server deployed earlier (progress %v)", res, err, log.events)
	}
	if n := len(log.events); n < 2 || !slices.Equal(log.events[n-2:], []string{"setup:running", "setup:failed"}) {
		t.Fatalf("progress = %v, want it to end with the setup failing", log.events)
	}

	// A later run does not take the panel for its own either: its database is no longer new,
	// and with no password to sign in with, the panel stays someone else's.
	again, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload})
	if err != nil || !again.AlreadyDeployed {
		t.Fatalf("second Deploy = %+v, %v; want only AlreadyDeployed", again, err)
	}
}

// Whoever reaches a new panel without its setup key, such as another user of the server, gets
// nowhere, and the deployer sets it up as usual.
func TestDeployOutrunsWhoeverLacksTheSetupKey(t *testing.T) {
	v := deploytest.New(t)
	refused := false
	v.OnFirstStart = func(panelURL string) {
		refused = !postSetup(t, panelURL, map[string]string{"username": "first", "password": "set before the deployer"})
	}
	c := dialVPS(t, v, testKnownHosts(t))
	res, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload})
	if !refused {
		t.Fatal("the panel was set up without its setup key")
	}
	if err != nil || res.AlreadyDeployed || res.AdminUser != AdminUser || res.AdminPassword == "" {
		t.Fatalf("Deploy = %+v, %v; want the deployer's own admin", res, err)
	}
	p := c.panel()
	defer p.close()
	if err := p.do(testContext(t), http.MethodPost, "/api/login", map[string]string{"username": res.AdminUser, "password": res.AdminPassword}, nil); err != nil {
		t.Fatalf("login with the returned password: %v", err)
	}
}

func TestDeployStopsEarlyOnAnUnsuitableServer(t *testing.T) {
	tests := []struct {
		name   string
		setup  func(*deploytest.VPS)
		reason string
	}{
		{"not Linux", func(v *deploytest.VPS) { v.OS = "FreeBSD" }, "it runs FreeBSD, not Linux"},
		{"32-bit ARM", func(v *deploytest.VPS) { v.Machine = "armv7l" }, "its CPU is armv7l; only x86_64 and arm64 are supported"},
		{"no systemd", func(v *deploytest.VPS) { v.Systemd = false }, "it does not use systemd"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			v := deploytest.New(t)
			tt.setup(v)
			c := dialVPS(t, v, testKnownHosts(t))
			_, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload})
			var unsupported *UnsupportedError
			if !errors.As(err, &unsupported) || unsupported.Reason != tt.reason {
				t.Fatalf("err = %v, want UnsupportedError %q", err, tt.reason)
			}
			if names := v.RanNames(); !slices.Equal(names, []string{"inspect"}) {
				t.Fatalf("scripts run = %v, want only inspect", names)
			}
		})
	}
}

func TestDeployPicksThePayloadForTheServerCPU(t *testing.T) {
	v := deploytest.New(t)
	v.Machine = "aarch64"
	c := dialVPS(t, v, testKnownHosts(t))
	var asked []string
	res, err := c.Deploy(testContext(t), Request{PanelBinary: func(arch string) ([]byte, error) {
		asked = append(asked, arch)
		return fakePanelBinary, nil
	}})
	if err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(asked, []string{"arm64"}) || res.Arch != "arm64" {
		t.Fatalf("payload asked for %v, result arch %q; want arm64", asked, res.Arch)
	}
	for _, r := range v.Ran() {
		if r.Name == "xray-install" && (r.Vars["ASSET"] != "xray-linux-arm64" || r.Vars["PINNED"] != xrayAssets["arm64"].sha256) {
			t.Fatalf("Xray asset = %q with digest %q, want the arm64 one", r.Vars["ASSET"], r.Vars["PINNED"])
		}
	}
}

// A build without the payload must say so before it has changed anything on the server.
func TestDeployWithoutPayloadChangesNothing(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	var log stepLog
	_, err := c.Deploy(testContext(t), Request{Report: log.report, PanelBinary: func(string) ([]byte, error) { return nil, ErrNoPayload }})
	if !errors.Is(err, ErrNoPayload) {
		t.Fatalf("err = %v, want ErrNoPayload", err)
	}
	if names := v.RanNames(); !slices.Equal(names, []string{"inspect"}) {
		t.Fatalf("scripts run = %v, want only inspect", names)
	}
	if want := []string{"inspect:running", "inspect:failed"}; !slices.Equal(log.events, want) {
		t.Fatalf("progress = %v, want %v", log.events, want)
	}
}

// Once setup has run the password exists only in the result; an error in a later step must not lose it.
func TestDeployKeepsThePasswordWhenALaterStepFails(t *testing.T) {
	v := deploytest.New(t)
	v.CoverSite = ""
	c := dialVPS(t, v, testKnownHosts(t))
	res, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload})
	if !errors.Is(err, ErrNoCoverSite) {
		t.Fatalf("err = %v, want ErrNoCoverSite", err)
	}
	if res == nil || len(res.AdminPassword) != 24 {
		t.Fatalf("result = %+v, want the admin password that was already set", res)
	}
}

// A retry after a failure past the setup step must finish the job with the password it set,
// not mistake its own panel for someone else's and skip the line and firewall.
func TestDeployRetryFinishesWithTheEarlierPassword(t *testing.T) {
	v := deploytest.New(t)
	v.Firewall = "ufw"
	v.CoverSite = ""
	c := dialVPS(t, v, testKnownHosts(t))
	first, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload})
	if !errors.Is(err, ErrNoCoverSite) || first == nil || first.AdminPassword == "" {
		t.Fatalf("first run: %+v, %v; want ErrNoCoverSite with a password", first, err)
	}

	v.Set(func(v *deploytest.VPS) { v.CoverSite = "www.campus.example" })
	var log stepLog
	res, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, AdminPassword: first.AdminPassword, Report: log.report})
	if err != nil {
		t.Fatalf("retry: %v", err)
	}
	if res.AlreadyDeployed || res.AdminPassword != first.AdminPassword || !strings.HasPrefix(res.Link, "vless://") {
		t.Fatalf("retry result = %+v, want the same password and a link", res)
	}
	if !slices.Contains(log.events, "firewall:done") || len(v.OpenedPorts()) != 1 {
		t.Fatalf("retry progress %v, opened ports %v; want the firewall step done once", log.events, v.OpenedPorts())
	}

	// Running it once more reuses the line and client instead of adding new ones.
	again, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, AdminPassword: first.AdminPassword})
	if err != nil || again.Link != res.Link {
		t.Fatalf("third run = %+v, %v; want the same link %q", again, err, res.Link)
	}
}

// Asking a finished panel for its link again must not undo what its owner set since, nor add
// a visitor when no name is given.
func TestResumeKeepsWhatThePanelOwnerSet(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	ctx := testContext(t)
	first, err := c.Deploy(ctx, Request{PanelBinary: fakePayload, ClientName: "phone"})
	if err != nil {
		t.Fatal(err)
	}
	p := c.panel()
	defer p.close()
	if err := p.do(ctx, http.MethodPost, "/api/login", map[string]string{"username": first.AdminUser, "password": first.AdminPassword}, nil); err != nil {
		t.Fatal(err)
	}
	custom := map[string]string{"publicHost": "vpn.example.com", "subscriptionBaseUrl": "https://sub.example.com"}
	if err := p.do(ctx, http.MethodPut, "/api/settings", custom, nil); err != nil {
		t.Fatal(err)
	}

	res, err := c.Deploy(ctx, Request{PanelBinary: fakePayload, AdminPassword: first.AdminPassword})
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(res.Link, "@vpn.example.com:") {
		t.Fatalf("link = %q, want it on the public host the owner set", res.Link)
	}
	var now map[string]any
	if err := p.do(ctx, http.MethodGet, "/api/settings", nil, &now); err != nil {
		t.Fatal(err)
	}
	if now["publicHost"] != custom["publicHost"] || now["subscriptionBaseUrl"] != custom["subscriptionBaseUrl"] {
		t.Fatalf("settings after the rerun = %v, want %v kept", now, custom)
	}
	var clients struct {
		Clients []struct{ Name string } `json:"clients"`
	}
	if err := p.do(ctx, http.MethodGet, "/api/clients", nil, &clients); err != nil {
		t.Fatal(err)
	}
	if len(clients.Clients) != 1 || clients.Clients[0].Name != "phone" {
		t.Fatalf("clients = %+v, want only phone", clients.Clients)
	}
}

func TestDeployRetryUsesAnEnabledRealityLine(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	ctx := testContext(t)
	res, err := c.Deploy(ctx, Request{PanelBinary: fakePayload})
	if err != nil {
		t.Fatal(err)
	}
	p := c.panel()
	defer p.close()
	if err := p.do(ctx, http.MethodPost, "/api/login", map[string]string{"username": res.AdminUser, "password": res.AdminPassword}, nil); err != nil {
		t.Fatal(err)
	}
	var list struct{ Lines []map[string]any }
	if err := p.do(ctx, http.MethodGet, "/api/lines", nil, &list); err != nil {
		t.Fatal(err)
	}
	first := list.Lines[0]
	disable := func(id any, line map[string]any) {
		t.Helper()
		line["enabled"] = false
		if err := p.do(ctx, http.MethodPut, fmt.Sprintf("/api/lines/%v", id), line, nil); err != nil {
			t.Fatal(err)
		}
	}
	disable(first["id"], first)
	var draft map[string]any
	if err := p.do(ctx, http.MethodPost, "/api/lines/draft", map[string]string{"protocol": "vless-reality"}, &draft); err != nil {
		t.Fatal(err)
	}
	draft["port"], draft["name"] = 8443, "second"
	var second map[string]any
	if err := p.do(ctx, http.MethodPost, "/api/lines", draft, &second); err != nil {
		t.Fatal(err)
	}
	retry := Request{PanelBinary: fakePayload, AdminPassword: res.AdminPassword}
	got, err := c.Deploy(ctx, retry)
	if err != nil {
		t.Fatal(err)
	}
	link, err := url.Parse(got.Link)
	if err != nil || link.Scheme != "vless" || link.Port() != "8443" || got.Port != 8443 || got.LineName != "second" {
		t.Fatalf("rerun did not return the enabled REALITY line: port=%d name=%q", got.Port, got.LineName)
	}
	disable(second["id"], second)
	got, err = c.Deploy(ctx, retry)
	if err == nil || !strings.Contains(err.Error(), "all existing REALITY lines are disabled") || got.Port != 0 || got.Link != "" {
		t.Fatalf("rerun with only disabled lines: port=%d, err=%v", got.Port, err)
	}
	if lines, clients := panelCounts(t, c, res.AdminUser, res.AdminPassword); lines != 2 || clients != 1 {
		t.Fatalf("reruns left %d lines and %d visitors, want 2 lines and 1 visitor", lines, clients)
	}
}

func TestDeployRetryUsesRealityLineAllowedByVisitorScope(t *testing.T) {
	v := deploytest.New(t)
	v.Firewall = "ufw"
	c := dialVPS(t, v, testKnownHosts(t))
	ctx := testContext(t)
	first, err := c.Deploy(ctx, Request{PanelBinary: fakePayload, ClientName: "phone"})
	if err != nil {
		t.Fatal(err)
	}
	p := c.panel()
	defer p.close()
	if err := p.do(ctx, http.MethodPost, "/api/login", map[string]string{"username": first.AdminUser, "password": first.AdminPassword}, nil); err != nil {
		t.Fatal(err)
	}
	var clients struct{ Clients []struct{ ID int64 } }
	if err := p.do(ctx, http.MethodGet, "/api/clients", nil, &clients); err != nil {
		t.Fatal(err)
	}
	if len(clients.Clients) != 1 {
		t.Fatalf("visitors = %d, want 1", len(clients.Clients))
	}
	var draft map[string]any
	if err := p.do(ctx, http.MethodPost, "/api/lines/draft", map[string]string{"protocol": "vless-reality"}, &draft); err != nil {
		t.Fatal(err)
	}
	draft["port"], draft["name"] = 8443, "second"
	var second panelLine
	if err := p.do(ctx, http.MethodPost, "/api/lines", draft, &second); err != nil {
		t.Fatal(err)
	}
	retry := Request{PanelBinary: fakePayload, AdminPassword: first.AdminPassword}
	control, err := c.Deploy(ctx, retry)
	if err != nil || control.Port != first.Port {
		t.Fatalf("unscoped retry did not reuse the first line: result=%t, err=%v", control != nil && control.Port == first.Port, err)
	}

	path := fmt.Sprintf("/api/clients/%d", clients.Clients[0].ID)
	if err := p.do(ctx, http.MethodPut, path, map[string]any{"name": "phone", "lineIds": []int64{second.ID}}, nil); err != nil {
		t.Fatal(err)
	}
	got, err := c.Deploy(ctx, retry)
	if err != nil {
		t.Fatal(err)
	}
	link, err := url.Parse(got.Link)
	if err != nil || link.Scheme != "vless" || link.Port() != "8443" || got.LineName != "second" || got.Port != 8443 {
		t.Fatalf("scoped retry did not return the second REALITY line: port=%d name=%q", got.Port, got.LineName)
	}
	if ports := v.OpenedPorts(); !slices.Contains(ports, "8443/tcp") {
		t.Errorf("opened ports = %v, want selected line's port", ports)
	}

	if err := p.do(ctx, http.MethodPost, fmt.Sprintf("/api/lines/%d/disable", second.ID), nil, nil); err != nil {
		t.Fatal(err)
	}
	got, err = c.Deploy(ctx, retry)
	if err == nil || !strings.Contains(err.Error(), "visitor has no share link for an enabled REALITY line") || got.Port != 0 || got.Link != "" {
		t.Fatalf("retry without an accessible enabled REALITY line: port=%d, err=%v", got.Port, err)
	}
	if lines, visitors := panelCounts(t, c, first.AdminUser, first.AdminPassword); lines != 2 || visitors != 1 {
		t.Fatalf("retries left %d lines and %d visitors, want 2 lines and 1 visitor", lines, visitors)
	}
}

// panelCounts signs in to the panel and counts its lines and visitors.
func panelCounts(t *testing.T, c *Client, user, password string) (lines, clients int) {
	t.Helper()
	ctx := testContext(t)
	p := c.panel()
	defer p.close()
	if err := p.do(ctx, http.MethodPost, "/api/login", map[string]string{"username": user, "password": password}, nil); err != nil {
		t.Fatalf("login with the returned password: %v", err)
	}
	var l struct {
		Lines []panelLine `json:"lines"`
	}
	if err := p.do(ctx, http.MethodGet, "/api/lines", nil, &l); err != nil {
		t.Fatal(err)
	}
	var cl struct {
		Clients []struct{ ID int64 } `json:"clients"`
	}
	if err := p.do(ctx, http.MethodGet, "/api/clients", nil, &cl); err != nil {
		t.Fatal(err)
	}
	return len(l.Lines), len(cl.Clients)
}

// Moving from 3x-ui: mintyx import-3xui only fills an empty panel, and 3x-ui still holds its
// ports, so the deploy stops at the admin and leaves lines, visitors and the firewall alone.
func TestDeployWithoutALine(t *testing.T) {
	v := deploytest.New(t)
	v.Firewall = "ufw"
	c := dialVPS(t, v, testKnownHosts(t))
	var log stepLog
	res, err := c.Deploy(testContext(t), Request{Region: "jp", ClientName: "phone", PanelBinary: fakePayload, Report: log.report, SkipFirstLine: true})
	if err != nil {
		t.Fatalf("Deploy: %v", err)
	}
	wantEvents := []string{
		"inspect:running", "inspect:done", "panel:running", "panel:done", "xray:running", "xray:done",
		"service:running", "service:done", "setup:running", "setup:done", "line:skipped", "firewall:skipped",
	}
	if !slices.Equal(log.events, wantEvents) {
		t.Fatalf("progress = %v\nwant %v", log.events, wantEvents)
	}
	if !res.LineSkipped || res.AlreadyDeployed || res.Link != "" || res.LineName != "" || res.Port != 0 || res.Firewall != "" {
		t.Fatalf("result = %+v, want the line skipped and no line or firewall in it", res)
	}
	if res.AdminUser != AdminUser || len(res.AdminPassword) != 24 {
		t.Fatalf("admin = %q with a %d-character password, want %q and 24", res.AdminUser, len(res.AdminPassword), AdminUser)
	}
	if slices.Contains(v.RanNames(), "firewall") || len(v.OpenedPorts()) != 0 {
		t.Fatalf("scripts run = %v, opened ports %v; want the firewall left alone", v.RanNames(), v.OpenedPorts())
	}
	if lines, clients := panelCounts(t, c, res.AdminUser, res.AdminPassword); lines != 0 || clients != 0 {
		t.Fatalf("the panel has %d lines and %d visitors, want none", lines, clients)
	}

	t.Run("a resumed run skips the line too", func(t *testing.T) {
		var log stepLog
		again, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, Report: log.report, AdminPassword: res.AdminPassword, SkipFirstLine: true})
		if err != nil {
			t.Fatalf("Deploy: %v", err)
		}
		wantTail := []string{"setup:running", "setup:done", "line:skipped", "firewall:skipped"}
		if n := len(log.events); n < 4 || !slices.Equal(log.events[n-4:], wantTail) {
			t.Fatalf("progress = %v, want it to end with %v", log.events, wantTail)
		}
		if !again.LineSkipped || again.AlreadyDeployed || again.AdminPassword != res.AdminPassword || again.Link != "" {
			t.Fatalf("result = %+v, want the line skipped and the same password", again)
		}
		if slices.Contains(v.RanNames(), "firewall") {
			t.Fatalf("scripts run = %v, want no firewall", v.RanNames())
		}
		if lines, clients := panelCounts(t, c, res.AdminUser, res.AdminPassword); lines != 0 || clients != 0 {
			t.Fatalf("the panel has %d lines and %d visitors, want none", lines, clients)
		}
	})

	t.Run("without the password it is someone else's panel, as before", func(t *testing.T) {
		again, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, SkipFirstLine: true})
		if err != nil || !again.AlreadyDeployed || again.LineSkipped || again.AdminPassword != "" {
			t.Fatalf("result = %+v, %v; want only AlreadyDeployed", again, err)
		}
	})
}

func TestDeployOnlyValidatesRegionWhenCreatingLine(t *testing.T) {
	c := dialVPS(t, deploytest.New(t), testKnownHosts(t))
	req := Request{Region: "not-a-region", PanelBinary: fakePayload}
	if _, err := c.Deploy(testContext(t), req); err == nil || !strings.Contains(err.Error(), "unknown region") {
		t.Fatalf("deploy with an invalid region = %v, want unknown region", err)
	}
	req.SkipFirstLine = true
	res, err := c.Deploy(testContext(t), req)
	if err != nil || !res.LineSkipped {
		t.Fatalf("deploy skipping first line = %v, want success", err)
	}
}

// A deploy that stopped at the line (no cover site) leaves the panel empty, so its retry may
// still choose to move 3x-ui in instead.
func TestRetryWithoutALineAfterTheLineFailed(t *testing.T) {
	v := deploytest.New(t)
	v.CoverSite = ""
	c := dialVPS(t, v, testKnownHosts(t))
	first, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload})
	if !errors.Is(err, ErrNoCoverSite) || first == nil || first.AdminPassword == "" {
		t.Fatalf("first run: %+v, %v; want ErrNoCoverSite with a password", first, err)
	}
	var log stepLog
	res, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, AdminPassword: first.AdminPassword, SkipFirstLine: true, Report: log.report})
	if err != nil || !res.LineSkipped || res.AdminPassword != first.AdminPassword {
		t.Fatalf("retry = %+v, %v; want the line skipped with the first password", res, err)
	}
	if !slices.Contains(log.events, "line:skipped") || slices.Contains(v.RanNames(), "firewall") {
		t.Fatalf("progress %v, scripts run %v; want the line skipped and no firewall", log.events, v.RanNames())
	}
	if lines, clients := panelCounts(t, c, res.AdminUser, res.AdminPassword); lines != 0 || clients != 0 {
		t.Fatalf("the panel has %d lines and %d visitors, want none", lines, clients)
	}
}

func TestDeployGivesUpWhenThePanelNeverAnswers(t *testing.T) {
	v := deploytest.New(t)
	// Nothing answers on any forwarded address, as if the service crashed on start.
	v.SSH.Forward(nil)
	c := dialVPS(t, v, testKnownHosts(t))
	_, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, PanelWait: 300 * time.Millisecond})
	if !errors.Is(err, ErrPanelNotAnswering) {
		t.Fatalf("err = %v, want ErrPanelNotAnswering", err)
	}
	if !strings.Contains(err.Error(), "(fake journal)") {
		t.Fatalf("err = %v, want the service log in it", err)
	}
}

func TestDeployRejectsUnknownRegion(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	if _, err := c.Deploy(testContext(t), Request{Region: "mars", PanelBinary: fakePayload}); err == nil || err.Error() != `unknown region "mars"` {
		t.Fatalf("err = %v, want unknown region", err)
	}
	if len(v.Ran()) != 0 {
		t.Fatalf("scripts ran for an invalid request: %v", v.RanNames())
	}
}

func TestResetAdminPasswordNeedsADeployedPanel(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	if _, _, err := c.ResetAdminPassword(testContext(t)); !errors.Is(err, ErrNotDeployed) {
		t.Fatalf("reset on a bare server = %v, want ErrNotDeployed", err)
	}
	for _, r := range v.Ran() {
		if r.Name == "reset-password" && !r.AsRoot {
			t.Fatal("reset-password ran without root")
		}
	}
}

// Deployed answers as Deploy would decide: a panel counts once it has its admin, not when it is
// merely installed and running.
func TestDeployedNeedsAPanelWithItsAdmin(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	if c.Deployed(testContext(t)) {
		t.Fatal("a bare server counts as deployed")
	}

	ctx, cancel := context.WithCancel(testContext(t))
	defer cancel()
	_, _ = c.Deploy(ctx, Request{PanelBinary: fakePayload, Report: func(id StepID, status StepStatus, _ string) {
		if id == StepService && status == StatusDone {
			cancel()
		}
	}})
	if c.Deployed(testContext(t)) {
		t.Fatal("a running panel without its admin counts as deployed")
	}

	res, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload})
	if err != nil || res.AlreadyDeployed {
		t.Fatalf("Deploy = %+v, %v; want a fresh setup", res, err)
	}
	if !c.Deployed(testContext(t)) {
		t.Fatal("a set-up panel does not count as deployed")
	}
}

// An upgrade that uploads the new build and then stops (here: cancelled before the Xray step)
// leaves the old process running. The retry finds the file already in place and must still
// restart the service, or it reports success while the old version keeps serving.
func TestDeployRetryRestartsAPanelStillRunningTheOldBuild(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	if _, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload}); err != nil {
		t.Fatalf("first install: %v", err)
	}

	newBuild := []byte("\x7fELF pretend panel build, next version")
	upgrade := func(string) ([]byte, error) { return newBuild, nil }
	ctx, cancel := context.WithCancel(testContext(t))
	defer cancel()
	_, err := c.Deploy(ctx, Request{PanelBinary: upgrade, Report: func(id StepID, status StepStatus, _ string) {
		if id == StepPanel && status == StatusDone {
			cancel()
		}
	}})
	if err == nil {
		t.Fatal("interrupted upgrade reported success")
	}
	if got, _ := v.File(PanelBinaryPath); !bytes.Equal(got, newBuild) {
		t.Fatalf("installed binary = %q, want the new build uploaded before the interruption", got)
	}

	if _, err := c.Deploy(testContext(t), Request{PanelBinary: upgrade}); err != nil {
		t.Fatalf("retry: %v", err)
	}
	if got := v.RunningPanel(); !bytes.Equal(got, newBuild) {
		t.Fatalf("after the retry the panel still runs %q, want the new build", got)
	}
}

func TestDeployRestartsServiceAfterUpdatingGeo(t *testing.T) {
	for _, tc := range []struct {
		name, geoDir string
		update       bool
		want         string
	}{
		{"refresh active files", "", true, "restarted"},
		{"refresh explicit default directory", XrayDir + "/.", true, "restarted"},
		{"keep active files", "", false, "started"},
		{"refresh unused files", "/opt/custom-geo", true, "started"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			v := deploytest.New(t)
			c := dialVPS(t, v, testKnownHosts(t))
			req := Request{PanelBinary: fakePayload, SkipFirstLine: true, GeoDir: tc.geoDir}
			if _, err := c.Deploy(testContext(t), req); err != nil {
				t.Fatal(err)
			}
			var geo, service string
			req.UpdateGeo = tc.update
			req.Report = func(id StepID, status StepStatus, detail string) {
				if status == StatusDone {
					switch id {
					case StepXray:
						geo = detail
					case StepService:
						service = detail
					}
				}
			}
			if _, err := c.Deploy(testContext(t), req); err != nil {
				t.Fatal(err)
			}
			t.Logf("Xray step=%q; service step=%q", geo, service)
			if tc.update && !strings.Contains(geo, "geo files updated") {
				t.Fatalf("fixture did not update geo files: %s", geo)
			}
			if service != tc.want {
				t.Fatalf("service = %q, want %q", service, tc.want)
			}
		})
	}
}

// GeoDir reaches the panel as -geo-dir in the unit; UpdateGeo reaches the install script.
func TestDeployPassesTheGeoSettings(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	if _, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, GeoDir: "/usr/local/share/xray", UpdateGeo: true}); err != nil {
		t.Fatal(err)
	}
	var unit, updateGeo string
	for _, r := range v.Ran() {
		switch r.Name {
		case "service":
			unit = r.Vars["UNIT"]
		case "xray-install":
			updateGeo = r.Vars["UPDATE_GEO"]
		}
	}
	if want := "-xray " + XrayDir + "/xray -geo-dir /usr/local/share/xray\n"; !strings.Contains(unit, want) {
		t.Errorf("unit does not pass the geo directory:\n%s", unit)
	}
	if updateGeo != "1" {
		t.Errorf("UPDATE_GEO = %q, want 1", updateGeo)
	}

	// Without them the unit is the plain one and the geo files are left alone.
	v2 := deploytest.New(t)
	if _, err := dialVPS(t, v2, testKnownHosts(t)).Deploy(testContext(t), Request{PanelBinary: fakePayload}); err != nil {
		t.Fatal(err)
	}
	for _, r := range v2.Ran() {
		if r.Name == "service" && (r.Vars["UNIT"] != unitFile || strings.Contains(unitFile, "geo-dir")) {
			t.Errorf("unit without GeoDir:\n%s", r.Vars["UNIT"])
		}
		if r.Name == "xray-install" && r.Vars["UPDATE_GEO"] != "0" {
			t.Errorf("UPDATE_GEO = %q, want 0", r.Vars["UPDATE_GEO"])
		}
	}
}

func TestDeployRejectsAnUnsafeGeoDir(t *testing.T) {
	for _, dir := range []string{"geo", "/", "/srv/my geo", "/srv/geo;rm", "/srv/$HOME", "/srv/../etc", "/srv//geo", `/srv/"geo"`} {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		if _, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, GeoDir: dir}); err == nil {
			t.Errorf("GeoDir %q was accepted", dir)
		}
		if len(v.Ran()) != 0 {
			t.Fatalf("scripts ran for GeoDir %q: %v", dir, v.RanNames())
		}
	}
	for _, dir := range []string{"/usr/local/share/xray", "/opt/geo-files_2", "/srv/geo.d"} {
		if !ValidGeoDir(dir) {
			t.Errorf("GeoDir %q was refused", dir)
		}
	}
}

// domainLineView is a panel line with what the domain step sets.
type domainLineView struct {
	Protocol string `json:"protocol"`
	Host     string `json:"host"`
	Port     int    `json:"port"`
	Naive    *struct {
		Domain   string `json:"domain"`
		AutoCert bool   `json:"autoCert"`
		Cover    string `json:"cover"`
	} `json:"naive"`
	Hysteria2 *struct {
		Domain   string `json:"domain"`
		AutoCert bool   `json:"autoCert"`
	} `json:"hysteria2"`
}

func panelLines(t *testing.T, c *Client, user, password string) []domainLineView {
	t.Helper()
	ctx := testContext(t)
	p := c.panel()
	defer p.close()
	if err := p.do(ctx, http.MethodPost, "/api/login", map[string]string{"username": user, "password": password}, nil); err != nil {
		t.Fatalf("login: %v", err)
	}
	var l struct {
		Lines []domainLineView `json:"lines"`
	}
	if err := p.do(ctx, http.MethodGet, "/api/lines", nil, &l); err != nil {
		t.Fatal(err)
	}
	return l.Lines
}

// A domain adds a Naive line and a Hysteria2 line dialled by the same domain, so Myntra pairs
// them, and both use the one certificate the panel got.
func TestDeployWithADomain(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	var log stepLog
	res, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, Report: log.report, Domain: " Naive.Example.com. "})
	if err != nil {
		t.Fatalf("Deploy: %v", err)
	}
	if n := len(log.events); n < 4 || !slices.Equal(log.events[n-4:], []string{"firewall:running", "firewall:done", "domain:running", "domain:done"}) {
		t.Fatalf("progress = %v, want it to end with the domain step done", log.events)
	}
	if res.DomainError != nil || res.DomainLines != "naive.example.com" || res.NaivePort == 0 || res.Hysteria2Port == 0 {
		t.Fatalf("result = %+v, want both lines for naive.example.com", res)
	}
	if !strings.HasPrefix(res.Link, "vless://") {
		t.Fatalf("link = %q, want the REALITY line's all the same", res.Link)
	}
	if got := v.Certs(); !slices.Equal(got, []string{"naive.example.com"}) {
		t.Fatalf("certificates got = %v, want one for the domain", got)
	}
	lines := panelLines(t, c, res.AdminUser, res.AdminPassword)
	var naive, hy2 *domainLineView
	for i, l := range lines {
		switch l.Protocol {
		case "naive":
			naive = &lines[i]
		case "hysteria2":
			hy2 = &lines[i]
		}
	}
	if len(lines) != 3 || naive == nil || hy2 == nil {
		t.Fatalf("lines = %+v, want REALITY, Naive and Hysteria2", lines)
	}
	if naive.Naive.Domain != "naive.example.com" || !naive.Naive.AutoCert || naive.Port != res.NaivePort {
		t.Fatalf("naive line = %+v, want the domain with an automatic certificate on port %d", naive, res.NaivePort)
	}
	if naive.Naive.Cover != "builtin" {
		t.Fatalf("naive line shows strangers %q, want the built-in website", naive.Naive.Cover)
	}
	if hy2.Hysteria2.Domain != "naive.example.com" || !hy2.Hysteria2.AutoCert || hy2.Host != "naive.example.com" || hy2.Port != res.Hysteria2Port {
		t.Fatalf("hysteria2 line = %+v, want the domain as its host and SNI with an automatic certificate", hy2)
	}

	t.Run("a retry keeps the lines it made", func(t *testing.T) {
		again, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, AdminPassword: res.AdminPassword, Domain: "naive.example.com"})
		if err != nil || again.DomainLines != "naive.example.com" || again.NaivePort != res.NaivePort || again.Hysteria2Port != res.Hysteria2Port {
			t.Fatalf("retry = %+v, %v; want the same two lines", again, err)
		}
		if n := len(panelLines(t, c, res.AdminUser, res.AdminPassword)); n != 3 {
			t.Fatalf("%d lines after the retry, want still 3", n)
		}
	})

	t.Run("a deployed server is left alone", func(t *testing.T) {
		var log stepLog
		again, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, Report: log.report, Domain: "other.example.com"})
		if err != nil || !again.AlreadyDeployed || again.DomainLines != "" {
			t.Fatalf("deploy = %+v, %v; want already deployed and no lines", again, err)
		}
		if !slices.Contains(log.events, "domain:skipped") {
			t.Fatalf("progress = %v, want the domain step skipped", log.events)
		}
	})
}

// A domain that does not point at the server is the admin's to fix: the deploy still succeeds,
// with the REALITY line and the panel's reason.
func TestDeployDomainFailureKeepsTheDeploy(t *testing.T) {
	v := deploytest.New(t)
	v.Set(func(v *deploytest.VPS) { v.CertProblem = certauto.Elsewhere })
	c := dialVPS(t, v, testKnownHosts(t))
	var log stepLog
	res, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, Report: log.report, Domain: "naive.example.com"})
	if err != nil {
		t.Fatalf("Deploy: %v", err)
	}
	if !strings.HasPrefix(res.Link, "vless://") || res.DomainLines != "" {
		t.Fatalf("result = %+v, want the REALITY link and no domain lines", res)
	}
	var pe *PanelError
	if !errors.As(res.DomainError, &pe) || pe.Code != "certificate" || pe.Field != string(certauto.Elsewhere) {
		t.Fatalf("domain error = %v, want the panel's certificate error naming elsewhere", res.DomainError)
	}
	if !slices.Contains(log.events, "domain:failed") {
		t.Fatalf("progress = %v, want the domain step failed", log.events)
	}
	if lines := panelLines(t, c, res.AdminUser, res.AdminPassword); len(lines) != 1 {
		t.Fatalf("lines = %+v, want only the REALITY line", lines)
	}

	t.Run("a retry once the domain points here makes them", func(t *testing.T) {
		v.Set(func(v *deploytest.VPS) { v.CertProblem = "" })
		again, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, AdminPassword: res.AdminPassword, Domain: "naive.example.com"})
		if err != nil || again.DomainError != nil || again.DomainLines != "naive.example.com" {
			t.Fatalf("retry = %+v, %v; want the lines made", again, err)
		}
	})
}

func TestDeployWithoutADomainReportsNoDomainStep(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	var log stepLog
	if _, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, Report: log.report, SkipFirstLine: true}); err != nil {
		t.Fatal(err)
	}
	for _, e := range log.events {
		if strings.HasPrefix(e, "domain:") {
			t.Fatalf("progress = %v, want no domain step without a domain", log.events)
		}
	}
}

func TestDeployRejectsABadDomain(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	if _, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, Domain: "https://naive.example.com"}); err == nil || !strings.Contains(err.Error(), "not a domain name") {
		t.Fatalf("err = %v, want not a domain name", err)
	}
	if len(v.Ran()) != 0 {
		t.Fatalf("scripts ran for an invalid request: %v", v.RanNames())
	}
}

func TestValidDomain(t *testing.T) {
	for s, want := range map[string]bool{
		"naive.example.com": true, "a-b.example.co.uk": true, "xn--fiqs8s.example": true, "1.example.com": true,
		"example": false, "203.0.113.7": false, "naive.example.123": false, "-a.example.com": false,
		"a..example.com": false, "naive.example.com:443": false, "https://naive.example.com": false,
		"Naive.example.com": false, "*.example.com": false, "": false,
	} {
		if got := ValidDomain(s); got != want {
			t.Errorf("ValidDomain(%q) = %v, want %v", s, got, want)
		}
	}
}
