package main

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"encoding/json"
	"encoding/pem"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"golang.org/x/crypto/ssh"

	"github.com/Link2theWorld/mintyx/internal/deploy"
	"github.com/Link2theWorld/mintyx/internal/deploy/deploytest"
)

var fakePanel = []byte("pretend panel")

type harness struct {
	t          *testing.T
	vps        *deploytest.VPS
	knownHosts string
	archs      []string
}

func newHarness(t *testing.T) *harness {
	t.Helper()
	return &harness{
		t:          t,
		vps:        deploytest.New(t),
		knownHosts: filepath.Join(t.TempDir(), "mintyx", "known_hosts.json"),
		archs:      []string{"amd64", "arm64"},
	}
}

// syncBuffer lets a test read what a command still running in another goroutine has printed.
type syncBuffer struct {
	mu  sync.Mutex
	buf bytes.Buffer
}

func (b *syncBuffer) Write(p []byte) (int, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.Write(p)
}

func (b *syncBuffer) String() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.String()
}

func (h *harness) env(vars map[string]string, stdin string, stdout, stderr io.Writer) cliEnv {
	return cliEnv{
		stdin: strings.NewReader(stdin), stdout: stdout, stderr: stderr,
		getenv: func(k string) string { return vars[k] },
		payload: func(path string) (panelPayload, error) {
			if path != "" {
				return loadPayload(path)
			}
			archs := h.archs
			return panelPayload{archs: archs, binary: func(arch string) ([]byte, error) {
				if !slices.Contains(archs, arch) {
					return nil, fmt.Errorf("%w (linux/%s)", deploy.ErrNoPayload, arch)
				}
				return fakePanel, nil
			}}, nil
		},
		knownHosts: func() (string, error) { return h.knownHosts, nil },
	}
}

type ran struct {
	code           int
	stdout, stderr string
}

func (h *harness) run(vars map[string]string, stdin string, args ...string) ran {
	h.t.Helper()
	cmd, ok := lookupCommand(args[0])
	if !ok {
		h.t.Fatalf("no command %q", args[0])
	}
	ctx, cancel := context.WithTimeout(context.Background(), time.Minute)
	defer cancel()
	var stdout, stderr bytes.Buffer
	code := cmd(ctx, args[1:], h.env(vars, stdin, &stdout, &stderr))
	return ran{code: code, stdout: stdout.String(), stderr: stderr.String()}
}

// login is the flags that reach the fake VPS; the password comes from withPassword.
func (h *harness) login(more ...string) []string {
	return append([]string{"-host", "127.0.0.1", "-port", strconv.Itoa(h.vps.SSH.Port()), "-user", deploytest.User}, more...)
}

func (h *harness) cmd(name string, more ...string) []string {
	return append([]string{name}, h.login(more...)...)
}

var withPassword = map[string]string{envSSHPassword: deploytest.Password}

func with(vars map[string]string, k, v string) map[string]string {
	out := map[string]string{k: v}
	for key, val := range vars {
		if key != k {
			out[key] = val
		}
	}
	return out
}

// decodeLine requires stdout to be exactly one line of JSON.
func decodeLine[T any](t *testing.T, r ran) T {
	t.Helper()
	if strings.Count(r.stdout, "\n") != 1 || !strings.HasSuffix(r.stdout, "\n") {
		t.Fatalf("stdout is not one line of JSON: %q (stderr %q)", r.stdout, r.stderr)
	}
	var v T
	if err := json.Unmarshal([]byte(r.stdout), &v); err != nil {
		t.Fatalf("decode %q: %v", r.stdout, err)
	}
	return v
}

func expectFailure(t *testing.T, r ran, exit int, code string) *cliError {
	t.Helper()
	st := decodeLine[status](t, r)
	if r.code != exit || st.OK || st.Error == nil || st.Error.Code != code {
		t.Fatalf("exit %d, %+v; want exit %d with code %q (stderr %q)", r.code, st.Error, exit, code, r.stderr)
	}
	return st.Error
}

func noSecrets(t *testing.T, stderr string, secrets ...string) {
	t.Helper()
	for _, s := range secrets {
		if s != "" && strings.Contains(stderr, s) {
			t.Fatalf("stderr carries a secret: %q", stderr)
		}
	}
}

func TestDeployPrintsOneObjectAndIsSafeToRepeat(t *testing.T) {
	h := newHarness(t)
	r := h.run(withPassword, "", h.cmd("deploy", "-json", "-client-name", "phone", "-region", "JP")...)
	first := decodeLine[deployOut](t, r)
	if r.code != 0 || !first.OK || first.Error != nil {
		t.Fatalf("exit %d, %+v (stderr %q)", r.code, first.Error, r.stderr)
	}
	if !strings.HasPrefix(first.Link, "vless://") || !strings.Contains(first.Link, "security=reality") {
		t.Fatalf("link = %q, want a VLESS REALITY link", first.Link)
	}
	if first.AdminUser != deploy.AdminUser || len(first.AdminPassword) != 24 || first.Firewall != "none" || first.Arch != "amd64" {
		t.Fatalf("result = %+v", first)
	}
	srv := first.Server
	if srv == nil || !srv.FirstSeen || srv.Root || srv.User != deploytest.User || srv.Fingerprint != h.vps.SSH.HostKeyFingerprint() {
		t.Fatalf("server = %+v, want a first, non-root login with the VPS's fingerprint", srv)
	}
	if len(first.Steps) != len(deploy.Steps) {
		t.Fatalf("steps = %+v", first.Steps)
	}
	for _, s := range first.Steps {
		if s.Status != "done" {
			t.Fatalf("step %s is %q, want done", s.ID, s.Status)
		}
	}
	if !strings.Contains(r.stderr, "inspect: done (linux/amd64)") {
		t.Fatalf("stderr does not show progress: %q", r.stderr)
	}
	noSecrets(t, r.stderr, deploytest.Password, first.AdminPassword)

	t.Run("again: already deployed, account left alone", func(t *testing.T) {
		r := h.run(withPassword, "", h.cmd("deploy", "-json")...)
		again := decodeLine[deployOut](t, r)
		if r.code != 0 || !again.OK || !again.AlreadyDeployed || again.AdminPassword != "" || again.Link != "" || again.Server.FirstSeen {
			t.Fatalf("exit %d, %+v", r.code, again)
		}
		for _, s := range again.Steps[len(again.Steps)-3:] {
			if s.Status != "skipped" {
				t.Fatalf("step %s is %q, want skipped", s.ID, s.Status)
			}
		}
	})

	// As the docs say: only the password, not the visitor's name, and nobody new is added.
	t.Run("with the admin password: the same link again", func(t *testing.T) {
		vars := with(withPassword, envAdminPassword, first.AdminPassword)
		r := h.run(vars, "", h.cmd("deploy", "-json")...)
		again := decodeLine[deployOut](t, r)
		if r.code != 0 || !again.OK || again.AlreadyDeployed || again.Link != first.Link {
			t.Fatalf("exit %d, %+v; want the first link %q", r.code, again, first.Link)
		}
		noSecrets(t, r.stderr, first.AdminPassword)
		r = h.run(vars, "", h.cmd("deploy", "-json", "-client-name", "phone")...)
		if named := decodeLine[deployOut](t, r); named.Link != first.Link {
			t.Fatalf("by name: %q, want %q", named.Link, first.Link)
		}
	})
}

func TestAnotherAdminName(t *testing.T) {
	h := newHarness(t)
	r := h.run(withPassword, "", h.cmd("deploy", "-json", "-admin-user", "operator")...)
	first := decodeLine[deployOut](t, r)
	if r.code != 0 || first.AdminUser != "operator" || first.AdminPassword == "" {
		t.Fatalf("exit %d, %+v", r.code, first)
	}
	vars := with(withPassword, envAdminPassword, first.AdminPassword)

	r = h.run(vars, "", h.cmd("deploy", "-json")...)
	refused := decodeLine[deployOut](t, r)
	if r.code != exitFailed || refused.Error == nil || refused.Error.Code != "panel" || refused.Error.Field != envAdminPassword ||
		!strings.Contains(refused.Error.Hint, "-admin-user") || refused.AdminPassword != "" {
		t.Fatalf("as admin: exit %d, %+v / %+v; want refused, with a hint and no password echoed", r.code, refused, refused.Error)
	}

	r = h.run(vars, "", h.cmd("deploy", "-json", "-admin-user", "operator")...)
	if again := decodeLine[deployOut](t, r); r.code != 0 || again.Link != first.Link || again.AdminUser != "operator" {
		t.Fatalf("as operator: exit %d, %+v", r.code, again)
	}
	r = h.run(withPassword, "", h.cmd("reset-password", "-json")...)
	if reset := decodeLine[passwordOut](t, r); r.code != 0 || reset.AdminUser != "operator" {
		t.Fatalf("reset-password: exit %d, %+v; want the admin's own name", r.code, reset)
	}
}

// An agent that forgot to send the password must still be able to stop the command.
func TestSilentStdinDoesNotOutliveTheCommand(t *testing.T) {
	h := newHarness(t)
	silent, keepOpen := io.Pipe()
	defer keepOpen.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 200*time.Millisecond)
	defer cancel()
	var stdout, stderr bytes.Buffer
	env := h.env(nil, "", &stdout, &stderr)
	env.stdin = silent
	done := make(chan int, 1)
	go func() { done <- cmdCheck(ctx, h.login("-json", "-password-stdin"), env) }()
	select {
	case code := <-done:
		e := expectFailure(t, ran{code: code, stdout: stdout.String()}, exitFailed, "timeout")
		if e.Field != "password-stdin" {
			t.Fatalf("field = %q", e.Field)
		}
	case <-time.After(10 * time.Second):
		t.Fatal("still waiting for stdin after the command's time ran out")
	}
}

// The way back from a changed host key must act on the host key file the login used.
func TestForgetHostHintKeepsTheKnownHostsFile(t *testing.T) {
	h := newHarness(t)
	own := filepath.Join(t.TempDir(), "my servers", "fleet.json")
	port := strconv.Itoa(h.vps.SSH.Port())
	if r := h.run(withPassword, "", h.cmd("check", "-json", "-known-hosts", own)...); r.code != 0 {
		t.Fatalf("first check: exit %d", r.code)
	}
	h.vps.SSH.RotateHostKey()
	e := expectFailure(t, h.run(withPassword, "", h.cmd("check", "-json", "-known-hosts", own)...), exitFailed, "host_key_changed")
	want := "forget-host -host 127.0.0.1 -port " + port + " -known-hosts '" + own + "'"
	if !strings.Contains(e.Hint, want) {
		t.Fatalf("hint = %q, want it to contain %q", e.Hint, want)
	}
	if r := h.run(nil, "", "forget-host", "-json", "-host", "127.0.0.1", "-port", port, "-known-hosts", own); r.code != 0 {
		t.Fatalf("forget-host: exit %d", r.code)
	}
	if r := h.run(withPassword, "", h.cmd("check", "-json", "-known-hosts", own)...); r.code != 0 {
		t.Fatalf("check after forgetting: exit %d, %q", r.code, r.stdout)
	}
}

func TestShellArg(t *testing.T) {
	for in, want := range map[string]string{
		"192.0.2.1":            "192.0.2.1",
		"~/.ssh/id_ed25519":    "~/.ssh/id_ed25519",
		"/home/a b/fleet.json": "'/home/a b/fleet.json'",
		"it's":                 `'it'\''s'`,
		"":                     "''",
	} {
		if got := shellArg(in); got != want {
			t.Errorf("shellArg(%q) = %s, want %s", in, got, want)
		}
	}
}

func TestDeployForPeople(t *testing.T) {
	h := newHarness(t)
	r := h.run(withPassword, "", h.cmd("deploy")...)
	if r.code != 0 {
		t.Fatalf("exit %d, stderr %q", r.code, r.stderr)
	}
	for _, want := range []string{"Link      vless://", "Admin     admin\nPassword  ", "saved nowhere",
		"mintyx-deploy tunnel -host 127.0.0.1 -port " + strconv.Itoa(h.vps.SSH.Port()) + " -user " + deploytest.User} {
		if !strings.Contains(r.stdout, want) {
			t.Fatalf("stdout lacks %q:\n%s", want, r.stdout)
		}
	}
	noSecrets(t, r.stderr, deploytest.Password)

	r = h.run(withPassword, "", h.cmd("deploy")...)
	if r.code != 0 || !strings.Contains(r.stdout, "already set up") || !strings.Contains(r.stdout, "reset-password -host 127.0.0.1") {
		t.Fatalf("second run: exit %d\n%s", r.code, r.stdout)
	}
}

// A run that stops after the panel took its password must still hand the password over, and a
// rerun with it finishes the job.
func TestFailedDeployCarriesThePassword(t *testing.T) {
	h := newHarness(t)
	h.vps.Set(func(v *deploytest.VPS) { v.CoverSite = "" })
	r := h.run(withPassword, "", h.cmd("deploy", "-json")...)
	failed := decodeLine[deployOut](t, r)
	if r.code != exitFailed || failed.OK || failed.Error == nil || failed.Error.Code != "no_cover_site" {
		t.Fatalf("exit %d, %+v", r.code, failed.Error)
	}
	if len(failed.AdminPassword) != 24 || !strings.Contains(failed.Error.Hint, envAdminPassword) {
		t.Fatalf("failed run = %+v / %+v, want the password and a hint to pass it back", failed, failed.Error)
	}
	if line := failed.Steps[5]; line.ID != deploy.StepLine || line.Status != "failed" {
		t.Fatalf("line step = %+v, want failed", line)
	}

	h.vps.Set(func(v *deploytest.VPS) { v.CoverSite = "www.campus.example" })
	r = h.run(with(withPassword, envAdminPassword, failed.AdminPassword), "", h.cmd("deploy", "-json")...)
	done := decodeLine[deployOut](t, r)
	if r.code != 0 || !done.OK || done.AdminPassword != failed.AdminPassword || !strings.HasPrefix(done.Link, "vless://") {
		t.Fatalf("retry: exit %d, %+v", r.code, done)
	}
}

// Moving from 3x-ui: -no-line leaves an empty panel for mintyx import-3xui, succeeds, and keeps
// the output's shape, minus the line.
func TestDeployWithoutALine(t *testing.T) {
	h := newHarness(t)
	h.vps.Set(func(v *deploytest.VPS) { v.Firewall = "ufw" })
	r := h.run(withPassword, "", h.cmd("deploy", "-json", "--no-line", "-region", "jp")...)
	out := decodeLine[deployOut](t, r)
	if r.code != 0 || !out.OK || out.Error != nil {
		t.Fatalf("exit %d, %+v (stderr %q)", r.code, out.Error, r.stderr)
	}
	if !out.LineSkipped || out.AlreadyDeployed || out.Link != "" || out.LineName != "" || out.Port != 0 || out.Firewall != "" {
		t.Fatalf("result = %+v, want the line skipped and nothing about a line or firewall", out)
	}
	if out.AdminUser != deploy.AdminUser || len(out.AdminPassword) != 24 {
		t.Fatalf("admin = %q with a %d-character password", out.AdminUser, len(out.AdminPassword))
	}
	for _, s := range out.Steps {
		want := "done"
		if s.ID == deploy.StepLine || s.ID == deploy.StepFirewall {
			want = "skipped"
		}
		if s.Status != want {
			t.Fatalf("step %s is %q, want %s", s.ID, s.Status, want)
		}
	}
	var top map[string]json.RawMessage
	if err := json.Unmarshal([]byte(r.stdout), &top); err != nil {
		t.Fatal(err)
	}
	for _, key := range []string{"link", "lineName", "port", "firewall"} {
		if _, ok := top[key]; ok {
			t.Fatalf("stdout carries %q: %s", key, r.stdout)
		}
	}
	if string(top["lineSkipped"]) != "true" || slices.Contains(h.vps.RanNames(), "firewall") {
		t.Fatalf("stdout %s, scripts run %v; want lineSkipped and no firewall script", r.stdout, h.vps.RanNames())
	}
	noSecrets(t, r.stderr, deploytest.Password, out.AdminPassword)

	t.Run("resumed, for people", func(t *testing.T) {
		r := h.run(with(withPassword, envAdminPassword, out.AdminPassword), "", h.cmd("deploy", "-no-line")...)
		if r.code != 0 {
			t.Fatalf("exit %d, stderr %q", r.code, r.stderr)
		}
		for _, want := range []string{"Line      none", "Admin     admin\nPassword  " + out.AdminPassword, "mintyx-deploy tunnel -host 127.0.0.1",
			"  sudo mintyx import-3xui -db /etc/x-ui/x-ui.db -data /var/lib/mintyx\n",
			"sudo mintyx import-3xui -db /etc/x-ui/x-ui.db -data /var/lib/mintyx -apply && sudo systemctl stop x-ui && sudo systemctl restart mintyx",
			"docs/import-3xui.md"} {
			if !strings.Contains(r.stdout, want) {
				t.Fatalf("stdout lacks %q:\n%s", want, r.stdout)
			}
		}
		if strings.Contains(r.stdout, "Link") || strings.Contains(r.stdout, "Firewall") {
			t.Fatalf("stdout talks of a link or firewall:\n%s", r.stdout)
		}
		if !strings.Contains(r.stderr, "line: skipped") || !strings.Contains(r.stderr, "firewall: skipped") || slices.Contains(h.vps.RanNames(), "firewall") {
			t.Fatalf("stderr %q, scripts run %v; want the line and firewall skipped again", r.stderr, h.vps.RanNames())
		}
	})
}

func TestDeployNoLineIgnoresFirstLineOptions(t *testing.T) {
	h := newHarness(t)
	options := []string{"-region", "not-a-region", "-client-name", strings.Repeat("x", maxClientName+1)}
	for i := 0; i < len(options); i += 2 {
		flag := options[i]
		err := expectFailure(t, h.run(withPassword, "", h.cmd("deploy", "-json", flag, options[i+1])...), 2, "usage")
		if err.Field != strings.TrimPrefix(flag, "-") {
			t.Fatalf("invalid %s returned field %q", flag, err.Field)
		}
	}
	r := h.run(withPassword, "", h.cmd("deploy", append([]string{"-json", "-no-line"}, options...)...)...)
	out := decodeLine[deployOut](t, r)
	if r.code != 0 || !out.OK || !out.LineSkipped {
		t.Fatalf("deploy -no-line: exit %d, want success with the line skipped (error %v)", r.code, out.Error)
	}
}

func TestFailuresHaveCodes(t *testing.T) {
	h := newHarness(t)
	port := strconv.Itoa(h.vps.SSH.Port())

	t.Run("wrong password", func(t *testing.T) {
		expectFailure(t, h.run(map[string]string{envSSHPassword: "nope"}, "", h.cmd("check", "-json")...), exitFailed, "auth")
	})
	t.Run("nothing to log in with", func(t *testing.T) {
		e := expectFailure(t, h.run(nil, "", h.cmd("check", "-json")...), exitUsage, "usage")
		if e.Field != envSSHPassword {
			t.Fatalf("field = %q", e.Field)
		}
	})
	for _, tt := range []struct {
		name  string
		args  []string
		field string
	}{
		{"no host", []string{"deploy", "-json"}, "host"},
		{"user in the host", []string{"deploy", "-json", "-host", "root@192.0.2.1"}, "host"},
		{"port out of range", []string{"deploy", "-json", "-host", "192.0.2.1", "-port", "70000"}, "port"},
		{"unknown region", h.cmd("deploy", "-json", "-region", "mars"), "region"},
		{"long visitor name", h.cmd("deploy", "-json", "-client-name", strings.Repeat("名", 65)), "client-name"},
		{"relative geo directory", h.cmd("deploy", "-json", "-geo-dir", "geo"), "geo-dir"},
		{"missing key file", h.cmd("deploy", "-json", "-key", filepath.Join(t.TempDir(), "absent")), "key"},
	} {
		t.Run(tt.name, func(t *testing.T) {
			e := expectFailure(t, h.run(withPassword, "", tt.args...), exitUsage, "usage")
			if e.Field != tt.field {
				t.Fatalf("field = %q, want %q", e.Field, tt.field)
			}
		})
	}
	t.Run("malformed command lines answer in JSON too", func(t *testing.T) {
		expectFailure(t, h.run(withPassword, "", "deploy", "-nope", "-json"), exitUsage, "usage")
		expectFailure(t, h.run(withPassword, "", "check", "-json", "-host", "192.0.2.1", "extra"), exitUsage, "usage")
		if r := h.run(nil, "", "deploy", "-h"); r.code != 0 || !strings.Contains(r.stderr, "Usage: mintyx-deploy deploy") {
			t.Fatalf("-h: exit %d, stderr %q", r.code, r.stderr)
		}
	})
	t.Run("cannot become root", func(t *testing.T) {
		h.vps.Set(func(v *deploytest.VPS) { v.SudoPassword = "" })
		defer h.vps.Set(func(v *deploytest.VPS) { v.SudoPassword = deploytest.Password })
		expectFailure(t, h.run(withPassword, "", h.cmd("deploy", "-json")...), exitFailed, "needs_root")
	})
	t.Run("no panel inside: stops before logging in", func(t *testing.T) {
		h.archs = nil
		defer func() { h.archs = []string{"amd64", "arm64"} }()
		r := h.run(withPassword, "", h.cmd("deploy", "-json")...)
		expectFailure(t, r, exitFailed, "no_payload")
		if strings.Contains(r.stderr, "connecting") {
			t.Fatalf("it connected anyway: %q", r.stderr)
		}
		// A command line that is wrong as well is reported as that first.
		expectFailure(t, h.run(withPassword, "", "deploy", "-json"), exitUsage, "usage")
	})
	t.Run("key needs a passphrase", func(t *testing.T) {
		_, priv, _ := ed25519.GenerateKey(rand.Reader)
		block, err := ssh.MarshalPrivateKeyWithPassphrase(priv, "", []byte("secret"))
		if err != nil {
			t.Fatal(err)
		}
		path := filepath.Join(t.TempDir(), "id_ed25519")
		if err := os.WriteFile(path, pem.EncodeToMemory(block), 0o600); err != nil {
			t.Fatal(err)
		}
		e := expectFailure(t, h.run(nil, "", h.cmd("check", "-json", "-key", path)...), exitFailed, "passphrase_required")
		if e.Field != envSSHPassphrase {
			t.Fatalf("field = %q", e.Field)
		}
	})

	t.Run("host key changed, then forgotten", func(t *testing.T) {
		if r := h.run(withPassword, "", h.cmd("check", "-json")...); r.code != 0 {
			t.Fatalf("first check: exit %d, %q", r.code, r.stdout)
		}
		known := h.vps.SSH.HostKeyFingerprint()
		h.vps.SSH.RotateHostKey()
		e := expectFailure(t, h.run(withPassword, "", h.cmd("deploy", "-json")...), exitFailed, "host_key_changed")
		if e.Known != known || e.Presented != h.vps.SSH.HostKeyFingerprint() || !strings.Contains(e.Hint, "forget-host -host 127.0.0.1 -port "+port) {
			t.Fatalf("error = %+v", e)
		}
		if got := h.vps.RanNames(); slices.Contains(got, "service") {
			t.Fatalf("something ran on a server with a changed key: %v", got)
		}

		r := h.run(nil, "", "forget-host", "-host", "127.0.0.1", "-port", port, "-json")
		forgot := decodeLine[forgetOut](t, r)
		if r.code != 0 || !forgot.OK || forgot.Forgot != "127.0.0.1:"+port {
			t.Fatalf("forget-host: exit %d, %+v", r.code, forgot)
		}
		r = h.run(withPassword, "", h.cmd("check", "-json")...)
		if c := decodeLine[checkOut](t, r); r.code != 0 || !c.Server.FirstSeen || c.Server.Fingerprint != h.vps.SSH.HostKeyFingerprint() {
			t.Fatalf("check after forgetting: exit %d, %+v", r.code, c.Server)
		}
	})
}

func TestCheckChangesNothing(t *testing.T) {
	h := newHarness(t)
	r := h.run(withPassword, "", h.cmd("check", "-json")...)
	c := decodeLine[checkOut](t, r)
	if r.code != 0 || !c.OK || c.OS != "Linux" || c.Machine != "x86_64" || c.Arch != "amd64" || c.Systemd == nil || !*c.Systemd || c.SSHDPasswords != "on" {
		t.Fatalf("exit %d, %+v (stderr %q)", r.code, c, r.stderr)
	}
	if !slices.Equal(c.Payload, []string{"amd64", "arm64"}) {
		t.Fatalf("payload = %v", c.Payload)
	}
	for _, name := range h.vps.RanNames() {
		if name != "inspect" && name != "sshd-settings" {
			t.Fatalf("check ran %q; scripts run = %v", name, h.vps.RanNames())
		}
	}
	if h.vps.Uploads() != 0 {
		t.Fatal("check uploaded something")
	}

	h.vps.Set(func(v *deploytest.VPS) { v.Machine = "armv7l" })
	r = h.run(withPassword, "", h.cmd("check", "-json")...)
	expectFailure(t, r, exitFailed, "unsupported")
	if c := decodeLine[checkOut](t, r); c.Machine != "armv7l" || c.Arch != "" {
		t.Fatalf("unsupported check = %+v, want the machine reported", c)
	}

	h.vps.Set(func(v *deploytest.VPS) { v.Machine = "x86_64" })
	h.archs = []string{"arm64"}
	expectFailure(t, h.run(withPassword, "", h.cmd("check", "-json")...), exitFailed, "no_payload")
}

func TestOtherWaysToLogIn(t *testing.T) {
	h := newHarness(t)
	t.Run("password on stdin", func(t *testing.T) {
		if r := h.run(nil, deploytest.Password+"\r\n", h.cmd("check", "-json", "-password-stdin")...); r.code != 0 {
			t.Fatalf("exit %d, %q", r.code, r.stdout)
		}
		e := expectFailure(t, h.run(withPassword, "", h.cmd("check", "-json", "-password-stdin")...), exitUsage, "usage")
		if e.Field != "password-stdin" {
			t.Fatalf("field = %q", e.Field)
		}
	})
	t.Run("private key", func(t *testing.T) {
		pub, priv, _ := ed25519.GenerateKey(rand.Reader)
		sshPub, _ := ssh.NewPublicKey(pub)
		h.vps.SSH.AuthorizeKey(deploytest.User, sshPub)
		h.vps.Set(func(v *deploytest.VPS) { v.SudoNoPassword = true })
		block, err := ssh.MarshalPrivateKey(priv, "")
		if err != nil {
			t.Fatal(err)
		}
		path := filepath.Join(t.TempDir(), "id_ed25519")
		if err := os.WriteFile(path, pem.EncodeToMemory(block), 0o600); err != nil {
			t.Fatal(err)
		}
		if r := h.run(nil, "", h.cmd("check", "-json", "-key", path)...); r.code != 0 {
			t.Fatalf("exit %d, %q", r.code, r.stdout)
		}
	})
}

func TestResetPassword(t *testing.T) {
	h := newHarness(t)
	expectFailure(t, h.run(withPassword, "", h.cmd("reset-password", "-json")...), exitFailed, "not_deployed")

	first := decodeLine[deployOut](t, h.run(withPassword, "", h.cmd("deploy", "-json")...))
	r := h.run(withPassword, "", h.cmd("reset-password", "-json")...)
	reset := decodeLine[passwordOut](t, r)
	if r.code != 0 || !reset.OK || reset.AdminUser != deploy.AdminUser || reset.AdminPassword == "" || reset.AdminPassword == first.AdminPassword {
		t.Fatalf("exit %d, %+v", r.code, reset)
	}
	noSecrets(t, r.stderr, reset.AdminPassword)

	expectFailure(t, h.run(with(withPassword, envAdminPassword, first.AdminPassword), "", h.cmd("deploy", "-json")...), exitFailed, "panel")
	r = h.run(with(withPassword, envAdminPassword, reset.AdminPassword), "", h.cmd("deploy", "-json")...)
	if out := decodeLine[deployOut](t, r); r.code != 0 || out.Link != first.Link {
		t.Fatalf("deploy with the new password: exit %d, %+v", r.code, out)
	}

	r = h.run(withPassword, "", h.cmd("reset-password")...)
	if r.code != 0 || !strings.HasPrefix(r.stdout, "username: admin\npassword: ") {
		t.Fatalf("for people: exit %d, %q", r.code, r.stdout)
	}
}

// startTunnel runs the tunnel command until ctx ends and returns its first line of output.
func startTunnel(t *testing.T, h *harness, ctx context.Context) (tunnelOut, *syncBuffer, chan int) {
	t.Helper()
	var stdout, stderr syncBuffer
	exit := make(chan int, 1)
	go func() { exit <- cmdTunnel(ctx, h.login("-json"), h.env(withPassword, "", &stdout, &stderr)) }()
	deadline := time.Now().Add(20 * time.Second)
	for !strings.Contains(stdout.String(), "\n") {
		if time.Now().After(deadline) {
			t.Fatalf("no tunnel address; stderr %q", stderr.String())
		}
		time.Sleep(10 * time.Millisecond)
	}
	line, _, _ := strings.Cut(stdout.String(), "\n")
	var out tunnelOut
	if err := json.Unmarshal([]byte(line), &out); err != nil || !out.OK {
		t.Fatalf("tunnel said %q (%v)", line, err)
	}
	return out, &stdout, exit
}

func TestTunnel(t *testing.T) {
	h := newHarness(t)
	if r := h.run(withPassword, "", h.cmd("deploy", "-json")...); r.code != 0 {
		t.Fatalf("deploy: exit %d", r.code)
	}

	ctx, cancel := context.WithCancel(context.Background())
	out, _, exit := startTunnel(t, h, ctx)
	client := &http.Client{Transport: &http.Transport{Proxy: nil, DisableKeepAlives: true}, Timeout: 10 * time.Second}
	resp, err := client.Get(out.URL + "api/session")
	if err != nil {
		t.Fatal(err)
	}
	resp.Body.Close()
	if resp.StatusCode != http.StatusOK || !strings.HasPrefix(out.URL, "http://127.0.0.1:") {
		t.Fatalf("panel through %s answered %d", out.URL, resp.StatusCode)
	}
	cancel()
	select {
	case code := <-exit:
		if code != 0 {
			t.Fatalf("stopped tunnel exited %d", code)
		}
	case <-time.After(10 * time.Second):
		t.Fatal("the tunnel did not stop")
	}

	t.Run("a dropped connection ends it with an error", func(t *testing.T) {
		ctx, cancel := context.WithCancel(context.Background())
		defer cancel()
		_, stdout, exit := startTunnel(t, h, ctx)
		h.vps.SSH.Close()
		select {
		case code := <-exit:
			lines := strings.Split(strings.TrimSpace(stdout.String()), "\n")
			var last status
			if code != exitFailed || len(lines) != 2 || json.Unmarshal([]byte(lines[1]), &last) != nil || last.Error == nil || last.Error.Code != "disconnected" {
				t.Fatalf("exit %d, stdout %q", code, stdout.String())
			}
		case <-time.After(10 * time.Second):
			t.Fatal("the tunnel outlived its connection")
		}
	})
}

func TestVersionAndHelp(t *testing.T) {
	h := newHarness(t)
	r := h.run(nil, "", "version", "-json")
	v := decodeLine[versionOut](t, r)
	if r.code != 0 || !v.OK || v.Version != version || !slices.Equal(v.Payload, h.archs) {
		t.Fatalf("version: exit %d, %+v", r.code, v)
	}
	if r := h.run(nil, "", "help"); r.code != 0 || !strings.Contains(r.stdout, "Commands:") || !strings.Contains(r.stdout, envSSHPassword) {
		t.Fatalf("help: exit %d, %q", r.code, r.stdout)
	}
	if _, ok := lookupCommand("-no-browser"); ok {
		t.Fatal("a page flag was taken for a command")
	}
}

func TestWantsJSON(t *testing.T) {
	for args, want := range map[string]bool{
		"-json":                   true,
		"--json":                  true,
		"-json=false":             false,
		"-host x -json=1":         true,
		"-host x":                 false,
		"-- -json":                false,
		"-client-name json -port": false,
	} {
		if got := wantsJSON(strings.Fields(args)); got != want {
			t.Errorf("wantsJSON(%q) = %v, want %v", args, got, want)
		}
	}
}
