package engine

import (
	"context"
	"errors"
	"os"
	"slices"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func buildWithRules(t *testing.T, lines []model.Line, clients []model.Client, exits []model.Exit, opt Options) jsonObj {
	t.Helper()
	opt.APIPort = 10085
	out, err := BuildConfig(lines, clients, exits, opt)
	if err != nil {
		t.Fatalf("BuildConfig: %v", err)
	}
	var cfg jsonObj
	if err := jsonUnmarshal(out, &cfg); err != nil {
		t.Fatal(err)
	}
	return cfg
}

// routeRules are the rules after api, the private block and the policy's blocks.
func routeRules(t *testing.T, cfg jsonObj, policyRules int) []any {
	t.Helper()
	rules := at(t, cfg, "routing", "rules").([]any)
	return rules[2+policyRules:]
}

func outboundTags(t *testing.T, cfg jsonObj) []string {
	t.Helper()
	var tags []string
	for _, o := range at(t, cfg, "outbounds").([]any) {
		tags = append(tags, o.(jsonObj)["tag"].(string))
	}
	return tags
}

// The acceptance order: policy blocks, then the rules table in order, then visitors' own exits,
// then lines' exits, then the fallback.
func TestRoutingOrder(t *testing.T) {
	lines := []model.Line{realityLine(1, 443), realityLine(2, 444)}
	lines[0].ExitID = 3
	clients := []model.Client{{ID: 2, Secret: "a", ExitID: 2}, {ID: 7, Secret: "b"}}
	exits := []model.Exit{ssExit(1, 0), ssExit(2, 0), ssExit(3, 0), ssExit(4, 0), ssExit(9, 0)}
	rules := []model.Rule{
		{ID: 5, Enabled: true, ClientIDs: []int64{7, 2}, Domains: []string{"geosite:openai", "domain:claude.ai"}, IPs: []string{"160.79.104.0/23"}, Action: model.RuleExit, ExitID: 1},
		{ID: 1, Enabled: true, ClientIDs: []int64{7}, Network: "udp", Action: model.RuleBlock},
		{ID: 8, Enabled: true, Domains: []string{"geosite:youtube"}, Action: model.RuleDirect},
		{ID: 9, Enabled: true, Sources: []string{"198.51.100.7", "203.0.113.0/24"}, LineIDs: []int64{2}, Protocols: []string{"tls"}, Action: model.RuleBlock},
	}
	cfg := buildWithRules(t, lines, clients, exits, Options{Policy: model.TrafficPolicy{BlockBitTorrent: true}, Rules: rules, FallbackExitID: 4})
	got := routeRules(t, cfg, 1)
	want := []any{
		jsonObj{"user": []any{"c2", "c7"}, "domain": []any{"geosite:openai", "domain:claude.ai"}, "ip": []any{"160.79.104.0/23"}, "outboundTag": "via-1"},
		jsonObj{"user": []any{"c7"}, "network": "udp", "outboundTag": "block"},
		jsonObj{"domain": []any{"geosite:youtube"}, "outboundTag": "direct"},
		jsonObj{"source": []any{"198.51.100.7", "203.0.113.0/24"}, "inboundTag": []any{"line-2"}, "protocol": []any{"tls"}, "outboundTag": "block"},
		// Client 2's own exit comes before line 1's, so it wins on line 1.
		jsonObj{"user": []any{"c2"}, "outboundTag": "via-2"},
		jsonObj{"inboundTag": []any{"line-1"}, "outboundTag": "via-3"},
		jsonObj{"network": "tcp,udp", "outboundTag": "via-4"},
	}
	if len(got) != len(want) {
		t.Fatalf("got %d rules, want %d:\n%s", len(got), len(want), mustJSON(t, got))
	}
	for i := range want {
		assertEqual(t, "rule", got[i], want[i])
	}
	assertEqual(t, "bittorrent before the table", at(t, cfg, "routing", "rules", 2), jsonObj{"protocol": []any{"bittorrent"}, "outboundTag": "block"})
	if tags := outboundTags(t, cfg); !slices.Equal(tags, []string{"direct", "block", "via-1", "via-2", "via-3", "via-4"}) {
		t.Errorf("outbounds = %v; exit 9 is used by nothing and must be absent", tags)
	}
	if ds := at(t, cfg, "routing", "domainStrategy"); ds != "IPOnDemand" {
		t.Errorf("domainStrategy = %v, want IPOnDemand", ds)
	}
}

func TestRulesThatApplyToNoOne(t *testing.T) {
	lines := []model.Line{realityLine(1, 443)}
	exits := []model.Exit{ssExit(1, 0), ssExit(2, 0), ssExit(3, 0)}
	clients := []model.Client{{ID: 1, Secret: "a"}, {ID: 2, Secret: "b", ExitID: 3, Disabled: model.DisabledQuota}}
	rules := []model.Rule{
		// Its visitors were all deleted: it must not turn into a rule for everyone.
		{ID: 1, Enabled: true, ClientIDs: []int64{}, Network: "udp", Action: model.RuleExit, ExitID: 1},
		{ID: 2, Enabled: true, LineIDs: []int64{}, Network: "udp", Action: model.RuleBlock},
		{ID: 3, Enabled: false, Network: "tcp", Action: model.RuleExit, ExitID: 2},
	}
	cfg := buildWithRules(t, lines, clients, exits, Options{Rules: rules})
	if got := routeRules(t, cfg, 0); len(got) != 0 {
		t.Fatalf("rules = %s, want none", mustJSON(t, got))
	}
	if tags := outboundTags(t, cfg); !slices.Equal(tags, []string{"direct", "block"}) {
		t.Errorf("outbounds = %v; nothing enabled uses an exit", tags)
	}
	if ds := at(t, cfg, "routing", "domainStrategy"); ds != "IPIfNonMatch" {
		t.Errorf("domainStrategy = %v", ds)
	}
}

func TestClientExitChainsShareOutbounds(t *testing.T) {
	// Client 1 and line 1 both reach exit 2 through exit 1; the rule reaches it directly.
	lines := []model.Line{realityLine(1, 443)}
	lines[0].ExitID = 1
	clients := []model.Client{{ID: 1, Secret: "a", ExitID: 1}}
	exits := []model.Exit{realityExit(1, 2), ssExit(2, 0)}
	rules := []model.Rule{{ID: 1, Enabled: true, Network: "udp", Action: model.RuleExit, ExitID: 2}}
	cfg := buildWithRules(t, lines, clients, exits, Options{Rules: rules})
	if tags := outboundTags(t, cfg); !slices.Equal(tags, []string{"direct", "block", "via-1", "via-1-2", "via-2"}) {
		t.Fatalf("outbounds = %v", tags)
	}
	got := routeRules(t, cfg, 0)
	assertEqual(t, "rule", got[0], jsonObj{"network": "udp", "outboundTag": "via-2"})
	assertEqual(t, "client", got[1], jsonObj{"user": []any{"c1"}, "outboundTag": "via-1-2"})
	assertEqual(t, "line", got[2], jsonObj{"inboundTag": []any{"line-1"}, "outboundTag": "via-1-2"})
}

func TestRoutingErrors(t *testing.T) {
	lines := []model.Line{realityLine(1, 443)}
	exits := []model.Exit{realityExit(1, 5)} // exit 5 does not exist
	tests := []struct {
		name    string
		clients []model.Client
		opt     Options
		check   func(error) bool
	}{
		{"rule to a missing exit", nil, Options{Rules: []model.Rule{{ID: 4, Enabled: true, Network: "udp", Action: model.RuleExit, ExitID: 9}}},
			func(err error) bool {
				var e *RuleError
				return errors.As(err, &e) && e.RuleID == 4 && e.Field == "ExitID"
			}},
		{"rule without a condition", nil, Options{Rules: []model.Rule{{ID: 4, Enabled: true, Action: model.RuleBlock}}},
			func(err error) bool { var e *RuleError; return errors.As(err, &e) && e.Field == "match" }},
		{"rule with a bad network", nil, Options{Rules: []model.Rule{{ID: 4, Enabled: true, Network: "icmp", Action: model.RuleBlock}}},
			func(err error) bool { var e *RuleError; return errors.As(err, &e) && e.Field == "Network" }},
		{"client to a missing exit", []model.Client{{ID: 3, Secret: "a", ExitID: 9}}, Options{},
			func(err error) bool {
				var e *ClientError
				return errors.As(err, &e) && e.ClientID == 3 && e.Field == "ExitID"
			}},
		{"fallback to a missing exit", nil, Options{FallbackExitID: 9},
			func(err error) bool { var e *OptionsError; return errors.As(err, &e) && e.Field == "FallbackExitID" }},
		{"client through a broken chain", []model.Client{{ID: 3, Secret: "a", ExitID: 1}}, Options{},
			func(err error) bool {
				var e *ExitError
				return errors.As(err, &e) && e.ExitID == 1 && e.Field == "NextID"
			}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			tt.opt.APIPort = 10085
			_, err := BuildConfig(lines, tt.clients, exits, tt.opt)
			if !tt.check(err) {
				t.Fatalf("err = %v (%T)", err, err)
			}
		})
	}
}

// TestRulesValidateWithRealXray needs XRAY_BIN with the geo files beside it.
func TestRulesValidateWithRealXray(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	priv, _, err := NewRealityKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	reality := realityLine(1, 24471)
	reality.Reality.PrivateKey = priv
	reality.ExitID = 2
	lines := []model.Line{reality, naiveLine(2, 24472, 24473)}
	exits := []model.Exit{realityExit(1, 0), ssExit(2, 0), ssExit(3, 0)}
	exits[0].Params.Reality.PublicKey = testPublicKey
	clients := []model.Client{{ID: 1, Secret: NewUUID(), ExitID: 1}, {ID: 2, Secret: NewUUID()}}
	rules := []model.Rule{
		{ID: 1, Enabled: true, ClientIDs: []int64{1, 2}, Domains: []string{"geosite:openai", "domain:claude.ai", "full:api.example.com", "regexp:^cdn[0-9]+\\.example\\.org$"},
			IPs: []string{"160.79.104.0/23", "2606:4700::/32", "geoip:telegram", "geoip:!cn", "192.0.2.1"}, Action: model.RuleExit, ExitID: 3},
		{ID: 2, Enabled: true, ClientIDs: []int64{2}, Network: "udp", Action: model.RuleBlock},
		{ID: 3, Enabled: true, LineIDs: []int64{2}, Sources: []string{"198.51.100.7", "203.0.113.0/24"}, Protocols: []string{"tls", "quic"}, Action: model.RuleDirect},
		{ID: 4, Enabled: true, Domains: []string{"geosite:youtube", "geosite:google@cn"}, Network: "tcp,udp", Action: model.RuleDirect},
	}
	cfg, err := BuildConfig(lines, clients, exits, Options{APIPort: 24470, Policy: model.DefaultTrafficPolicy(), Rules: rules, FallbackExitID: 3})
	if err != nil {
		t.Fatal(err)
	}
	if err := Validate(context.Background(), bin, nil, cfg); err != nil {
		t.Fatalf("xray rejected the config with rules: %v\n%s", err, cfg)
	}
	// A geosite tag the file does not have is Xray's to refuse.
	rules = []model.Rule{{ID: 1, Enabled: true, Domains: []string{"geosite:no-such-list"}, Action: model.RuleBlock}}
	cfg, err = BuildConfig(lines, clients, exits, Options{APIPort: 24470, Rules: rules})
	if err != nil {
		t.Fatal(err)
	}
	var cte *ConfigTestError
	if err := Validate(context.Background(), bin, nil, cfg); !errors.As(err, &cte) {
		t.Fatalf("Validate = %v, want Xray to refuse an unknown geosite list", err)
	}
}
