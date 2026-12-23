package hostapps

import (
	"compress/gzip"
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"sync"
	"testing"
	"testing/synctest"
	"time"
)

const installedJail = "# Written by Mintyx when it installed fail2ban. Change it as you need.\n" +
	"[sshd]\n" +
	"enabled = true\n" +
	"# Not every release keeps /var/log/auth.log.\n" +
	"backend = systemd\n" +
	"banaction = iptables-multiport\n"

// fakeFail2ban answers fail2ban-client with what version 1.1.0 on Debian 13 printed, and reads the
// settings file when its jail starts, as the real one does.
type fakeFail2ban struct {
	mu        sync.Mutex
	root      string
	stopped   bool // the service
	off       bool // the jail
	old       bool // before 0.11, without banip --with-time
	logTarget string
	banned    string // what banip --with-time prints
	list      string // what the status lists
	values    map[string]string
	ran       []string
	refuse    string // a line of the file that keeps the jail from starting
	revived   string // what a restart of the jail adds to banned
}

func newFakeFail2ban(t *testing.T, jail string) (*fakeFail2ban, *Manager) {
	t.Helper()
	f := &fakeFail2ban{
		root: t.TempDir(), logTarget: "/var/log/fail2ban.log",
		banned: "203.0.113.7 \t2026-12-23 07:33:55 + 600 = 2026-12-23 07:43:55\n203.0.113.10 \t2026-12-23 07:34:57 + -1 = 9999-12-31 23:59:59\n",
		list:   "203.0.113.7 203.0.113.10",
	}
	if jail != "" {
		f.write(t, jailFile, jail)
	}
	f.start()
	m := New(Options{
		Exec: func(_ context.Context, name string, args ...string) ([]byte, error) {
			switch {
			case name == "dpkg-query":
				return []byte("installed\n1.1.0-8"), nil
			case name == "systemctl" && f.stopped:
				return []byte("inactive\n"), errors.New("exit status 3")
			case name == "systemctl":
				return []byte("active\n"), nil
			}
			return nil, errors.New("not a command of this test: " + name)
		},
		Run:         f.run,
		Unsupported: func() string { return "" },
		Accounts:    func() []Account { return nil },
		FSRoot:      f.root,
		Now:         func() time.Time { return time.Date(2026, 12, 23, 9, 0, 0, 0, time.Local) },
	})
	return f, m
}

func (f *fakeFail2ban) write(t *testing.T, name, text string) {
	t.Helper()
	p := filepath.Join(f.root, name)
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(p, []byte(text), 0o644); err != nil {
		t.Fatal(err)
	}
}

func (f *fakeFail2ban) jailFile(t *testing.T) string {
	t.Helper()
	data, err := os.ReadFile(filepath.Join(f.root, jailFile))
	if err != nil {
		t.Fatal(err)
	}
	return string(data)
}

var optionLine = regexp.MustCompile(`(?mi)^(maxretry|findtime|bantime|ignoreip|port) *[:=] *([^;\n]*)`)

// start takes the settings from the file, over fail2ban's defaults.
func (f *fakeFail2ban) start() {
	f.values = map[string]string{"maxretry": "5", "findtime": "600", "bantime": "600", "ignoreip": "", "port": "ssh"}
	data, _ := os.ReadFile(filepath.Join(f.root, jailFile))
	sshd, _, _ := strings.Cut(string(data), "\n[recidive]")
	for _, sub := range optionLine.FindAllStringSubmatch(sshd, -1) {
		f.values[strings.ToLower(sub[1])] = strings.TrimSpace(sub[2])
	}
}

func (f *fakeFail2ban) run(_ context.Context, stdin io.Reader, name string, args ...string) ([]byte, []byte, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if name != "fail2ban-client" {
		f.ran = append(f.ran, name+" "+strings.Join(args, " "))
		if name == "journalctl" {
			return []byte("2026-12-22T07:35:32-08:00 host fail2ban[7251]: [sshd] Ban 203.0.113.11\n2026-12-22T07:36:32-08:00 host fail2ban[7251]: [sshd] Unban 203.0.113.11\n"), nil, nil
		}
		return nil, nil, errors.New("not a command of this test: " + name)
	}
	if slices.Equal(args, []string{"-i"}) {
		text, _ := io.ReadAll(stdin)
		var out strings.Builder
		out.WriteString("Fail2Ban v1.1.0 reads log file that contains password failure report\nand bans the corresponding IP addresses using firewall rules.\n\n")
		for line := range strings.Lines(string(text)) {
			out.WriteString("fail2ban> ")
			if line = strings.TrimSpace(line); line != "exit" {
				out.WriteString(f.answer(line))
			}
		}
		return []byte(out.String()), nil, nil
	}
	f.ran = append(f.ran, strings.Join(args, " "))
	if args[0] == "reload" {
		data, _ := os.ReadFile(filepath.Join(f.root, jailFile))
		if f.refuse != "" && strings.Contains(string(data), f.refuse) {
			return nil, []byte("2026-12-23 07:34:53,166 fail2ban                [6609]: ERROR   NOK: ('invalid decimal literal', ('<string>', 1, 2, '10q', 1, 2))\ninvalid decimal literal (<string>, line 1)\n"), errors.New("exit status 255")
		}
		f.start()
		f.banned += f.revived
		return []byte("OK\n"), nil, nil
	}
	return []byte("1\n"), nil, nil
}

func (f *fakeFail2ban) answer(q string) string {
	if f.off {
		return "Sorry but the jail 'sshd' does not exist\n"
	}
	switch q {
	case "status sshd":
		return "Status for the jail: sshd\n|- Filter\n|  |- Currently failed:\t4\n|  |- Total failed:\t512\n|  `- Journal matches:\t_SYSTEMD_UNIT=ssh.service + _COMM=sshd\n" +
			"`- Actions\n   |- Currently banned:\t2\n   |- Total banned:\t31\n   `- Banned IP list:\t" + f.list + "\n"
	case "get sshd banip --with-time":
		if f.old {
			return "Invalid command (no get action or not yet implemented)\n"
		}
		return f.banned
	case "get sshd maxretry", "get sshd findtime", "get sshd bantime":
		return f.values[strings.TrimPrefix(q, "get sshd ")] + "\n"
	case "get sshd ignoreip":
		items := strings.Fields(f.values["ignoreip"])
		if len(items) == 0 {
			return "No IP address/network is ignored\n"
		}
		items[len(items)-1] = "`- " + items[len(items)-1]
		for i := range items[:len(items)-1] {
			items[i] = "|- " + items[i]
		}
		return "These IP addresses/networks are ignored:\n" + strings.Join(items, "\n") + "\n"
	case "get sshd actions":
		return "The jail sshd has the following actions:\nsendmail, iptables-multiport\n"
	case "get sshd action iptables-multiport port":
		return f.values["port"] + "\n"
	case "get sshd action sendmail port":
		return "'Action' object has no attribute 'port'\n"
	case "get logtarget":
		return "Current logging target is:\n`- " + f.logTarget + "\n"
	}
	return "Invalid command\n"
}

func TestFail2ban(t *testing.T) {
	f, m := newFakeFail2ban(t, installedJail+"ignoreip = 198.51.100.4 10.0.0.0/8\n")
	f.write(t, "/var/log/fail2ban.log", `2026-12-23 07:33:55,534 fail2ban.actions        [5265]: NOTICE  [sshd] Ban 203.0.113.7
2026-12-23 07:33:56,692 fail2ban.actions        [5265]: NOTICE  [sshd] Unban 203.0.113.7
2026-12-23 07:35:31,884 fail2ban.actions        [7251]: NOTICE  [sshd] Restore Ban 203.0.113.8
2026-12-23 07:36:00,000 fail2ban.actions        [7251]: NOTICE  [recidive] Ban 203.0.113.8
2026-12-23 07:34:57,010 fail2ban.actions        [7251]: NOTICE  [sshd] Ban 203.0.113.10
`)
	f.write(t, "/var/log/fail2ban.log.1", "2026-12-20 01:00:00,000 fail2ban.actions        [1]: NOTICE  [sshd] Ban 203.0.113.9\n")
	f.write(t, "/var/log/fail2ban.log.2.gz", zipped(t, "2026-12-10 01:00:00,000 fail2ban.actions        [1]: NOTICE  [sshd] Ban 203.0.113.9\n"+
		"2026-12-09 01:00:00,000 fail2ban.actions        [1]: NOTICE  [sshd] Ban 203.0.113.9\n"))
	f.write(t, "/var/log/fail2ban.log.bak", "2026-12-20 01:00:00,000 fail2ban.actions        [1]: NOTICE  [sshd] Ban 203.0.113.9\n")

	got, err := m.Fail2ban(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if !got.Installed || !got.Running || got.BannedNow != 2 || got.BannedTotal != 31 || got.FailedNow != 4 || got.FailedTotal != 512 {
		t.Fatalf("jail = %+v", got)
	}
	since := time.Date(2026, 12, 23, 7, 33, 55, 0, time.Local)
	if want := []BannedAddress{
		{IP: "203.0.113.7", Since: since, Until: since.Add(10 * time.Minute)},
		{IP: "203.0.113.10", Since: time.Date(2026, 12, 23, 7, 34, 57, 0, time.Local)},
	}; !slices.Equal(got.Addresses, want) {
		t.Fatalf("addresses = %+v", got.Addresses)
	}
	if s := got.Settings; s.MaxRetry != 5 || s.FindTimeSec != 600 || s.BanTimeSec != 600 || s.Port != "22" || !s.Editable || !slices.Equal(s.Ignore, []string{"198.51.100.4", "10.0.0.0/8"}) {
		t.Fatalf("settings = %+v", s)
	}
	bans := map[string]int{}
	for _, d := range got.Days {
		if d.Bans > 0 {
			bans[d.Date] = d.Bans
		}
	}
	if len(got.Days) != 14 || got.Days[0].Date != "2026-12-10" || got.Days[13].Date != "2026-12-23" || len(bans) != 3 || bans["2026-12-23"] != 2 || bans["2026-12-20"] != 1 || bans["2026-12-10"] != 1 {
		t.Fatalf("days = %+v", got.Days)
	}
}

func zipped(t *testing.T, text string) string {
	t.Helper()
	var b strings.Builder
	z := gzip.NewWriter(&b)
	if _, err := z.Write([]byte(text)); err != nil {
		t.Fatal(err)
	}
	if err := z.Close(); err != nil {
		t.Fatal(err)
	}
	return b.String()
}

func TestFail2banWithoutTimesOrLogFile(t *testing.T) {
	f, m := newFakeFail2ban(t, "")
	f.old, f.logTarget = true, "SYSTEMD-JOURNAL"
	got, err := m.Fail2ban(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(got.Addresses, []BannedAddress{{IP: "203.0.113.7"}, {IP: "203.0.113.10"}}) {
		t.Fatalf("addresses = %+v", got.Addresses)
	}
	// The journal's day, and no file of the panel's to edit.
	if got.Days[12] != (BanDay{"2026-12-22", 1}) || got.Settings.Editable {
		t.Fatalf("jail = %+v", got)
	}
	if want := []string{"journalctl -u fail2ban.service --since=2026-12-10 -n 50000 -o short-iso --no-pager -q"}; !slices.Equal(f.ran, want) {
		t.Fatalf("ran %q", f.ran)
	}
}

func TestFail2banNotGuarding(t *testing.T) {
	for name, set := range map[string]func(*fakeFail2ban){
		"stopped":  func(f *fakeFail2ban) { f.stopped = true },
		"jail off": func(f *fakeFail2ban) { f.off = true },
	} {
		t.Run(name, func(t *testing.T) {
			f, m := newFakeFail2ban(t, installedJail)
			set(f)
			got, err := m.Fail2ban(context.Background())
			if err != nil || !got.Installed || got.Running || len(got.Addresses) != 0 {
				t.Fatalf("jail = %+v, %v", got, err)
			}
			if _, err := m.SetFail2ban(context.Background(), Fail2banSettings{MaxRetry: 3}); !errors.Is(err, ErrState) {
				t.Fatalf("set: %v", err)
			}
		})
	}
}

func TestUnban(t *testing.T) {
	f, m := newFakeFail2ban(t, installedJail)
	ctx := context.Background()
	for _, ip := range []string{" 203.0.113.7", "::ffff:203.0.113.7", "2001:DB8::7", "203.0.113.9/24"} {
		if err := m.Unban(ctx, ip); err != nil {
			t.Fatalf("%q: %v", ip, err)
		}
	}
	want := []string{"set sshd unbanip 203.0.113.7", "set sshd unbanip 203.0.113.7", "set sshd unbanip 2001:db8::7", "set sshd unbanip 203.0.113.0/24"}
	if !slices.Equal(f.ran, want) {
		t.Fatalf("ran %q", f.ran)
	}
	for _, ip := range []string{"", "--all", "example.com", "fe80::1%eth0", "203.0.113.7 203.0.113.8"} {
		var inv *InvalidError
		if err := m.Unban(ctx, ip); !errors.As(err, &inv) || inv.Field != "ip" {
			t.Fatalf("%q: %v", ip, err)
		}
	}
	f.stopped = true
	if err := m.Unban(ctx, "203.0.113.7"); !errors.Is(err, ErrState) {
		t.Fatalf("stopped: %v", err)
	}
}

func TestSetFail2ban(t *testing.T) {
	synctest.Test(t, testSetFail2ban)
}

func testSetFail2ban(t *testing.T) {
	const jail = installedJail +
		"MaxRetry : 4 ; by hand\n" +
		"ignoreip = 198.51.100.4\n" +
		"  # the office\n" +
		"  203.0.113.0/28\n" +
		"\n" +
		"[recidive]\n" +
		"enabled = false\n" +
		"maxretry = 9\n"
	f, m := newFakeFail2ban(t, jail)
	// The fake does not read values over several lines.
	f.values["ignoreip"] = "198.51.100.4 203.0.113.0/28"
	ctx := context.Background()

	// Nothing changes: nothing is written or restarted.
	same := Fail2banSettings{MaxRetry: 4, FindTimeSec: 600, BanTimeSec: 600, Ignore: []string{"203.0.113.1/28", "198.51.100.4"}, Port: "22"}
	if changed, err := m.SetFail2ban(ctx, same); err != nil || len(changed) != 0 || len(f.ran) != 0 || f.jailFile(t) != jail {
		t.Fatalf("same: %q, %v, ran %q", changed, err, f.ran)
	}

	want := Fail2banSettings{MaxRetry: 3, FindTimeSec: 600, BanTimeSec: -1, Ignore: []string{"198.51.100.4", "2001:DB8::1", "2001:db8::1"}, Port: "22, 2222"}
	changed, err := m.SetFail2ban(ctx, want)
	if err != nil || !slices.Equal(changed, []string{"maxRetry", "banTimeSec", "ignore", "port"}) {
		t.Fatalf("set: %q, %v", changed, err)
	}
	if want := installedJail +
		"MaxRetry : 3 ; by hand\n" +
		"ignoreip = 198.51.100.4 2001:db8::1\n" +
		"  # the office\n" +
		"bantime = -1\n" +
		"port = 22,2222\n" +
		"\n" +
		"[recidive]\n" +
		"enabled = false\n" +
		"maxretry = 9\n"; f.jailFile(t) != want {
		t.Fatalf("file now\n%s", f.jailFile(t))
	}
	if !slices.Equal(f.ran, []string{"reload --restart sshd"}) {
		t.Fatalf("ran %q", f.ran)
	}
	want.Ignore = nil
	if changed, err := m.SetFail2ban(ctx, want); err != nil || !slices.Equal(changed, []string{"ignore"}) || !strings.Contains(f.jailFile(t), "\nignoreip =\n") {
		t.Fatalf("no one ignored: %q, %v, file\n%s", changed, err, f.jailFile(t))
	}
	if entries, _ := os.ReadDir(filepath.Join(f.root, "/etc/fail2ban/jail.d")); len(entries) != 1 {
		t.Fatalf("jail.d holds %v", entries)
	}
}

// Settings fail2ban will not start with are taken back, and the jail starts as it was.
func TestSetFail2banRollsBack(t *testing.T) {
	synctest.Test(t, testSetFail2banRollsBack)
}

func testSetFail2banRollsBack(t *testing.T) {
	f, m := newFakeFail2ban(t, installedJail)
	f.refuse = "maxretry = 3"
	want := Fail2banSettings{MaxRetry: 3, FindTimeSec: 600, BanTimeSec: 600, Port: "22"}
	_, err := m.SetFail2ban(context.Background(), want)
	var te *ToolError
	if !errors.As(err, &te) || !strings.Contains(te.Output, "invalid decimal literal") {
		t.Fatalf("err = %v", err)
	}
	if f.jailFile(t) != installedJail || !slices.Equal(f.ran, []string{"reload --restart sshd", "reload --restart sshd"}) || f.values["maxretry"] != "5" {
		t.Fatalf("ran %q, file\n%s", f.ran, f.jailFile(t))
	}
}

// A longer ban does not bring back the bans that were over.
func TestSetFail2banRevivesNobody(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		f, m := newFakeFail2ban(t, installedJail)
		f.revived = "198.51.100.20 \t2026-12-23 06:00:00 + 86400 = 2026-12-24 06:00:00\n2001:db8::20 \t2026-12-23 08:00:00 + 86400 = 2026-12-24 08:00:00\n" +
			"198.51.100.21 \t2026-12-23 09:00:01 + 86400 = 2026-12-24 09:00:01\n"
		want := Fail2banSettings{MaxRetry: 5, FindTimeSec: 600, BanTimeSec: 86400, Port: "22"}
		if _, err := m.SetFail2ban(context.Background(), want); err != nil {
			t.Fatal(err)
		}
		if want := []string{"reload --restart sshd", "set sshd unbanip 198.51.100.20 2001:db8::20"}; !slices.Equal(f.ran, want) {
			t.Fatalf("ran %q", f.ran)
		}
	})
}

func TestSetFail2banChecksValues(t *testing.T) {
	good := Fail2banSettings{MaxRetry: 5, FindTimeSec: 600, BanTimeSec: 600, Port: "22"}
	for name, tc := range map[string]struct {
		field string
		set   func(*Fail2banSettings)
	}{
		"no tries":        {"maxRetry", func(s *Fail2banSettings) { s.MaxRetry = 0 }},
		"no window":       {"findTimeSec", func(s *Fail2banSettings) { s.FindTimeSec = 0 }},
		"an endless ban":  {"banTimeSec", func(s *Fail2banSettings) { s.BanTimeSec = -2 }},
		"a second line":   {"ignore", func(s *Fail2banSettings) { s.Ignore = []string{"203.0.113.7\nenabled = false"} }},
		"a host name":     {"ignore", func(s *Fail2banSettings) { s.Ignore = []string{"home.example"} }},
		"no port":         {"port", func(s *Fail2banSettings) { s.Port = "" }},
		"a port too high": {"port", func(s *Fail2banSettings) { s.Port = "22,70000" }},
		"a range upended": {"port", func(s *Fail2banSettings) { s.Port = "2100:2000" }},
		"a command":       {"port", func(s *Fail2banSettings) { s.Port = "22 -j ACCEPT" }},
		"too many":        {"port", func(s *Fail2banSettings) { s.Port = strings.Repeat("22,", 15) + "22" }},
	} {
		t.Run(name, func(t *testing.T) {
			f, m := newFakeFail2ban(t, installedJail)
			want := good
			tc.set(&want)
			var inv *InvalidError
			if _, err := m.SetFail2ban(context.Background(), want); !errors.As(err, &inv) || inv.Field != tc.field {
				t.Fatalf("err = %v", err)
			}
			if f.jailFile(t) != installedJail || len(f.ran) != 0 {
				t.Fatalf("ran %q", f.ran)
			}
		})
	}
}

// A setting nobody asked to change is kept as it is, even one the panel would not take.
func TestSetFail2banLeavesOthersValues(t *testing.T) {
	synctest.Test(t, testSetFail2banLeavesOthersValues)
}

func testSetFail2banLeavesOthersValues(t *testing.T) {
	f, m := newFakeFail2ban(t, installedJail+"ignoreip = home.example\nport = ssh,http\n")
	want := Fail2banSettings{MaxRetry: 8, FindTimeSec: 600, BanTimeSec: 600, Ignore: []string{"home.example"}, Port: "22,http"}
	if changed, err := m.SetFail2ban(context.Background(), want); err != nil || !slices.Equal(changed, []string{"maxRetry"}) {
		t.Fatalf("set: %q, %v", changed, err)
	}
	if want := installedJail + "ignoreip = home.example\nport = ssh,http\nmaxretry = 8\n"; f.jailFile(t) != want {
		t.Fatalf("file now\n%s", f.jailFile(t))
	}
}

func TestFail2banFileNotThePanels(t *testing.T) {
	for name, text := range map[string]string{
		"no mark":            "[sshd]\nenabled = true\n",
		"no section":         "# Written by Mintyx when it installed fail2ban.\n",
		"two sections":       installedJail + "[sshd]\nport = 22\n",
		"an option twice":    installedJail + "port = 22\nPort = 23\n",
		"an indented option": "# Written by Mintyx when it installed fail2ban.\n[sshd]\n  enabled = true\n",
		"not a setting":      installedJail + "port\n",
	} {
		t.Run(name, func(t *testing.T) {
			f, m := newFakeFail2ban(t, text)
			if got, err := m.Fail2ban(context.Background()); err != nil || got.Settings.Editable {
				t.Fatalf("settings = %+v, %v", got.Settings, err)
			}
			if _, err := m.SetFail2ban(context.Background(), Fail2banSettings{MaxRetry: 3}); !errors.Is(err, ErrState) || f.jailFile(t) != text {
				t.Fatalf("set: %v", err)
			}
		})
	}
	t.Run("a link", func(t *testing.T) {
		f, m := newFakeFail2ban(t, "")
		f.write(t, "/etc/elsewhere", installedJail)
		if err := os.MkdirAll(filepath.Join(f.root, filepath.Dir(jailFile)), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.Symlink(filepath.Join(f.root, "/etc/elsewhere"), filepath.Join(f.root, jailFile)); err != nil {
			t.Fatal(err)
		}
		if got, err := m.Fail2ban(context.Background()); err != nil || got.Settings.Editable {
			t.Fatalf("settings = %+v, %v", got.Settings, err)
		}
	})
}
