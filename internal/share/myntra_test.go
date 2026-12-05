package share

import (
	"testing"

	"gopkg.in/yaml.v3"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func myntraProxies(t *testing.T, lines []model.Line, c model.Client) map[string]map[string]any {
	t.Helper()
	body, ctype, err := Render(FormatMyntra, lines, nil, c, "203.0.113.7")
	if err != nil {
		t.Fatalf("Render: %v", err)
	}
	if ctype != "text/yaml; charset=utf-8" {
		t.Errorf("content type = %q", ctype)
	}
	var doc mihomoDocParsed
	if err := yaml.Unmarshal(body, &doc); err != nil {
		t.Fatalf("yaml: %v\n%s", err, body)
	}
	out := map[string]map[string]any{}
	for _, p := range doc.Proxies {
		out[p["name"].(string)] = p
	}
	return out
}

// Myntra's format is mihomo's with the Naive lines in it. The Naive proxy names the same server as
// the Hysteria2 proxy, so Myntra pairs them and sends the Naive line's UDP through Hysteria2, and
// gives its own domain as the SNI.
func TestRenderMyntra(t *testing.T) {
	lines := []model.Line{realityLine(), hy2Line(""), naiveLine()}
	got := myntraProxies(t, lines, testClient())
	if len(got) != 3 {
		t.Fatalf("proxies = %v, want three", got)
	}
	n := got["Naive"]
	want := map[string]any{"name": "Naive", "type": "naive", "server": "203.0.113.7", "port": 8443,
		"username": "c7", "password": testUUID, "sni": "n.example.com"}
	if len(n) != len(want) {
		t.Errorf("naive proxy = %v, want %v", n, want)
	}
	for k, v := range want {
		if n[k] != v {
			t.Errorf("naive proxy %s = %#v, want %#v", k, n[k], v)
		}
	}
	if hy := got["Hy"]; hy["server"] != "203.0.113.7" || hy["udp"] != true {
		t.Errorf("hysteria2 proxy = %v", hy)
	}
	if om := Omitted(FormatMyntra, lines, "203.0.113.7"); len(om) != 0 {
		t.Errorf("myntra omitted = %+v, want none", om)
	}
}

func TestRenderMyntraNaiveServer(t *testing.T) {
	ownHost := hy2Line("")
	ownHost.Host = "hy.example.net"
	elsewhere := hy2Line("")
	c := testClient()
	c.LineIDs = []int64{naiveLine().ID}
	bound := func(l model.Line, listen string) model.Line { l.Listen = listen; return l }
	hyOn7 := bound(hy2Line(""), "203.0.113.7")
	hyOn7.Host = "203.0.113.7"
	hyOn8 := bound(hy2Line(""), "203.0.113.8")
	hyOn8.ID, hyOn8.Host = 5, "203.0.113.8"
	hyWildcard4, hyWildcard6 := hy2Line(""), hy2Line("")
	hyWildcard4.Host, hyWildcard6.Host = "203.0.113.7", "[2001:0db8:0:0::7]"
	for _, tc := range []struct {
		name   string
		lines  []model.Line
		client model.Client
		want   string
	}{
		// With no Hysteria2 line to pair with, the domain is what the certificate is for.
		{"no hysteria2 line", []model.Line{naiveLine()}, testClient(), "n.example.com"},
		{"hysteria2 with its own host", []model.Line{ownHost, naiveLine()}, testClient(), "hy.example.net"},
		{"hysteria2 the visitor may not use", []model.Line{elsewhere, naiveLine()}, c, "n.example.com"},
		// A Naive line bound to one address is not reached at another one's.
		{"naive bound elsewhere", []model.Line{hyOn7, bound(naiveLine(), "203.0.113.8")}, testClient(), "n.example.com"},
		{"naive bound with a hysteria2 line", []model.Line{hyOn7, hyOn8, bound(naiveLine(), "203.0.113.8")}, testClient(), "203.0.113.8"},
		{"naive bound to the advertised IPv4 of wildcard hysteria2", []model.Line{hyWildcard4, bound(naiveLine(), "203.0.113.7")}, testClient(), "203.0.113.7"},
		{"naive bound to the advertised IPv6 of wildcard hysteria2", []model.Line{hyWildcard6, bound(naiveLine(), "2001:db8::7")}, testClient(), "2001:0db8:0:0::7"},
		{"naive bound to a different IPv4 from wildcard hysteria2", []model.Line{hyWildcard4, bound(naiveLine(), "203.0.113.8")}, testClient(), "n.example.com"},
		{"naive bound to IPv6 with wildcard hysteria2 advertising IPv4", []model.Line{hyWildcard4, bound(naiveLine(), "2001:db8::7")}, testClient(), "n.example.com"},
		{"naive on every address", []model.Line{hyOn7, naiveLine()}, testClient(), "203.0.113.7"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := myntraProxies(t, tc.lines, tc.client)["Naive"]["server"]; got != tc.want {
				t.Errorf("naive server = %v, want %s", got, tc.want)
			}
		})
	}
}

// A Naive line behind a REALITY line is reached on that line's port and addresses, so it pairs
// with a Hysteria2 line only where the REALITY line listens.
func TestRenderMyntraFrontedNaive(t *testing.T) {
	front := realityLine()
	front.Listen = "203.0.113.8"
	front.Reality.TargetLineID = 9
	front.Reality.ServerNames = []string{"n.example.com"}
	hyOn7 := hy2Line("")
	hyOn7.Listen, hyOn7.Host = "203.0.113.7", "203.0.113.7"
	hyOn8 := hy2Line("")
	hyOn8.ID, hyOn8.Name, hyOn8.Listen, hyOn8.Host = 5, "Hy 8", "203.0.113.8", "203.0.113.8"
	n := naiveLine()
	n.Port = 18443
	got := myntraProxies(t, []model.Line{front, hyOn7, hyOn8, n}, testClient())["Naive"]
	if got["server"] != "203.0.113.8" || got["port"] != 443 {
		t.Fatalf("naive proxy = %v, want the REALITY line's address and port", got)
	}
}

// Myntra makes a group called Myntra and puts its own UDP proxy in place of one called Myntra UDP,
// so no line is given either name there; plain mihomo has no such names.
func TestRenderMyntraRenamesLinesClashingWithItsNames(t *testing.T) {
	group, udp := naiveLine(), hy2Line("")
	group.Name, udp.Name = "Myntra", "Myntra UDP"
	lines := []model.Line{group, udp}
	got := myntraProxies(t, lines, testClient())
	if _, ok := got["Myntra (2)"]; !ok || got["Myntra UDP (2)"] == nil || got["Myntra"] != nil || got["Myntra UDP"] != nil {
		t.Fatalf("myntra proxies = %v, want both renamed", got)
	}
	body, _, err := Render(FormatMihomo, lines, nil, testClient(), "203.0.113.7")
	if err != nil {
		t.Fatal(err)
	}
	var doc mihomoDocParsed
	if err := yaml.Unmarshal(body, &doc); err != nil || len(doc.Proxies) != 1 || doc.Proxies[0]["name"] != "Myntra UDP" {
		t.Fatalf("mihomo proxies = %v (%v), want the Hysteria2 line under its own name", doc.Proxies, err)
	}
}
