package panel

import (
	"encoding/base64"
	"net/http"
	"slices"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/model"
)

func ssLineBody(name string, port int, method string) map[string]any {
	return map[string]any{"name": name, "protocol": "shadowsocks", "port": port, "enabled": true,
		"shadowsocks": map[string]any{"method": method}}
}

func socksLineBody(name string, port int) map[string]any {
	return map[string]any{"name": name, "protocol": "socks", "port": port, "enabled": true, "socks": map[string]any{}}
}

// The server's key is made on save, never sent back, kept while the method stays, and replaced
// when the method needs a key of another size; a key given is used.
func TestShadowsocksLineKey(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	storedKey := func(id int64) []byte {
		t.Helper()
		l, err := f.st.GetLine(t.Context(), id)
		if err != nil || l.Shadowsocks == nil {
			t.Fatalf("stored = %+v, err %v", l, err)
		}
		raw, err := base64.StdEncoding.DecodeString(l.Shadowsocks.Key)
		if err != nil {
			t.Fatalf("stored key %q is not standard base64", l.Shadowsocks.Key)
		}
		return raw
	}

	w := f.do("POST", "/api/lines", ssLineBody("landing", 23456, ""), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	if strings.Contains(w.Body.String(), `"key"`) {
		t.Fatalf("the server key was sent back: %s", w.Body.String())
	}
	line := decodeBody[lineDTO](t, w)
	if line.Shadowsocks == nil || line.Shadowsocks.Method != model.SS2022AES128 {
		t.Fatalf("created = %+v; want the default method", line.Shadowsocks)
	}
	first := storedKey(line.ID)
	if len(first) != 16 {
		t.Fatalf("key of %d bytes, want 16", len(first))
	}

	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(line.ID), ssLineBody("landing", 23456, model.SS2022AES128), withCookie(c)), http.StatusOK)
	if !slices.Equal(storedKey(line.ID), first) {
		t.Fatal("saving the line again changed its key")
	}
	expectStatus(t, f.do("POST", "/api/lines/"+itoa(line.ID)+"/disable", nil, withCookie(c)), http.StatusNoContent)
	expectStatus(t, f.do("POST", "/api/lines/"+itoa(line.ID)+"/enable", nil, withCookie(c)), http.StatusNoContent)
	if !slices.Equal(storedKey(line.ID), first) {
		t.Fatal("switching the line off and on changed its key")
	}

	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(line.ID), ssLineBody("landing", 23456, model.SS2022AES256), withCookie(c)), http.StatusOK)
	if k := storedKey(line.ID); len(k) != 32 {
		t.Fatalf("after the switch to %s the key has %d bytes, want 32", model.SS2022AES256, len(k))
	}

	given := make([]byte, 32)
	given[0] = 0xfb
	body := ssLineBody("landing", 23456, model.SS2022AES256)
	body["shadowsocks"].(map[string]any)["key"] = base64.RawURLEncoding.EncodeToString(given)
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(line.ID), body, withCookie(c)), http.StatusOK)
	if !slices.Equal(storedKey(line.ID), given) {
		t.Fatal("the key given was not the one stored")
	}

	body["shadowsocks"].(map[string]any)["key"] = base64.StdEncoding.EncodeToString(given[:16])
	expectError(t, f.do("PUT", "/api/lines/"+itoa(line.ID), body, withCookie(c)), http.StatusBadRequest, codeInvalid, "shadowsocks.key")
	expectError(t, f.do("POST", "/api/lines", ssLineBody("x", 23460, "2022-blake3-chacha20-poly1305"), withCookie(c)),
		http.StatusBadRequest, codeInvalid, "shadowsocks.method")
	expectError(t, f.do("POST", "/api/lines", map[string]any{"name": "x", "protocol": "shadowsocks", "port": 23461}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "shadowsocks")
}

// Off unless asked for; a client from before the switch saves the line without it, which leaves it
// as it was.
func TestLineMatchesVisitorsDistance(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	w := f.do("POST", "/api/lines", ssLineBody("landing", 23456, model.SS2022AES128), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	line := decodeBody[lineDTO](t, w)
	matches := func(want bool) {
		t.Helper()
		l, err := f.st.GetLine(t.Context(), line.ID)
		if err != nil {
			t.Fatal(err)
		}
		listed := decodeBody[struct{ Lines []lineDTO }](t, f.do("GET", "/api/lines", nil, withCookie(c)))
		if got := listed.Lines[0].Shadowsocks.MatchRTT; l.Shadowsocks.MatchRTT != want || got == nil || *got != want {
			t.Errorf("stored %v, listed %v, want %v", l.Shadowsocks.MatchRTT, got, want)
		}
	}
	matches(false)
	body := ssLineBody("landing", 23456, model.SS2022AES128)
	body["shadowsocks"].(map[string]any)["matchRtt"] = true
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(line.ID), body, withCookie(c)), http.StatusOK)
	matches(true)
	if got := f.lastAudit(); got.Action != "line.update" || got.Detail != "websites see visitors' distance" {
		t.Errorf("audit = %+v", got)
	}
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(line.ID), ssLineBody("landing", 23456, model.SS2022AES128), withCookie(c)), http.StatusOK)
	matches(true)
	body["shadowsocks"].(map[string]any)["matchRtt"] = false
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(line.ID), body, withCookie(c)), http.StatusOK)
	matches(false)
	if got := f.lastAudit(); got.Action != "line.update" || got.Detail != "websites see this server's distance" {
		t.Errorf("audit = %+v", got)
	}

	body = ssLineBody("another", 23457, model.SS2022AES128)
	body["shadowsocks"].(map[string]any)["matchRtt"] = true
	expectStatus(t, f.do("POST", "/api/lines", body, withCookie(c)), http.StatusCreated)
	if got := f.lastAudit(); got.Detail != "shadowsocks port 23457, websites see visitors' distance" {
		t.Errorf("audit = %+v", got)
	}
}

func TestServerLineDrafts(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	ss := decodeBody[lineDTO](t, f.do("POST", "/api/lines/draft", map[string]any{"protocol": "shadowsocks"}, withCookie(c)))
	if ss.Shadowsocks == nil || ss.Shadowsocks.Method != model.SS2022AES128 || ss.Shadowsocks.Key != "" ||
		!strings.HasPrefix(ss.Name, "SS2022 ") || ss.Port == 443 || ss.Port == 8388 {
		t.Fatalf("draft = %+v, shadowsocks %+v", ss, ss.Shadowsocks)
	}
	socks := decodeBody[lineDTO](t, f.do("POST", "/api/lines/draft", map[string]any{"protocol": "socks"}, withCookie(c)))
	if socks.SOCKS == nil || !strings.HasPrefix(socks.Name, "SOCKS5 ") || socks.Port == 1080 {
		t.Fatalf("draft = %+v", socks)
	}
}

// A Shadowsocks 2022 line holds its port on UDP as well as TCP: no other line may take either,
// and the firewall lets both in.
func TestShadowsocksLineHoldsTCPAndUDP(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	f.fw.set(hostfw.UFW)
	expectStatus(t, f.do("POST", "/api/lines", forwardLine("game", 23456, "udp"), withCookie(c)), http.StatusCreated)
	expectError(t, f.do("POST", "/api/lines", ssLineBody("landing", 23456, ""), withCookie(c)), http.StatusConflict, codeConflict, "port")

	w := f.do("POST", "/api/lines", ssLineBody("landing", 23457, ""), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	ss := decodeBody[lineDTO](t, w)
	if got := f.fw.took(); !slices.Equal(got[1:], []string{"open ufw 23457/tcp", "open ufw 23457/udp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	expectError(t, f.do("POST", "/api/lines", forwardLine("dns", 23457, "udp"), withCookie(c)), http.StatusConflict, codeConflict, "port")

	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(ss.ID), ssLineBody("landing", 23458, model.SS2022AES128), withCookie(c)), http.StatusOK)
	if got := f.fw.took(); !slices.Equal(got[3:], []string{"close ufw 23457/tcp", "close ufw 23457/udp", "open ufw 23458/tcp", "open ufw 23458/udp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	list := decodeBody[struct {
		Lines []lineDTO `json:"lines"`
	}](t, f.do("GET", "/api/lines", nil, withCookie(c)))
	for _, l := range list.Lines {
		if l.ID == ss.ID && l.Firewall != firewallOpen {
			t.Fatalf("firewall state = %q, want open on both transports", l.Firewall)
		}
	}
	expectStatus(t, f.do("DELETE", "/api/lines/"+itoa(ss.ID), nil, withCookie(c)), http.StatusNoContent)
	if got := f.fw.took(); !slices.Equal(got[7:], []string{"close ufw 23458/tcp", "close ufw 23458/udp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
}

// Xray answers a SOCKS5 UDP ASSOCIATE with a port of its own choosing, never the line's: the line
// holds its port on TCP alone, and that is all the firewall is asked to let in.
func TestSOCKSLineHoldsTCPOnly(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	f.fw.set(hostfw.UFW)
	expectStatus(t, f.do("POST", "/api/lines", socksLineBody("landing", 23457), withCookie(c)), http.StatusCreated)
	if got := f.fw.took(); !slices.Equal(got, []string{"open ufw 23457/tcp"}) {
		t.Fatalf("firewall calls = %q", got)
	}
	expectStatus(t, f.do("POST", "/api/lines", forwardLine("dns", 23457, "udp"), withCookie(c)), http.StatusCreated)
	expectError(t, f.do("POST", "/api/lines", forwardLine("ssh", 23457, "tcp"), withCookie(c)), http.StatusConflict, codeConflict, "port")
}

// Visitors get links for these lines, to paste into another server's exit; subscriptions leave
// them out and say so.
func TestServerLinesInShareButNotSubscriptions(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	expectStatus(t, f.do("PUT", "/api/settings", map[string]string{"publicHost": "203.0.113.7"}, withCookie(c)), http.StatusOK)
	reality := decodeBody[lineDTO](t, f.do("POST", "/api/lines", realityLine("tokyo", 443), withCookie(c)))
	ss := decodeBody[lineDTO](t, f.do("POST", "/api/lines", ssLineBody("to relays", 23456, ""), withCookie(c)))
	socks := decodeBody[lineDTO](t, f.do("POST", "/api/lines", socksLineBody("to relays socks", 23457), withCookie(c)))
	cl := f.createClient(c, "relay-ntt", 0)

	got := decodeBody[shareResp](t, f.do("GET", "/api/clients/"+itoa(cl.ID)+"/share", nil, withCookie(c)))
	var schemes []string
	for _, l := range got.Links {
		schemes = append(schemes, strings.SplitN(l.URI, "://", 2)[0])
	}
	if !slices.Equal(schemes, []string{"vless", "ss", "socks5"}) {
		t.Fatalf("links = %+v", got.Links)
	}
	for _, s := range got.Subscriptions {
		var ids []int64
		for _, o := range s.Omitted {
			ids = append(ids, o.LineID)
		}
		if !slices.Equal(ids, []int64{ss.ID, socks.ID}) {
			t.Fatalf("%s omits %+v, want the two server lines", s.Format, s.Omitted)
		}
	}
	w := f.do("GET", subPath(t, got.Subscriptions[0].URL), nil)
	expectStatus(t, w, http.StatusOK)
	raw, _ := base64.StdEncoding.DecodeString(w.Body.String())
	body := strings.Fields(string(raw))
	if len(body) != 1 || !strings.HasPrefix(body[0], "vless://") || !strings.HasSuffix(body[0], "#"+reality.Name) {
		t.Fatalf("subscription = %q, want the REALITY line alone", body)
	}
}
