package panel

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func naiveLine(name string, port int) map[string]any {
	return map[string]any{
		"name": name, "protocol": "naive", "port": port, "enabled": true,
		"naive": map[string]any{"domain": "n.example.com", "certFile": "/c", "keyFile": "/k"},
	}
}

func withCaddy(f *fixture) *fixture {
	f.eng.withCaddy(&NaiveStatus{BinaryFound: true, Version: "2.11.7"})
	return f
}

func TestNaiveLineNeedsCaddy(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	expectError(t, f.do("POST", "/api/lines", naiveLine("n", 8443), withCookie(c)), http.StatusConflict, codeConflict, "protocol")
	f.eng.withCaddy(&NaiveStatus{BinaryFound: false})
	expectError(t, f.do("POST", "/api/lines", naiveLine("n", 8443), withCookie(c)), http.StatusConflict, codeConflict, "protocol")
	if lines, _ := f.st.ListLines(t.Context()); len(lines) != 0 {
		t.Fatalf("stored %d lines without Caddy", len(lines))
	}

	// A line saved while Caddy was there may be kept, but not switched back on without it.
	f.eng.withCaddy(&NaiveStatus{BinaryFound: true})
	off := naiveLine("n", 8443)
	off["enabled"] = false
	created := decodeBody[lineDTO](t, f.do("POST", "/api/lines", off, withCookie(c)))
	f.eng.withCaddy(nil)
	on := naiveLine("n", 8443)
	expectError(t, f.do("PUT", "/api/lines/"+itoa(created.ID), on, withCookie(c)), http.StatusConflict, codeConflict, "protocol")
	renamed := naiveLine("renamed", 8443)
	renamed["enabled"] = false
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(created.ID), renamed, withCookie(c)), http.StatusOK)
}

func TestNaiveLineValidation(t *testing.T) {
	f := withCaddy(newFixture(t, nil))
	c := f.setup()
	with := func(mod func(m, p map[string]any)) map[string]any {
		m := naiveLine("n", 8443)
		mod(m, m["naive"].(map[string]any))
		return m
	}
	for _, tc := range []struct {
		name  string
		body  map[string]any
		field string
	}{
		{"missing params", with(func(m, _ map[string]any) { delete(m, "naive") }), "naive"},
		{"no domain", with(func(_, p map[string]any) { p["domain"] = "" }), "naive.domain"},
		{"IP for a domain", with(func(_, p map[string]any) { p["domain"] = "203.0.113.7" }), "naive.domain"},
		{"no certificate", with(func(_, p map[string]any) { p["certFile"] = " " }), "naive.certFile"},
		{"no key", with(func(_, p map[string]any) { p["keyFile"] = "" }), "naive.keyFile"},
		{"host given", with(func(m, _ map[string]any) { m["host"] = "203.0.113.7" }), "host"},
		{"cover over http", with(func(_, p map[string]any) { p["cover"] = "http://www.example.org" }), "naive.cover"},
		{"cover with a path", with(func(_, p map[string]any) { p["cover"] = "https://www.example.org/blog" }), "naive.cover"},
		{"cover with a port", with(func(_, p map[string]any) { p["cover"] = "https://www.example.org:8443" }), "naive.cover"},
		{"cover is the line itself", with(func(_, p map[string]any) { p["cover"] = "https://N.example.com" }), "naive.cover"},
		{"cover not a host name", with(func(_, p map[string]any) { p["cover"] = "https://example..com" }), "naive.cover"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			expectError(t, f.do("POST", "/api/lines", tc.body, withCookie(c)), http.StatusBadRequest, codeInvalid, tc.field)
		})
	}
}

// A Naive line may show a website on this server, such as the one a REALITY line handed probes to
// before it handed them to this line, but not on a port where Caddy's requests would reach a line,
// a relay or the panel and come back round.
func TestNaiveLocalCoverSite(t *testing.T) {
	var asked []string
	f := withCaddy(newFixture(t, func(c *Config) {
		c.CoverHeaders = func(_ context.Context, host string) (http.Header, error) {
			asked = append(asked, host)
			return http.Header{}, nil
		}
	}))
	c := f.setup()
	reality := realityLine("front", 443)
	reality["reality"].(map[string]any)["target"] = "127.0.0.1:9443"
	reality["reality"].(map[string]any)["serverNames"] = []string{"n.example.com", "www.example.com"}
	front := decodeBody[lineDTO](t, f.do("POST", "/api/lines", reality, withCookie(c)))
	withCover := func(cover string) map[string]any {
		m := naiveLine("naive", 18443)
		m["naive"].(map[string]any)["cover"] = cover
		return m
	}

	w := f.do("POST", "/api/lines", withCover(" https://127.0.0.1:9443/ "), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	n := decodeBody[lineDTO](t, w)
	if n.Naive == nil || n.Naive.Cover != "https://127.0.0.1:9443" || n.CoverCDN != nil || len(asked) != 0 {
		t.Fatalf("created %+v, coverCdn %v, asked %q; want the cover stored as https://127.0.0.1:9443 and no site asked", n.Naive, n.CoverCDN, asked)
	}

	// The REALITY line now hands the Naive line what it does not recognise; the website stays the cover.
	reality["reality"].(map[string]any)["target"] = ""
	reality["reality"].(map[string]any)["targetLineId"] = n.ID
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(front.ID), reality, withCookie(c)), http.StatusOK)
	stored, err := f.st.GetLine(t.Context(), n.ID)
	if err != nil {
		t.Fatal(err)
	}
	if stored.Naive.Cover != "https://127.0.0.1:9443" {
		t.Fatalf("stored cover = %q", stored.Naive.Cover)
	}

	for _, tc := range []struct {
		cover, why string
	}{
		{"https://127.0.0.1:443", "the line front"},
		{"https://[::1]:443", "the line front"},
		{"https://127.0.0.1:18443", "this line's own port"},
		{"http://127.0.0.1:" + itoa(int64(stored.Naive.RelayPort)), "this line's relay"},
		{"https://127.0.0.1:2096", "the panel's own"},
		{"https://10.0.0.5:9443", "127.0.0.1 or [::1]"},
		{"https://127.0.0.1:9443/path", "no path"},
		{"https://127.0.0.1", "its port"},
		{"https://www.example.org:8443", "port 443"},
	} {
		w := f.do("PUT", "/api/lines/"+itoa(n.ID), withCover(tc.cover), withCookie(c))
		expectError(t, w, http.StatusBadRequest, codeInvalid, "naive.cover")
		if !strings.Contains(w.Body.String(), tc.why) {
			t.Errorf("cover %s refused with %s, want it to say %q", tc.cover, w.Body, tc.why)
		}
	}

	// A second Naive line may not show the first one's port, nor the first one's relay.
	other := naiveLine("other", 28443)
	other["naive"].(map[string]any)["cover"] = "https://127.0.0.1:18443"
	expectError(t, f.do("POST", "/api/lines", other, withCookie(c)), http.StatusBadRequest, codeInvalid, "naive.cover")
	other["naive"].(map[string]any)["cover"] = "http://127.0.0.1:" + itoa(int64(stored.Naive.RelayPort))
	expectError(t, f.do("POST", "/api/lines", other, withCookie(c)), http.StatusBadRequest, codeInvalid, "naive.cover")

	// Nor may a line take the website's port.
	expectError(t, f.do("POST", "/api/lines", xhttpLine("cdn", 9443), withCookie(c)), http.StatusConflict, codeConflict, "port")
	hy2 := map[string]any{"name": "hy2", "protocol": "hysteria2", "port": 9443, "enabled": true,
		"hysteria2": map[string]any{"certFile": "/c", "keyFile": "/k"}}
	expectStatus(t, f.do("POST", "/api/lines", hy2, withCookie(c)), http.StatusCreated)

	// A public cover site still loses its port and is asked about a CDN.
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(n.ID), withCover("https://www.example.org"), withCookie(c)), http.StatusOK)
	if len(asked) != 1 || asked[0] != "www.example.org" {
		t.Fatalf("asked %q, want www.example.org", asked)
	}
}

func TestNaiveBuiltinCoverSite(t *testing.T) {
	var asked []string
	f := withCaddy(newFixture(t, nil))
	f.srv.coverHeaders = func(_ context.Context, host string) (http.Header, error) {
		asked = append(asked, host)
		return http.Header{}, nil
	}
	c := f.setup()
	body := naiveLine("n", 8443)
	body["naive"].(map[string]any)["cover"] = " Builtin "
	w := f.do("POST", "/api/lines", body, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	if got := decodeBody[lineDTO](t, w); got.Naive.Cover != "builtin" || got.CoverCDN != nil || len(asked) != 0 {
		t.Fatalf("created %+v after asking %q; want the cover stored as builtin and no site asked", got.Naive, asked)
	}
}

func TestNaiveLineGetsAHiddenRelayPort(t *testing.T) {
	f := withCaddy(newFixture(t, nil))
	c := f.setup()
	w := f.do("POST", "/api/lines/draft", map[string]string{"protocol": "naive"}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	draft := decodeBody[lineDTO](t, w)
	if draft.Port != 8443 || draft.Naive == nil || draft.Name != "Naive 8443" || draft.Naive.Cover != "builtin" {
		t.Fatalf("draft = %+v", draft)
	}

	body := naiveLine("n", 8443)
	body["naive"].(map[string]any)["cover"] = "  www.Example.org/ "
	w = f.do("POST", "/api/lines", body, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	if strings.Contains(strings.ToLower(w.Body.String()), "relay") {
		t.Fatalf("the relay port leaked into the API: %s", w.Body)
	}
	created := decodeBody[lineDTO](t, w)
	if created.Naive == nil || created.Naive.Cover != "https://www.example.org" {
		t.Fatalf("created = %+v", created.Naive)
	}
	stored, err := f.st.GetLine(t.Context(), created.ID)
	if err != nil {
		t.Fatal(err)
	}
	relay := stored.Naive.RelayPort
	if relay < relayPortMin || relay > relayPortMax {
		t.Fatalf("relay port %d, want one in %d-%d", relay, relayPortMin, relayPortMax)
	}

	// An edit keeps the relay port: the API cannot see or set it.
	edit := naiveLine("renamed", 9443)
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(created.ID), edit, withCookie(c)), http.StatusOK)
	if stored, _ = f.st.GetLine(t.Context(), created.ID); stored.Naive.RelayPort != relay || stored.Port != 9443 {
		t.Fatalf("after edit: port %d relay %d, want 9443 and %d", stored.Port, stored.Naive.RelayPort, relay)
	}

	// No other TCP line may take the relay port; a UDP one may.
	expectError(t, f.do("POST", "/api/lines", xhttpLine("x", relay), withCookie(c)), http.StatusConflict, codeConflict, "port")
	expectStatus(t, f.do("POST", "/api/lines", hysteria2Line("h", relay), withCookie(c)), http.StatusCreated)
	// Nor a second Naive line's relay, nor a port something else is listening on.
	f.srv.loopbackFree = func(port int) bool { return port != relay+1 }
	w = f.do("POST", "/api/lines", naiveLine("second", 9444), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	second, _ := f.st.GetLine(t.Context(), decodeBody[lineDTO](t, w).ID)
	if p := second.Naive.RelayPort; p == relay || p == relay+1 || p < relayPortMin || p > relayPortMax {
		t.Fatalf("second relay port %d (first %d)", p, relay)
	}
}

// A Naive line's relay port is never its own public port, whether picked or edited into.
func TestNaiveRelayIsNotTheLinesOwnPort(t *testing.T) {
	f := withCaddy(newFixture(t, nil))
	c := f.setup()
	// The only loopback port free is the one the line asks for, so there is no relay to pick.
	f.srv.loopbackFree = func(port int) bool { return port == 24443 }
	expectError(t, f.do("POST", "/api/lines", naiveLine("n", 24443), withCookie(c)), http.StatusConflict, codeConflict, "port")

	f.srv.loopbackFree = func(int) bool { return true }
	created := decodeBody[lineDTO](t, f.do("POST", "/api/lines", naiveLine("n", 8443), withCookie(c)))
	stored, _ := f.st.GetLine(t.Context(), created.ID)
	relay := stored.Naive.RelayPort
	expectError(t, f.do("PUT", "/api/lines/"+itoa(created.ID), naiveLine("n", relay), withCookie(c)), http.StatusConflict, codeConflict, "port")
	if after, _ := f.st.GetLine(t.Context(), created.ID); after.Port != 8443 {
		t.Fatalf("port after the refused edit = %d, want 8443 kept", after.Port)
	}
}

// Caddy could not take a port another program listens on, and every Naive line would go down.
func TestNaiveLineAvoidsPortsOtherProgramsHold(t *testing.T) {
	f := withCaddy(newFixture(t, nil))
	c := f.setup()
	taken := map[int]bool{8443: true}
	f.srv.portFree = func(_ string, port int, _ model.Network) bool { return !taken[port] }

	w := f.do("POST", "/api/lines/draft", map[string]string{"protocol": "naive"}, withCookie(c))
	if p := decodeBody[lineDTO](t, w).Port; p != 9443 {
		t.Fatalf("Naive draft port with 8443 held elsewhere = %d, want 9443", p)
	}
	expectError(t, f.do("POST", "/api/lines", naiveLine("n", 8443), withCookie(c)), http.StatusConflict, codeConflict, "port")
	off := naiveLine("off", 8443)
	off["enabled"] = false
	created := decodeBody[lineDTO](t, f.do("POST", "/api/lines", off, withCookie(c)))
	expectError(t, f.do("PUT", "/api/lines/"+itoa(created.ID), naiveLine("off", 8443), withCookie(c)), http.StatusConflict, codeConflict, "port")

	// A port the line already serves is held by our own Caddy: edits keep working.
	created = decodeBody[lineDTO](t, f.do("POST", "/api/lines", naiveLine("on", 9443), withCookie(c)))
	taken[9443] = true
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(created.ID), naiveLine("renamed", 9443), withCookie(c)), http.StatusOK)
}

func TestNaiveDraftLeaves443ToReality(t *testing.T) {
	f := withCaddy(newFixture(t, nil))
	c := f.setup()
	expectStatus(t, f.do("POST", "/api/lines", xhttpLine("x", 8443), withCookie(c)), http.StatusCreated)
	w := f.do("POST", "/api/lines/draft", map[string]string{"protocol": "naive"}, withCookie(c))
	if p := decodeBody[lineDTO](t, w).Port; p != 9443 {
		t.Fatalf("Naive draft port with 8443 taken = %d, want 9443", p)
	}
}

func TestNaiveShareAndSubscriptions(t *testing.T) {
	f := withCaddy(newFixture(t, nil))
	c := f.setup()
	line := decodeBody[lineDTO](t, f.do("POST", "/api/lines", naiveLine("naive", 8443), withCookie(c)))
	cl := f.createClient(c, "phone", 0)
	w := f.do("GET", "/api/clients/"+itoa(cl.ID)+"/share", nil, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	got := decodeBody[struct {
		Links []struct {
			URI string `json:"uri"`
		} `json:"links"`
		Subscriptions []struct {
			Format  string `json:"format"`
			Omitted []struct {
				LineName string `json:"lineName"`
			} `json:"omitted"`
		} `json:"subscriptions"`
	}](t, w)
	stored, _ := f.st.GetClient(t.Context(), cl.ID)
	want := "naive+https://" + model.Client{ID: cl.ID}.StatsTag() + ":" + stored.Secret + "@n.example.com:8443#naive"
	if len(got.Links) != 1 || got.Links[0].URI != want {
		t.Fatalf("links = %+v, want %s", got.Links, want)
	}
	var formats []string
	for _, s := range got.Subscriptions {
		formats = append(formats, s.Format)
		omitted := len(s.Omitted) == 1 && s.Omitted[0].LineName == "naive"
		if (s.Format == "mihomo") != omitted {
			t.Errorf("%s subscription omits %+v", s.Format, s.Omitted)
		}
	}
	if strings.Join(formats, ",") != "links,mihomo,myntra" {
		t.Errorf("formats = %q, want links, mihomo and myntra", formats)
	}
	w = f.do("GET", "/sub/"+stored.SubToken+"?format=myntra", nil)
	expectStatus(t, w, http.StatusOK)
	if body := w.Body.String(); !strings.Contains(body, "type: naive") || !strings.Contains(body, "sni: n.example.com") {
		t.Errorf("myntra subscription:\n%s", body)
	}

	// Without a Naive line Myntra's format is the mihomo one, and is not offered.
	off := naiveLine("naive", 8443)
	off["enabled"] = false
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(line.ID), off, withCookie(c)), http.StatusOK)
	w = f.do("GET", "/api/clients/"+itoa(cl.ID)+"/share", nil, withCookie(c))
	if strings.Contains(w.Body.String(), "myntra") {
		t.Errorf("share without an enabled Naive line offers myntra: %s", w.Body)
	}
}

// A save that gives a Naive line a cover site behind a CDN says so: Caddy takes the CDN's headers
// off, and the admin should know why the site answers differently through the line.
func TestNaiveCoverBehindCDNIsReported(t *testing.T) {
	var asked []string
	f := withCaddy(newFixture(t, func(c *Config) {
		c.CoverHeaders = func(_ context.Context, host string) (http.Header, error) {
			asked = append(asked, host)
			switch host {
			case "www.cf.example":
				return http.Header{"Server": {"cloudflare"}, "Cf-Ray": {"8abc-NRT"}}, nil
			case "www.cache.example":
				return http.Header{"Via": {"1.1 varnish"}}, nil
			case "www.down.example":
				return nil, errors.New("connection refused")
			}
			return http.Header{"Server": {"nginx"}}, nil
		}
	}))
	c := f.setup()
	withCover := func(cover string) map[string]any {
		m := naiveLine("n", 8443)
		m["naive"].(map[string]any)["cover"] = cover
		return m
	}
	coverCDN := func(w *httptest.ResponseRecorder) *string {
		t.Helper()
		var out struct {
			CoverCDN *string `json:"coverCdn"`
		}
		if err := json.Unmarshal(w.Body.Bytes(), &out); err != nil {
			t.Fatalf("%v: %s", err, w.Body)
		}
		return out.CoverCDN
	}

	w := f.do("POST", "/api/lines", withCover("https://www.cf.example"), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	if got := coverCDN(w); got == nil || *got != "Cloudflare" {
		t.Fatalf("coverCdn = %v, want Cloudflare", got)
	}
	id := decodeBody[lineDTO](t, w).ID

	// Saving the line again with the same cover asks nobody and says nothing.
	asked = nil
	w = f.do("PUT", "/api/lines/"+itoa(id), withCover("https://www.cf.example/"), withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if got := coverCDN(w); got != nil || len(asked) != 0 {
		t.Fatalf("same cover: coverCdn = %v, asked %q; want neither", got, asked)
	}

	for _, tc := range []struct {
		cover string
		want  *string
	}{
		{"https://www.cache.example", new(string)},
		{"https://www.plain.example", nil},
		{"https://www.down.example", nil},
		{"", nil},
	} {
		w = f.do("PUT", "/api/lines/"+itoa(id), withCover(tc.cover), withCookie(c))
		expectStatus(t, w, http.StatusOK)
		if got := coverCDN(w); (got == nil) != (tc.want == nil) || got != nil && *got != *tc.want {
			t.Errorf("cover %q: coverCdn = %v, want %v", tc.cover, got, tc.want)
		}
	}
	if strings.Contains(strings.Join(asked, " "), "n.example.com") {
		t.Errorf("asked the line's own domain: %q", asked)
	}
}
