package engine

import (
	"context"
	"encoding/json"
	"errors"
	"math/rand/v2"
	"os"
	"reflect"
	"slices"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// testPublicKey is RFC 7748 §6.1 Alice's public key in base64url.
const testPublicKey = "hSDwCYkwp1R0i33ctD73Wg2_Og0mOBr066SpjqqbTmo"

func realityExit(id int64, next int64) model.Exit {
	return model.Exit{ID: id, Name: "reality", NextID: next, Params: model.ExitParams{
		Protocol: model.ExitVLESS, Host: "203.0.113.7", Port: 443, Secret: "b831381d-6324-4d53-ad4f-8cda48b30811",
		Flow: "xtls-rprx-vision", Encryption: "none", Transport: model.ExitTransport{Network: model.ExitRaw},
		Reality: &model.ExitReality{ServerName: "www.example.com", Fingerprint: "chrome", PublicKey: testPublicKey, ShortID: "0123abcd"},
	}}
}

func hy2Exit(id, next int64) model.Exit {
	return model.Exit{ID: id, Name: "hy2", NextID: next, Params: model.ExitParams{
		Protocol: model.ExitHysteria2, Host: "198.51.100.9", Port: 443, Secret: "hy-auth", ObfsPassword: "obfs-pass",
		TLS: &model.ExitTLS{ServerName: "hy.example.com", ALPN: []string{"h3"}},
	}}
}

func ssExit(id, next int64) model.Exit {
	return model.Exit{ID: id, Name: "ss", NextID: next, Params: model.ExitParams{
		Protocol: model.ExitShadowsocks, Host: "203.0.113.9", Port: 8388, Method: "2022-blake3-aes-128-gcm",
		Secret: "AAAAAAAAAAAAAAAAAAAAAA==",
	}}
}

func outboundByTag(t *testing.T, cfg jsonObj, tag string) jsonObj {
	t.Helper()
	for _, o := range at(t, cfg, "outbounds").([]any) {
		if o.(jsonObj)["tag"] == tag {
			return o.(jsonObj)
		}
	}
	t.Fatalf("no outbound tagged %q", tag)
	return nil
}

func buildWithExits(t *testing.T, lines []model.Line, exits []model.Exit) jsonObj {
	t.Helper()
	out, err := BuildConfig(lines, testClients, exits, Options{APIPort: 10085})
	if err != nil {
		t.Fatalf("BuildConfig: %v", err)
	}
	var cfg jsonObj
	if err := jsonUnmarshal(out, &cfg); err != nil {
		t.Fatal(err)
	}
	return cfg
}

func TestExitOutboundShapes(t *testing.T) {
	tests := []struct {
		name string
		exit model.Exit
		want string
	}{
		{"vless reality vision", realityExit(1, 0),
			`{"protocol":"vless","settings":{"address":"203.0.113.7","encryption":"none","flow":"xtls-rprx-vision","id":"b831381d-6324-4d53-ad4f-8cda48b30811","port":443},"streamSettings":{"network":"raw","realitySettings":{"fingerprint":"chrome","password":"` + testPublicKey + `","serverName":"www.example.com","shortId":"0123abcd"},"security":"reality"},"tag":"via-1"}`},
		{"trojan ws tls", model.Exit{ID: 1, Params: model.ExitParams{Protocol: model.ExitTrojan, Host: "t.example.com", Port: 443, Secret: "pw",
			Transport: model.ExitTransport{Network: model.ExitWS, Path: "/ws", Host: "cdn.example.com"},
			TLS:       &model.ExitTLS{ServerName: "t.example.com", ALPN: []string{"h2", "http/1.1"}, PinSHA256: "ab"}}},
			`{"protocol":"trojan","settings":{"address":"t.example.com","password":"pw","port":443},"streamSettings":{"network":"ws","security":"tls","tlsSettings":{"alpn":["h2","http/1.1"],"fingerprint":"chrome","pinnedPeerCertSha256":"ab","serverName":"t.example.com"},"wsSettings":{"host":"cdn.example.com","path":"/ws"}},"tag":"via-1"}`},
		{"vless xhttp tls", model.Exit{ID: 1, Params: model.ExitParams{Protocol: model.ExitVLESS, Host: "x.example.com", Port: 443, Secret: "id",
			Transport: model.ExitTransport{Network: model.ExitXHTTP, Path: "/p"}, TLS: &model.ExitTLS{ServerName: "x.example.com"}}},
			`{"protocol":"vless","settings":{"address":"x.example.com","encryption":"none","id":"id","port":443},"streamSettings":{"network":"xhttp","security":"tls","tlsSettings":{"fingerprint":"chrome","serverName":"x.example.com"},"xhttpSettings":{"mode":"auto","path":"/p"}},"tag":"via-1"}`},
		{"vless grpc multi", model.Exit{ID: 1, Params: model.ExitParams{Protocol: model.ExitVLESS, Host: "g.example.com", Port: 443, Secret: "id",
			Transport: model.ExitTransport{Network: model.ExitGRPC, ServiceName: "svc", Authority: "a.example.com", MultiMode: true},
			TLS:       &model.ExitTLS{ServerName: "g.example.com"}}},
			`{"protocol":"vless","settings":{"address":"g.example.com","encryption":"none","id":"id","port":443},"streamSettings":{"grpcSettings":{"authority":"a.example.com","multiMode":true,"serviceName":"svc"},"network":"grpc","security":"tls","tlsSettings":{"fingerprint":"chrome","serverName":"g.example.com"}},"tag":"via-1"}`},
		{"shadowsocks", ssExit(1, 0),
			`{"protocol":"shadowsocks","settings":{"address":"203.0.113.9","method":"2022-blake3-aes-128-gcm","password":"AAAAAAAAAAAAAAAAAAAAAA==","port":8388},"tag":"via-1"}`},
		{"socks with auth", model.Exit{ID: 1, Params: model.ExitParams{Protocol: model.ExitSOCKS, Host: "203.0.113.10", Port: 1080, Username: "u", Secret: "p"}},
			`{"protocol":"socks","settings":{"address":"203.0.113.10","pass":"p","port":1080,"user":"u"},"tag":"via-1"}`},
		{"socks without auth", model.Exit{ID: 1, Params: model.ExitParams{Protocol: model.ExitSOCKS, Host: "203.0.113.10", Port: 1080}},
			`{"protocol":"socks","settings":{"address":"203.0.113.10","port":1080},"tag":"via-1"}`},
		{"hysteria2 salamander", hy2Exit(1, 0),
			`{"protocol":"hysteria","settings":{"address":"198.51.100.9","port":443,"version":2},"streamSettings":{"finalmask":{"udp":[{"settings":{"password":"obfs-pass"},"type":"salamander"}]},"hysteriaSettings":{"auth":"hy-auth","version":2},"network":"hysteria","security":"tls","tlsSettings":{"alpn":["h3"],"serverName":"hy.example.com"}},"tag":"via-1"}`},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			out, err := ExitOutbound(tt.exit.ID, "via-1", tt.exit.Params, "", false)
			if err != nil {
				t.Fatal(err)
			}
			if got := mustJSON(t, out); got != tt.want {
				t.Errorf("outbound =\n  %s\nwant\n  %s", got, tt.want)
			}
		})
	}
}

func TestExitChainsShareOutboundsAndRouteAfterTheBlockRule(t *testing.T) {
	// L1 → 1 → 2 and L2 → 1 → 2 share both outbounds; L3 → 3 → 2 reaches 2 through another
	// dialer, so 2 is emitted twice under different paths; L4 has no exit.
	exits := []model.Exit{ssExit(2, 0), realityExit(1, 2), realityExit(3, 2), ssExit(9, 0)}
	lines := []model.Line{realityLine(1, 443), realityLine(2, 444), realityLine(3, 445), realityLine(4, 446)}
	lines[0].ExitID, lines[1].ExitID, lines[2].ExitID = 1, 1, 3
	cfg := buildWithExits(t, lines, exits)

	var tags []string
	for _, o := range at(t, cfg, "outbounds").([]any) {
		tags = append(tags, o.(jsonObj)["tag"].(string))
	}
	if want := []string{"direct", "block", "via-1", "via-1-2", "via-3", "via-3-2"}; !slices.Equal(tags, want) {
		t.Fatalf("outbound tags = %v, want %v (exit 9 is not wired, so absent)", tags, want)
	}
	assertEqual(t, "via-1-2 sockopt", at(t, outboundByTag(t, cfg, "via-1-2"), "streamSettings", "sockopt"), jsonObj{"dialerProxy": "via-1"})
	assertEqual(t, "via-3-2 sockopt", at(t, outboundByTag(t, cfg, "via-3-2"), "streamSettings", "sockopt"), jsonObj{"dialerProxy": "via-3"})
	if _, has := outboundByTag(t, cfg, "via-1")["streamSettings"].(jsonObj)["sockopt"]; has {
		t.Error("the first hop must dial directly")
	}

	if ds := at(t, cfg, "routing", "domainStrategy"); ds != "IPOnDemand" {
		t.Errorf("domainStrategy with exits = %v, want IPOnDemand so names are resolved for the block rule", ds)
	}
	rules := at(t, cfg, "routing", "rules").([]any)
	if len(rules) != 5 || rules[1].(jsonObj)["outboundTag"] != blockTag {
		t.Fatalf("rules = %v, want api, block, then one rule per chained line", rules)
	}
	for i, want := range []struct{ line, tag string }{{"line-1", "via-1-2"}, {"line-2", "via-1-2"}, {"line-3", "via-3-2"}} {
		assertEqual(t, "rule", rules[2+i], jsonObj{"inboundTag": []any{want.line}, "outboundTag": want.tag})
	}
}

func TestVisionLetsUDP443ThroughToAHysteria2Hop(t *testing.T) {
	lines := []model.Line{realityLine(1, 443), realityLine(2, 444)}
	lines[0].ExitID, lines[1].ExitID = 1, 3
	trojan := model.Exit{ID: 3, NextID: 4, Params: model.ExitParams{Protocol: model.ExitTrojan, Host: "t.example.com", Port: 443, Secret: "pw",
		TLS: &model.ExitTLS{ServerName: "t.example.com"}}}
	cfg := buildWithExits(t, lines, []model.Exit{realityExit(1, 2), hy2Exit(2, 0), trojan, hy2Exit(4, 0)})
	if flow := at(t, outboundByTag(t, cfg, "via-1"), "settings", "flow"); flow != visionUDP443Flow {
		t.Errorf("Vision in front of Hysteria2 has flow %v, want %s", flow, visionUDP443Flow)
	}
	if _, has := at(t, outboundByTag(t, cfg, "via-3"), "settings").(jsonObj)["flow"]; has {
		t.Error("Trojan in front of Hysteria2 gained a flow")
	}
	assertEqual(t, "hysteria hop dialer", at(t, outboundByTag(t, cfg, "via-1-2"), "streamSettings", "sockopt"), jsonObj{"dialerProxy": "via-1"})
}

// A Shadowsocks or SOCKS5 last hop on port 443 behind a Vision relay sends its UDP to 443 through
// the relay; plain Vision would drop it ("XTLS rejected UDP/443 traffic").
func TestVisionLetsUDP443ThroughToEveryHopThatSendsUDP(t *testing.T) {
	ss443 := ssExit(2, 0)
	ss443.Params.Port = 443
	socks := model.Exit{ID: 2, Params: model.ExitParams{Protocol: model.ExitSOCKS, Host: "203.0.113.10", Port: 443, Username: "u", Secret: "p"}}
	wg := wireGuardExit(2, 0)
	trojan := model.Exit{ID: 2, Params: model.ExitParams{Protocol: model.ExitTrojan, Host: "t.example.com", Port: 443, Secret: "pw",
		TLS: &model.ExitTLS{ServerName: "t.example.com"}}}
	tests := []struct {
		name string
		next model.Exit
		want any
	}{
		{"shadowsocks 2022", ss443, visionUDP443Flow},
		{"socks5", socks, visionUDP443Flow},
		{"wireguard", wg, visionUDP443Flow},
		{"hysteria2", hy2Exit(2, 0), visionUDP443Flow},
		// UDP rides inside these hops' TCP connection: nothing to let through.
		{"vless reality", realityExit(2, 0), vlessVisionFlow},
		{"trojan", trojan, vlessVisionFlow},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			line := realityLine(1, 443)
			line.ExitID = 1
			cfg := buildWithExits(t, []model.Line{line}, []model.Exit{realityExit(1, 2), tt.next})
			if flow := at(t, outboundByTag(t, cfg, "via-1"), "settings", "flow"); flow != tt.want {
				t.Errorf("Vision in front of %s has flow %v, want %v", tt.name, flow, tt.want)
			}
			if flow, has := at(t, outboundByTag(t, cfg, "via-1-2"), "settings").(jsonObj)["flow"]; has && flow != vlessVisionFlow {
				t.Errorf("the last hop has flow %v; only the hop in front of it may change", flow)
			}
		})
	}
	// A Vision exit that is itself the last hop keeps plain Vision: visitors' QUIC must not pass.
	line := realityLine(1, 443)
	line.ExitID = 2
	cfg := buildWithExits(t, []model.Line{line}, []model.Exit{ssExit(2, 1), realityExit(1, 0)})
	if flow := at(t, outboundByTag(t, cfg, "via-2-1"), "settings", "flow"); flow != vlessVisionFlow {
		t.Errorf("Vision as the last hop has flow %v, want %s", flow, vlessVisionFlow)
	}
}

func TestExitChainErrors(t *testing.T) {
	line := realityLine(1, 443)
	tests := []struct {
		name  string
		first int64
		exits []model.Exit
		check func(error) bool
	}{
		{"missing first exit", 5, nil, func(err error) bool {
			var le *LineError
			return errors.As(err, &le) && le.LineID == 1 && le.Field == "ExitID"
		}},
		{"missing next exit", 1, []model.Exit{realityExit(1, 8)}, func(err error) bool {
			var ee *ExitError
			return errors.As(err, &ee) && ee.ExitID == 1 && ee.Field == "NextID"
		}},
		{"loop", 1, []model.Exit{realityExit(1, 2), realityExit(2, 1)}, func(err error) bool {
			var ee *ExitError
			return errors.As(err, &ee) && ee.Field == "NextID" && strings.Contains(ee.Problem, "loop")
		}},
		{"too long", 1, []model.Exit{realityExit(1, 2), realityExit(2, 3), realityExit(3, 4), realityExit(4, 5), realityExit(5, 0)}, func(err error) bool {
			var ee *ExitError
			return errors.As(err, &ee) && ee.ExitID == 1 && strings.Contains(ee.Problem, "more than")
		}},
		{"bad params", 1, []model.Exit{{ID: 1, Params: model.ExitParams{Protocol: model.ExitShadowsocks, Host: "h", Port: 1, Method: "rc4-md5", Secret: "k"}}}, func(err error) bool {
			var ee *ExitError
			return errors.As(err, &ee) && ee.Field == "Method"
		}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			l := line
			l.ExitID = tt.first
			_, err := BuildConfig([]model.Line{l}, testClients, tt.exits, Options{APIPort: 10085})
			if !tt.check(err) {
				t.Fatalf("err = %v", err)
			}
		})
	}

	// Broken exits nobody uses, or used only by a disabled line, never fail the build.
	broken := model.Exit{ID: 7, Params: model.ExitParams{Protocol: model.ExitShadowsocks, Host: "h", Port: 1, Method: "rc4-md5"}}
	off := realityLine(2, 444)
	off.Enabled, off.ExitID = false, 7
	if _, err := BuildConfig([]model.Line{line, off}, testClients, []model.Exit{broken}, Options{APIPort: 10085}); err != nil {
		t.Fatalf("an unwired broken exit failed the build: %v", err)
	}
}

func TestExitRoutingInvariantsOnRandomGraphs(t *testing.T) {
	r := rand.New(rand.NewPCG(1, 2))
	for round := range 200 {
		n := 1 + r.IntN(6)
		var exits []model.Exit
		for id := int64(1); id <= int64(n); id++ {
			var next int64
			if r.IntN(2) == 0 {
				next = 1 + r.Int64N(int64(n))
			}
			e := ssExit(id, next)
			if r.IntN(3) == 0 {
				e = hy2Exit(id, next)
			}
			exits = append(exits, e)
		}
		var lines []model.Line
		for id := int64(1); id <= 4; id++ {
			l := realityLine(id, 440+int(id))
			if r.IntN(4) > 0 {
				l.ExitID = 1 + r.Int64N(int64(n))
			}
			lines = append(lines, l)
		}
		out, err := BuildConfig(lines, testClients, exits, Options{APIPort: 10085})
		if err != nil {
			var ee *ExitError
			if !errors.As(err, &ee) {
				t.Fatalf("round %d: unexpected error type %v", round, err)
			}
			continue // loops and long chains are refused; that is fine
		}
		var cfg jsonObj
		if err := jsonUnmarshal(out, &cfg); err != nil {
			t.Fatal(err)
		}
		outs := at(t, cfg, "outbounds").([]any)
		if outs[0].(jsonObj)["tag"] != directTag {
			t.Fatalf("round %d: first outbound is %v, want direct", round, outs[0])
		}
		tags := map[string]bool{}
		for _, o := range outs {
			tag := o.(jsonObj)["tag"].(string)
			if tags[tag] {
				t.Fatalf("round %d: duplicate tag %s", round, tag)
			}
			tags[tag] = true
		}
		for _, o := range outs {
			stream, _ := o.(jsonObj)["streamSettings"].(jsonObj)
			sockopt, _ := stream["sockopt"].(jsonObj)
			if d, ok := sockopt["dialerProxy"].(string); ok {
				tag := o.(jsonObj)["tag"].(string)
				if !tags[d] || !strings.HasPrefix(tag, d+"-") {
					t.Fatalf("round %d: %s dials through %s, which is missing or not its prefix", round, tag, d)
				}
			}
		}
		for _, rule := range at(t, cfg, "routing", "rules").([]any) {
			if tag := rule.(jsonObj)["outboundTag"].(string); !tags[tag] && tag != apiTag {
				t.Fatalf("round %d: rule points at missing outbound %s", round, tag)
			}
		}
	}
}

func TestExitConfigIsDeterministic(t *testing.T) {
	exits := []model.Exit{ssExit(2, 0), realityExit(1, 2), hy2Exit(3, 0)}
	lines := []model.Line{realityLine(1, 443), realityLine(2, 444), realityLine(3, 445)}
	lines[0].ExitID, lines[1].ExitID = 1, 3
	first, err := BuildConfig(lines, testClients, exits, Options{APIPort: 10085})
	if err != nil {
		t.Fatal(err)
	}
	r := rand.New(rand.NewPCG(3, 4))
	for range 20 {
		r.Shuffle(len(exits), func(i, j int) { exits[i], exits[j] = exits[j], exits[i] })
		r.Shuffle(len(lines), func(i, j int) { lines[i], lines[j] = lines[j], lines[i] })
		again, err := BuildConfig(lines, testClients, exits, Options{APIPort: 10085})
		if err != nil {
			t.Fatal(err)
		}
		if string(again) != string(first) {
			t.Fatal("shuffled input changed the config")
		}
	}
}

// TestExitConfigValidatesWithRealXray needs a real binary: XRAY_BIN=/path/to/xray go test ./internal/engine/
func TestExitConfigValidatesWithRealXray(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	priv, pub, err := NewRealityKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	reality := realityExit(1, 2)
	reality.Params.Reality.PublicKey = pub
	reality.Sockopt = tunedTCP
	trojanWS := model.Exit{ID: 4, NextID: 5, Params: model.ExitParams{Protocol: model.ExitTrojan, Host: "t.example.com", Port: 443, Secret: "pw",
		Transport: model.ExitTransport{Network: model.ExitWS, Path: "/ws"}, TLS: &model.ExitTLS{ServerName: "t.example.com"}}}
	grpc := model.Exit{ID: 5, NextID: 6, Params: model.ExitParams{Protocol: model.ExitVLESS, Host: "g.example.com", Port: 443, Secret: NewUUID(),
		Transport: model.ExitTransport{Network: model.ExitGRPC, ServiceName: "svc", MultiMode: true}, TLS: &model.ExitTLS{ServerName: "g.example.com"}}}
	xhttp := model.Exit{ID: 6, Params: model.ExitParams{Protocol: model.ExitVLESS, Host: "x.example.com", Port: 443, Secret: NewUUID(),
		Transport: model.ExitTransport{Network: model.ExitXHTTP, Path: "/x"}, TLS: &model.ExitTLS{ServerName: "x.example.com", PinSHA256: strings.Repeat("ab", 32)}}}
	socks := model.Exit{ID: 7, NextID: 3, Params: model.ExitParams{Protocol: model.ExitSOCKS, Host: "203.0.113.10", Port: 1080, Username: "u", Secret: "p"}}
	exits := []model.Exit{reality, hy2Exit(2, 0), ssExit(3, 0), trojanWS, grpc, xhttp, socks}

	lines := []model.Line{realityLine(1, 24441), realityLine(2, 24442), realityLine(3, 24443)}
	for i := range lines {
		lines[i].Reality.PrivateKey = priv
	}
	lines[0].ExitID, lines[1].ExitID, lines[2].ExitID = 1, 4, 7
	cfg, err := BuildConfig(lines, []model.Client{{ID: 1, Secret: NewUUID()}}, exits, Options{APIPort: 24440})
	if err != nil {
		t.Fatal(err)
	}
	if err := Validate(context.Background(), bin, nil, cfg); err != nil {
		t.Fatalf("xray rejected the config with exits: %v\n%s", err, cfg)
	}
}

func mustJSON(t *testing.T, v any) string {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

func jsonUnmarshal(b []byte, v any) error { return json.Unmarshal(b, v) }

// The parser checks only the shape of a VLESS Encryption string; Xray checks the rest, and the
// panel rolls wiring back when it refuses. This pins that Xray does refuse a misspelt mode.
func TestXrayRefusesAMisspeltVLESSEncryption(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	priv, _, err := NewRealityKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	exit := model.Exit{ID: 1, Params: model.ExitParams{Protocol: model.ExitVLESS, Host: "198.51.100.9", Port: 443, Secret: NewUUID(),
		Encryption: "mlkem768x25519plus.natve.0rtt.AbC_d-e9", Transport: model.ExitTransport{Network: model.ExitRaw}}}
	line := realityLine(1, 24451)
	line.Reality.PrivateKey, line.ExitID = priv, 1
	cfg, err := BuildConfig([]model.Line{line}, []model.Client{{ID: 1, Secret: NewUUID()}}, []model.Exit{exit}, Options{APIPort: 24450})
	if err != nil {
		t.Fatal(err)
	}
	var cte *ConfigTestError
	if err := Validate(context.Background(), bin, nil, cfg); !errors.As(err, &cte) {
		t.Fatalf("Validate = %v, want Xray to refuse the misspelt encryption", err)
	}
}

const (
	wgPriv = "YFpnSmVNRnhwSmtkT3d2eXhMa2N0R0htTlVsUUVXc0E=" // 32 bytes of test text, not a real key
	wgPub  = "bmB2L3dCR1ZyU3dzRlE2VmpNeDhVWmJtTlpRV3NTb0Q="
)

func wireGuardExit(id, next int64) model.Exit {
	return model.Exit{ID: id, NextID: next, Name: "warp", Params: model.ExitParams{Protocol: model.ExitWireGuard, Host: "162.159.192.1", Port: 2408,
		WireGuard: &model.WireGuardParams{PrivateKey: wgPriv, PeerPublicKey: wgPub, Addresses: []string{"172.16.0.2/32"},
			Reserved: []int{1, 2, 3}, MTU: 1280, KeepAlive: 25}}}
}

func freedomExit(id, next int64) model.Exit {
	return model.Exit{ID: id, NextID: next, Name: "nic", Params: model.ExitParams{Protocol: model.ExitFreedom,
		Freedom: &model.FreedomParams{SendThrough: "192.0.2.10", Interface: "warp0", DomainStrategy: "UseIPv4"}}}
}

func TestWireGuardAndFreedomOutbounds(t *testing.T) {
	wg, err := ExitOutbound(1, "via-1", wireGuardExit(1, 0).Params, "", false)
	if err != nil {
		t.Fatal(err)
	}
	want := `{"protocol":"wireguard","settings":{"address":["172.16.0.2/32"],"domainStrategy":"ForceIPv4","mtu":1280,"noKernelTun":true,` +
		`"peers":[{"allowedIPs":["0.0.0.0/0","::/0"],"endpoint":"162.159.192.1:2408","keepAlive":25,"publicKey":"` + wgPub + `"}],` +
		`"reserved":[1,2,3],"secretKey":"` + wgPriv + `"},"tag":"via-1"}`
	if got := mustJSON(t, wg); got != want {
		t.Errorf("wireguard outbound\n got  %s\n want %s", got, want)
	}

	// With an IPv6 address the resolver may answer AAAA, and a dialer chains it like any exit.
	dual := wireGuardExit(1, 0).Params
	dual.WireGuard.Addresses = []string{"172.16.0.2/32", "2606:4700:110:8a36::1/128"}
	dual.Host, dual.Port = "2606:4700:d0::a29f:c001", 2408
	wg, err = ExitOutbound(1, "via-2-1", dual, "via-2", false)
	if err != nil {
		t.Fatal(err)
	}
	if got := mustJSON(t, wg); strings.Contains(got, "domainStrategy") || !strings.Contains(got, `"endpoint":"[2606:4700:d0::a29f:c001]:2408"`) ||
		!strings.Contains(got, `"streamSettings":{"sockopt":{"dialerProxy":"via-2"}}`) {
		t.Errorf("dual-stack wireguard behind another exit: %s", got)
	}

	fr, err := ExitOutbound(5, "via-5", freedomExit(5, 0).Params, "", false)
	if err != nil {
		t.Fatal(err)
	}
	want = `{"protocol":"freedom","sendThrough":"192.0.2.10","settings":{},"streamSettings":{"sockopt":{"domainStrategy":"UseIPv4","interface":"warp0"}},"tag":"via-5"}`
	if got := mustJSON(t, fr); got != want {
		t.Errorf("freedom outbound\n got  %s\n want %s", got, want)
	}
	// A dialer joins the interface instead of replacing it.
	fr, err = ExitOutbound(5, "via-1-5", freedomExit(5, 0).Params, "via-1", false)
	if err != nil {
		t.Fatal(err)
	}
	if got := mustJSON(t, fr); !strings.Contains(got, `"sockopt":{"dialerProxy":"via-1","domainStrategy":"UseIPv4","interface":"warp0"}`) {
		t.Errorf("freedom behind another exit: %s", got)
	}
	plain, err := ExitOutbound(6, "via-6", model.ExitParams{Protocol: model.ExitFreedom, Freedom: &model.FreedomParams{}}, "", false)
	if err != nil || mustJSON(t, plain) != `{"protocol":"freedom","settings":{},"tag":"via-6"}` {
		t.Errorf("bare freedom = %s, %v", mustJSON(t, plain), err)
	}
}

// A freedom exit that visitors leave through refuses private destinations as direct does; one
// that only carries the next exit's connection, or rides another exit's, does not.
func TestFreedomExitsRefusePrivateDestinations(t *testing.T) {
	alone, first, behind := realityLine(1, 443), realityLine(2, 8443), realityLine(3, 9443)
	alone.ExitID, first.ExitID, behind.ExitID = 5, 6, 8
	exits := []model.Exit{freedomExit(5, 0), freedomExit(6, 7), ssExit(7, 0), ssExit(8, 9), freedomExit(9, 0)}
	cfg := buildWithPolicy(t, []model.Line{alone, first, behind}, exits, model.TrafficPolicy{})
	assertEqual(t, "visitors leave through it", outboundByTag(t, cfg, "via-5")["settings"], refusing(privateDestinations...))
	assertEqual(t, "carries the next exit", outboundByTag(t, cfg, "via-6")["settings"], jsonObj{})
	assertEqual(t, "behind another exit", outboundByTag(t, cfg, "via-8-9")["settings"], jsonObj{})
}

func TestWireGuardAndFreedomRejectBadParams(t *testing.T) {
	for _, tc := range []struct {
		name  string
		edit  func(p *model.ExitParams)
		field string
	}{
		{"short private key", func(p *model.ExitParams) { p.WireGuard.PrivateKey = "YWJj" }, "WireGuard.PrivateKey"},
		{"bad peer key", func(p *model.ExitParams) { p.WireGuard.PeerPublicKey = "not base64!" }, "WireGuard.PeerPublicKey"},
		{"bad psk", func(p *model.ExitParams) { p.WireGuard.PreSharedKey = "eA==" }, "WireGuard.PreSharedKey"},
		{"no address", func(p *model.ExitParams) { p.WireGuard.Addresses = nil }, "WireGuard.Addresses"},
		{"bare address", func(p *model.ExitParams) { p.WireGuard.Addresses = []string{"172.16.0.2"} }, "WireGuard.Addresses"},
		{"two reserved bytes", func(p *model.ExitParams) { p.WireGuard.Reserved = []int{1, 2} }, "WireGuard.Reserved"},
		{"reserved over a byte", func(p *model.ExitParams) { p.WireGuard.Reserved = []int{1, 2, 256} }, "WireGuard.Reserved"},
		{"tiny mtu", func(p *model.ExitParams) { p.WireGuard.MTU = 100 }, "WireGuard.MTU"},
		{"no params", func(p *model.ExitParams) { p.WireGuard = nil }, "WireGuard"},
		{"no endpoint", func(p *model.ExitParams) { p.Host = "" }, "Host"},
	} {
		p := wireGuardExit(1, 0).Params
		tc.edit(&p)
		_, err := ExitOutbound(1, "via-1", p, "", false)
		var ee *ExitError
		if !errors.As(err, &ee) || ee.Field != tc.field {
			t.Errorf("%s: err = %v, want field %s", tc.name, err, tc.field)
		}
	}
	for _, tc := range []struct {
		name  string
		f     *model.FreedomParams
		field string
	}{
		{"no params", nil, "Freedom"},
		{"bad strategy", &model.FreedomParams{DomainStrategy: "PreferIPv4"}, "Freedom.DomainStrategy"},
		{"bad source", &model.FreedomParams{SendThrough: "eth0"}, "Freedom.SendThrough"},
		{"bad interface", &model.FreedomParams{Interface: "eth0; reboot"}, "Freedom.Interface"},
	} {
		_, err := ExitOutbound(1, "via-1", model.ExitParams{Protocol: model.ExitFreedom, Freedom: tc.f}, "", false)
		var ee *ExitError
		if !errors.As(err, &ee) || ee.Field != tc.field {
			t.Errorf("%s: err = %v, want field %s", tc.name, err, tc.field)
		}
	}
}

// IPv4 only keeps freedom and WireGuard exits on IPv4 too, unless a freedom exit chose a strategy.
func TestIPv4OnlyReachesFreedomAndWireGuardExits(t *testing.T) {
	line := realityLine(1, 443)
	line.ExitID = 1
	plain := model.Exit{ID: 2, Params: model.ExitParams{Protocol: model.ExitFreedom, Freedom: &model.FreedomParams{Interface: "warp0"}}}
	dual := wireGuardExit(1, 0)
	dual.Params.WireGuard.Addresses = []string{"172.16.0.2/32", "2606:4700:110:8a36::1/128"}
	opt := Options{APIPort: 10085, Policy: model.TrafficPolicy{IPv4Only: true, DNSServers: []string{"1.1.1.1"}},
		Rules: []model.Rule{{ID: 1, Enabled: true, Network: "udp", Action: model.RuleExit, ExitID: 2},
			{ID: 2, Enabled: true, Network: "tcp", Action: model.RuleExit, ExitID: 3}}}
	exits := []model.Exit{dual, plain, freedomExit(3, 0)}
	cfg, err := BuildConfig([]model.Line{line}, []model.Client{{ID: 1, Secret: NewUUID()}}, exits, opt)
	if err != nil {
		t.Fatal(err)
	}
	var parsed struct {
		Outbounds []struct {
			Tag            string         `json:"tag"`
			Protocol       string         `json:"protocol"`
			Settings       map[string]any `json:"settings"`
			StreamSettings struct {
				Sockopt map[string]any `json:"sockopt"`
			} `json:"streamSettings"`
		} `json:"outbounds"`
	}
	if err := jsonUnmarshal(cfg, &parsed); err != nil {
		t.Fatal(err)
	}
	// WireGuard keeps its own setting as well; freedom has only sockopt's, the deprecated
	// settings.domainStrategy never.
	want := map[string]string{"direct": "ForceIPv4", "via-1": "ForceIPv4", "via-2": "ForceIPv4", "via-3": "UseIPv4"}
	for _, o := range parsed.Outbounds {
		if w, ok := want[o.Tag]; ok {
			if got := o.StreamSettings.Sockopt["domainStrategy"]; got != w {
				t.Errorf("%s sockopt domainStrategy = %v, want %s", o.Tag, got, w)
			}
			if got, set := o.Settings["domainStrategy"]; (o.Protocol == "wireguard") != set || set && got != w {
				t.Errorf("%s (%s) settings domainStrategy = %v", o.Tag, o.Protocol, got)
			}
			delete(want, o.Tag)
		}
	}
	if len(want) != 0 {
		t.Errorf("missing outbounds %v", want)
	}
}

func TestWireGuardAndFreedomValidateWithRealXray(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	priv, _, err := NewRealityKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	lines := []model.Line{realityLine(1, 24461), realityLine(2, 24462)}
	for i := range lines {
		lines[i].Reality.PrivateKey = priv
	}
	// line 1 → WARP; line 2 → the other interface, then on through WARP.
	lines[0].ExitID, lines[1].ExitID = 1, 2
	plain := freedomExit(2, 1)
	plain.Params.Freedom.SendThrough = "" // an address this machine lacks would only fail when used
	exits := []model.Exit{wireGuardExit(1, 0), plain}
	clients := []model.Client{{ID: 1, Secret: NewUUID(), ExitID: 1}}
	cfg, err := BuildConfig(lines, clients, exits, Options{APIPort: 24460, Policy: model.TrafficPolicy{IPv4Only: true, DNSServers: []string{"1.1.1.1"}}})
	if err != nil {
		t.Fatal(err)
	}
	if err := Validate(context.Background(), bin, nil, cfg); err != nil {
		t.Fatalf("xray rejected the config with wireguard and freedom exits: %v\n%s", err, cfg)
	}
}

var tunedTCP = model.ExitSockopt{TCPFastOpen: true, KeepAliveIdle: 30, KeepAliveInterval: 10, Congestion: "bbr"}

// TCP options go where this server dials the exit itself over TCP, and nowhere else.
func TestExitSockopt(t *testing.T) {
	first, second := realityExit(1, 2), ssExit(2, 0)
	first.Sockopt, second.Sockopt = tunedTCP, tunedTCP
	hy2 := hy2Exit(3, 0)
	hy2.Sockopt = tunedTCP
	nic := freedomExit(4, 0)
	nic.Sockopt = model.ExitSockopt{Congestion: "cubic"}
	lines := []model.Line{realityLine(1, 443), realityLine(2, 444), realityLine(3, 445), realityLine(4, 446)}
	lines[0].ExitID, lines[1].ExitID, lines[2].ExitID, lines[3].ExitID = 1, 2, 3, 4
	out, err := BuildConfig(lines, testClients, []model.Exit{first, second, hy2, nic}, Options{APIPort: 10085})
	if err != nil {
		t.Fatal(err)
	}
	var cfg jsonObj
	if err := json.Unmarshal(out, &cfg); err != nil {
		t.Fatal(err)
	}
	tuned := jsonObj{"tcpFastOpen": true, "tcpKeepAliveIdle": float64(30), "tcpKeepAliveInterval": float64(10), "tcpcongestion": "bbr"}
	assertEqual(t, "via-1 sockopt", at(t, outboundByTag(t, cfg, "via-1"), "streamSettings", "sockopt"), tuned)
	// The second hop rides the first one's connection: only the dialer.
	assertEqual(t, "via-1-2 sockopt", at(t, outboundByTag(t, cfg, "via-1-2"), "streamSettings", "sockopt"), jsonObj{"dialerProxy": "via-1"})
	// The same exit dialled directly by another line gets its options.
	assertEqual(t, "via-2 sockopt", at(t, outboundByTag(t, cfg, "via-2"), "streamSettings", "sockopt"), tuned)
	if s, ok := at(t, outboundByTag(t, cfg, "via-3"), "streamSettings").(jsonObj)["sockopt"]; ok {
		t.Errorf("Hysteria2 exit got TCP options: %v", s)
	}
	assertEqual(t, "via-4 sockopt", at(t, outboundByTag(t, cfg, "via-4"), "streamSettings", "sockopt"), jsonObj{"domainStrategy": "UseIPv4", "interface": "warp0", "tcpcongestion": "cubic"})

	// Being told how far away visitors are is for a Shadowsocks 2022 exit this server dials itself.
	told := jsonObj{"customSockopt": []any{jsonObj{"system": "mintyx", "type": "trip"}}}
	for _, tc := range []struct {
		name  string
		first model.Exit
		want  jsonObj // the first exit's sockopt; nil for none
	}{
		{"Shadowsocks 2022", ssExit(2, 0), told},
		{"an older Shadowsocks", model.Exit{ID: 2, Params: model.ExitParams{Protocol: model.ExitShadowsocks,
			Host: "203.0.113.9", Port: 8388, Method: "aes-128-gcm", Secret: "k"}}, nil},
		{"REALITY", realityExit(2, 0), nil},
	} {
		tc.first.Sockopt.SendRTT = true
		out, err := BuildConfig([]model.Line{{ID: 2, Protocol: model.VLESSReality, Port: 444, Enabled: true, ExitID: 2, Reality: realityLine(2, 444).Reality}},
			testClients, []model.Exit{tc.first}, Options{APIPort: 10085})
		if err != nil {
			t.Fatalf("%s: %v", tc.name, err)
		}
		var cfg jsonObj
		if err := json.Unmarshal(out, &cfg); err != nil {
			t.Fatal(err)
		}
		stream, _ := outboundByTag(t, cfg, "via-2")["streamSettings"].(jsonObj)
		got, ok := stream["sockopt"].(jsonObj)
		if ok != (tc.want != nil) || ok && !reflect.DeepEqual(got, tc.want) {
			t.Errorf("%s: sockopt = %v, want %v", tc.name, stream["sockopt"], tc.want)
		}
	}
	// In a chain neither is: visitors do not leave for websites from the first, and this server does
	// not dial the second.
	first, second = ssExit(1, 2), ssExit(2, 0)
	first.Sockopt.SendRTT, second.Sockopt.SendRTT = true, true
	if out, err = BuildConfig(lines[:1], testClients, []model.Exit{first, second}, Options{APIPort: 10085}); err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(out), "customSockopt") {
		t.Error("an exit in a chain is to be told how far away visitors are")
	}

	bad := realityExit(1, 0)
	bad.Sockopt = model.ExitSockopt{Congestion: "vegas"}
	_, err = BuildConfig(lines[:1], testClients, []model.Exit{bad}, Options{APIPort: 10085})
	var ee *ExitError
	if !errors.As(err, &ee) || ee.ExitID != 1 || ee.Field != "Sockopt.Congestion" {
		t.Fatalf("unknown congestion control: err = %v", err)
	}
}
