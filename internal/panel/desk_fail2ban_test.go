package panel

import (
	"context"
	"errors"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

const testJail = "# Written by Mintyx when it installed fail2ban.\n[sshd]\nenabled = true\n"

// deskFixture is a panel on a server where every app is installed and runs. run answers the
// commands the desktop's windows use.
func deskFixture(t *testing.T, run hostapps.Run) (*fixture, string, *http.Cookie) {
	t.Helper()
	root := t.TempDir()
	m := hostapps.New(hostapps.Options{
		Exec: func(_ context.Context, name string, args ...string) ([]byte, error) {
			if name == "systemctl" {
				return []byte("active\n"), nil
			}
			return []byte("installed\n1.0"), nil
		},
		Run:         run,
		Unsupported: func() string { return "" },
		Accounts:    func() []hostapps.Account { return nil },
		FSRoot:      root,
	})
	f := newFixture(t, func(c *Config) { c.Apps = m })
	return f, root, f.setup()
}

func TestFail2banWindow(t *testing.T) {
	maxretry, fails := "5", false
	f, root, c := deskFixture(t, func(_ context.Context, stdin io.Reader, name string, args ...string) ([]byte, []byte, error) {
		if args[0] != "-i" {
			if fails {
				return nil, []byte("ERROR   NOK: no\n"), errors.New("exit status 255")
			}
			if args[0] == "reload" {
				maxretry = "3"
			}
			return []byte("OK\n"), nil, nil
		}
		text, _ := io.ReadAll(stdin)
		if strings.Contains(string(text), "action iptables") {
			return []byte("fail2ban> ssh\nfail2ban> "), nil, nil
		}
		return []byte("banner\nfail2ban> Status for the jail: sshd\n   |- Currently banned:\t1\n   |- Total banned:\t2\n   `- Banned IP list:\t203.0.113.7\n" +
			"fail2ban> 203.0.113.7 \t2026-12-23 07:33:55 + -1 = 9999-12-31 23:59:59\nfail2ban> " + maxretry + "\nfail2ban> 600\nfail2ban> 600\nfail2ban> No IP address/network is ignored\n" +
			"fail2ban> The jail sshd has the following actions:\niptables-multiport\nfail2ban> Current logging target is:\n`- /var/log/fail2ban.log\nfail2ban> "), nil, nil
	})
	file := filepath.Join(root, "/etc/fail2ban/jail.d/mintyx.local")
	if err := os.MkdirAll(filepath.Dir(file), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(file, []byte(testJail), 0o644); err != nil {
		t.Fatal(err)
	}

	w := f.do("GET", "/api/fail2ban", nil, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	d := decodeBody[fail2banDTO](t, w)
	if !d.Supported || !d.Installed || !d.Running || d.BannedNow != 1 || d.BannedTotal != 2 || len(d.Addresses) != 1 || d.Addresses[0].Since == nil || d.Addresses[0].Until != nil || len(d.Days) != 14 || d.Settings.MaxRetry != 5 || d.Settings.Port != "22" || !d.Settings.Editable {
		t.Fatalf("body = %s", w.Body)
	}
	if !strings.Contains(w.Body.String(), `"ignore":[]`) {
		t.Fatalf("body = %s", w.Body)
	}

	expectStatus(t, f.do("POST", "/api/fail2ban/unban", map[string]string{"ip": "203.0.113.7"}, withCookie(c)), http.StatusNoContent)
	if a := f.lastAudit(); a.Action != "fail2ban.unban" || a.Target != "203.0.113.7" {
		t.Fatalf("audit = %+v", a)
	}
	expectError(t, f.do("POST", "/api/fail2ban/unban", map[string]string{"ip": "--all"}, withCookie(c)), http.StatusBadRequest, codeInvalid, "ip")

	settings := map[string]any{"maxRetry": 3, "findTimeSec": 600, "banTimeSec": 600, "ignore": []string{}, "port": "22"}
	w = f.do("PUT", "/api/fail2ban/settings", settings, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if d := decodeBody[fail2banDTO](t, w); d.Settings.MaxRetry != 3 {
		t.Fatalf("body = %s", w.Body)
	}
	if a := f.lastAudit(); a.Action != "fail2ban.settings" || a.Target != "sshd" || a.Detail != "maxRetry" {
		t.Fatalf("audit = %+v", a)
	}
	if text, _ := os.ReadFile(file); string(text) != testJail+"maxretry = 3\n" {
		t.Fatalf("file now %q", text)
	}
	settings["port"] = "0"
	expectError(t, f.do("PUT", "/api/fail2ban/settings", settings, withCookie(c)), http.StatusBadRequest, codeInvalid, "port")
	settings["port"], fails = "2222", true
	expectError(t, f.do("PUT", "/api/fail2ban/settings", settings, withCookie(c)), http.StatusBadGateway, codeTool, "")
	if a := f.lastAudit(); a.Detail != "maxRetry" {
		t.Fatalf("a refused change is in the audit log: %+v", a)
	}
}

func TestDeskWindowsWithoutTheApps(t *testing.T) {
	f, _, c := appsFixture(t, &fakeApt{installed: map[string]bool{}})
	for path, want := range map[string]string{
		"/api/fail2ban": `{"supported":true,"reason":"","installed":false,"running":false,"bannedNow":0,"bannedTotal":0,"failedNow":0,"failedTotal":0,"addresses":[],"days":[],"settings":{"maxRetry":0,"findTimeSec":0,"banTimeSec":0,"ignore":[],"port":"","editable":false}}`,
		"/api/vnstat":   `{"supported":true,"reason":"","installed":false,"running":false,"interfaces":[]}`,
		"/api/iperf3":   `{"supported":true,"reason":"","installed":false,"listening":null}`,
	} {
		w := f.do("GET", path, nil, withCookie(c))
		expectStatus(t, w, http.StatusOK)
		if got := strings.TrimSpace(w.Body.String()); got != want {
			t.Errorf("%s = %s", path, got)
		}
	}
	for _, req := range []struct {
		method, path string
		body         any
	}{
		{"POST", "/api/fail2ban/unban", map[string]string{"ip": "203.0.113.7"}},
		{"PUT", "/api/fail2ban/settings", map[string]any{}},
		{"POST", "/api/iperf3/listen", nil},
		{"POST", "/api/iperf3/run", map[string]any{"host": "203.0.113.5", "port": 5201}},
	} {
		expectError(t, f.do(req.method, req.path, req.body, withCookie(c)), http.StatusConflict, codeConflict, "state")
	}
}

func TestDeskWindowsOnAnUnsupportedServer(t *testing.T) {
	f := newFixture(t, func(c *Config) {
		c.Apps = hostapps.New(hostapps.Options{Unsupported: func() string { return hostapps.ReasonApt }})
	})
	c := f.setup()
	for _, path := range []string{"/api/fail2ban", "/api/vnstat", "/api/iperf3"} {
		w := f.do("GET", path, nil, withCookie(c))
		expectStatus(t, w, http.StatusOK)
		if !strings.HasPrefix(w.Body.String(), `{"supported":false,"reason":"apt","installed":false,`) {
			t.Errorf("%s = %s", path, w.Body)
		}
	}
	expectError(t, f.do("POST", "/api/fail2ban/unban", map[string]string{"ip": "203.0.113.7"}, withCookie(c)), http.StatusConflict, codeConflict, "host")
	expectError(t, f.do("POST", "/api/iperf3/listen", nil, withCookie(c)), http.StatusConflict, codeConflict, "host")
}
