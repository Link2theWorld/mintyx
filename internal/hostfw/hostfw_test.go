package hostfw

import (
	"context"
	"errors"
	"maps"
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

// What ufw 0.36.2 on Debian 13 printed for these rules, less some of the IPv6 twins.
const ufwVerbose = `Status: active
Logging: on (low)
Default: deny (incoming), allow (outgoing), deny (routed)
New profiles: skip

To                         Action      From
--                         ------      ----
22/tcp                     ALLOW IN    Anywhere                  
443                        ALLOW IN    Anywhere                   # web
2222/tcp                   LIMIT IN    Anywhere                  
8000:8100/udp              ALLOW IN    Anywhere                  
9000/tcp                   ALLOW IN    203.0.113.5               
80,443/tcp (Nginx Full)    ALLOW IN    Anywhere                  
22/tcp (OpenSSH)           ALLOW IN    Anywhere                  
9300/tcp on lo             ALLOW IN    Anywhere                  
198.51.100.7 9200/tcp      ALLOW IN    Anywhere                  
9100/udp                   DENY IN     Anywhere                  
9500/tcp                   ALLOW IN    Anywhere                   (log)
10000:10100,11000:11100/tcp ALLOW IN    Anywhere                   # long
443 (v6)                   ALLOW IN    Anywhere (v6)              # web
80,443/tcp (Nginx Full (v6)) ALLOW IN    Anywhere (v6)             
9300/tcp (v6) on lo        ALLOW IN    Anywhere (v6)             

9400/udp                   ALLOW OUT   Anywhere                  
9400/udp (v6)              ALLOW OUT   Anywhere (v6)             

`

func TestListAndWithdrawUFW(t *testing.T) {
	h := &fakeHost{ufw: ufwVerbose}
	f := New(Options{Exec: h.exec})
	b, got := f.List(t.Context())
	want := []Opening{
		{From: 22, To: 22, Proto: "tcp"},
		{From: 443, To: 443},
		{From: 2222, To: 2222, Proto: "tcp", limit: true},
		{From: 8000, To: 8100, Proto: "udp"},
		{From: 80, To: 80, Proto: "tcp", Fixed: true},
		{From: 443, To: 443, Proto: "tcp", Fixed: true},
		{From: 22, To: 22, Proto: "tcp", Fixed: true},
		{From: 9300, To: 9300, Proto: "tcp", Fixed: true},
		{From: 9200, To: 9200, Proto: "tcp", Fixed: true},
		{From: 9500, To: 9500, Proto: "tcp", Fixed: true},
		{From: 10000, To: 10100, Proto: "tcp", Fixed: true},
		{From: 11000, To: 11100, Proto: "tcp", Fixed: true},
	}
	if b != UFW || !slices.Equal(got, want) {
		t.Fatalf("List = %q\n%+v\nwant\n%+v", b, got, want)
	}
	h.calls = nil
	for _, o := range got[1:4] {
		if err := f.Withdraw(t.Context(), b, o); err != nil {
			t.Fatal(err)
		}
	}
	if want := []string{"ufw delete allow 443", "ufw delete limit 2222/tcp", "ufw delete allow 8000:8100/udp"}; !slices.Equal(h.calls, want) {
		t.Fatalf("calls = %q", h.calls)
	}
	if err := f.Withdraw(t.Context(), b, got[4]); err == nil || len(h.calls) != 3 {
		t.Fatalf("took back a profile's rule: %v, %q", err, h.calls)
	}
}

func TestListAndWithdrawFirewalld(t *testing.T) {
	h := &fakeHost{firewalld: "8443/tcp 2000-2100/udp", services: map[string]string{
		"ssh": "ssh\n  ports: 22/tcp\n  protocols: \n  source-ports: \n  modules: \n  destination: \n  includes: \n  helpers: \n",
		"dns": "dns\n  ports: 53/tcp 53/udp\n  protocols: \n",
	}}
	f := New(Options{Exec: h.exec})
	b, got := f.List(t.Context())
	want := []Opening{
		{From: 8443, To: 8443, Proto: "tcp"},
		{From: 2000, To: 2100, Proto: "udp"},
		{From: 53, To: 53, Proto: "tcp", Fixed: true},
		{From: 53, To: 53, Proto: "udp", Fixed: true},
		{From: 22, To: 22, Proto: "tcp", Fixed: true},
	}
	if b != Firewalld || !slices.Equal(got, want) {
		t.Fatalf("List = %q %+v", b, got)
	}
	h.calls = nil
	if err := f.Withdraw(t.Context(), b, got[1]); err != nil {
		t.Fatal(err)
	}
	if want := []string{"firewall-cmd --remove-port=2000-2100/udp", "firewall-cmd --permanent --remove-port=2000-2100/udp"}; !slices.Equal(h.calls, want) {
		t.Fatalf("calls = %q", h.calls)
	}
}

func TestListWithNoFirewall(t *testing.T) {
	f := New(Options{Exec: (&fakeHost{ufw: "Status: inactive\n"}).exec})
	if b, open := f.List(t.Context()); b != None || len(open) != 0 {
		t.Fatalf("List = %q %+v", b, open)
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
	ufw, firewalld string            // status output; "" for not installed
	services       map[string]string // firewalld's services by name, with what --info-service prints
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
	case name == "firewall-cmd" && args[0] == "--list-services":
		return []byte(strings.Join(slices.Sorted(maps.Keys(h.services)), " ") + "\n"), nil
	case name == "firewall-cmd" && strings.HasPrefix(args[0], "--info-service="):
		return []byte(h.services[strings.TrimPrefix(args[0], "--info-service=")]), nil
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
