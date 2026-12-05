package panel

import (
	"context"
	"fmt"
	"net"
	"net/http"
	"slices"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/hostport"
	"github.com/Link2theWorld/mintyx/internal/model"
)

func TestValidHostnameShape(t *testing.T) {
	for _, h := range []string{
		"example.com",
		"a-b.example",
		"localhost",
		"xn--nxasmq6b.example",
		"1.example.com",
		strings.Repeat("a", 63) + ".example",
	} {
		if !validHostname(h) {
			t.Errorf("validHostname(%q) = false, want true", h)
		}
	}
	for _, h := range []string{
		"",
		".",
		".example.com",
		"example..com",
		"-bad.example",
		"bad-.example",
		"example.com.",
		"123",
		"123.456",
		"a.123",
		strings.Repeat("a", 64) + ".example",
	} {
		if validHostname(h) {
			t.Errorf("validHostname(%q) = true, want false", h)
		}
	}
	if validDialHost("123.456") {
		t.Error(`validDialHost("123.456") = true, want false`)
	}
	if !validDialHost("203.0.113.7") {
		t.Error(`validDialHost("203.0.113.7") = false, want true`)
	}
}

func TestLineValidation(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	with := func(mod func(m map[string]any)) map[string]any {
		m := realityLine("tokyo", 443)
		mod(m)
		return m
	}
	params := func(m map[string]any) map[string]any { return m["reality"].(map[string]any) }
	for _, tc := range []struct {
		name  string
		body  map[string]any
		field string
	}{
		{"empty name", with(func(m map[string]any) { m["name"] = "  " }), "name"},
		{"port zero", with(func(m map[string]any) { m["port"] = 0 }), "port"},
		{"port too high", with(func(m map[string]any) { m["port"] = 65536 }), "port"},
		{"reserved port", with(func(m map[string]any) { m["port"] = 2096 }), "port"},
		{"port not a number", with(func(m map[string]any) { m["port"] = "443" }), "port"},
		{"unknown protocol", with(func(m map[string]any) { m["protocol"] = "vmess" }), "protocol"},
		{"missing params block", with(func(m map[string]any) { delete(m, "reality") }), "reality"},
		{"reality without server name", with(func(m map[string]any) { params(m)["serverName"] = "" }), "reality.serverName"},
		{"reality malformed server name", with(func(m map[string]any) { params(m)["serverName"] = "-bad.example" }), "reality.serverName"},
		{"reality target without port", with(func(m map[string]any) { params(m)["target"] = "www.example.com" }), "reality.target"},
		{"reality target with a malformed host", with(func(m map[string]any) { params(m)["target"] = "bad host:443" }), "reality.target"},
		{"reality bad short id", with(func(m map[string]any) { params(m)["shortId"] = "xyz" }), "reality.shortId"},
		{"reality public key without private", with(func(m map[string]any) { params(m)["publicKey"] = "abc" }), "reality.publicKey"},
		{"bad host", with(func(m map[string]any) { m["host"] = "a b" }), "host"},
		{"malformed numeric host", with(func(m map[string]any) { m["host"] = "123.456" }), "host"},
		{"xhttp tls without cert", map[string]any{"name": "x", "protocol": "vless-xhttp", "port": 8443,
			"xhttp": map[string]any{"path": "/p", "domain": "cdn.example.com", "security": "tls", "keyFile": "/k"}}, "xhttp.certFile"},
		{"xhttp without domain", map[string]any{"name": "x", "protocol": "vless-xhttp", "port": 8443,
			"xhttp": map[string]any{"path": "/p", "security": "none"}}, "xhttp.domain"},
		{"xhttp bad security", map[string]any{"name": "x", "protocol": "vless-xhttp", "port": 8443,
			"xhttp": map[string]any{"path": "/p", "domain": "cdn.example.com", "security": "ssl"}}, "xhttp.security"},
		{"hysteria2 without key file", map[string]any{"name": "h", "protocol": "hysteria2", "port": 8443,
			"hysteria2": map[string]any{"domain": "h.example.com", "certFile": "/c"}}, "hysteria2.keyFile"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			w := f.do("POST", "/api/lines", tc.body, withCookie(c))
			expectError(t, w, http.StatusBadRequest, codeInvalid, tc.field)
		})
	}
	if lines, _ := f.st.ListLines(t.Context()); len(lines) != 0 {
		t.Fatalf("invalid requests stored %d lines", len(lines))
	}
	if n := f.eng.syncCount(); n != 0 {
		t.Fatalf("invalid requests synced %d times", n)
	}

	absoluteTarget := realityLine("absolute target", 443)
	absoluteTarget["reality"].(map[string]any)["target"] = "cover.example.:443"
	created := decodeBody[lineDTO](t, f.do("POST", "/api/lines", absoluteTarget, withCookie(c)))
	if created.Reality == nil || created.Reality.Target != "cover.example.:443" {
		t.Fatalf("created REALITY target = %+v; want cover.example.:443 preserved", created.Reality)
	}
	stored, err := f.st.GetLine(t.Context(), created.ID)
	if err != nil || stored.Reality == nil || stored.Reality.Target != "cover.example.:443" {
		t.Fatalf("stored REALITY target = %+v, err %v; want cover.example.:443 preserved", stored.Reality, err)
	}
}

func TestLineDuplicatePortConflict(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	expectStatus(t, f.do("POST", "/api/lines", realityLine("a", 443), withCookie(c)), http.StatusCreated)
	w := f.do("POST", "/api/lines", realityLine("b", 443), withCookie(c))
	expectError(t, w, http.StatusConflict, codeConflict, "port")
	expectStatus(t, f.do("POST", "/api/lines", xhttpLine("c", 8443), withCookie(c)), http.StatusCreated)
	expectError(t, f.do("POST", "/api/lines", xhttpLine("d", 8443), withCookie(c)), http.StatusConflict, codeConflict, "port")
}

func TestRealityLinesOnTwoPorts(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	first := decodeBody[lineDTO](t, f.do("POST", "/api/lines", realityLine("public", 443), withCookie(c)))
	// A second REALITY line on another port, for one customer or for the relays, is fine.
	w := f.do("POST", "/api/lines", realityLine("customer", 8443), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	second := decodeBody[lineDTO](t, w)
	if first.Port != 443 || second.Port != 8443 || first.Reality.PublicKey == second.Reality.PublicKey {
		t.Fatalf("lines = %+v and %+v, want 443 and 8443 with keys of their own", first, second)
	}
	// Only 443 is taken from other programs; another port must be free.
	if calls := f.ports.callsMade(); len(calls) != 1 || calls[0].port != 443 {
		t.Fatalf("FreeTCP calls = %+v, want only the one for 443", calls)
	}
	f.srv.portFree = func(_ string, port int, _ model.Network) bool { return port != 2053 }
	expectError(t, f.do("POST", "/api/lines", realityLine("busy", 2053), withCookie(c)), http.StatusConflict, codeConflict, "port")
	expectError(t, f.do("POST", "/api/lines", realityLine("again", 443), withCookie(c)), http.StatusConflict, codeConflict, "port")

	// Moving a line off 443 and back is an ordinary port change.
	body := realityLine("public", 9443)
	body["reality"].(map[string]any)["publicKey"] = first.Reality.PublicKey
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(first.ID), body, withCookie(c)), http.StatusOK)
	lines, err := f.st.ListLines(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if len(lines) != 2 || lines[0].Port != 9443 || lines[1].Port != 8443 {
		t.Fatalf("stored lines = %+v", lines)
	}
}

func TestRealityLineFreesPort443(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	f.ports.stopped = []hostport.Stopped{{Unit: "nginx.service", Name: "nginx"}, {PID: 812, Name: "python3"}}

	syncs := f.eng.syncCount()
	w := f.do("POST", "/api/lines", realityLine("tokyo", 443), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	calls := f.ports.callsMade()
	if len(calls) != 1 || calls[0].port != 443 {
		t.Fatalf("FreeTCP calls = %+v, want one for 443", calls)
	}
	// The panel's own Xray (pid 42 in the fake engine) is never stopped, and the port is
	// freed before Xray is given the new line, so it can bind.
	if !slices.Equal(calls[0].keep, []int{42}) || calls[0].syncs != syncs {
		t.Fatalf("FreeTCP call = %+v, want keep [42] before the sync", calls[0])
	}
	if f.eng.syncCount() != syncs+1 {
		t.Fatalf("syncs = %d, want one after freeing the port", f.eng.syncCount()-syncs)
	}
	e, _ := f.st.ListAudit(t.Context(), 2, 0)
	if e[1].Action != "port.free" || e[1].Target != "443/tcp" || e[1].Detail != "nginx.service, python3 (pid 812)" {
		t.Fatalf("audit = %+v, want what was stopped on 443/tcp", e[1])
	}
	if e[0].Action != "line.create" {
		t.Fatalf("latest audit = %+v, want the line", e[0])
	}

	// Nothing to free for another protocol or a disabled REALITY line.
	first := decodeBody[lineDTO](t, w)
	expectStatus(t, f.do("POST", "/api/lines", xhttpLine("cdn", 8443), withCookie(c)), http.StatusCreated)
	expectStatus(t, f.do("DELETE", "/api/lines/"+itoa(first.ID), nil, withCookie(c)), http.StatusNoContent)
	body := realityLine("later", 443)
	body["enabled"] = false
	later := decodeBody[lineDTO](t, f.do("POST", "/api/lines", body, withCookie(c)))
	if n := len(f.ports.callsMade()); n != 1 {
		t.Fatalf("FreeTCP calls = %d, want none for an XHTTP or a disabled REALITY line", n)
	}
	// Switching it on is when 443 is needed.
	body["enabled"] = true
	body["reality"].(map[string]any)["publicKey"] = later.Reality.PublicKey
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(later.ID), body, withCookie(c)), http.StatusOK)
	if n := len(f.ports.callsMade()); n != 2 {
		t.Fatalf("FreeTCP calls = %d, want one more when the line is switched on", n)
	}
}

func TestRealityLineRefusedWhen443CannotBeFreed(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	f.ports.err = &hostport.RefusedError{Port: 443, Holder: hostport.Process{PID: 700, Name: "sshd", Unit: "ssh.service"}, Reason: "stopping SSH would lock you out of the server"}

	syncs := f.eng.syncCount()
	w := f.do("POST", "/api/lines", realityLine("tokyo", 443), withCookie(c))
	expectError(t, w, http.StatusConflict, codeConflict, "port")
	if !strings.Contains(w.Body.String(), "ssh.service") {
		t.Fatalf("error does not name the holder: %s", w.Body)
	}
	if lines, _ := f.st.ListLines(t.Context()); len(lines) != 0 {
		t.Fatalf("a line whose port is held was kept: %+v", lines)
	}
	if f.eng.syncCount() != syncs {
		t.Fatal("a line whose port is held was given to Xray")
	}

	// Switching an existing line on is taken back the same way.
	f.ports.err = nil
	body := realityLine("tokyo", 443)
	body["enabled"] = false
	created := decodeBody[lineDTO](t, f.do("POST", "/api/lines", body, withCookie(c)))
	f.ports.err = hostport.ErrStillHeld
	body["enabled"] = true
	body["reality"].(map[string]any)["publicKey"] = created.Reality.PublicKey
	expectError(t, f.do("PUT", "/api/lines/"+itoa(created.ID), body, withCookie(c)), http.StatusConflict, codeConflict, "port")
	if l, _ := f.st.GetLine(t.Context(), created.ID); l.Enabled {
		t.Fatal("the line stayed on although 443 is still held")
	}
}

func TestRealityPrivateKeyHiddenAndPreserved(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	w := f.do("POST", "/api/lines", realityLine("tokyo", 443), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	if strings.Contains(w.Body.String(), "PRIVATEKEY") {
		t.Fatalf("create response leaks the private key: %s", w.Body)
	}
	created := decodeBody[lineDTO](t, w)
	if created.Reality == nil || created.Reality.PublicKey != "pub1" {
		t.Fatalf("created reality = %+v, want generated public key pub1", created.Reality)
	}
	if created.XHTTP != nil || created.Hysteria2 != nil {
		t.Fatal("response carries params blocks for other protocols")
	}

	w = f.do("GET", "/api/lines", nil, withCookie(c))
	if strings.Contains(w.Body.String(), "PRIVATEKEY") || strings.Contains(w.Body.String(), "rivate") {
		t.Fatalf("list leaks the private key: %s", w.Body)
	}

	upd := realityLine("tokyo renamed", 443)
	upd["reality"].(map[string]any)["publicKey"] = "pub1"
	path := "/api/lines/" + itoa(created.ID)
	w = f.do("PUT", path, upd, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if strings.Contains(w.Body.String(), "PRIVATEKEY") {
		t.Fatalf("update response leaks the private key: %s", w.Body)
	}
	stored, err := f.st.GetLine(t.Context(), created.ID)
	if err != nil {
		t.Fatal(err)
	}
	if stored.Name != "tokyo renamed" || stored.Reality.PrivateKey != "PRIVATEKEY1" || stored.Reality.PublicKey != "pub1" {
		t.Fatalf("after update stored = %q %+v, want renamed with key pair 1 kept", stored.Name, *stored.Reality)
	}

	upd["reality"].(map[string]any)["publicKey"] = "someone-elses-key"
	expectError(t, f.do("PUT", path, upd, withCookie(c)), http.StatusBadRequest, codeInvalid, "reality.publicKey")

	upd["reality"].(map[string]any)["publicKey"] = ""
	expectStatus(t, f.do("PUT", path, upd, withCookie(c)), http.StatusOK)
	stored, _ = f.st.GetLine(t.Context(), created.ID)
	if stored.Reality.PrivateKey != "PRIVATEKEY2" || stored.Reality.PublicKey != "pub2" {
		t.Fatalf("empty public key should regenerate the pair, got %+v", *stored.Reality)
	}
}

func TestLineUpdateCannotChangeProtocol(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	created := decodeBody[lineDTO](t, f.do("POST", "/api/lines", realityLine("a", 443), withCookie(c)))
	w := f.do("PUT", "/api/lines/"+itoa(created.ID), map[string]any{"name": "a", "protocol": "hysteria2", "port": 443,
		"hysteria2": map[string]any{"certFile": "/c", "keyFile": "/k"}}, withCookie(c))
	expectError(t, w, http.StatusBadRequest, codeInvalid, "protocol")
}

func TestLineUpdateKeepsEnabledWhenOmitted(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	body := realityLine("a", 443)
	body["enabled"] = false
	created := decodeBody[lineDTO](t, f.do("POST", "/api/lines", body, withCookie(c)))
	delete(body, "enabled")
	body["reality"].(map[string]any)["publicKey"] = created.Reality.PublicKey
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(created.ID), body, withCookie(c)), http.StatusOK)
	if l, _ := f.st.GetLine(t.Context(), created.ID); l.Enabled {
		t.Fatal("PUT without enabled re-enabled the line")
	}
}

func TestLineDraftSuggestsPortByProtocol(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	draftPort := func(protocol string) float64 {
		t.Helper()
		w := f.do("POST", "/api/lines/draft", map[string]string{"protocol": protocol}, withCookie(c))
		expectStatus(t, w, http.StatusOK)
		return decodeBody[map[string]any](t, w)["port"].(float64)
	}
	if p := draftPort("vless-reality"); p != 443 {
		t.Fatalf("REALITY draft port = %v, want 443", p)
	}
	// XHTTP never gets 443, which belongs to REALITY; it walks the CDN-friendly ports instead.
	if p := draftPort("vless-xhttp"); p != 8443 {
		t.Fatalf("first XHTTP draft port = %v, want 8443", p)
	}
	expectStatus(t, f.do("POST", "/api/lines", xhttpLine("cdn", 8443), withCookie(c)), http.StatusCreated)
	if p := draftPort("vless-xhttp"); p != 2053 {
		t.Fatalf("second XHTTP draft port = %v, want 2053", p)
	}
	expectStatus(t, f.do("POST", "/api/lines", realityLine("a", 443), withCookie(c)), http.StatusCreated)
	// With 443 held by a line, a further REALITY line is drafted on a free port of its own.
	if p := draftPort("vless-reality"); p == 443 || p < 10000 {
		t.Fatalf("REALITY draft port with 443 taken = %v, want a free high port", p)
	}
	// REALITY holds 443/tcp, which leaves 443/udp to Hysteria2.
	if p := draftPort("hysteria2"); p != 443 {
		t.Fatalf("Hysteria2 draft port = %v, want 443 (on UDP)", p)
	}
}

func hysteria2Line(name string, port int) map[string]any {
	return map[string]any{
		"name": name, "protocol": "hysteria2", "port": port, "enabled": true,
		"hysteria2": map[string]any{"domain": "h.example.com", "certFile": "/c", "keyFile": "/k"},
	}
}

// Hysteria2 is UDP, so it must not push REALITY off 443/tcp, nor the other way round.
func TestHysteria2AndRealityBothOn443(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	draft := func(protocol string) map[string]any {
		t.Helper()
		w := f.do("POST", "/api/lines/draft", map[string]string{"protocol": protocol}, withCookie(c))
		expectStatus(t, w, http.StatusOK)
		return decodeBody[map[string]any](t, w)
	}

	hy := draft("hysteria2")
	if hy["port"] != float64(443) {
		t.Fatalf("Hysteria2 draft port = %v, want 443", hy["port"])
	}
	hy["hysteria2"] = map[string]any{"certFile": "/c", "keyFile": "/k"}
	expectStatus(t, f.do("POST", "/api/lines", hy, withCookie(c)), http.StatusCreated)

	re := draft("vless-reality")
	if re["port"] != float64(443) {
		t.Fatalf("REALITY draft port after Hysteria2 = %v, want 443", re["port"])
	}
	expectStatus(t, f.do("POST", "/api/lines", re, withCookie(c)), http.StatusCreated)

	lines, err := f.st.ListLines(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	var networks []string
	for _, l := range lines {
		if l.Port != 443 {
			t.Fatalf("line %q is on port %d, want 443", l.Name, l.Port)
		}
		networks = append(networks, string(l.Protocol.Network()))
	}
	if !slices.Equal(networks, []string{"udp", "tcp"}) {
		t.Fatalf("lines on 443 use %v, want one udp and one tcp", networks)
	}

	// Each transport's 443 is still taken once.
	expectError(t, f.do("POST", "/api/lines", hysteria2Line("hy2", 443), withCookie(c)), http.StatusConflict, codeConflict, "port")
	expectError(t, f.do("POST", "/api/lines", xhttpLine("cdn", 443), withCookie(c)), http.StatusConflict, codeConflict, "port")
	if p := draft("hysteria2")["port"]; p == float64(443) {
		t.Fatal("a second Hysteria2 draft was given the taken 443/udp")
	}
	// The panel's reserved ports are TCP listeners; a UDP line may use the number.
	expectStatus(t, f.do("POST", "/api/lines", hysteria2Line("udp-2096", 2096), withCookie(c)), http.StatusCreated)
	expectError(t, f.do("POST", "/api/lines", xhttpLine("tcp-2096", 2096), withCookie(c)), http.StatusBadRequest, codeInvalid, "port")
}

// Xray exits when it cannot bind a line's port, taking every line down with it, so drafts and
// saves avoid ports another program on this server holds, on the line's own transport.
func TestLinesAvoidPortsOtherProgramsHold(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	taken := map[portKey]bool{{8443, model.TCP}: true, {443, model.UDP}: true}
	f.srv.portFree = func(_ string, port int, network model.Network) bool { return !taken[portKey{port, network}] }
	draftPort := func(protocol string) float64 {
		t.Helper()
		w := f.do("POST", "/api/lines/draft", map[string]string{"protocol": protocol}, withCookie(c))
		expectStatus(t, w, http.StatusOK)
		return decodeBody[map[string]any](t, w)["port"].(float64)
	}
	if p := draftPort("vless-xhttp"); p != 2053 {
		t.Fatalf("XHTTP draft port with 8443/tcp held elsewhere = %v, want 2053", p)
	}
	if p := draftPort("hysteria2"); p == 443 {
		t.Fatal("Hysteria2 was drafted on 443/udp, which another program holds")
	}
	// Saving a REALITY line frees 443/tcp itself, so it is still drafted there.
	if p := draftPort("vless-reality"); p != 443 {
		t.Fatalf("REALITY draft port = %v, want 443", p)
	}

	expectError(t, f.do("POST", "/api/lines", xhttpLine("cdn", 8443), withCookie(c)), http.StatusConflict, codeConflict, "port")
	w := f.do("POST", "/api/lines", hysteria2Line("hy", 443), withCookie(c))
	expectError(t, w, http.StatusConflict, codeConflict, "port")
	if !strings.Contains(w.Body.String(), "443/udp is in use by another program") {
		t.Fatalf("refusal = %s, want it to name 443/udp", w.Body)
	}
	// The transports are separate ports: 8443/udp and 443/tcp are free.
	expectStatus(t, f.do("POST", "/api/lines", hysteria2Line("hy", 8443), withCookie(c)), http.StatusCreated)
	expectStatus(t, f.do("POST", "/api/lines", realityLine("r", 443), withCookie(c)), http.StatusCreated)

	// A disabled line binds nothing, so it may wait on a held port; enabling it is refused.
	off := xhttpLine("off", 8443)
	off["enabled"] = false
	created := decodeBody[lineDTO](t, f.do("POST", "/api/lines", off, withCookie(c)))
	expectError(t, f.do("PUT", "/api/lines/"+itoa(created.ID), xhttpLine("off", 8443), withCookie(c)), http.StatusConflict, codeConflict, "port")

	// A port the line already serves is held by our own Xray: edits keep working, but moving the
	// line onto a port another program holds does not.
	created = decodeBody[lineDTO](t, f.do("POST", "/api/lines", xhttpLine("on", 2053), withCookie(c)))
	taken[portKey{2053, model.TCP}] = true
	taken[portKey{2083, model.TCP}] = true
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(created.ID), xhttpLine("renamed", 2053), withCookie(c)), http.StatusOK)
	expectError(t, f.do("PUT", "/api/lines/"+itoa(created.ID), xhttpLine("renamed", 2083), withCookie(c)), http.StatusConflict, codeConflict, "port")
	if l, _ := f.st.GetLine(t.Context(), created.ID); l.Port != 2053 {
		t.Fatalf("port after the refused move = %d, want 2053 kept", l.Port)
	}
}

// hostPortFree binds the port the way the line's listener will, on its own transport only.
func TestHostPortFree(t *testing.T) {
	l, err := net.Listen("tcp", ":0")
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	tcpPort := l.Addr().(*net.TCPAddr).Port
	if hostPortFree("", tcpPort, model.TCP) {
		t.Fatalf("%d/tcp has a listener but was reported free", tcpPort)
	}
	u, err := net.ListenPacket("udp", ":0")
	if err != nil {
		t.Fatal(err)
	}
	defer u.Close()
	udpPort := u.LocalAddr().(*net.UDPAddr).Port
	if hostPortFree("", udpPort, model.UDP) {
		t.Fatalf("%d/udp is bound but was reported free", udpPort)
	}
	l.Close()
	if !hostPortFree("", tcpPort, model.TCP) {
		t.Fatalf("%d/tcp was reported held after its listener closed", tcpPort)
	}
}

func TestLineDraftSuggestsFreePort(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()

	w := f.do("POST", "/api/lines/draft", map[string]string{"protocol": "vless-reality"}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	d := decodeBody[map[string]any](t, w)
	if _, has := d["id"]; has {
		t.Fatalf("draft has an id: %s", w.Body)
	}
	if d["port"] != float64(443) {
		t.Fatalf("draft port = %v, want 443", d["port"])
	}
	r := d["reality"].(map[string]any)
	if r["publicKey"] != "" || r["shortId"] == "" {
		t.Fatalf("draft reality = %v, want empty publicKey and a generated short id", r)
	}
	if r["serverName"] != "www.campus.example" || r["target"] != "www.campus.example:443" {
		t.Fatalf("draft cover site = %v / %v, want the picked site and its port 443", r["serverName"], r["target"])
	}
	// The draft must save as-is.
	expectStatus(t, f.do("POST", "/api/lines", d, withCookie(c)), http.StatusCreated)

	expectError(t, f.do("POST", "/api/lines/draft", map[string]string{"protocol": "trojan"}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "protocol")
}

func TestLineDraftPicksCoverSiteForRegion(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	w := f.do("POST", "/api/lines/draft", map[string]string{"protocol": "vless-reality", "region": "jp"}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	r := decodeBody[map[string]any](t, w)["reality"].(map[string]any)
	if r["serverName"] != "www.jp.example" || r["target"] != "www.jp.example:443" {
		t.Fatalf("draft cover site = %v / %v, want the site picked for region jp", r["serverName"], r["target"])
	}

	for _, protocol := range []string{"vless-reality", "hysteria2"} {
		w = f.do("POST", "/api/lines/draft", map[string]string{"protocol": protocol, "region": "mars"}, withCookie(c))
		expectError(t, w, http.StatusBadRequest, codeInvalid, "region")
	}
}

func TestLineDraftLeavesCoverSiteEmptyWhenNoneIsReachable(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.CoverSite = func(context.Context, string) string { return "" } })
	c := f.setup()
	w := f.do("POST", "/api/lines/draft", map[string]string{"protocol": "vless-reality"}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	r := decodeBody[map[string]any](t, w)["reality"].(map[string]any)
	// A guessed site would be saved unchecked; an empty field makes the admin choose.
	if r["serverName"] != "" || r["target"] != "" {
		t.Fatalf("draft cover site = %v / %v, want both empty", r["serverName"], r["target"])
	}
}

func TestLineDeleteSyncsAndAudits(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	created := decodeBody[lineDTO](t, f.do("POST", "/api/lines", realityLine("gone", 443), withCookie(c)))
	expectStatus(t, f.do("DELETE", "/api/lines/"+itoa(created.ID), nil, withCookie(c)), http.StatusNoContent)
	if n := f.eng.syncCount(); n != 2 {
		t.Fatalf("syncs = %d, want 2 (create + delete)", n)
	}
	e, _ := f.st.ListAudit(t.Context(), 1, 0)
	if e[0].Action != "line.delete" || e[0].Target != "gone" {
		t.Fatalf("audit = %+v", e[0])
	}
	expectError(t, f.do("DELETE", "/api/lines/"+itoa(created.ID), nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")
}

// A REALITY line moved from another panel keeps its key pair, short IDs and server names, so
// clients set up there connect unchanged.
func TestRealityLineTakesGivenKeyAndLists(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	body := realityLine("moved", 443)
	r := body["reality"].(map[string]any)
	r["privateKey"] = " dwdtCnMYpX08FsFyUbJmRd9ML4frwJkqsXf7pR25LCo= " // the RFC 7748 example key, standard base64
	r["serverNames"] = []string{"www.example.com", "cdn.example.com", "www.example.com"}
	r["shortIds"] = []string{"", "0A1B", "6ba85179e30d4fc2"}
	w := f.do("POST", "/api/lines", body, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	if strings.Contains(w.Body.String(), "pX08FsFy") {
		t.Fatalf("create response leaks the private key: %s", w.Body)
	}
	dto := decodeBody[lineDTO](t, w)
	if dto.Reality.PublicKey != "pub-of-dwdtCnMY" || dto.Reality.ServerName != "www.example.com" || dto.Reality.ShortID != "" ||
		!slices.Equal(dto.Reality.ServerNames, []string{"www.example.com", "cdn.example.com"}) ||
		!slices.Equal(dto.Reality.ShortIDs, []string{"", "0a1b", "6ba85179e30d4fc2"}) {
		t.Fatalf("reality = %+v", *dto.Reality)
	}
	stored, _ := f.st.GetLine(t.Context(), dto.ID)
	if stored.Reality.PrivateKey != "dwdtCnMYpX08FsFyUbJmRd9ML4frwJkqsXf7pR25LCo" {
		t.Errorf("stored private key = %q", stored.Reality.PrivateKey)
	}

	// An edit that sends the singular fields only, as older clients do, still works; the
	// echoed public key keeps the given pair.
	upd := realityLine("moved", 443)
	upd["reality"].(map[string]any)["publicKey"] = "pub-of-dwdtCnMY"
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(dto.ID), upd, withCookie(c)), http.StatusOK)
	stored, _ = f.st.GetLine(t.Context(), dto.ID)
	if stored.Reality.PrivateKey != "dwdtCnMYpX08FsFyUbJmRd9ML4frwJkqsXf7pR25LCo" || !slices.Equal(stored.Reality.ShortIDs, []string{"abcd"}) {
		t.Errorf("after a singular edit = %+v", *stored.Reality)
	}

	many := make([]string, 17)
	for i := range many {
		many[i] = fmt.Sprintf("s%d.example.com", i)
	}
	for _, tc := range []struct {
		name, key string
		value     any
		field     string
	}{
		{"short private key", "privateKey", "c2hvcnQ=", "reality.privateKey"},
		{"not base64", "privateKey", "not base64!", "reality.privateKey"},
		{"bad short ID", "shortIds", []string{"abc"}, "reality.shortIds"},
		{"no server names", "serverNames", []string{" "}, "reality.serverNames"},
		{"too many server names", "serverNames", many, "reality.serverNames"},
		{"bad server name", "serverNames", []string{"www.example.com", "not a host"}, "reality.serverNames"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			b := realityLine("x", 443)
			b["reality"].(map[string]any)[tc.key] = tc.value
			expectError(t, f.do("PUT", "/api/lines/"+itoa(dto.ID), b, withCookie(c)), http.StatusBadRequest, codeInvalid, tc.field)
		})
	}
}
