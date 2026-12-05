package panel

import (
	"net/http"
	"slices"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/hostfw"
)

// frontLine is a REALITY line on 443 that hands what it does not recognise to Naive line target.
func frontLine(name string, target int64, names ...string) map[string]any {
	m := realityLine(name, 443)
	r := m["reality"].(map[string]any)
	delete(r, "serverName")
	delete(r, "target")
	r["targetLineId"] = target
	r["serverNames"] = names
	return m
}

func lineNamed(t *testing.T, lines []lineDTO, name string) lineDTO {
	t.Helper()
	for _, l := range lines {
		if l.Name == name {
			return l
		}
	}
	t.Fatalf("no line %q in %+v", name, lines)
	return lineDTO{}
}

// A Naive line put behind a REALITY line shares its port: REALITY hands Caddy what it does not
// recognise, the Naive line listens on loopback, and its visitors dial the REALITY line's port.
func TestRealityInFrontOfNaive(t *testing.T) {
	f := withCaddy(newFixture(t, nil))
	c := f.setup()
	f.fw.set(hostfw.UFW)
	naive := decodeBody[lineDTO](t, f.do("POST", "/api/lines", naiveLine("naive", 18443), withCookie(c)))
	xhttp := decodeBody[lineDTO](t, f.do("POST", "/api/lines", xhttpLine("cdn", 2053), withCookie(c)))
	if got := f.fw.took(); !slices.Equal(got, []string{"open ufw 18443/tcp", "open ufw 2053/tcp"}) {
		t.Fatalf("firewall calls = %q", got)
	}

	for _, tc := range []struct {
		name  string
		body  map[string]any
		field string
	}{
		{"no such line", frontLine("r", 999, "n.example.com"), "reality.targetLineId"},
		{"not a Naive line", frontLine("r", xhttp.ID, "n.example.com"), "reality.targetLineId"},
		{"negative", frontLine("r", -1, "n.example.com"), "reality.targetLineId"},
		{"the Naive domain missing", frontLine("r", naive.ID, "www.example.com"), "reality.serverNames"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			expectError(t, f.do("POST", "/api/lines", tc.body, withCookie(c)), http.StatusBadRequest, codeInvalid, tc.field)
		})
	}

	f.fw.set(hostfw.UFW, hostfw.Rule{Port: 18443, Proto: "tcp"}, hostfw.Rule{Port: 2053, Proto: "tcp"})
	w := f.do("POST", "/api/lines", frontLine("front", naive.ID, "N.example.com", "www.example.com"), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	front := decodeBody[lineDTO](t, w)
	if front.Reality == nil || front.Reality.TargetLineID != naive.ID || front.Reality.Target != "127.0.0.1:18443" {
		t.Fatalf("created reality = %+v", front.Reality)
	}
	// The Naive line's own port is no longer for visitors.
	if got := f.fw.took(); !slices.Equal(got, []string{"open ufw 443/tcp", "close ufw 18443/tcp"}) {
		t.Fatalf("firewall calls = %q", got)
	}

	list := decodeBody[linesResp](t, f.do("GET", "/api/lines", nil, withCookie(c))).Lines
	if n := lineNamed(t, list, "naive"); n.Naive == nil || n.Naive.FrontLineID != front.ID || n.Firewall != "" {
		t.Fatalf("listed Naive line = %+v (firewall %q), want it shown behind line %d", n.Naive, n.Firewall, front.ID)
	}

	// Links and subscriptions send Naive visitors to the REALITY line's port, under the Naive domain.
	cl := f.createClient(c, "phone", 0)
	share := f.do("GET", "/api/clients/"+itoa(cl.ID)+"/share", nil, withCookie(c))
	expectStatus(t, share, http.StatusOK)
	if !strings.Contains(share.Body.String(), "@n.example.com:443#naive") {
		t.Fatalf("share = %s, want the Naive link on port 443", share.Body)
	}
	// A visitor kept to the Naive line reaches it through the REALITY line all the same.
	w = f.do("POST", "/api/clients", map[string]any{"name": "naive only", "lineIds": []int64{naive.ID}}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	only := decodeBody[clientDTO](t, w)
	onlyShare := func() string {
		w := f.do("GET", "/api/clients/"+itoa(only.ID)+"/share", nil, withCookie(c))
		expectStatus(t, w, http.StatusOK)
		return w.Body.String()
	}
	if got := onlyShare(); !strings.Contains(got, "@n.example.com:443#naive") || strings.Contains(got, "vless://") {
		t.Fatalf("share for the Naive-only visitor = %s, want only the Naive link on port 443", got)
	}

	// Moving the Naive line moves the REALITY target with it.
	moved := naiveLine("naive", 18444)
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(naive.ID), moved, withCookie(c)), http.StatusOK)
	list = decodeBody[linesResp](t, f.do("GET", "/api/lines", nil, withCookie(c))).Lines
	if r := lineNamed(t, list, "front"); r.Reality.Target != "127.0.0.1:18444" {
		t.Fatalf("REALITY target after the Naive line moved = %q", r.Reality.Target)
	}
	if got := f.fw.took(); slices.ContainsFunc(got, func(s string) bool { return strings.HasPrefix(s, "open") && strings.Contains(s, "1844") }) {
		t.Fatalf("firewall calls = %q, want the fronted line's port left shut", got)
	}

	// Nothing may leave the REALITY line pointing at a line that is not there.
	expectError(t, f.do("DELETE", "/api/lines/"+itoa(naive.ID), nil, withCookie(c)), http.StatusConflict, codeConflict, "line")
	off := naiveLine("naive", 18444)
	off["enabled"] = false
	expectError(t, f.do("PUT", "/api/lines/"+itoa(naive.ID), off, withCookie(c)), http.StatusConflict, codeConflict, "enabled")
	renamed := naiveLine("naive", 18444)
	renamed["naive"].(map[string]any)["domain"] = "other.example.com"
	expectError(t, f.do("PUT", "/api/lines/"+itoa(naive.ID), renamed, withCookie(c)), http.StatusConflict, codeConflict, "naive.domain")
	dropped := frontLine("front", naive.ID, "www.example.com")
	dropped["reality"].(map[string]any)["publicKey"] = front.Reality.PublicKey
	expectError(t, f.do("PUT", "/api/lines/"+itoa(front.ID), dropped, withCookie(c)), http.StatusBadRequest, codeInvalid, "reality.serverNames")

	// With the REALITY line off, the Naive line cannot be reached and is left out of links.
	frontOff := frontLine("front", naive.ID, "n.example.com")
	frontOff["enabled"] = false
	frontOff["reality"].(map[string]any)["publicKey"] = front.Reality.PublicKey
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(front.ID), frontOff, withCookie(c)), http.StatusOK)
	share = f.do("GET", "/api/clients/"+itoa(cl.ID)+"/share", nil, withCookie(c))
	if strings.Contains(share.Body.String(), "naive+https://") || !strings.Contains(share.Body.String(), "switched off") {
		t.Fatalf("share with the REALITY line off = %s", share.Body)
	}
	if got := onlyShare(); strings.Contains(got, "naive+https://") || !strings.Contains(got, "switched off") || strings.Contains(got, `"lineName":"front"`) {
		t.Fatalf("share for the Naive-only visitor with the REALITY line off = %s", got)
	}
	// Now the Naive line may be switched off, but not deleted while the REALITY line points at it.
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(naive.ID), off, withCookie(c)), http.StatusOK)
	expectError(t, f.do("DELETE", "/api/lines/"+itoa(naive.ID), nil, withCookie(c)), http.StatusConflict, codeConflict, "line")
	// A REALITY line cannot be switched on in front of a Naive line that is off.
	frontOn := frontLine("front", naive.ID, "n.example.com")
	frontOn["reality"].(map[string]any)["publicKey"] = front.Reality.PublicKey
	expectError(t, f.do("PUT", "/api/lines/"+itoa(front.ID), frontOn, withCookie(c)), http.StatusBadRequest, codeInvalid, "reality.targetLineId")

	// Pointing the REALITY line elsewhere frees the Naive line, which gets its own port back,
	// unless another program holds that port beside loopback: Caddy could not bind it.
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(naive.ID), moved, withCookie(c)), http.StatusOK)
	f.fw.set(hostfw.UFW, hostfw.Rule{Port: 443, Proto: "tcp"}, hostfw.Rule{Port: 2053, Proto: "tcp"})
	site := realityLine("front", 443)
	site["reality"].(map[string]any)["publicKey"] = front.Reality.PublicKey
	f.srv.portFreeOffLoopback = func(port int) bool { return port != 18444 }
	expectError(t, f.do("PUT", "/api/lines/"+itoa(front.ID), site, withCookie(c)), http.StatusConflict, codeConflict, "reality.targetLineId")
	if got := f.fw.took(); len(got) != 0 {
		t.Fatalf("firewall calls = %q after a refused change", got)
	}
	f.srv.portFreeOffLoopback = func(int) bool { return true }
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(front.ID), site, withCookie(c)), http.StatusOK)
	if got := f.fw.took(); !slices.Equal(got, []string{"open ufw 18444/tcp"}) {
		t.Fatalf("firewall calls = %q, want the Naive line's port opened again", got)
	}
	share = f.do("GET", "/api/clients/"+itoa(cl.ID)+"/share", nil, withCookie(c))
	if !strings.Contains(share.Body.String(), "@n.example.com:18444#naive") {
		t.Fatalf("share = %s, want the Naive link on its own port again", share.Body)
	}
	expectStatus(t, f.do("DELETE", "/api/lines/"+itoa(naive.ID), nil, withCookie(c)), http.StatusNoContent)
}

// Deleting the REALITY line frees the Naive line too.
func TestDeletingTheFrontFreesTheNaiveLine(t *testing.T) {
	f := withCaddy(newFixture(t, nil))
	c := f.setup()
	naive := decodeBody[lineDTO](t, f.do("POST", "/api/lines", naiveLine("naive", 18443), withCookie(c)))
	front := decodeBody[lineDTO](t, f.do("POST", "/api/lines", frontLine("front", naive.ID, "n.example.com"), withCookie(c)))
	f.fw.set(hostfw.Firewalld, hostfw.Rule{Port: 443, Proto: "tcp"})
	f.srv.portFreeOffLoopback = func(port int) bool { return port != 18443 }
	expectError(t, f.do("DELETE", "/api/lines/"+itoa(front.ID), nil, withCookie(c)), http.StatusConflict, codeConflict, "line")
	f.srv.portFreeOffLoopback = func(int) bool { return true }
	expectStatus(t, f.do("DELETE", "/api/lines/"+itoa(front.ID), nil, withCookie(c)), http.StatusNoContent)
	if got := f.fw.took(); !slices.Equal(got, []string{"open firewalld 18443/tcp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	list := decodeBody[linesResp](t, f.do("GET", "/api/lines", nil, withCookie(c))).Lines
	if n := lineNamed(t, list, "naive"); n.Naive.FrontLineID != 0 {
		t.Fatalf("Naive line still shown behind a deleted line: %+v", n.Naive)
	}
}
