package panel

import (
	"context"
	"errors"
	"net/http"
	"reflect"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func TestTrafficPolicyDefaultsAndSaves(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()

	got := decodeBody[trafficDTO](t, f.do("GET", "/api/settings/traffic", nil, withCookie(c)))
	want := trafficDTO{BlockBitTorrent: true, BlockIPv6: true, IPv4Only: true,
		DNSServers: model.DefaultDNSServers(), DefaultDNSServers: model.DefaultDNSServers()}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("fresh panel: %+v, want every block but mainland China and IPv4 only on: %+v", got, want)
	}

	syncs := f.eng.syncCount()
	w := f.do("PUT", "/api/settings/traffic", map[string]any{
		"blockChina": true, "blockBitTorrent": true, "blockIPv6": false, "ipv4Only": true,
		"dnsServers": []string{" https://dns.example/dns-query ", "", "9.9.9.9"},
	}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	saved := decodeBody[trafficDTO](t, w)
	if !saved.BlockChina || !saved.BlockBitTorrent || saved.BlockIPv6 || !saved.IPv4Only ||
		!reflect.DeepEqual(saved.DNSServers, []string{"https://dns.example/dns-query", "9.9.9.9"}) {
		t.Fatalf("saved %+v", saved)
	}
	if f.eng.syncCount() != syncs+1 {
		t.Errorf("saving the policy did not apply it")
	}
	stored, err := f.st.TrafficPolicy(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if !stored.BlockChina || stored.BlockIPv6 || !reflect.DeepEqual(stored.DNSServers, saved.DNSServers) {
		t.Fatalf("stored %+v", stored)
	}
	entries, err := f.st.ListAudit(t.Context(), 1, 0)
	if err != nil {
		t.Fatal(err)
	}
	if e := entries[0]; e.Action != "settings.traffic" || e.Detail != "blockChina=on, blockIPv6=off, dnsServers=https://dns.example/dns-query 9.9.9.9" {
		t.Errorf("audit = %+v", e)
	}

	// Everything off with no DNS servers is allowed: there is no dns section to fill.
	expectStatus(t, f.do("PUT", "/api/settings/traffic", map[string]any{}, withCookie(c)), http.StatusOK)
	if got := decodeBody[trafficDTO](t, f.do("GET", "/api/settings/traffic", nil, withCookie(c))); got.BlockChina || got.IPv4Only || len(got.DNSServers) != 0 {
		t.Fatalf("after turning everything off: %+v", got)
	}
}

func TestTrafficPolicyRejectsBadDNSServers(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	for _, servers := range [][]string{
		{},
		{"ftp://1.1.1.1"},
		{"https://"},
		{"https://user@dns.example/dns-query"},
		{"https://dns.example/dns-query?x=1"},
		{"not a server"},
		{"8.8.8.8", "8.8.8.8"},
		{"1.1.1.1", "1.0.0.1", "8.8.8.8", "8.8.4.4", "9.9.9.9", "149.112.112.112", "208.67.222.222", "208.67.220.220", "94.140.14.14"},
	} {
		w := f.do("PUT", "/api/settings/traffic", map[string]any{"ipv4Only": true, "dnsServers": servers}, withCookie(c))
		expectError(t, w, http.StatusBadRequest, codeInvalid, "dnsServers")
	}
	for _, ok := range []string{"localhost", "2606:4700:4700::1111", "tcp://1.1.1.1:53", "quic+local://dns.example", "https+local://[2606:4700:4700::1111]/dns-query"} {
		expectStatus(t, f.do("PUT", "/api/settings/traffic", map[string]any{"ipv4Only": true, "dnsServers": []string{ok}}, withCookie(c)), http.StatusOK)
	}
}

// A policy Xray refuses, say the China block without geo files, must not stay in the store:
// at the next start Xray would refuse to run any line.
func TestTrafficPolicyXrayRefusesIsRolledBack(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	off := map[string]any{"blockChina": false, "ipv4Only": true, "dnsServers": []string{"1.1.1.1"}}
	expectStatus(t, f.do("PUT", "/api/settings/traffic", off, withCookie(c)), http.StatusOK)

	f.eng.refuseWhen(func(ctx context.Context) (string, bool) {
		p, _ := f.st.TrafficPolicy(ctx)
		return "failed to load geosite: cn", p.BlockChina
	})
	w := f.do("PUT", "/api/settings/traffic", map[string]any{"blockChina": true, "ipv4Only": true, "dnsServers": []string{"1.1.1.1"}}, withCookie(c))
	expectError(t, w, http.StatusBadRequest, codeInvalid, "traffic")
	if p, _ := f.st.TrafficPolicy(t.Context()); p.BlockChina {
		t.Fatal("the refused policy stayed in the store")
	}

	// Other engine failures keep the saved change and say 502.
	f.eng.refuseWhen(nil)
	f.eng.failSync(errors.New("xray binary not found"))
	w = f.do("PUT", "/api/settings/traffic", map[string]any{"blockIPv6": true}, withCookie(c))
	expectError(t, w, http.StatusBadGateway, codeEngine, "")
	if p, _ := f.st.TrafficPolicy(t.Context()); !p.BlockIPv6 {
		t.Fatal("a non-refusal engine failure rolled the policy back")
	}
}
