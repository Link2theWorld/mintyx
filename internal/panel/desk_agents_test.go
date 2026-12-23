package panel

import (
	"context"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

type agentsBody struct {
	Supported bool       `json:"supported"`
	Reason    string     `json:"reason"`
	Agents    []agentDTO `json:"agents"`
}

// agentsFixture has Claude Code installed, signed in, and no Codex.
func agentsFixture(t *testing.T) (*fixture, *http.Cookie, string) {
	root := t.TempDir()
	if err := os.MkdirAll(filepath.Join(root, "root/.claude"), 0o700); err != nil {
		t.Fatal(err)
	}
	settings := filepath.Join(root, "root/.claude/settings.json")
	if err := os.WriteFile(settings, []byte("{\"model\": \"haiku\", \"env\": {}}\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	f := newFixture(t, func(c *Config) {
		c.Apps = hostapps.New(hostapps.Options{
			FSRoot:      root,
			Unsupported: func() string { return "" },
			FileID:      func(p string) (string, bool) { return p, p == "/usr/local/bin/claude" },
			Accounts:    func() []hostapps.Account { return nil },
			Exec: func(context.Context, string, ...string) ([]byte, error) {
				return []byte("2.1.354 (Claude Code)\n"), nil
			},
			Run: func(_ context.Context, _ io.Reader, name string, args ...string) ([]byte, []byte, error) {
				if cmd := name + " " + strings.Join(args, " "); cmd != "/usr/local/bin/claude auth status --json" {
					t.Errorf("ran %q", cmd)
				}
				return []byte(`{"loggedIn":true,"authMethod":"claude.ai","email":"someone@example.com","subscriptionType":"pro"}`), nil, nil
			},
		})
	})
	return f, f.setup(), settings
}

func TestAgents(t *testing.T) {
	f, c, settings := agentsFixture(t)
	w := f.do("GET", "/api/agents", nil, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	got := decodeBody[agentsBody](t, w)
	if !got.Supported || len(got.Agents) != 2 {
		t.Fatalf("body = %s", w.Body)
	}
	if a := got.Agents[0]; a.ID != "claude-code" || !a.Installed || a.SignedIn == nil || !*a.SignedIn || a.Account != "someone@example.com" ||
		a.Plan != "pro" || a.Model != "haiku" || len(a.Models) == 0 || a.Commands.SignOut != "claude auth logout" {
		t.Errorf("Claude Code = %+v", a)
	}
	if a := got.Agents[1]; a.ID != "codex" || a.Installed || a.SignedIn != nil {
		t.Errorf("Codex = %+v", a)
	}

	expectStatus(t, f.do("PUT", "/api/agents/claude-code/model", map[string]any{"model": "opus"}, withCookie(c)), http.StatusNoContent)
	if data, _ := os.ReadFile(settings); string(data) != "{\"model\": \"opus\", \"env\": {}}\n" {
		t.Fatalf("settings = %s", data)
	}
	if a := f.lastAudit(); a.Action != "agent.model" || a.Target != "claude-code" || a.Detail != "opus" {
		t.Fatalf("audit = %+v", a)
	}
	expectError(t, f.do("PUT", "/api/agents/claude-code/model", map[string]any{"model": "--x"}, withCookie(c)), http.StatusBadRequest, codeInvalid, "model")
	expectError(t, f.do("PUT", "/api/agents/claude-code/model", map[string]any{}, withCookie(c)), http.StatusBadRequest, codeInvalid, "model")
	expectError(t, f.do("PUT", "/api/agents/codex/model", map[string]any{"model": "x"}, withCookie(c)), http.StatusConflict, codeConflict, "state")
	expectError(t, f.do("PUT", "/api/agents/docker/model", map[string]any{"model": "x"}, withCookie(c)), http.StatusNotFound, codeNotFound, "")
}

func TestAgentsOnAnUnsupportedHost(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	w := f.do("GET", "/api/agents", nil, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if got := decodeBody[agentsBody](t, w); got.Supported || got.Reason != hostapps.ReasonOS || got.Agents == nil || len(got.Agents) != 0 {
		t.Fatalf("body = %s", w.Body)
	}
	expectError(t, f.do("PUT", "/api/agents/codex/model", map[string]any{"model": "x"}, withCookie(c)), http.StatusConflict, codeConflict, "host")
}
