package hostapps

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"
)

const (
	kiraHome = "/home/hermes"
	opsHome  = "/home/opsbot"
	kiraBin  = kiraHome + "/.local/bin/hermes"
	opsBin   = opsHome + "/.local/bin/hermes"
)

// hermesHost is a server where two accounts each installed Hermes Agent for themselves and run
// its gateway as a system service, as an administrator sets one up by hand.
func hermesHost(t *testing.T) (*fakeHost, *Manager) {
	t.Helper()
	h := newFakeHost()
	h.root = t.TempDir()
	uid, gid := os.Getuid(), os.Getgid()
	h.accounts = []Account{
		{Name: "hermes", UID: uid, GID: gid, Home: kiraHome},
		{Name: "opsbot", UID: uid, GID: gid, Home: opsHome},
		{Name: "ops", UID: uid, GID: gid, Home: "/home/ops"},
	}
	for _, home := range []string{kiraHome, opsHome} {
		h.links[home+"/.local/bin/hermes"] = home + "/.hermes/hermes-agent/.hermes/bin/hermes"
		h.programs[home+"/.hermes/hermes-agent/.hermes/bin/hermes"] = "Hermes Agent v0.21.5 (2026.9.24)\nPython: 3.14.0\n"
	}
	put(t, h, kiraHome+"/.hermes/config.yaml", "_config_version: 57\nmodel:\n  default: grok-4.7\n  provider: xai-oauth\nterminal:\n  backend: local\n")
	put(t, h, kiraHome+"/.hermes/SOUL.md", "You are Kira.\n")
	put(t, h, opsHome+"/.hermes/config.yaml", "model: gemini-3.5-pro\n")
	put(t, h, opsHome+"/.hermes/ESTOP", `{"engaged_at": "2026-12-19T08:00:00.123456+00:00", "reason": "disk is full"}`+"\n")
	put(t, h, "/etc/systemd/system/hermes-gateway.service", `[Unit]
Description=Hermes Agent Gateway
[Service]
User=hermes
ExecStart="/home/hermes/.hermes/hermes-agent/.hermes/bin/hermes" "gateway" "run"
ExecStop=-"/home/hermes/.hermes/hermes-agent/.hermes/bin/hermes" "--run-module" "gateway.systemd_stop_mark"
`)
	put(t, h, "/etc/systemd/system/opsbot-gateway.service", `[Service]
# resource caps
User=opsbot
ExecStart=/home/opsbot/.hermes/hermes-agent/.hermes/bin/hermes \
  gateway run
`)
	// Runs as hermes but is no gateway.
	put(t, h, "/etc/systemd/system/buttplug-bridge.service", "[Service]\nUser=hermes\nExecStart=/usr/bin/socat UNIX-LISTEN:/run/b.sock TCP:127.0.0.1:12345\n")
	// Starts the hermes account's program, but as root: not that account's gateway.
	put(t, h, "/etc/systemd/system/stray.service", "[Service]\nExecStart=/home/hermes/.local/bin/hermes gateway run\n")
	put(t, h, "/etc/systemd/system/hermes@.service", "[Service]\nUser=%i\nExecStart=/home/%i/.local/bin/hermes gateway run\n")
	if err := os.Symlink("/dev/null", filepath.Join(h.root, "/etc/systemd/system/masked.service")); err != nil {
		t.Fatal(err)
	}
	h.units["hermes-gateway.service"] = map[string]string{"Description": "Hermes Agent Gateway", "ActiveState": "active", "UnitFileState": "enabled", "ActiveEnterTimestamp": "@1797576033"}
	h.units["opsbot-gateway.service"] = map[string]string{"Description": "Hermes ops bot", "ActiveState": "failed", "UnitFileState": "disabled", "ActiveEnterTimestamp": "@1797576033"}
	return h, newManager(h)
}

func put(t *testing.T, h *fakeHost, name, text string) {
	t.Helper()
	p := filepath.Join(h.root, name)
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(p, []byte(text), 0o600); err != nil {
		t.Fatal(err)
	}
}

// An account's own copy shows as its own, asked for its version as that account, and does not
// count as the panel's install, which it could not remove.
func TestOtherAccountsCopiesAreTheirOwn(t *testing.T) {
	h, m := hermesHost(t)
	st := stateOf(t, m, HermesID)
	if st.Installed {
		t.Fatalf("an account's copy counted as root's: %+v", st)
	}
	want := []Copy{{Account: "hermes", Path: kiraBin, Version: "0.21.5"}, {Account: "opsbot", Path: opsBin, Version: "0.21.5"}}
	if !slices.Equal(st.Others, want) {
		t.Fatalf("others = %+v, want %+v", st.Others, want)
	}
	if c := stateOf(t, m, "claude-code"); len(c.Others) != 0 {
		t.Fatalf("claude-code others = %+v", c.Others)
	}
	for _, line := range h.asRan {
		if strings.Contains(line, kiraBin) && !strings.HasPrefix(line, "runuser -u hermes -- env -i HOME=/home/hermes USER=hermes LOGNAME=hermes PATH=/home/hermes/.local/bin:") {
			t.Fatalf("ran the hermes account's program as someone else: %s", line)
		}
	}
	if err := m.Begin(context.Background(), HermesID, ActionRemove, nil, nil); !errors.Is(err, ErrState) {
		t.Fatalf("removing an account's copy: %v", err)
	}
}

func TestHermesAgents(t *testing.T) {
	_, m := hermesHost(t)
	got, err := m.HermesAgents(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if len(got) != 2 {
		t.Fatalf("agents = %+v", got)
	}
	kira, ops := got[0], got[1]
	since := time.Unix(1797576033, 0).UTC()
	wantKira := Hermes{
		Account: "hermes", Home: kiraHome + "/.hermes", Version: "0.21.5", Model: "grok-4.7", Provider: "xai-oauth", Soul: true,
		Gateways: []Gateway{{Unit: "hermes-gateway.service", Description: "Hermes Agent Gateway", Status: ServiceRunning, Enabled: true, Since: since}},
	}
	if !equalHermes(kira, wantKira) {
		t.Fatalf("hermes = %+v\nwant %+v", kira, wantKira)
	}
	pausedAt := time.Date(2026, 12, 19, 8, 0, 0, 123456000, time.UTC)
	wantOps := Hermes{
		Account: "opsbot", Home: opsHome + "/.hermes", Version: "0.21.5", Model: "gemini-3.5-pro",
		Paused: true, PauseReason: "disk is full", PausedAt: pausedAt,
		Gateways: []Gateway{{Unit: "opsbot-gateway.service", Description: "Hermes ops bot", Status: ServiceFailed}},
	}
	if !equalHermes(ops, wantOps) {
		t.Fatalf("opsbot = %+v\nwant %+v", ops, wantOps)
	}
}

func equalHermes(a, b Hermes) bool {
	if !a.PausedAt.Equal(b.PausedAt) || len(a.Gateways) != len(b.Gateways) {
		return false
	}
	for i := range a.Gateways {
		if !a.Gateways[i].Since.Equal(b.Gateways[i].Since) {
			return false
		}
		a.Gateways[i].Since, b.Gateways[i].Since = time.Time{}, time.Time{}
	}
	a.PausedAt, b.PausedAt = time.Time{}, time.Time{}
	return slices.Equal(a.Gateways, b.Gateways) && a.Account == b.Account && a.Home == b.Home && a.Version == b.Version &&
		a.Model == b.Model && a.Provider == b.Provider && a.Paused == b.Paused && a.PauseReason == b.PauseReason && a.Soul == b.Soul
}

// Root's own install comes first, and a gateway without User= is root's.
func TestRootsHermesAndItsGateway(t *testing.T) {
	h, m := hermesHost(t)
	h.links["/usr/local/bin/hermes"] = "/root/.local/bin/hermes"
	h.links["/root/.local/bin/hermes"] = "/root/.hermes/hermes-agent/.hermes/bin/hermes"
	h.programs["/root/.hermes/hermes-agent/.hermes/bin/hermes"] = "Hermes Agent v0.22.0\n"
	put(t, h, "/root/.hermes/config.yaml", "model: {default: claude-opus-5-5, provider: anthropic}\n")
	put(t, h, "/etc/systemd/system/hermes-root.service", "[Service]\nExecStart=/usr/local/bin/hermes gateway run\n")
	h.units["hermes-root.service"] = map[string]string{"ActiveState": "inactive", "UnitFileState": "enabled"}

	got, err := m.HermesAgents(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if len(got) != 3 || got[0].Account != "root" || got[0].Home != "/root/.hermes" || got[0].Model != "claude-opus-5-5" || got[0].Version != "0.22.0" {
		t.Fatalf("agents = %+v", got)
	}
	if g := got[0].Gateways; len(g) != 1 || g[0].Unit != "hermes-root.service" || g[0].Status != ServiceStopped || !g[0].Enabled || !g[0].Since.IsZero() {
		t.Fatalf("root's gateways = %+v", g)
	}
	if g := got[1].Gateways; len(g) != 1 || g[0].Unit != "hermes-gateway.service" {
		t.Fatalf("the stray root service went to the hermes account: %+v", g)
	}
}

func TestHermesOnSystemdWithoutUnixTimestamps(t *testing.T) {
	h, m := hermesHost(t)
	h.oldSystemd = true
	got, err := m.HermesAgents(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if g := got[0].Gateways[0]; g.Status != ServiceRunning || !g.Since.IsZero() {
		t.Fatalf("gateway = %+v", g)
	}
}

func TestHermesUnsupportedHost(t *testing.T) {
	h, _ := hermesHost(t)
	m := New(Options{Exec: h.exec, FileID: h.fileID, Unsupported: func() string { return ReasonRoot }, Accounts: func() []Account { return h.accounts }, FSRoot: h.root})
	if _, err := m.HermesAgents(context.Background()); !errors.Is(err, ErrUnsupported) {
		t.Fatalf("err = %v", err)
	}
}

// Hermes is changed through its own commands, run as its account with its HERMES_HOME.
func TestHermesCommandsRunAsTheAccount(t *testing.T) {
	h, m := hermesHost(t)
	ctx := context.Background()
	h.makers["as hermes: "+kiraBin+" pause --reason update tonight"] = func(*fakeHost) {
		put(t, h, kiraHome+"/.hermes/ESTOP", "")
	}
	if err := m.PauseHermes(ctx, "hermes", "  update tonight "); err != nil {
		t.Fatal(err)
	}
	if a, err := m.HermesAgent(ctx, "hermes"); err != nil || !a.Paused || a.PauseReason != "" {
		t.Fatalf("after pause: %+v, %v", a, err)
	}
	if err := m.PauseHermes(ctx, "opsbot", ""); err != nil {
		t.Fatal(err)
	}
	if err := m.ResumeHermes(ctx, "opsbot"); err != nil {
		t.Fatal(err)
	}
	if err := m.SetHermesModel(ctx, "hermes", "grok-4.7-fast"); err != nil {
		t.Fatal(err)
	}
	want := []string{
		"as hermes: " + kiraBin + " pause --reason update tonight",
		"as opsbot: " + opsBin + " pause",
		"as opsbot: " + opsBin + " resume",
		"as hermes: " + kiraBin + " config set model.default grok-4.7-fast",
	}
	if got := h.commands(); !slices.Equal(got, want) {
		t.Fatalf("ran\n%q\nwant\n%q", got, want)
	}
	last := h.asRan[len(h.asRan)-1]
	if !strings.Contains(last, " HERMES_HOME=/home/hermes/.hermes "+kiraBin+" config") {
		t.Fatalf("not given its HERMES_HOME: %s", last)
	}
}

func TestHermesRefusesBeforeRunningAnything(t *testing.T) {
	h, m := hermesHost(t)
	ctx := context.Background()
	var inv *InvalidError
	for _, tc := range []struct {
		name string
		err  error
	}{
		{"reason on two lines", m.PauseHermes(ctx, "hermes", "one\ntwo")},
		{"reason too long", m.PauseHermes(ctx, "hermes", strings.Repeat("长", 201))},
		{"model like an option", m.SetHermesModel(ctx, "hermes", "--force")},
		{"model with a space", m.SetHermesModel(ctx, "hermes", "grok 4")},
		{"empty model", m.SetHermesModel(ctx, "hermes", " ")},
		{"soul not UTF-8", m.SetHermesSoul(ctx, "hermes", "\xff")},
		{"soul too long", m.SetHermesSoul(ctx, "hermes", strings.Repeat("a", MaxSoul+1))},
	} {
		if !errors.As(tc.err, &inv) {
			t.Errorf("%s: err = %v", tc.name, tc.err)
		}
	}
	for _, err := range []error{
		m.PauseHermes(ctx, "ops", ""), // an account without Hermes
		m.ResumeHermes(ctx, "root"),
		m.SetHermesModel(ctx, "nobody", "x"),
	} {
		if !errors.Is(err, ErrUnknownAgent) {
			t.Errorf("err = %v", err)
		}
	}
	if got := h.commands(); len(got) != 0 {
		t.Fatalf("ran %q", got)
	}
}

func TestHermesCommandFailureSaysWhy(t *testing.T) {
	h, m := hermesHost(t)
	h.agentFail["as hermes: "+kiraBin+" config set model.default nope"] = strings.Repeat("x", 700) + "\nUnknown model 'nope' for provider xai-oauth\n"
	err := m.SetHermesModel(context.Background(), "hermes", "nope")
	var ae *AgentError
	if !errors.As(err, &ae) || ae.Command != "config" || ae.Output != "Unknown model 'nope' for provider xai-oauth" {
		t.Fatalf("err = %#v", err)
	}
}

func TestHermesSoul(t *testing.T) {
	h, m := hermesHost(t)
	ctx := context.Background()
	text, exists, err := m.HermesSoul(ctx, "hermes")
	if err != nil || !exists || text != "You are Kira.\n" {
		t.Fatalf("soul = %q %v %v", text, exists, err)
	}
	if text, exists, err := m.HermesSoul(ctx, "opsbot"); err != nil || exists || text != "" {
		t.Fatalf("missing soul = %q %v %v", text, exists, err)
	}

	// A persona someone made read-only for the agent stays so.
	soul := filepath.Join(h.root, kiraHome, ".hermes/SOUL.md")
	if err := os.Chmod(soul, 0o444); err != nil {
		t.Fatal(err)
	}
	if err := m.SetHermesSoul(ctx, "hermes", "你是 Kira。\n"); err != nil {
		t.Fatal(err)
	}
	if b, _ := os.ReadFile(soul); string(b) != "你是 Kira。\n" {
		t.Fatalf("soul = %q", b)
	}
	if fi, _ := os.Stat(soul); fi.Mode().Perm() != 0o444 {
		t.Fatalf("mode = %v", fi.Mode())
	}
	if err := m.SetHermesSoul(ctx, "opsbot", "New.\n"); err != nil {
		t.Fatal(err)
	}
	if fi, err := os.Stat(filepath.Join(h.root, opsHome, ".hermes/SOUL.md")); err != nil || fi.Mode().Perm() != 0o600 {
		t.Fatalf("new soul: %v %v", fi, err)
	}
	leftovers, _ := filepath.Glob(filepath.Join(h.root, "/home/*/.hermes/.SOUL.md.*"))
	if len(leftovers) != 0 {
		t.Fatalf("left %q", leftovers)
	}
}

// The account owns its home and could plant links there to have root write elsewhere.
func TestHermesSoulStaysInTheAccountsHome(t *testing.T) {
	h, m := hermesHost(t)
	ctx := context.Background()
	outside := filepath.Join(h.root, "etc/target")
	put(t, h, "etc/target", "root's\n")

	soul := filepath.Join(h.root, kiraHome, ".hermes/SOUL.md")
	os.Remove(soul)
	if err := os.Symlink(outside, soul); err != nil {
		t.Fatal(err)
	}
	if err := m.SetHermesSoul(ctx, "hermes", "owned\n"); !errors.Is(err, ErrState) {
		t.Fatalf("write through a link: %v", err)
	}
	if _, _, err := m.HermesSoul(ctx, "hermes"); err == nil {
		t.Fatal("read through a link out of the home")
	}

	dir := filepath.Join(h.root, opsHome, ".hermes")
	if err := os.Rename(dir, dir+".real"); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(filepath.Join(h.root, "etc"), dir); err != nil {
		t.Fatal(err)
	}
	if err := m.SetHermesSoul(ctx, "opsbot", "owned\n"); err == nil {
		t.Fatal("wrote through a linked HERMES_HOME")
	}
	if _, err := os.Stat(filepath.Join(h.root, "etc/SOUL.md")); err == nil {
		t.Fatal("a SOUL.md landed outside the home")
	}
	if b, _ := os.ReadFile(outside); string(b) != "root's\n" {
		t.Fatalf("target = %q", b)
	}
}

func TestGatewayActions(t *testing.T) {
	h, m := hermesHost(t)
	ctx := context.Background()
	var finished Job
	if err := m.BeginGateway(ctx, "opsbot", "opsbot-gateway.service", ActionStart, nil, func(j Job) { finished = j }); err != nil {
		t.Fatal(err)
	}
	m.Wait()
	if finished.State != JobDone || finished.App != HermesID || finished.Action != ActionStart || finished.Target != "opsbot-gateway.service" {
		t.Fatalf("job = %+v", finished)
	}
	for _, action := range []string{ActionStop, ActionRestart} {
		if err := m.BeginGateway(ctx, "hermes", "hermes-gateway.service", action, nil, nil); err != nil {
			t.Fatal(err)
		}
		m.Wait()
	}
	want := []string{
		"systemctl enable --now opsbot-gateway.service",
		"systemctl disable --now hermes-gateway.service",
		"systemctl restart hermes-gateway.service",
	}
	if got := h.commands(); !slices.Equal(got, want) {
		t.Fatalf("ran %q, want %q", got, want)
	}
	for _, tc := range []struct {
		account, unit, action string
		want                  error
	}{
		{"hermes", "opsbot-gateway.service", ActionStop, ErrUnknownGateway},
		{"hermes", "buttplug-bridge.service", ActionStop, ErrUnknownGateway},
		{"hermes", "../../etc/passwd", ActionStop, ErrUnknownGateway},
		{"hermes", "hermes-gateway.service", ActionRemove, ErrUnknownVerb},
		{"ops", "hermes-gateway.service", ActionStop, ErrUnknownAgent},
	} {
		if err := m.BeginGateway(ctx, tc.account, tc.unit, tc.action, nil, nil); !errors.Is(err, tc.want) {
			t.Errorf("%+v: err = %v", tc, err)
		}
	}
}

func TestGatewayLog(t *testing.T) {
	h, m := hermesHost(t)
	h.journal["hermes-gateway.service"] = "2026-12-19T16:05:47+00:00 host hermes[1]: started\n" + strings.Repeat("y", 500) + "\n"
	lines, err := m.GatewayLog(context.Background(), "hermes", "hermes-gateway.service")
	if err != nil {
		t.Fatal(err)
	}
	if len(lines) != 2 || lines[0] != "2026-12-19T16:05:47+00:00 host hermes[1]: started" || len(lines[1]) != maxLineLen+len("…") {
		t.Fatalf("lines = %q", lines)
	}
	if _, err := m.GatewayLog(context.Background(), "opsbot", "hermes-gateway.service"); !errors.Is(err, ErrUnknownGateway) {
		t.Fatalf("err = %v", err)
	}
}

func TestSplitExec(t *testing.T) {
	for _, tc := range []struct {
		in   string
		want []string
	}{
		{`/usr/bin/hermes gateway run`, []string{"/usr/bin/hermes", "gateway", "run"}},
		{`"/home/a b/hermes" "gateway" 'run'`, []string{"/home/a b/hermes", "gateway", "run"}},
		{`-+/usr/bin/hermes  gateway`, []string{"/usr/bin/hermes", "gateway"}},
		{`@/usr/bin/python3 hermes -m gateway`, []string{"/usr/bin/python3", "-m", "gateway"}},
		{`/bin/echo a\ b ""`, []string{"/bin/echo", "a b", ""}},
	} {
		if got := splitExec(tc.in); !slices.Equal(got, tc.want) {
			t.Errorf("splitExec(%q) = %q, want %q", tc.in, got, tc.want)
		}
	}
}

func TestParseUnit(t *testing.T) {
	u := parseUnit("[Unit]\nUser=nobody\n[Service]\n; comment\nUser = hermes\nExecStart=/old\nExecStart=\nExecStart=/a \\\n  b\nExecStart=/c\n[Install]\nExecStart=/d\n")
	if u.user != "hermes" || !slices.Equal(u.argv, []string{"/a", "b"}) {
		t.Fatalf("unit = %+v", u)
	}
}

func TestParsePasswd(t *testing.T) {
	got := parsePasswd("root:x:0:0:root:/root:/bin/bash\n" +
		"daemon:x:1:1::/usr/sbin:/usr/sbin/nologin\n" +
		"hermes:x:1000:1000::/home/hermes:/bin/bash\n" +
		"opsbot:x:1001:1001::/home/opsbot/:/bin/bash\r\n" +
		"nobody:x:65534:65534::/nonexistent:/usr/sbin/nologin\n" +
		"-u:x:1002:1002::/home/x:/bin/sh\n" +
		"slash:x:1003:1003::/:/bin/sh\n" +
		"rel:x:1004:1004::home/rel:/bin/sh\n" +
		"short:x:1005\n")
	want := []Account{{Name: "hermes", UID: 1000, GID: 1000, Home: "/home/hermes"}, {Name: "opsbot", UID: 1001, GID: 1001, Home: "/home/opsbot"}}
	if !slices.Equal(got, want) {
		t.Fatalf("accounts = %+v", got)
	}
}
