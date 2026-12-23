package hostapps

import (
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

// What `claude auth status --json` 2.1.354 and `codex login status` 0.163.0 print.
const (
	claudeSignedOut = `{
  "loggedIn": false,
  "authMethod": "none",
  "apiProvider": "firstParty",
  "analyticsDisabled": false,
  "projectsDirectory": "/root/.claude/projects",
  "configDirectory": "/root/.claude",
  "loginExpiresAt": null,
  "consoleProfileSignInOffered": true
}
`
	claudeSignedIn = `{
  "loggedIn": true,
  "authMethod": "claude.ai",
  "apiProvider": "firstParty",
  "analyticsDisabled": false,
  "projectsDirectory": "/root/.claude/projects",
  "configDirectory": "/root/.claude",
  "loginExpiresAt": null,
  "consoleProfileSignInOffered": true,
  "email": "someone@example.com",
  "orgId": "00000000-0000-4000-8000-000000000002",
  "orgName": "Example",
  "subscriptionType": "max",
  "storedClaudeAiLogin": true,
  "planTier": "max_other"
}
`
	codexSignedOut = "Not logged in\n"
	codexWithKey   = "Logged in using an API key - sk-proj-***-0001\n"
)

// answer is what a command prints, and whether it fails.
type toolAnswer struct {
	stdout, stderr string
	fails          bool
}

type agentHost struct {
	*fakeHost
	answers map[string]toolAnswer
	calls   []string
}

// newAgentHost has both agents installed, in a root's home of its own.
func newAgentHost(t *testing.T) (*agentHost, *Manager) {
	h := &agentHost{fakeHost: newFakeHost(), answers: map[string]toolAnswer{}}
	h.root = t.TempDir()
	if err := os.MkdirAll(filepath.Join(h.root, "root"), 0o700); err != nil {
		t.Fatal(err)
	}
	h.programs["/usr/local/bin/claude"] = "2.1.354 (Claude Code)\n"
	h.programs["/root/.local/bin/codex"] = "codex-cli 0.163.0\n"
	return h, New(Options{
		Exec: h.exec, FileID: h.fileID, FSRoot: h.root,
		Unsupported: func() string { return "" },
		Accounts:    func() []Account { return nil },
		Run: func(_ context.Context, _ io.Reader, name string, args ...string) ([]byte, []byte, error) {
			cmd := strings.Join(append([]string{name}, args...), " ")
			h.mu.Lock()
			defer h.mu.Unlock()
			h.calls = append(h.calls, cmd)
			a := h.answers[cmd]
			if a.fails {
				return []byte(a.stdout), []byte(a.stderr), errors.New("exit status 1")
			}
			return []byte(a.stdout), []byte(a.stderr), nil
		},
	})
}

func (h *agentHost) config(t *testing.T, name string) string {
	t.Helper()
	data, err := os.ReadFile(filepath.Join(h.root, "root", name))
	if err != nil {
		t.Fatal(err)
	}
	return string(data)
}

func (h *agentHost) write(t *testing.T, name, text string) {
	t.Helper()
	put(t, h.fakeHost, "/root/"+name, text)
}

func TestAgents(t *testing.T) {
	h, m := newAgentHost(t)
	h.answers["/usr/local/bin/claude auth status --json"] = toolAnswer{stdout: claudeSignedIn}
	h.answers["/root/.local/bin/codex login status"] = toolAnswer{stderr: codexSignedOut, fails: true}
	h.write(t, ".claude/settings.json", `{"permissions": {"allow": []}, "model": "opus"}`)
	got, err := m.Agents(t.Context())
	if err != nil || len(got) != 2 {
		t.Fatalf("Agents = %+v, %v", got, err)
	}
	c, x := got[0], got[1]
	if c.ID != "claude-code" || !c.Installed || c.Version != "2.1.354" || c.SignedIn == nil || !*c.SignedIn ||
		c.Account != "someone@example.com" || c.Plan != "max" || c.Model != "opus" || c.Commands.SignIn != "claude auth login" {
		t.Errorf("Claude Code = %+v", c)
	}
	if x.ID != "codex" || !x.Installed || x.Version != "0.163.0" || x.SignedIn == nil || *x.SignedIn ||
		x.Account != "" || x.Plan != "" || x.Model != "" || x.Commands.SignIn != "codex login --device-auth" {
		t.Errorf("Codex = %+v", x)
	}
	for _, a := range got {
		for _, model := range a.Models {
			if !agentModel.MatchString(model) {
				t.Errorf("%s offers %q, which it would refuse", a.ID, model)
			}
		}
	}
}

func TestAgentsNotInstalled(t *testing.T) {
	h, m := newAgentHost(t)
	clear(h.programs)
	h.write(t, ".codex/config.toml", "model = \"gpt-6.2-sol\"\n")
	got, err := m.Agents(t.Context())
	if err != nil || len(got) != 2 {
		t.Fatalf("Agents = %+v, %v", got, err)
	}
	for _, a := range got {
		if a.Installed || a.SignedIn != nil || a.Model != "" || a.Commands.Open == "" {
			t.Errorf("%+v", a)
		}
	}
	if len(h.calls) != 0 {
		t.Errorf("ran %q", h.calls)
	}
	if err := m.SetAgentModel(t.Context(), "codex", "gpt-6-luna"); !errors.Is(err, ErrState) {
		t.Errorf("SetAgentModel = %v", err)
	}
}

func TestAgentSignInStatus(t *testing.T) {
	yes, no := true, false
	for _, tc := range []struct {
		name     string
		parse    func(stdout, stderr []byte, ok bool) (*bool, string, string)
		answer   toolAnswer
		signedIn *bool
		account  string
		plan     string
	}{
		{"claude, subscription", parseClaudeStatus, toolAnswer{stdout: claudeSignedIn}, &yes, "someone@example.com", "max"},
		{"claude, signed out", parseClaudeStatus, toolAnswer{stdout: claudeSignedOut, fails: true}, &no, "", ""},
		{"claude, API key", parseClaudeStatus, toolAnswer{stdout: `{"loggedIn":true,"authMethod":"api_key","apiProvider":"firstParty"}`}, &yes, "", "api"},
		{"claude too old", parseClaudeStatus, toolAnswer{stderr: "error: unknown option '--json'\n", fails: true}, nil, "", ""},
		{"codex, ChatGPT", parseCodexStatus, toolAnswer{stderr: "Logged in using ChatGPT\n"}, &yes, "", "chatgpt"},
		{"codex, API key", parseCodexStatus, toolAnswer{stderr: codexWithKey}, &yes, "", "api"},
		{"codex, something else", parseCodexStatus, toolAnswer{stderr: "Logged in using access token\n"}, &yes, "", ""},
		{"codex, signed out", parseCodexStatus, toolAnswer{stderr: codexSignedOut, fails: true}, &no, "", ""},
		{"codex cannot tell", parseCodexStatus, toolAnswer{stderr: "Error loading configuration: config.toml:1:1\n", fails: true}, nil, "", ""},
	} {
		t.Run(tc.name, func(t *testing.T) {
			in, account, plan := tc.parse([]byte(tc.answer.stdout), []byte(tc.answer.stderr), !tc.answer.fails)
			if (in == nil) != (tc.signedIn == nil) || in != nil && *in != *tc.signedIn || account != tc.account || plan != tc.plan {
				t.Errorf("got %v %q %q", in, account, plan)
			}
		})
	}
}

func TestSetJSONModel(t *testing.T) {
	const settings = `{
  // comment
}`
	for _, tc := range []struct{ name, in, model, want string }{
		{"new file", "", "opus", "{\n  \"model\": \"opus\"\n}\n"},
		{"empty object", "{}\n", "opus", "{\n  \"model\": \"opus\"\n}\n"},
		{"first of others", "{\n    \"env\": {\"model\": \"x\"},\n    \"n\": 1.50\n}\n", "sonnet[1m]", "{\n    \"model\": \"sonnet[1m]\",\n    \"env\": {\"model\": \"x\"},\n    \"n\": 1.50\n}\n"},
		{"on one line", `{"a":1}`, "opus", `{"model": "opus","a":1}`},
		{"in place", "{\n\t\"a\" : 1 ,\n\t\"model\" :\t\"haiku\" ,\n\t\"é\": \"\\u00e9\"\n}", "opus", "{\n\t\"a\" : 1 ,\n\t\"model\" :\t\"opus\" ,\n\t\"é\": \"\\u00e9\"\n}"},
		{"take out the first", "{\n  \"model\": \"opus\",\n  \"a\": [1, 2]\n}\n", "", "{\n  \"a\": [1, 2]\n}\n"},
		{"take out the last", "{\n  \"a\": [1, 2],\n  \"model\": \"opus\"\n}\n", "", "{\n  \"a\": [1, 2]\n}\n"},
		{"take out the middle", `{"a":1, "model":"opus", "b":2}`, "", `{"a":1, "b":2}`},
		{"take out the only one", "{\n  \"model\": \"opus\"\n}\n", "", "{}\n"},
		{"nothing to take out", "{ \"a\": 1 }", "", "{ \"a\": 1 }"},
		{"nor in a new file", "", "", ""},
	} {
		t.Run(tc.name, func(t *testing.T) {
			got, err := setJSONModel([]byte(tc.in), tc.model)
			if err != nil || string(got) != tc.want {
				t.Fatalf("got %v\n%s\nwant\n%s", err, got, tc.want)
			}
			if tc.want != "" {
				if model, err := jsonModel(got); err != nil || model != tc.model {
					t.Errorf("reads back %q, %v", model, err)
				}
			}
		})
	}
	for _, in := range []string{settings, "[]", `{"a":1`, `{"a":1} {}`, `{"model":"a","model":"b"}`, "\ufeff{}"} {
		if got, err := setJSONModel([]byte(in), "opus"); !errors.Is(err, ErrState) {
			t.Errorf("%q: %q, %v", in, got, err)
		}
	}
}

func TestSetTOMLModel(t *testing.T) {
	const config = `# my settings
model_reasoning_effort = "high"   # not the model
notify = ["bash", '-c', """
model = "in a string"
]""", { a = 1, b = "}" }] # x
"model" = 'gpt-6-luna'  # cheap
odd.model = 'a\'
text = '''it's
model = "no"'''

[profiles.x]
model = "gpt-6.3-astra"
`
	if got, err := tomlModel([]byte(config)); err != nil || got != "gpt-6-luna" {
		t.Fatalf("model = %q, %v", got, err)
	}
	for _, tc := range []struct{ name, in, model, want string }{
		{"new file", "", "gpt-6.2-sol", "model = \"gpt-6.2-sol\"\n"},
		{"in place", config, "gpt-6.2-sol", strings.Replace(config, `'gpt-6-luna'`, `"gpt-6.2-sol"`, 1)},
		{"take out", config, "", strings.Replace(config, "\"model\" = 'gpt-6-luna'  # cheap\n", "", 1)},
		{"tables only", "[profiles.x]\nmodel = \"a\"\n", "gpt-6.2-sol", "model = \"gpt-6.2-sol\"\n[profiles.x]\nmodel = \"a\"\n"},
		{"nothing to take out", "[profiles.x]\nmodel = \"a\"\n", "", "[profiles.x]\nmodel = \"a\"\n"},
		{"Windows line ends", "a = 1\r\nmodel = \"x\"\r\nb = 2\r\n", "", "a = 1\r\nb = 2\r\n"},
		{"no line end", "a = 1979-05-27\nmodel=\"x\"", "y", "a = 1979-05-27\nmodel=\"y\""},
	} {
		t.Run(tc.name, func(t *testing.T) {
			got, err := setTOMLModel([]byte(tc.in), tc.model)
			if err != nil || string(got) != tc.want {
				t.Fatalf("got %v\n%s\nwant\n%s", err, got, tc.want)
			}
			if model, err := tomlModel(got); err != nil || model != tc.model {
				t.Errorf("reads back %q, %v", model, err)
			}
		})
	}
	for _, in := range []string{"model", "model = ", "a = \"open\n", "a = [1, 2\n", "a = ]\n", "model = \"a\"\nmodel = \"b\"\n", "a = 1 b = 2\n", "= 1\n", "a = \"\"\"x", "\ufeffa = 1\n"} {
		if got, err := setTOMLModel([]byte(in), "x"); !errors.Is(err, ErrState) {
			t.Errorf("%q: %q, %v", in, got, err)
		}
	}
}

func TestSetAgentModel(t *testing.T) {
	h, m := newAgentHost(t)
	ctx := t.Context()
	if err := m.SetAgentModel(ctx, "claude-code", "opus"); err != nil {
		t.Fatal(err)
	}
	if got := h.config(t, ".claude/settings.json"); got != "{\n  \"model\": \"opus\"\n}\n" {
		t.Fatalf("settings.json = %q", got)
	}
	h.write(t, ".codex/config.toml", "# mine\nmodel = \"gpt-6-luna\"\n[tools]\n")
	file := filepath.Join(h.root, "root/.codex/config.toml")
	if err := os.Chmod(file, 0o640); err != nil {
		t.Fatal(err)
	}
	if err := m.SetAgentModel(ctx, "codex", ""); err != nil {
		t.Fatal(err)
	}
	if got := h.config(t, ".codex/config.toml"); got != "# mine\n[tools]\n" {
		t.Fatalf("config.toml = %q", got)
	}
	if fi, err := os.Stat(file); err != nil || fi.Mode().Perm() != 0o640 {
		t.Fatalf("mode = %v, %v", fi.Mode(), err)
	}
	entries, _ := os.ReadDir(filepath.Dir(file))
	if len(entries) != 1 {
		t.Fatalf("left %v behind", entries)
	}
	if len(h.calls) != 0 {
		t.Fatalf("ran %q", h.calls)
	}
}

func TestSetAgentModelRefuses(t *testing.T) {
	h, m := newAgentHost(t)
	ctx := t.Context()
	for _, model := range []string{"-x", "a b", "a\"b", "a\nb", "opus[1m]x", strings.Repeat("a", maxModel+1)} {
		var inv *InvalidError
		if err := m.SetAgentModel(ctx, "codex", model); !errors.As(err, &inv) || inv.Field != "model" {
			t.Errorf("%q: %v", model, err)
		}
	}
	if err := m.SetAgentModel(ctx, HermesID, "x"); !errors.Is(err, ErrUnknownApp) {
		t.Errorf("another app: %v", err)
	}
	h.write(t, "dotfiles/settings.json", "{}")
	if err := os.MkdirAll(filepath.Join(h.root, "root/.claude"), 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink("../dotfiles/settings.json", filepath.Join(h.root, "root/.claude/settings.json")); err != nil {
		t.Fatal(err)
	}
	if err := m.SetAgentModel(ctx, "claude-code", "opus"); !errors.Is(err, ErrState) {
		t.Errorf("a link: %v", err)
	}
	h.write(t, ".codex/config.toml", "model = \n")
	if err := m.SetAgentModel(ctx, "codex", "x"); !errors.Is(err, ErrState) {
		t.Errorf("a file that cannot be read: %v", err)
	}
	if got := h.config(t, ".codex/config.toml"); got != "model = \n" || h.config(t, "dotfiles/settings.json") != "{}" {
		t.Errorf("changed all the same: %q", got)
	}
	if !slices.Equal(h.calls, nil) {
		t.Errorf("ran %q", h.calls)
	}
}
