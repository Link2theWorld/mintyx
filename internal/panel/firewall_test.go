package panel

import (
	"context"
	"errors"
	"net/http"
	"slices"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/model"
)

type linesResp struct {
	Lines    []lineDTO `json:"lines"`
	Firewall string    `json:"firewall"`
}

func (f *fixture) lineFirewalls(c *http.Cookie) (string, map[string]string) {
	f.t.Helper()
	got := decodeBody[linesResp](f.t, f.do("GET", "/api/lines", nil, withCookie(c)))
	states := map[string]string{}
	for _, l := range got.Lines {
		states[l.Name] = l.Firewall
	}
	return got.Firewall, states
}

func TestLinePortsOpenInUFW(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	// The admin let 443/tcp in long ago.
	f.fw.set(hostfw.UFW, hostfw.Rule{Port: 443, Proto: "tcp"})

	reality := decodeBody[lineDTO](t, f.do("POST", "/api/lines", realityLine("reality", 443), withCookie(c)))
	w := f.do("POST", "/api/lines", hysteria2Line("hy2", 8443), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	hy2 := decodeBody[lineDTO](t, w)
	// Hysteria2 runs on UDP; the port that was open already is not the panel's.
	if got := f.fw.took(); !slices.Equal(got, []string{"open ufw 8443/udp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	if a := f.lastAudit(); a.Action != "firewall.open" || a.Target != "hy2" || a.Detail != "8443/udp (ufw)" {
		t.Fatalf("audit = %+v", a)
	}
	if backend, states := f.lineFirewalls(c); backend != "ufw" || states["reality"] != firewallOpen || states["hy2"] != firewallOpen {
		t.Fatalf("list: %q %v", backend, states)
	}

	// Moving the line takes its old rule back and opens the new port.
	body := hysteria2Line("hy2", 9443)
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(hy2.ID), body, withCookie(c)), http.StatusOK)
	if got := f.fw.took(); !slices.Equal(got[1:], []string{"close ufw 8443/udp", "open ufw 9443/udp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	// Saving it again changes nothing.
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(hy2.ID), body, withCookie(c)), http.StatusOK)
	if got := f.fw.took(); len(got) != 3 {
		t.Fatalf("firewall calls = %q", got)
	}

	// Deleting a line takes back only the rule the panel added for it.
	expectStatus(t, f.do("DELETE", "/api/lines/"+itoa(hy2.ID), nil, withCookie(c)), http.StatusNoContent)
	expectStatus(t, f.do("DELETE", "/api/lines/"+itoa(reality.ID), nil, withCookie(c)), http.StatusNoContent)
	if got := f.fw.took(); !slices.Equal(got[3:], []string{"close ufw 9443/udp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	if snap := f.fw.Look(t.Context()); !snap.Allows(hostfw.Rule{Port: 443, Proto: "tcp"}) || snap.Allows(hostfw.Rule{Port: 9443, Proto: "udp"}) {
		t.Fatal("the admin's own rule went, or the panel's stayed")
	}
	if _, found, _ := f.st.FirewallRule(t.Context(), 9443, model.UDP); found {
		t.Fatal("the panel still records a rule it took back")
	}
}

func TestLinePortsWithAFirewallThePanelDoesNotKnow(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	expectStatus(t, f.do("POST", "/api/lines", hysteria2Line("hy2", 8443), withCookie(c)), http.StatusCreated)
	if got := f.fw.took(); len(got) != 0 {
		t.Fatalf("firewall calls = %q", got)
	}
	// No ufw or firewalld (say, nftables rules of the admin's own): the list says so, line by line.
	if backend, states := f.lineFirewalls(c); backend != "" || states["hy2"] != firewallUnknown {
		t.Fatalf("list: %q %v", backend, states)
	}
	body := f.do("GET", "/api/lines", nil, withCookie(c)).Body.String()
	if !strings.Contains(body, `"firewall":""`) || !strings.Contains(body, `"firewall":"unknown"`) {
		t.Fatalf("lines = %s", body)
	}
}

func TestLinePortThatCouldNotBeOpened(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	f.fw.set(hostfw.Firewalld)
	f.fw.fail = errors.New("firewall-cmd: not authorized")
	w := f.do("POST", "/api/lines", xhttpLine("cdn", 2053), withCookie(c))
	// The line stays; the firewall's refusal is logged and the list shows the port closed.
	expectStatus(t, w, http.StatusCreated)
	if a := f.lastAudit(); a.Action != "firewall.open.fail" || !strings.Contains(a.Detail, "2053/tcp: firewall-cmd: not authorized") {
		t.Fatalf("audit = %+v", a)
	}
	if _, found, _ := f.st.FirewallRule(t.Context(), 2053, model.TCP); found {
		t.Fatal("a rule that was never added is recorded")
	}
	// The list looks again at most once a minute.
	f.fw.fail = nil
	if _, states := f.lineFirewalls(c); states["cdn"] != firewallClosed {
		t.Fatalf("states = %v", states)
	}
	f.fw.set(hostfw.Firewalld, hostfw.Rule{Port: 2053, Proto: "tcp"})
	if _, states := f.lineFirewalls(c); states["cdn"] != firewallClosed {
		t.Fatalf("looked again within the minute: %v", states)
	}
	*f.clock = f.clock.Add(firewallLookEvery)
	if _, states := f.lineFirewalls(c); states["cdn"] != firewallOpen {
		t.Fatalf("states after a minute = %v", states)
	}
}

func TestFirewalldPermanentOpenFailureClosesRuntimePort(t *testing.T) {
	const port = "2053/tcp"
	var runtimeOpen bool
	var changes []string
	fw := hostfw.New(hostfw.Options{Exec: func(_ context.Context, name string, args ...string) ([]byte, error) {
		switch cmd := name + " " + strings.Join(args, " "); cmd {
		case "ufw status":
			return nil, errors.New("ufw not installed")
		case "firewall-cmd --state":
			return []byte("running"), nil
		case "firewall-cmd --list-ports":
			if runtimeOpen {
				return []byte(port), nil
			}
		case "firewall-cmd --add-port=" + port:
			runtimeOpen = true
			changes = append(changes, "open runtime")
		case "firewall-cmd --permanent --add-port=" + port:
			changes = append(changes, "open permanent")
			return nil, errors.New("permanent configuration write failed")
		case "firewall-cmd --remove-port=" + port:
			runtimeOpen = false
			changes = append(changes, "close runtime")
		default:
			t.Errorf("unexpected firewall command: %s", cmd)
		}
		return nil, nil
	}})
	f := newFixture(t, func(cfg *Config) { cfg.Firewall = fw })
	c := f.setup()
	w := f.do("POST", "/api/lines", xhttpLine("cdn", 2053), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	line := decodeBody[lineDTO](t, w)
	if a := f.lastAudit(); a.Action != "firewall.open.fail" || !strings.Contains(a.Detail, "permanent configuration write failed") {
		t.Errorf("audit = %+v, want permanent open failure", a)
	}
	if want := []string{"open runtime", "open permanent", "close runtime"}; !slices.Equal(changes, want) {
		t.Errorf("firewall changes = %v, want %v", changes, want)
	}
	if _, states := f.lineFirewalls(c); states["cdn"] != firewallClosed {
		t.Errorf("firewall states = %v, want cdn closed", states)
	}
	if _, owned, err := f.st.FirewallRule(t.Context(), 2053, model.TCP); err != nil || owned {
		t.Errorf("firewall rule owned = %v, err = %v; want no record", owned, err)
	}
	expectStatus(t, f.do("DELETE", "/api/lines/"+itoa(line.ID), nil, withCookie(c)), http.StatusNoContent)
	if runtimeOpen {
		t.Error("runtime port remained open after line deletion")
	}
}
