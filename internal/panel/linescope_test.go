package panel

import (
	"encoding/base64"
	"net/http"
	"slices"
	"strings"
	"testing"
)

func TestVisitorKeptToSomeLines(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	expectStatus(t, f.do("PUT", "/api/settings", map[string]string{"publicHost": "vpn.example.com"}, withCookie(c)), http.StatusOK)
	public := decodeBody[lineDTO](t, f.do("POST", "/api/lines", realityLine("public", 443), withCookie(c)))
	customer := decodeBody[lineDTO](t, f.do("POST", "/api/lines", realityLine("customer", 8443), withCookie(c)))

	expectError(t, f.do("POST", "/api/clients", map[string]any{"name": "x", "lineIds": []int64{}}, withCookie(c)), http.StatusBadRequest, codeInvalid, "lineIds")
	expectError(t, f.do("POST", "/api/clients", map[string]any{"name": "x", "lineIds": []int64{99}}, withCookie(c)), http.StatusBadRequest, codeInvalid, "lineIds")

	w := f.do("POST", "/api/clients", map[string]any{"name": "vip", "lineIds": []int64{customer.ID, customer.ID}}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	vip := decodeBody[clientDTO](t, w)
	if !slices.Equal(vip.LineIDs, []int64{customer.ID}) {
		t.Fatalf("lineIds = %v, want [%d]", vip.LineIDs, customer.ID)
	}
	if a := f.lastAudit(); a.Detail != "lines → customer" {
		t.Errorf("audit = %+v", a)
	}
	if everyone := f.createClient(c, "everyone", 0); everyone.LineIDs != nil {
		t.Fatalf("a visitor made without lineIds has %v", everyone.LineIDs)
	}

	// The share page and the subscription carry only the visitor's own lines.
	linkLines := func() []int64 {
		t.Helper()
		got := decodeBody[shareResp](t, f.do("GET", "/api/clients/"+itoa(vip.ID)+"/share", nil, withCookie(c)))
		var ids []int64
		for _, l := range got.Links {
			ids = append(ids, l.LineID)
		}
		return ids
	}
	if got := linkLines(); !slices.Equal(got, []int64{customer.ID}) {
		t.Fatalf("share links for lines %v, want only %d", got, customer.ID)
	}
	stored, _ := f.st.GetClient(t.Context(), vip.ID)
	raw, _ := base64.StdEncoding.DecodeString(f.do("GET", "/sub/"+stored.SubToken, nil).Body.String())
	if n := strings.Count(string(raw), "vless://"); n != 1 || !strings.Contains(string(raw), ":8443?") {
		t.Fatalf("subscription = %q, want the 8443 line alone", raw)
	}

	path := "/api/clients/" + itoa(vip.ID)
	w = f.do("PUT", path, map[string]any{"name": "vip", "lineIds": nil}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if got := decodeBody[clientDTO](t, w); got.LineIDs != nil || f.lastAudit().Detail != "lines → all" {
		t.Fatalf("after null: lineIds %v, audit %q", got.LineIDs, f.lastAudit().Detail)
	}
	if got := linkLines(); !slices.Equal(got, []int64{public.ID, customer.ID}) {
		t.Fatalf("share links for lines %v, want both", got)
	}
	expectStatus(t, f.do("PUT", path, map[string]any{"name": "vip", "lineIds": []int64{public.ID}}, withCookie(c)), http.StatusOK)
	// An update that leaves the lines alone does not log them.
	expectStatus(t, f.do("PUT", path, map[string]any{"name": "vip 2", "lineIds": []int64{public.ID}}, withCookie(c)), http.StatusOK)
	if a := f.lastAudit(); a.Detail != "" {
		t.Errorf("audit after a rename = %q", a.Detail)
	}

	// Deleting its only line leaves the visitor on none, shown as [] rather than null.
	expectStatus(t, f.do("DELETE", "/api/lines/"+itoa(public.ID), nil, withCookie(c)), http.StatusNoContent)
	body := f.do("GET", "/api/clients", nil, withCookie(c)).Body.String()
	if !strings.Contains(body, `"name":"vip 2"`) || !strings.Contains(body, `"lineIds":[]`) {
		t.Fatalf("clients = %s", body)
	}
	if got := linkLines(); len(got) != 0 {
		t.Fatalf("a visitor on no line has links for %v", got)
	}
}

func TestLineListenAddress(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	body := realityLine("v4 only", 443)
	body["listen"] = " ::ffff:192.0.2.10 "
	w := f.do("POST", "/api/lines", body, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	created := decodeBody[lineDTO](t, w)
	if created.Listen != "192.0.2.10" {
		t.Fatalf("listen = %q, want the plain IPv4 address", created.Listen)
	}
	if l, _ := f.st.GetLine(t.Context(), created.ID); l.Listen != "192.0.2.10" {
		t.Fatalf("stored listen = %q", l.Listen)
	}
	for _, bad := range []string{"0.0.0.0", "::", "198.51.100.1", "vpn.example.com", "fe80::1%eth0", "192.0.2.10:443"} {
		body := xhttpLine("x", 8080)
		body["listen"] = bad
		expectError(t, f.do("POST", "/api/lines", body, withCookie(c)), http.StatusBadRequest, codeInvalid, "listen")
	}
	body = xhttpLine("v6", 8080)
	body["listen"] = "[2001:DB8::10]"
	if got := decodeBody[lineDTO](t, f.do("POST", "/api/lines", body, withCookie(c))); got.Listen != "2001:db8::10" {
		t.Fatalf("IPv6 listen = %q", got.Listen)
	}
	// Leaving it out of an update binds every address again.
	update := realityLine("v4 only", 443)
	update["reality"].(map[string]any)["publicKey"] = created.Reality.PublicKey
	w = f.do("PUT", "/api/lines/"+itoa(created.ID), update, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if got := decodeBody[lineDTO](t, w); got.Listen != "" {
		t.Fatalf("listen after an update without it = %q", got.Listen)
	}
}
