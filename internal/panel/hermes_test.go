package panel

import (
	"context"
	"errors"
	"net/http"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

const hermesProgram = "/home/hermes/.local/bin/hermes"

// fakeHermes is a server where the hermes account runs Hermes Agent and its gateway.
type fakeHermes struct {
	mu   sync.Mutex
	root string
	ran  []string
	fail string // the Hermes command that fails
}

func (h *fakeHermes) exec(_ context.Context, name string, args ...string) ([]byte, error) {
	h.mu.Lock()
	defer h.mu.Unlock()
	switch {
	case name == "runuser":
		prog := slices.IndexFunc(args, func(a string) bool { return strings.HasPrefix(a, "/") })
		cmd := strings.Join(args[prog:], " ")
		switch {
		case args[prog] != hermesProgram:
			return nil, errors.New("no such file or directory")
		case strings.HasSuffix(cmd, " --version"):
			return []byte("Hermes Agent v0.21.5\n"), nil
		case cmd == h.fail:
			return []byte("Error: the config is locked\n"), errors.New("exit status 1")
		}
		h.ran = append(h.ran, args[1]+": "+cmd)
		if strings.HasSuffix(cmd, " pause") {
			_ = os.WriteFile(filepath.Join(h.root, "/home/hermes/.hermes/ESTOP"), nil, 0o600)
		}
		return nil, nil
	case slices.Equal(args, []string{"--version"}), name == "dpkg-query":
		return nil, errors.New("exit status 1")
	case name == "systemctl" && args[0] == "show":
		return []byte("Id=hermes-gateway.service\nDescription=Hermes\nActiveState=active\nUnitFileState=enabled\nActiveEnterTimestamp=@1797576033\n"), nil
	case name == "journalctl":
		return []byte("a\nb\n"), nil
	}
	h.ran = append(h.ran, name+" "+strings.Join(args, " "))
	return nil, nil
}

func (h *fakeHermes) commands() []string {
	h.mu.Lock()
	defer h.mu.Unlock()
	return slices.Clone(h.ran)
}

func hermesFixture(t *testing.T) (*fixture, *hostapps.Manager, *fakeHermes, *http.Cookie) {
	t.Helper()
	h := &fakeHermes{root: t.TempDir()}
	for name, text := range map[string]string{
		"/home/hermes/.hermes/config.yaml":           "model:\n  default: grok-4.7\n  provider: xai-oauth\n",
		"/home/hermes/.hermes/SOUL.md":               "You are Kira.\n",
		"/etc/systemd/system/hermes-gateway.service": "[Service]\nUser=hermes\nExecStart=/home/hermes/.hermes/hermes-agent/.hermes/bin/hermes gateway run\n",
	} {
		p := filepath.Join(h.root, name)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(text), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	m := hostapps.New(hostapps.Options{
		Exec: h.exec,
		FileID: func(p string) (string, bool) {
			return p, p == hermesProgram
		},
		Unsupported: func() string { return "" },
		WriteFile:   func(string, []byte) error { return nil },
		Accounts: func() []hostapps.Account {
			return []hostapps.Account{{Name: "hermes", UID: os.Getuid(), GID: os.Getgid(), Home: "/home/hermes"}}
		},
		FSRoot: h.root,
	})
	f := newFixture(t, func(c *Config) { c.Apps = m })
	return f, m, h, f.setup()
}

type hermesBody struct {
	Supported bool        `json:"supported"`
	Agents    []hermesDTO `json:"agents"`
	Job       *appJobDTO  `json:"job"`
}

func hermesAudit(t *testing.T, f *fixture) []string {
	t.Helper()
	entries, err := f.st.ListAudit(context.Background(), 50, 0)
	if err != nil {
		t.Fatal(err)
	}
	var out []string
	for _, e := range entries {
		if strings.HasPrefix(e.Action, "hermes.") {
			out = append(out, e.Action+" "+e.Target+" "+e.Detail)
		}
	}
	slices.Reverse(out)
	return out
}

func TestHermesListAndChanges(t *testing.T) {
	f, m, h, c := hermesFixture(t)

	apps := decodeBody[appsBody](t, f.do("GET", "/api/apps", nil, withCookie(c)))
	if a := appByID(t, apps, hostapps.HermesID); a.Installed || len(a.Others) != 1 || a.Others[0] != (appCopyDTO{Account: "hermes", Version: "0.21.5"}) {
		t.Fatalf("hermes-agent in the apps: %+v", a)
	}
	if a := appByID(t, apps, "codex"); a.Others == nil || len(a.Others) != 0 {
		t.Fatalf("codex others = %#v", a.Others)
	}

	body := decodeBody[hermesBody](t, f.do("GET", "/api/hermes", nil, withCookie(c)))
	if !body.Supported || len(body.Agents) != 1 || body.Job != nil {
		t.Fatalf("hermes: %+v", body)
	}
	a := body.Agents[0]
	if a.Account != "hermes" || a.Home != "/home/hermes/.hermes" || a.Model != "grok-4.7" || a.Provider != "xai-oauth" || a.Paused || !a.Soul ||
		len(a.Gateways) != 1 || a.Gateways[0].Unit != "hermes-gateway.service" || a.Gateways[0].Status != hostapps.ServiceRunning || a.Gateways[0].Since == nil {
		t.Fatalf("agent: %+v", a)
	}

	paused := decodeBody[hermesDTO](t, f.do("POST", "/api/hermes/hermes/pause", map[string]string{"reason": ""}, withCookie(c)))
	if !paused.Paused {
		t.Fatalf("after pause: %+v", paused)
	}
	decodeBody[hermesDTO](t, f.do("POST", "/api/hermes/hermes/resume", nil, withCookie(c)))
	decodeBody[hermesDTO](t, f.do("PUT", "/api/hermes/hermes/model", map[string]string{"model": "grok-4.7-fast"}, withCookie(c)))
	expectError(t, f.do("PUT", "/api/hermes/hermes/model", map[string]string{"model": "-x"}, withCookie(c)), http.StatusBadRequest, codeInvalid, "model")

	soul := decodeBody[map[string]any](t, f.do("GET", "/api/hermes/hermes/soul", nil, withCookie(c)))
	if soul["text"] != "You are Kira.\n" || soul["exists"] != true {
		t.Fatalf("soul = %v", soul)
	}
	expectStatus(t, f.do("PUT", "/api/hermes/hermes/soul", map[string]string{"text": "你是 Kira。\n"}, withCookie(c)), http.StatusNoContent)
	if b, _ := os.ReadFile(filepath.Join(h.root, "/home/hermes/.hermes/SOUL.md")); string(b) != "你是 Kira。\n" {
		t.Fatalf("soul on disk = %q", b)
	}

	expectStatus(t, f.do("POST", "/api/hermes/hermes/gateways/hermes-gateway.service/restart", nil, withCookie(c)), http.StatusAccepted)
	m.Wait()
	body = decodeBody[hermesBody](t, f.do("GET", "/api/hermes", nil, withCookie(c)))
	if j := body.Job; j == nil || j.App != hostapps.HermesID || j.Action != "restart" || j.Target != "hermes-gateway.service" || j.State != hostapps.JobDone {
		t.Fatalf("job = %+v", j)
	}
	log := decodeBody[map[string][]string](t, f.do("GET", "/api/hermes/hermes/gateways/hermes-gateway.service/log", nil, withCookie(c)))
	if !slices.Equal(log["lines"], []string{"a", "b"}) {
		t.Fatalf("log = %v", log)
	}

	want := []string{
		"hermes: " + hermesProgram + " pause",
		"hermes: " + hermesProgram + " resume",
		"hermes: " + hermesProgram + " config set model.default grok-4.7-fast",
		"systemctl restart hermes-gateway.service",
	}
	if got := h.commands(); !slices.Equal(got, want) {
		t.Fatalf("ran %q, want %q", got, want)
	}
	wantAudit := []string{
		"hermes.pause hermes ",
		"hermes.resume hermes ",
		"hermes.model hermes grok-4.7-fast",
		"hermes.soul hermes ",
		"hermes.gateway.restart hermes/hermes-gateway.service ",
	}
	if got := hermesAudit(t, f); !slices.Equal(got, wantAudit) {
		t.Fatalf("audit = %q, want %q", got, wantAudit)
	}
}

func TestHermesErrors(t *testing.T) {
	f, _, h, c := hermesFixture(t)
	expectError(t, f.do("POST", "/api/hermes/nobody/resume", nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")
	expectError(t, f.do("POST", "/api/hermes/hermes/gateways/ssh.service/stop", nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")
	expectError(t, f.do("POST", "/api/hermes/hermes/gateways/hermes-gateway.service/remove", nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")

	h.fail = hermesProgram + " resume"
	w := f.do("POST", "/api/hermes/hermes/resume", nil, withCookie(c))
	expectError(t, w, http.StatusBadGateway, codeAgent, "")
	if !strings.Contains(w.Body.String(), "the config is locked") {
		t.Fatalf("body = %s", w.Body)
	}

	// The journal holds what people told the agent: not for a sign-in that may only read.
	read := writeToken(t, f, c, "read")
	expectError(t, f.do("GET", "/api/hermes/hermes/gateways/hermes-gateway.service/log", nil, withHeader("Authorization", "Bearer "+read)), http.StatusForbidden, codeForbidden, "scope")
	expectStatus(t, f.do("GET", "/api/hermes", nil, withHeader("Authorization", "Bearer "+read)), http.StatusOK)
	expectError(t, f.do("POST", "/api/hermes/hermes/pause", map[string]string{}, withHeader("Authorization", "Bearer "+read)), http.StatusForbidden, codeForbidden, "")
}
