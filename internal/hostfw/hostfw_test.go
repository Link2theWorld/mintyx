package hostfw

import (
	"context"
	"errors"
	"slices"
	"strings"
	"testing"
)

const ufwStatus = `Status: active

To                         Action      From
--                         ------      ----
22/tcp                     ALLOW       Anywhere
443                        ALLOW       Anywhere                   # web
8000:8100/udp              LIMIT       Anywhere
9000/tcp                   ALLOW       203.0.113.5
9100/udp                   DENY        Anywhere
198.51.100.7 9200/tcp      ALLOW       Anywhere
9300/tcp on eth0           ALLOW       Anywhere
Nginx Full                 ALLOW       Anywhere
9400/udp                   ALLOW OUT   Anywhere
80,8080/tcp                ALLOW       Anywhere
7000/udp (v6)              ALLOW       Anywhere (v6)
`

func TestUFWSnapshot(t *testing.T) {
	s := Snapshot{Backend: UFW, open: parseUFW(ufwStatus)}
	for _, c := range []struct {
		rule Rule
		want bool
	}{
		{Rule{22, "tcp"}, true},
		{Rule{22, "udp"}, false},
		{Rule{443, "udp"}, true}, // no protocol: both
		{Rule{8050, "udp"}, true},
		{Rule{8101, "udp"}, false},
		{Rule{9000, "tcp"}, false}, // one source only
		{Rule{9100, "udp"}, false},
		{Rule{9200, "tcp"}, true},
		{Rule{9300, "tcp"}, true},
		{Rule{9400, "udp"}, false}, // outgoing
		{Rule{8080, "tcp"}, true},
		{Rule{7000, "udp"}, false}, // IPv6 only
	} {
		if got := s.Allows(c.rule); got != c.want {
			t.Errorf("Allows(%s) = %v, want %v", c.rule, got, c.want)
		}
	}
}

func TestFirewalldSnapshot(t *testing.T) {
	s := Snapshot{Backend: Firewalld, open: parseFirewalld("443/tcp 2000-2100/udp 8443/sctp junk\n")}
	if !s.Allows(Rule{443, "tcp"}) || s.Allows(Rule{443, "udp"}) || !s.Allows(Rule{2050, "udp"}) || s.Allows(Rule{8443, "tcp"}) {
		t.Fatalf("snapshot = %+v", s.open)
	}
}

// fakeHost answers the commands as a host with the given firewall would.
type fakeHost struct {
	ufw, firewalld string // status output; "" for not installed
	calls          []string
	fail           string // a command that fails
}

func (h *fakeHost) exec(_ context.Context, name string, args ...string) ([]byte, error) {
	cmd := strings.Join(append([]string{name}, args...), " ")
	h.calls = append(h.calls, cmd)
	if cmd == h.fail {
		return []byte("ERROR: something"), errors.New("exit status 1")
	}
	switch {
	case name == "ufw" && h.ufw == "":
		return nil, errors.New(`exec: "ufw": executable file not found in $PATH`)
	case name == "ufw" && args[0] == "status":
		return []byte(h.ufw), nil
	case name == "firewall-cmd" && h.firewalld == "":
		return nil, errors.New(`exec: "firewall-cmd": executable file not found in $PATH`)
	case name == "firewall-cmd" && args[0] == "--state":
		if h.firewalld == "not running" {
			return []byte("not running\n"), errors.New("exit status 252")
		}
		return []byte("running\n"), nil
	case name == "firewall-cmd" && args[0] == "--list-ports":
		return []byte(h.firewalld), nil
	}
	return nil, nil
}

func TestLookFindsTheFirewallThatIsOn(t *testing.T) {
	for _, c := range []struct {
		name string
		host fakeHost
		want Backend
	}{
		{"nothing installed", fakeHost{}, None},
		{"ufw off", fakeHost{ufw: "Status: inactive\n"}, None},
		{"ufw on", fakeHost{ufw: ufwStatus}, UFW},
		{"firewalld off", fakeHost{firewalld: "not running"}, None},
		{"firewalld on", fakeHost{ufw: "Status: inactive\n", firewalld: "443/tcp"}, Firewalld},
		{"ufw not run as root", fakeHost{ufw: "ERROR: You need to be root to run this script"}, None},
	} {
		t.Run(c.name, func(t *testing.T) {
			f := New(Options{Exec: c.host.exec})
			if got := f.Look(t.Context()).Backend; got != c.want {
				t.Fatalf("backend = %q, want %q", got, c.want)
			}
		})
	}
}

func TestOpenAndClose(t *testing.T) {
	h := &fakeHost{ufw: ufwStatus, firewalld: "443/tcp"}
	f := New(Options{Exec: h.exec})
	ctx := t.Context()
	if err := f.Open(ctx, UFW, Rule{8443, "udp"}); err != nil {
		t.Fatal(err)
	}
	if err := f.Close(ctx, UFW, Rule{8443, "udp"}); err != nil {
		t.Fatal(err)
	}
	if err := f.Open(ctx, Firewalld, Rule{443, "tcp"}); err != nil {
		t.Fatal(err)
	}
	if err := f.Close(ctx, Firewalld, Rule{443, "tcp"}); err != nil {
		t.Fatal(err)
	}
	want := []string{
		"ufw allow 8443/udp comment mintyx",
		"ufw delete allow 8443/udp",
		"firewall-cmd --add-port=443/tcp",
		"firewall-cmd --permanent --add-port=443/tcp",
		"firewall-cmd --remove-port=443/tcp",
		"firewall-cmd --permanent --remove-port=443/tcp",
	}
	if !slices.Equal(h.calls, want) {
		t.Fatalf("calls = %q", h.calls)
	}
	if err := f.Open(ctx, None, Rule{443, "tcp"}); err == nil {
		t.Fatal("opened a port with no firewall")
	}
	if err := f.Open(ctx, UFW, Rule{443, "sctp"}); err == nil {
		t.Fatal("opened a bad rule")
	}
	h.fail = "ufw allow 9443/tcp comment mintyx"
	if err := f.Open(ctx, UFW, Rule{9443, "tcp"}); err == nil || !strings.Contains(err.Error(), "ERROR: something") {
		t.Fatalf("err = %v", err)
	}
}
