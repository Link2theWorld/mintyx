package engine

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func buildWithPolicy(t *testing.T, lines []model.Line, exits []model.Exit, p model.TrafficPolicy) jsonObj {
	t.Helper()
	out, err := BuildConfig(lines, testClients, exits, Options{APIPort: 10085, Policy: p})
	if err != nil {
		t.Fatalf("BuildConfig: %v", err)
	}
	var cfg jsonObj
	if err := jsonUnmarshal(out, &cfg); err != nil {
		t.Fatal(err)
	}
	return cfg
}

// Every line sniffs, so rules by domain and by protocol see what a client sends by IP; the
// loopback API inbound does not.
func TestEveryLineSniffs(t *testing.T) {
	lines := []model.Line{realityLine(1, 443), xhttpLine(2, 8443, model.XHTTPTLS), xhttpLine(3, 8080, model.XHTTPPlain), hy2Line(4, 443, ""), naiveLine(5, 8444, 20005)}
	for _, p := range []model.TrafficPolicy{{}, model.DefaultTrafficPolicy()} {
		cfg := buildWithPolicy(t, lines, nil, p)
		for _, tag := range []string{"line-1", "line-2", "line-3", "line-4", "line-5"} {
			assertEqual(t, tag+" sniffing", inboundByTag(t, cfg, tag)["sniffing"],
				jsonObj{"enabled": true, "destOverride": []any{"http", "tls", "quic"}, "routeOnly": true})
		}
		if s, has := inboundByTag(t, cfg, "api")["sniffing"]; has {
			t.Errorf("api inbound sniffs: %v", s)
		}
	}
}

var (
	chinaDomainRule = jsonObj{"domain": []any{"geosite:cn"}, "outboundTag": "block"}
	chinaIPRule     = jsonObj{"ip": []any{"geoip:cn"}, "outboundTag": "block"}
	btRule          = jsonObj{"protocol": []any{"bittorrent"}, "outboundTag": "block"}
	ipv6Rule        = jsonObj{"ip": []any{"::/0"}, "outboundTag": "block"}
)

func TestPolicyBlockRules(t *testing.T) {
	tests := []struct {
		name   string
		policy model.TrafficPolicy
		want   []any
	}{
		{"nothing", model.TrafficPolicy{}, nil},
		{"china", model.TrafficPolicy{BlockChina: true}, []any{chinaDomainRule, chinaIPRule}},
		{"bittorrent", model.TrafficPolicy{BlockBitTorrent: true}, []any{btRule}},
		{"ipv6", model.TrafficPolicy{BlockIPv6: true}, []any{ipv6Rule}},
		{"all, in order", model.TrafficPolicy{BlockChina: true, BlockBitTorrent: true, BlockIPv6: true}, []any{chinaDomainRule, chinaIPRule, btRule, ipv6Rule}},
		{"default", model.DefaultTrafficPolicy(), []any{btRule, ipv6Rule}},
		// IPv4Only changes outbounds and DNS, never the rules.
		{"ipv4 only", model.TrafficPolicy{IPv4Only: true}, nil},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			// L1 leaves through an exit: its rule must come after every block rule.
			lines := []model.Line{realityLine(1, 443), realityLine(2, 444)}
			lines[0].ExitID = 1
			cfg := buildWithPolicy(t, lines, []model.Exit{ssExit(1, 0)}, tt.policy)
			rules := at(t, cfg, "routing", "rules").([]any)
			if len(rules) != 3+len(tt.want) {
				t.Fatalf("got %d rules, want api, private, %d policy rules and the exit rule:\n%s", len(rules), len(tt.want), mustJSON(t, rules))
			}
			assertEqual(t, "rule 0", rules[0], jsonObj{"inboundTag": []any{"api"}, "outboundTag": "api"})
			assertEqual(t, "rule 1", at(t, rules[1], "outboundTag"), "block")
			if len(at(t, rules[1], "ip").([]any)) != len(privateDestinations) {
				t.Errorf("rule 1 is not the private address block: %v", rules[1])
			}
			for i, want := range tt.want {
				assertEqual(t, "policy rule", rules[2+i], want)
			}
			assertEqual(t, "last rule", rules[len(rules)-1], jsonObj{"inboundTag": []any{"line-1"}, "outboundTag": "via-1"})
		})
	}
}

func TestIPv4Only(t *testing.T) {
	// L1 → 1 → 2: via-1-2 already has a dialerProxy, which must survive.
	lines := []model.Line{realityLine(1, 443)}
	lines[0].ExitID = 1
	exits := []model.Exit{realityExit(1, 2), ssExit(2, 0)}

	t.Run("off", func(t *testing.T) {
		cfg := buildWithPolicy(t, lines, exits, model.TrafficPolicy{BlockIPv6: true, DNSServers: []string{"8.8.8.8"}})
		assertEqual(t, "direct", outboundByTag(t, cfg, "direct"),
			jsonObj{"tag": "direct", "protocol": "freedom", "settings": refusing(privateDestinations...)})
		if _, has := outboundByTag(t, cfg, "via-1")["streamSettings"].(jsonObj)["sockopt"]; has {
			t.Error("via-1 has a sockopt")
		}
		assertEqual(t, "via-1-2 sockopt", at(t, outboundByTag(t, cfg, "via-1-2"), "streamSettings", "sockopt"), jsonObj{"dialerProxy": "via-1"})
		if dns, has := cfg["dns"]; has {
			t.Errorf("dns section without IPv4Only: %v", dns)
		}
	})

	t.Run("on", func(t *testing.T) {
		cfg := buildWithPolicy(t, lines, exits, model.TrafficPolicy{IPv4Only: true})
		assertEqual(t, "direct", outboundByTag(t, cfg, "direct"), jsonObj{"tag": "direct", "protocol": "freedom",
			"settings": refusing(privateDestinations...), "streamSettings": jsonObj{"sockopt": jsonObj{"domainStrategy": "ForceIPv4"}}})
		if first := at(t, cfg, "outbounds", 0, "tag"); first != "direct" {
			t.Errorf("first outbound = %v; unmatched traffic goes to the first, which must stay direct", first)
		}
		assertEqual(t, "via-1 sockopt", at(t, outboundByTag(t, cfg, "via-1"), "streamSettings", "sockopt"), jsonObj{"domainStrategy": "ForceIPv4"})
		assertEqual(t, "via-1-2 sockopt", at(t, outboundByTag(t, cfg, "via-1-2"), "streamSettings", "sockopt"),
			jsonObj{"dialerProxy": "via-1", "domainStrategy": "ForceIPv4"})
		assertEqual(t, "dns", cfg["dns"], jsonObj{
			"servers":       []any{"https+local://1.1.1.1/dns-query", "https+local://8.8.8.8/dns-query"},
			"queryStrategy": "UseIPv4",
		})
	})

	t.Run("an exit without streamSettings gets them", func(t *testing.T) {
		single := []model.Line{realityLine(1, 443)}
		single[0].ExitID = 2
		cfg := buildWithPolicy(t, single, []model.Exit{ssExit(2, 0)}, model.TrafficPolicy{IPv4Only: true})
		assertEqual(t, "via-2 streamSettings", outboundByTag(t, cfg, "via-2")["streamSettings"],
			jsonObj{"sockopt": jsonObj{"domainStrategy": "ForceIPv4"}})
	})

	t.Run("forward lines leave over IPv4 too", func(t *testing.T) {
		cfg := buildWithPolicy(t, []model.Line{forwardLine(1, 13389, model.TCP)}, nil, model.TrafficPolicy{IPv4Only: true})
		assertEqual(t, "forward streamSettings", outboundByTag(t, cfg, "forward")["streamSettings"],
			jsonObj{"sockopt": jsonObj{"domainStrategy": "ForceIPv4"}})
	})

	t.Run("own DNS servers", func(t *testing.T) {
		cfg := buildWithPolicy(t, lines, exits, model.TrafficPolicy{IPv4Only: true, DNSServers: []string{"https://dns.example/dns-query", "9.9.9.9"}})
		assertEqual(t, "dns", cfg["dns"], jsonObj{
			"servers":       []any{"https://dns.example/dns-query", "9.9.9.9"},
			"queryStrategy": "UseIPv4",
		})
	})
}

// TestPolicyValidatesWithRealXray needs XRAY_BIN with geoip.dat and geosite.dat beside it, as
// the release zip has them, or XRAY_LOCATION_ASSET pointing at them.
func TestPolicyValidatesWithRealXray(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	priv, _, err := NewRealityKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	certFile, keyFile := writeSelfSignedCert(t)
	reality := realityLine(1, 24451)
	reality.Reality.PrivateKey = priv
	reality.ExitID = 1
	hy := hy2Line(2, 24452, "")
	hy.Hysteria2.CertFile, hy.Hysteria2.KeyFile = certFile, keyFile
	lines := []model.Line{reality, hy, naiveLine(3, 24453, 24454)}
	exits := []model.Exit{realityExit(1, 2), ssExit(2, 0)}
	exits[0].Params.Reality.PublicKey = testPublicKey
	cfg, err := BuildConfig(lines, []model.Client{{ID: 1, Secret: NewUUID()}}, exits,
		Options{APIPort: 24450, Policy: model.DefaultTrafficPolicy()})
	if err != nil {
		t.Fatal(err)
	}
	if err := Validate(context.Background(), bin, nil, cfg); err != nil {
		t.Fatalf("xray rejected the config with the default policy: %v\n%s", err, cfg)
	}
}

// TestGeoDirReachesXray copies XRAY_BIN somewhere without geo files: the China block then loads
// only with Env pointing at the directory that has them.
func TestGeoDirReachesXray(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	geoDir := filepath.Dir(bin)
	for _, f := range []string{"geoip.dat", "geosite.dat"} {
		if _, err := os.Stat(filepath.Join(geoDir, f)); err != nil {
			t.Skipf("no %s beside XRAY_BIN", f)
		}
	}
	data, err := os.ReadFile(bin)
	if err != nil {
		t.Fatal(err)
	}
	lone := filepath.Join(t.TempDir(), "xray")
	if err := os.WriteFile(lone, data, 0o755); err != nil {
		t.Fatal(err)
	}
	cfg, err := BuildConfig([]model.Line{realityLine(1, 24461)}, nil, nil,
		Options{APIPort: 24460, Policy: model.TrafficPolicy{BlockChina: true}})
	if err != nil {
		t.Fatal(err)
	}
	var cte *ConfigTestError
	if err := Validate(context.Background(), lone, nil, cfg); !errors.As(err, &cte) {
		t.Fatalf("without geo files Validate = %v, want Xray to refuse geosite:cn", err)
	}
	if err := Validate(context.Background(), lone, Env(geoDir), cfg); err != nil {
		t.Fatalf("with %s=%s: %v", AssetEnvVar, geoDir, err)
	}
}

func TestEnv(t *testing.T) {
	if env := Env(""); env != nil {
		t.Errorf("Env(\"\") = %v, want nil so Xray inherits the panel's environment", env)
	}
	t.Setenv("MINTYX_TEST_KEEP", "1")
	env := Env("/srv/geo")
	if !slices.Contains(env, "XRAY_LOCATION_ASSET=/srv/geo") || !slices.Contains(env, "MINTYX_TEST_KEEP=1") {
		t.Errorf("Env = %v, want the panel's environment plus XRAY_LOCATION_ASSET", env)
	}
}
