package panel

import (
	"context"
	"fmt"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// Made-up WireGuard keys: 32 bytes each in standard base64.
const (
	wgPriv  = "+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+/8="
	wgPriv2 = "AAEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE="
	wgPub   = "bmB2L3dCR1ZyU3dzRlE2VmpNeDhVWmJtTlpRV3NTb0Q="
	wgPSK   = "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY="
)

func wgBody(name string, wg map[string]any) map[string]any {
	in := map[string]any{"privateKey": wgPriv, "addresses": []string{"172.16.0.2/32"}, "peerPublicKey": wgPub,
		"endpoint": "warp.example:2408", "reserved": []int{1, 2, 3}, "mtu": 1280}
	for k, v := range wg {
		in[k] = v
	}
	return map[string]any{"name": name, "region": "", "wireguard": in}
}

func TestWireGuardExitByHand(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	w := f.do("POST", "/api/exits", wgBody("", map[string]any{"preSharedKey": wgPSK}), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	if body := w.Body.String(); strings.Contains(body, wgPriv) || strings.Contains(body, wgPSK) {
		t.Fatalf("response leaks a key: %s", body)
	}
	e := decodeBody[exitDTO](t, w)
	// The name was resolved to its IPv4 address and kept for display.
	s := e.Summary
	if s.Protocol != model.ExitWireGuard || s.Host != "192.0.2.53" || s.Port != 2408 || !s.UDP || s.WireGuard == nil ||
		s.WireGuard.EndpointName != "warp.example" || !s.WireGuard.PreSharedKey || s.WireGuard.PeerPublicKey != wgPub ||
		fmt.Sprint(s.WireGuard.Reserved) != "[1 2 3]" || s.WireGuard.MTU != 1280 {
		t.Fatalf("summary = %+v %+v", s, s.WireGuard)
	}
	if e.Name != "WIREGUARD warp.example" {
		t.Errorf("default name = %q", e.Name)
	}
	if a := f.lastAudit(); a.Action != "exit.create" || a.Detail != "wireguard 192.0.2.53:2408" {
		t.Errorf("audit = %+v", a)
	}

	// An edit that leaves the keys out keeps them; null keeps the pre-shared key, "" removes it.
	path := fmt.Sprintf("/api/exits/%d", e.ID)
	expectStatus(t, f.do("PUT", path, wgBody("WARP", map[string]any{"privateKey": "", "endpoint": "162.159.192.1:2408", "mtu": 0}), withCookie(c)), http.StatusOK)
	got, err := f.st.GetExit(t.Context(), e.ID)
	if err != nil {
		t.Fatal(err)
	}
	if got.Params.WireGuard.PrivateKey != wgPriv || got.Params.WireGuard.PreSharedKey != wgPSK || got.Params.Host != "162.159.192.1" ||
		got.Params.WireGuard.EndpointName != "" || got.Params.WireGuard.MTU != 0 || got.Name != "WARP" {
		t.Fatalf("after edit = %+v %+v", got, got.Params.WireGuard)
	}
	expectStatus(t, f.do("PUT", path, wgBody("WARP", map[string]any{"privateKey": wgPriv2, "preSharedKey": ""}), withCookie(c)), http.StatusOK)
	got, _ = f.st.GetExit(t.Context(), e.ID)
	if got.Params.WireGuard.PrivateKey != wgPriv2 || got.Params.WireGuard.PreSharedKey != "" {
		t.Fatalf("new key / removed psk = %+v", got.Params.WireGuard)
	}
	// A name-only edit keeps everything.
	expectStatus(t, f.do("PUT", path, map[string]any{"name": "WARP 2", "region": "us"}, withCookie(c)), http.StatusOK)
	if again, _ := f.st.GetExit(t.Context(), e.ID); again.Params.WireGuard.PrivateKey != wgPriv2 || again.Name != "WARP 2" {
		t.Fatalf("rename changed the exit: %+v", again)
	}

	for _, tc := range []struct {
		body  map[string]any
		field string
	}{
		{wgBody("x", map[string]any{"privateKey": "short"}), "wireguard.privateKey"},
		{wgBody("x", map[string]any{"privateKey": ""}), "wireguard.privateKey"},
		{wgBody("x", map[string]any{"peerPublicKey": "nope"}), "wireguard.peerPublicKey"},
		{wgBody("x", map[string]any{"addresses": []string{}}), "wireguard.addresses"},
		{wgBody("x", map[string]any{"endpoint": "warp.example"}), "wireguard.endpoint"},
		{wgBody("x", map[string]any{"endpoint": "nowhere.invalid:2408"}), "wireguard.endpoint"},
		{wgBody("x", map[string]any{"reserved": []int{1, 2}}), "wireguard.reserved"},
		{wgBody("x", map[string]any{"mtu": 70000}), "wireguard.mtu"},
		{map[string]any{"name": "x", "link": ssLink, "freedom": map[string]any{}}, "link"},
		{map[string]any{"name": "x"}, "link"},
	} {
		expectError(t, f.do("POST", "/api/exits", tc.body, withCookie(c)), http.StatusBadRequest, codeInvalid, tc.field)
	}
	// Switching a link exit to WireGuard needs a private key: there is none to keep.
	ss := f.createExit(c, "SS", ssLink)
	expectError(t, f.do("PUT", fmt.Sprintf("/api/exits/%d", ss.ID), wgBody("SS", map[string]any{"privateKey": ""}), withCookie(c)),
		http.StatusBadRequest, codeInvalid, "wireguard.privateKey")
}

func TestWireGuardExitFromConfigFile(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	conf := "[Interface]\nPrivateKey = " + wgPriv + "\nAddress = 172.16.0.2/32, 2606:4700:110:8a36::1/128\nDNS = 1.1.1.1\n\n" +
		"[Peer]\nPublicKey = " + wgPub + "\nAllowedIPs = 0.0.0.0/0, ::/0\nEndpoint = engage.example:2408\n"
	w := f.do("POST", "/api/exits/parse", map[string]any{"link": conf}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if body := w.Body.String(); strings.Contains(body, wgPriv) || !strings.Contains(body, `"protocol":"wireguard"`) {
		t.Fatalf("preview = %s", body)
	}
	commented := strings.Replace(conf, "[Interface]\n", "[Interface] # local tunnel\n", 1)
	commented = strings.Replace(commented, "172.16.0.2/32, 2606:4700:110:8a36::1/128\n", "172.16.0.2/32, 2606:4700:110:8a36::1/128 # tunnel addresses\n", 1)
	preview := f.do("POST", "/api/exits/parse", map[string]any{"link": commented}, withCookie(c))
	expectStatus(t, preview, http.StatusOK)
	if preview.Body.String() != w.Body.String() {
		t.Fatalf("commented preview differs from plain preview")
	}
	e := f.createExit(c, "WARP", conf)
	if e.Summary.Host != "192.0.2.53" || e.Summary.WireGuard.EndpointName != "engage.example" || len(e.Summary.WireGuard.Addresses) != 2 {
		t.Fatalf("exit from config = %+v %+v", e.Summary, e.Summary.WireGuard)
	}
	expectError(t, f.do("POST", "/api/exits", map[string]any{"name": "x", "link": strings.Replace(conf, "engage.example", "gone.invalid", 1)}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "link.host")
	expectError(t, f.do("POST", "/api/exits", map[string]any{"name": "x", "link": strings.Replace(conf, wgPub, "bad", 1)}, withCookie(c)),
		http.StatusBadRequest, codeInvalid, "link.publicKey")
}

func TestFreedomExit(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	w := f.do("POST", "/api/exits", map[string]any{"name": "", "region": "",
		"freedom": map[string]any{"interface": " warp0 ", "sendThrough": "192.0.2.10", "domainStrategy": "UseIPv4"}}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	e := decodeBody[exitDTO](t, w)
	if e.Summary.Protocol != model.ExitFreedom || e.Summary.Freedom == nil || e.Summary.Freedom.Interface != "warp0" ||
		e.Summary.Freedom.SendThrough != "192.0.2.10" || e.Summary.Freedom.DomainStrategy != "UseIPv4" || e.Name != "FREEDOM warp0" {
		t.Fatalf("freedom exit = %+v %+v", e, e.Summary.Freedom)
	}
	if a := f.lastAudit(); a.Detail != "freedom via warp0 from 192.0.2.10" {
		t.Errorf("audit detail = %q", a.Detail)
	}
	plain := decodeBody[exitDTO](t, f.do("POST", "/api/exits", map[string]any{"freedom": map[string]any{}}, withCookie(c)))
	if plain.Name != "FREEDOM direct" {
		t.Errorf("bare freedom name = %q", plain.Name)
	}
	for _, tc := range []struct {
		freedom map[string]any
		field   string
	}{
		{map[string]any{"interface": "eth0; reboot"}, "freedom.interface"},
		{map[string]any{"sendThrough": "eth0"}, "freedom.sendThrough"},
		{map[string]any{"sendThrough": "0.0.0.0"}, "freedom.sendThrough"},
		{map[string]any{"domainStrategy": "PreferIPv4"}, "freedom.domainStrategy"},
	} {
		expectError(t, f.do("POST", "/api/exits", map[string]any{"name": "x", "freedom": tc.freedom}, withCookie(c)),
			http.StatusBadRequest, codeInvalid, tc.field)
	}

	// It can be the next hop of another exit, a visitor's exit and a rule's exit.
	line := f.createLineAt(c, "entry", 443)
	a := f.createExit(c, "A", realityLink("203.0.113.7", 443, "A"))
	expectStatus(t, f.do("PUT", "/api/routing", map[string]any{
		"lines": []any{map[string]any{"id": line.ID, "exitId": a.ID}},
		"exits": []any{map[string]any{"id": a.ID, "nextId": e.ID}},
	}, withCookie(c)), http.StatusOK)
	expectStatus(t, f.do("POST", "/api/rules", map[string]any{"domains": []string{"geosite:openai"}, "action": "exit", "exitId": e.ID}, withCookie(c)), http.StatusCreated)
	cl := f.createClient(c, "phone", 0)
	expectStatus(t, f.do("PUT", fmt.Sprintf("/api/clients/%d", cl.ID), map[string]any{"name": "phone", "exitId": e.ID}, withCookie(c)), http.StatusOK)
}

func TestWireGuardAndFreedomLatencyIsNotDialled(t *testing.T) {
	dialled := make(chan string, 8)
	f := newFixture(t, func(cfg *Config) {
		cfg.ExitRTT = func(_ context.Context, host string, _ int) (time.Duration, error) {
			dialled <- host
			return time.Millisecond, nil
		}
	})
	c := f.setup()
	line := f.createLineAt(c, "entry", 443)
	wg := decodeBody[exitDTO](t, f.do("POST", "/api/exits", wgBody("WARP", nil), withCookie(c)))
	fr := decodeBody[exitDTO](t, f.do("POST", "/api/exits", map[string]any{"name": "NIC", "freedom": map[string]any{"interface": "warp0"}}, withCookie(c)))
	expectStatus(t, f.do("PUT", "/api/routing", map[string]any{"lines": []any{map[string]any{"id": line.ID, "exitId": wg.ID}}}, withCookie(c)), http.StatusOK)
	got := decodeBody[struct {
		Exits []exitLatencyDTO `json:"exits"`
	}](t, f.do("GET", "/api/exits/latency", nil, withCookie(c)))
	why := map[int64]string{}
	for _, e := range got.Exits {
		why[e.ID] = e.Unmeasured
	}
	if why[wg.ID] != "udp" || why[fr.ID] != "local" {
		t.Errorf("unmeasured = %v", why)
	}
	select {
	case h := <-dialled:
		t.Errorf("dialled %s", h)
	case <-time.After(50 * time.Millisecond):
	}
}
