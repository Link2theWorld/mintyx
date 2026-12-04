package panel

import (
	"encoding/base64"
	"fmt"
	"net/http"
	"slices"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/model"
)

func forwardLine(name string, port int, network string, sources ...string) map[string]any {
	if sources == nil {
		sources = []string{}
	}
	return map[string]any{
		"name": name, "protocol": "forward", "port": port, "enabled": true,
		"forward": map[string]any{"host": "198.51.100.7", "port": 3389, "network": network, "sources": sources},
	}
}

func TestForwardLineCreateNormalizesAndAudits(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	body := forwardLine("office", 13389, "tcp", " 203.0.113.9/24 ", "", "::ffff:192.0.2.1", "192.0.2.1", "2001:db8::1")
	body["forward"].(map[string]any)["host"] = " [2001:db8::7] "
	w := f.do("POST", "/api/lines", body, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	got := decodeBody[lineDTO](t, w)
	want := forwardDTO{Host: "2001:db8::7", Port: 3389, Network: "tcp", Sources: []string{"203.0.113.0/24", "192.0.2.1", "2001:db8::1"}}
	if got.Protocol != "forward" || got.Forward == nil || !equalForward(*got.Forward, want) {
		t.Fatalf("created = %+v, forward %+v; want %+v", got, got.Forward, want)
	}
	stored, err := f.st.GetLine(t.Context(), got.ID)
	if err != nil || stored.Forward == nil || stored.Forward.Host != "2001:db8::7" || stored.Network() != model.TCP {
		t.Fatalf("stored = %+v, err %v", stored, err)
	}
	if a := f.lastAudit(); a.Action != "line.create" || a.Detail != "forward port 13389/tcp → [2001:db8::7]:3389 from 203.0.113.0/24, 192.0.2.1, 2001:db8::1" {
		t.Fatalf("audit = %+v", a)
	}

	// A draft for a forward line asks for the target; no port is preferred.
	draft := decodeBody[lineDTO](t, f.do("POST", "/api/lines/draft", map[string]any{"protocol": "forward"}, withCookie(c)))
	if draft.Forward == nil || draft.Forward.Network != "tcp" || draft.Forward.Sources == nil || draft.Port == 443 || !strings.HasPrefix(draft.Name, "Forward ") {
		t.Fatalf("draft = %+v, forward %+v", draft, draft.Forward)
	}

	// Changing the target is in the log too.
	body = forwardLine("office", 13389, "tcp")
	body["forward"].(map[string]any)["port"] = 3390
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(got.ID), body, withCookie(c)), http.StatusOK)
	if a := f.lastAudit(); a.Action != "line.update" || a.Detail != "forward port 13389/tcp → 198.51.100.7:3390" {
		t.Fatalf("audit = %+v", a)
	}
}

func equalForward(a, b forwardDTO) bool {
	return a.Host == b.Host && a.Port == b.Port && a.Network == b.Network && slices.Equal(a.Sources, b.Sources)
}

func TestForwardLineValidation(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	with := func(mod func(m, fw map[string]any)) map[string]any {
		m := forwardLine("fw", 13389, "tcp")
		mod(m, m["forward"].(map[string]any))
		return m
	}
	many := make([]string, maxForwardSources+1)
	for i := range many {
		many[i] = fmt.Sprintf("192.0.2.%d", i)
	}
	for _, tc := range []struct {
		name  string
		body  map[string]any
		field string
	}{
		{"missing block", with(func(m, _ map[string]any) { delete(m, "forward") }), "forward"},
		{"host given", with(func(m, _ map[string]any) { m["host"] = "vpn.example.com" }), "host"},
		{"no target", with(func(_, fw map[string]any) { fw["host"] = " " }), "forward.host"},
		{"malformed target", with(func(_, fw map[string]any) { fw["host"] = "a b" }), "forward.host"},
		{"loopback", with(func(_, fw map[string]any) { fw["host"] = "127.0.0.1" }), "forward.host"},
		{"loopback range", with(func(_, fw map[string]any) { fw["host"] = "127.8.0.1" }), "forward.host"},
		{"IPv6 loopback", with(func(_, fw map[string]any) { fw["host"] = "[::1]" }), "forward.host"},
		{"mapped loopback", with(func(_, fw map[string]any) { fw["host"] = "::ffff:127.0.0.1" }), "forward.host"},
		{"unspecified", with(func(_, fw map[string]any) { fw["host"] = "0.0.0.0" }), "forward.host"},
		{"localhost", with(func(_, fw map[string]any) { fw["host"] = "LocalHost" }), "forward.host"},
		{"under localhost", with(func(_, fw map[string]any) { fw["host"] = "api.localhost" }), "forward.host"},
		{"port zero", with(func(_, fw map[string]any) { fw["port"] = 0 }), "forward.port"},
		{"port too high", with(func(_, fw map[string]any) { fw["port"] = 70000 }), "forward.port"},
		{"both networks", with(func(_, fw map[string]any) { fw["network"] = "tcp,udp" }), "forward.network"},
		{"no network", with(func(_, fw map[string]any) { fw["network"] = "" }), "forward.network"},
		{"bad source", with(func(_, fw map[string]any) { fw["sources"] = []string{"office"} }), "forward.sources"},
		{"source with zone", with(func(_, fw map[string]any) { fw["sources"] = []string{"fe80::1%eth0"} }), "forward.sources"},
		{"too many sources", with(func(_, fw map[string]any) { fw["sources"] = many }), "forward.sources"},
		{"reserved port on tcp", forwardLine("fw", 2096, "tcp"), "port"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			expectError(t, f.do("POST", "/api/lines", tc.body, withCookie(c)), http.StatusBadRequest, codeInvalid, tc.field)
		})
	}
	if lines, _ := f.st.ListLines(t.Context()); len(lines) != 0 {
		t.Fatalf("invalid requests stored %d lines", len(lines))
	}
	// The panel's port is TCP only, so a UDP forward may use the number.
	expectStatus(t, f.do("POST", "/api/lines", forwardLine("dns", 2096, "udp"), withCookie(c)), http.StatusCreated)
	// A domain target is fine; it is looked up when a connection comes in.
	named := forwardLine("named", 13390, "tcp")
	named["forward"].(map[string]any)["host"] = "rdp.example"
	expectStatus(t, f.do("POST", "/api/lines", named, withCookie(c)), http.StatusCreated)
}

func TestForwardLinePortsFollowItsNetwork(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	f.fw.set(hostfw.UFW)
	expectStatus(t, f.do("POST", "/api/lines", realityLine("reality", 443), withCookie(c)), http.StatusCreated)
	// 443/tcp is REALITY's; 443/udp is free.
	expectError(t, f.do("POST", "/api/lines", forwardLine("clash", 443, "tcp"), withCookie(c)), http.StatusConflict, codeConflict, "port")
	w := f.do("POST", "/api/lines", forwardLine("game", 443, "udp"), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	game := decodeBody[lineDTO](t, w)
	if got := f.fw.took(); !slices.Equal(got, []string{"open ufw 443/tcp", "open ufw 443/udp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	// Switching the forward to TCP needs 443/tcp, which REALITY holds.
	expectError(t, f.do("PUT", "/api/lines/"+itoa(game.ID), forwardLine("game", 443, "tcp"), withCookie(c)), http.StatusConflict, codeConflict, "port")
	// Elsewhere it moves the rule over.
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(game.ID), forwardLine("game", 13389, "tcp"), withCookie(c)), http.StatusOK)
	if got := f.fw.took(); !slices.Equal(got[2:], []string{"close ufw 443/udp", "open ufw 13389/tcp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(game.ID), forwardLine("game", 13389, "udp"), withCookie(c)), http.StatusOK)
	if got := f.fw.took(); !slices.Equal(got[4:], []string{"close ufw 13389/tcp", "open ufw 13389/udp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	expectStatus(t, f.do("DELETE", "/api/lines/"+itoa(game.ID), nil, withCookie(c)), http.StatusNoContent)
	if got := f.fw.took(); !slices.Equal(got[6:], []string{"close ufw 13389/udp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
}

// A forward line has no visitors: it gives out no links, takes no exit and no rule.
func TestForwardLineHasNoVisitors(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	expectStatus(t, f.do("PUT", "/api/settings", map[string]string{"publicHost": "vpn.example.com"}, withCookie(c)), http.StatusOK)
	reality := decodeBody[lineDTO](t, f.do("POST", "/api/lines", realityLine("tokyo", 443), withCookie(c)))
	fwd := decodeBody[lineDTO](t, f.do("POST", "/api/lines", forwardLine("office", 13389, "tcp"), withCookie(c)))
	exit := f.createExit(c, "osaka", ssLink)

	expectError(t, f.do("POST", "/api/clients", map[string]any{"name": "x", "lineIds": []int64{reality.ID, fwd.ID}}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "lineIds")
	cl := f.createClient(c, "phone", 0)
	got := decodeBody[shareResp](t, f.do("GET", "/api/clients/"+itoa(cl.ID)+"/share", nil, withCookie(c)))
	if len(got.Links) != 1 || got.Links[0].LineID != reality.ID {
		t.Fatalf("links = %+v, want only the REALITY line", got.Links)
	}
	for _, s := range got.Subscriptions {
		if len(s.Omitted) != 0 {
			t.Fatalf("%s omits %+v; a forward line is not the visitor's to miss", s.Format, s.Omitted)
		}
	}
	for _, format := range []string{"", "?format=mihomo"} {
		w := f.do("GET", subPath(t, got.Subscriptions[0].URL)+format, nil)
		expectStatus(t, w, http.StatusOK)
		body := w.Body.String()
		if raw, err := base64.StdEncoding.DecodeString(body); err == nil {
			body = string(raw)
		}
		if strings.Contains(body, "office") || strings.Contains(body, "13389") || !strings.Contains(body, "tokyo") {
			t.Fatalf("subscription%s = %s", format, body)
		}
	}

	routing := decodeBody[routingDTO](t, f.do("GET", "/api/routing", nil, withCookie(c)))
	if len(routing.Lines) != 1 || routing.Lines[0].ID != reality.ID {
		t.Fatalf("routing lines = %+v, want only the REALITY line", routing.Lines)
	}
	expectError(t, f.do("PUT", "/api/routing", map[string]any{"lines": []any{map[string]any{"id": fwd.ID, "exitId": exit.ID}}}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "lines[0].exitId")
	// Listing it with no exit is harmless.
	expectStatus(t, f.do("PUT", "/api/routing", map[string]any{"lines": []any{map[string]any{"id": fwd.ID, "exitId": nil}}}, withCookie(c)), http.StatusOK)

	expectError(t, f.do("POST", "/api/rules", map[string]any{"name": "r", "lineIds": []int64{fwd.ID}, "domains": []string{"example.com"}, "action": "block"}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "lineIds")
}

// An exit that dials one of this server's forward lines is passed on, not looped back.
func TestExitThroughOwnForwardLineIsAllowed(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	f.createLineAt(c, "own", 8443)
	expectStatus(t, f.do("POST", "/api/lines", forwardLine("relay", 8388, "tcp"), withCookie(c)), http.StatusCreated)
	self := func(port string) string {
		return strings.Replace(strings.Replace(ssLink, "203.0.113.9", testHost, 1), "8388", port, 1)
	}
	expectError(t, f.do("POST", "/api/exits", map[string]any{"name": "loop", "link": self("8443")}, withCookie(c)), http.StatusBadRequest, codeInvalid, "link")
	expectStatus(t, f.do("POST", "/api/exits", map[string]any{"name": "relay", "link": self("8388")}, withCookie(c)), http.StatusCreated)
}
