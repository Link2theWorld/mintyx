package exitlink

import (
	"errors"
	"net/url"
	"reflect"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// Test keys: 32 bytes each in standard base64, made up for these tests.
const (
	tWGPriv = "+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+/8="
	tWGPub  = "bmB2L3dCR1ZyU3dzRlE2VmpNeDhVWmJtTlpRV3NTb0Q="
	tWGPSK  = "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY="
)

func TestParseWireGuardConfig(t *testing.T) {
	conf := "[Interface]\r\n" +
		"PrivateKey = " + tWGPriv + "\r\n" +
		"Address = 172.16.0.2/32\r\n" +
		"address = 2606:4700:110:8A36::1/128\r\n" +
		"DNS = 1.1.1.1\r\n" +
		"MTU\t=\t1280\r\n" +
		"# Reserved = 9,9,9 is a comment\r\n" +
		"\r\n" +
		"[Peer]\r\n" +
		"PublicKey = " + tWGPub + "\r\n" +
		"AllowedIPs = 0.0.0.0/0\r\n" +
		"AllowedIPs = ::/0\r\n" +
		"Endpoint = Engage.cloudflareclient.com:2408\r\n" +
		"PersistentKeepalive = 25\r\n" +
		"Reserved = [12, 34, 56]\r\n"
	got, name, err := Parse("\n  " + conf)
	if err != nil {
		t.Fatal(err)
	}
	want := model.ExitParams{Protocol: model.ExitWireGuard, Host: "engage.cloudflareclient.com", Port: 2408,
		WireGuard: &model.WireGuardParams{PrivateKey: tWGPriv, PeerPublicKey: tWGPub,
			Addresses: []string{"172.16.0.2/32", "2606:4700:110:8a36::1/128"}, Reserved: []int{12, 34, 56}, MTU: 1280, KeepAlive: 25}}
	if !reflect.DeepEqual(got, want) || name != "" {
		t.Errorf("got %s %q\nwant %s", show(got), name, show(want))
	}

	// The smallest file: no MTU, keepalive off, a bare address, an IPv6 endpoint.
	got, _, err = Parse("[Interface]\nPrivateKey=" + tWGPriv + "\nAddress=10.0.0.2\n[Peer]\nPublicKey=" + tWGPub +
		"\nPresharedKey=" + tWGPSK + "\nEndpoint=[2001:db8::1]:51820\nPersistentKeepalive=off")
	if err != nil {
		t.Fatal(err)
	}
	if got.Host != "2001:db8::1" || got.Port != 51820 || got.WireGuard.PreSharedKey != tWGPSK ||
		!reflect.DeepEqual(got.WireGuard.Addresses, []string{"10.0.0.2/32"}) || got.WireGuard.KeepAlive != 0 || got.WireGuard.Reserved != nil {
		t.Errorf("minimal config = %s", show(got))
	}
}

func TestParseWireGuardLink(t *testing.T) {
	link := "wireguard://" + url.PathEscape(tWGPriv) + "@162.159.192.1:2408/?publickey=" + url.QueryEscape(tWGPub) +
		"&address=172.16.0.2%2F32,2606:4700:110:8a36::1/128&reserved=DAeA&mtu=1280&keepalive=15#WARP%20JP"
	got, name, err := Parse(link)
	if err != nil {
		t.Fatal(err)
	}
	want := model.ExitParams{Protocol: model.ExitWireGuard, Host: "162.159.192.1", Port: 2408,
		WireGuard: &model.WireGuardParams{PrivateKey: tWGPriv, PeerPublicKey: tWGPub,
			Addresses: []string{"172.16.0.2/32", "2606:4700:110:8a36::1/128"}, Reserved: []int{12, 7, 128}, MTU: 1280, KeepAlive: 15}}
	if !reflect.DeepEqual(got, want) || name != "WARP JP" {
		t.Errorf("got %s %q\nwant %s", show(got), name, show(want))
	}
	// wg:// with a raw key and "ip" for the addresses.
	got, _, err = Parse("wg://" + tWGPriv + "@example.com:51820?publickey=" + tWGPub + "&ip=10.0.0.2/32")
	if err != nil || got.Host != "example.com" || got.WireGuard.Addresses[0] != "10.0.0.2/32" {
		t.Errorf("wg:// = %s, %v", show(got), err)
	}
}

func TestParseWireGuardConfigInlineComments(t *testing.T) {
	conf := "[Interface]\nPrivateKey = " + tWGPriv + "\nAddress = 172.16.0.2/32\nMTU = 1280\n" +
		"[Peer]\nPublicKey = " + tWGPub + "\nEndpoint = example.com:51820\nReserved = 1,2,3"
	want, _, err := Parse(conf)
	if err != nil {
		t.Fatal(err)
	}
	lines := strings.Split(conf, "\n")
	for i, line := range lines {
		lines[i] = line + "\t# inline comment"
	}
	for _, prefix := range []string{"", "# generated configuration\r\n"} {
		got, name, err := Parse(prefix + strings.Join(lines, "\r\n"))
		if err != nil {
			t.Fatal(err)
		}
		if !reflect.DeepEqual(got, want) || name != "" {
			t.Errorf("got %s %q; want %s", show(got), name, show(want))
		}
	}
}

func TestParseReserved(t *testing.T) {
	for in, want := range map[string][]int{
		"": nil, "1,2,3": {1, 2, 3}, " [0, 255, 7] ": {0, 255, 7}, "1 2 3": {1, 2, 3}, "AAAA": {0, 0, 0}, "DAeA": {12, 7, 128},
	} {
		got, err := ParseReserved(in)
		if err != nil || !reflect.DeepEqual(got, want) {
			t.Errorf("ParseReserved(%q) = %v, %v; want %v", in, got, err, want)
		}
	}
	for _, in := range []string{"1,2", "1,2,3,4", "1,2,256", "a,b,c", "-1,0,0", "AAAAAA"} {
		if _, err := ParseReserved(in); err == nil {
			t.Errorf("ParseReserved(%q) accepted", in)
		}
	}
}

func TestWireGuardErrors(t *testing.T) {
	conf := func(iface, peer string) string {
		return "[Interface]\nPrivateKey = " + tWGPriv + "\nAddress = 172.16.0.2/32\n" + iface +
			"[Peer]\nPublicKey = " + tWGPub + "\nEndpoint = 162.159.192.1:2408\n" + peer
	}
	short := "c2hvcnQta2V5"
	link := "wireguard://" + tWGPriv + "@162.159.192.1:2408?publickey=" + tWGPub + "&address=172.16.0.2/32"
	for _, tc := range []struct{ name, text, part, problem string }{
		{"two peers", conf("", "[Peer]\nPublicKey = "+tWGPub+"\n"), "text", "more than one [Peer]"},
		{"no peer", "[Interface]\nPrivateKey = " + tWGPriv + "\n", "text", "no [Peer]"},
		{"unknown section", conf("[Wat]\n", ""), "text", "is not [Interface] or [Peer]"},
		{"stray line", conf("hello\n", ""), "text", "Key = value"},
		{"repeated key", conf("PrivateKey = "+tWGPriv+"\n", ""), "text", "repeats PrivateKey"},
		{"short private key", strings.Replace(conf("", ""), tWGPriv, short, 1), PartPrivateKey, "32 bytes"},
		{"bad psk", conf("", "PresharedKey = "+short+"\n"), PartPreSharedKey, "32 bytes"},
		{"bad address", conf("Address = 172.16.0.300/32\n", ""), PartAddresses, "172.16.0.300"},
		{"no port", strings.Replace(conf("", ""), ":2408", "", 1), PartEndpoint, "required"},
		{"bad mtu", conf("MTU = big\n", ""), PartMTU, "number"},
		{"tiny mtu", conf("MTU = 100\n", ""), PartMTU, "576"},
		{"bad reserved", conf("", "Reserved = 1,2\n"), PartReserved, "three numbers"},
		{"link key", strings.Replace(link, tWGPriv, short, 1), "userinfo", "private key"},
		{"link no key", "wireguard://162.159.192.1:2408?publickey=" + tWGPub, "userinfo", "missing"},
		{"link peer key", strings.Replace(link, tWGPub, short, 1), "publickey", "32 bytes"},
		{"link address", strings.Replace(link, "172.16.0.2/32", "nope", 1), "address", "nope"},
		{"link mtu", link + "&mtu=x", "mtu", "number"},
		{"link path", strings.Replace(link, ":2408", ":2408/x", 1), "text", "path"},
	} {
		_, _, err := Parse(tc.text)
		var e *Error
		if !errors.As(err, &e) || e.Part != tc.part || !strings.Contains(e.Problem, tc.problem) {
			t.Errorf("%s: err = %v; want part %s with %q", tc.name, err, tc.part, tc.problem)
			continue
		}
		if strings.Contains(err.Error(), short) || strings.Contains(err.Error(), tWGPriv) {
			t.Errorf("%s: error %q echoes a key", tc.name, err)
		}
	}
}
