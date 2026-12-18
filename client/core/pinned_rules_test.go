package core

import (
	"maps"
	"net/netip"
	"slices"
	"testing"

	"core/killswitch"

	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/config"
	C "github.com/metacubex/mihomo/constant"
	RC "github.com/metacubex/mihomo/rules/common"
	"github.com/metacubex/mihomo/tunnel"
)

const pinningProfile = `
mode: global
proxies:
  - {name: Tokyo, type: http, server: 192.0.2.1, port: 443}
  - {name: Seattle, type: http, server: 192.0.2.3, port: 443}
  - {name: Osaka, type: http, server: 192.0.2.2, port: 443, dialer-proxy: Chain}
  - {name: escape, type: direct}
proxy-groups:
  - {name: Proxy, type: select, proxies: [Tokyo, Seattle, DIRECT]}
  - {name: AI, type: select, proxies: [Seattle, DIRECT, escape, COMPATIBLE, PASS, Backup], empty-fallback: DIRECT}
  - {name: Backup, type: fallback, proxies: [DIRECT, Tokyo]}
  - {name: Chain, type: select, proxies: [DIRECT]}
  - {name: Everything, type: select, include-all: true}
  - {name: Nowhere, type: select, include-all: true, filter: "^none$", empty-fallback: DIRECT}
  - {name: Bypass, type: select, proxies: [DIRECT, Proxy]}
  - {name: Nested, type: select, proxies: [Bypass, Tokyo]}
  - {name: Ads, type: select, proxies: [REJECT, DIRECT]}
rules:
  - DOMAIN-SUFFIX,example.com,AI
  - AND,((NETWORK,TCP),(DOMAIN,and.example)),AI
  - DOMAIN-SUFFIX,example.net,Everything
  - DOMAIN-SUFFIX,nowhere.example,Nowhere
  - DOMAIN-SUFFIX,ads.example,Ads
  - DOMAIN-SUFFIX,example.org,Bypass
  - DOMAIN-SUFFIX,nested.example,Nested
  - DOMAIN-SUFFIX,direct.example,DIRECT
  - IP-CIDR,203.0.113.0/24,DIRECT,no-resolve
  - GEOIP,XX,DIRECT
  - DOMAIN-SUFFIX,escape.example,escape
  - DOMAIN-SUFFIX,global.example,GLOBAL
  - DOMAIN-SUFFIX,pass.example,PASS
  - SUB-RULE,(NETWORK,TCP),inner
  - URL-REGEX,^http://unsupported,AI
  - MATCH,DIRECT
  - DOMAIN-SUFFIX,unreachable.example,AI
sub-rules:
  inner:
    - MATCH,DIRECT
`

var pinnedByProfile = []string{
	"DOMAIN-SUFFIX,example.com,AI",
	"AND,((NETWORK,TCP),(DOMAIN,and.example)),AI",
	"DOMAIN-SUFFIX,example.net,Everything",
	"DOMAIN-SUFFIX,nowhere.example,Nowhere",
	"DOMAIN-SUFFIX,ads.example,Ads",
}

func loadPinningProfile(t *testing.T, profile string) *config.Config {
	t.Helper()
	withLockdown(t)
	t.Cleanup(func() { activePins.Store(nil) })
	return loadLockedProfile(t, profile)
}

func routeThroughProfile(t *testing.T, profile string, selected map[string]string) func(*C.Metadata) C.Proxy {
	t.Helper()
	cfg := loadPinningProfile(t, profile)
	keepTunnel(t)
	tunnel.UpdateProxies(cfg.Proxies, cfg.Providers)
	tunnel.UpdateRules(cfg.Rules, cfg.SubRules, cfg.RuleProviders)
	patchSelectGroup(selected)
	return func(metadata *C.Metadata) C.Proxy {
		proxy, err := tunnel.ResolveRoute(metadata)
		if err != nil {
			t.Fatalf("ResolveRoute(%s) = %v", metadata.RemoteAddress(), err)
		}
		return proxy
	}
}

func exitOf(proxy C.Proxy) C.Proxy {
	for next := proxy.Unwrap(nil, false); next != nil; next = next.Unwrap(nil, false) {
		proxy = next
	}
	return proxy
}

func tcpTo(host string) *C.Metadata {
	return &C.Metadata{NetWork: C.TCP, Host: host, DstPort: 443}
}

func targetsOf(lines []string) []string {
	targets := make([]string, 0, len(lines))
	for _, line := range lines {
		_, _, target, _ := RC.ParseRulePayload(line, true)
		targets = append(targets, target)
	}
	return targets
}

func adaptersOf(rules []C.Rule) []string {
	adapters := make([]string, 0, len(rules))
	for _, rule := range rules {
		adapters = append(adapters, rule.Adapter())
	}
	return adapters
}

func TestLockdownKeepsTheRulesThatPinSitesToTheProfilesGroups(t *testing.T) {
	cfg := loadPinningProfile(t, pinningProfile)

	if got := currentPins(); !slices.Equal(got, pinnedByProfile) {
		t.Fatalf("pinned rules = %q, want %q", got, pinnedByProfile)
	}
	got := adaptersOf(cfg.Rules)
	if want := targetsOf(routedRules(routingGlobal, pinnedByProfile)); !slices.Equal(got, want) {
		t.Errorf("rule targets = %v, want the IPv6 and LAN rules, the pins, then the UDP carrier and %s: %v", got, lockdownGroup, want)
	}
	machine := slices.DeleteFunc(slices.Clone(localPrefixes), func(prefix netip.Prefix) bool {
		return !prefix.Addr().Is4() || slices.Contains(killswitch.LocalPrefixes, prefix)
	})
	if direct := slices.DeleteFunc(got, func(target string) bool { return target != "DIRECT" }); len(direct) != len(machine) {
		t.Errorf("%d rules go DIRECT, want only the %d IPv4 ranges of this machine", len(direct), len(machine))
	}
}

func TestLockdownRoutesAPinnedSiteToItsGroupWhateverServerIsSelected(t *testing.T) {
	route := routeThroughProfile(t, pinningProfile, map[string]string{lockdownGroup: "Tokyo"})

	if proxy := route(tcpTo("www.example.com")); proxy.Name() != "AI" || exitOf(proxy).Name() != "Seattle" {
		t.Errorf("example.com goes to %s via %s, want AI via Seattle", proxy.Name(), exitOf(proxy).Name())
	}
	if proxy := route(tcpTo("and.example")); proxy.Name() != "AI" {
		t.Errorf("and.example goes to %s, want AI", proxy.Name())
	}
	if proxy := route(tcpTo("ads.example")); exitOf(proxy).Type() != C.Reject {
		t.Errorf("ads.example goes to %s, want the profile's REJECT", exitOf(proxy).Name())
	}
	if proxy := route(tcpTo("other.example")); proxy.Name() != lockdownGroup || exitOf(proxy).Name() != "Tokyo" {
		t.Errorf("other.example goes to %s via %s, want the selected Tokyo", proxy.Name(), exitOf(proxy).Name())
	}
}

func TestLockdownIgnoresTheProfilesDirectRules(t *testing.T) {
	route := routeThroughProfile(t, pinningProfile, map[string]string{lockdownGroup: "Tokyo"})
	addressed := &C.Metadata{NetWork: C.TCP, DstIP: netip.MustParseAddr("203.0.113.5"), DstPort: 443}

	for _, metadata := range []*C.Metadata{
		tcpTo("direct.example"), addressed, tcpTo("example.org"), tcpTo("nested.example"),
		tcpTo("escape.example"), tcpTo("global.example"), tcpTo("pass.example"), tcpTo("unreachable.example"),
	} {
		if proxy := route(metadata); proxy.Name() != lockdownGroup {
			t.Errorf("%s goes to %s, want %s rather than the profile's direct rule", metadata.RemoteAddress(), proxy.Name(), lockdownGroup)
		}
	}
}

func serverlessMembers(proxy C.Proxy, seen map[string]bool) []string {
	group, ok := adapterAs[outboundgroup.ProxyGroup](proxy)
	if !ok || seen[proxy.Name()] {
		return nil
	}
	seen[proxy.Name()] = true
	var found []string
	for _, member := range group.Proxies() {
		switch member.Type() {
		case C.Direct, C.Compatible, C.Pass, C.PassRule, C.Dns, C.Rematch, C.Pair:
			found = append(found, proxy.Name()+" > "+member.Name())
		default:
			found = append(found, serverlessMembers(member, seen)...)
		}
	}
	return found
}

func TestLockdownLeavesTheProfilesGroupsNoWayOutButAServer(t *testing.T) {
	route := routeThroughProfile(t, pinningProfile, map[string]string{"AI": "DIRECT", "Backup": "DIRECT"})

	for _, name := range []string{"AI", "Everything", "Nowhere", "Ads"} {
		if found := serverlessMembers(tunnel.Proxies()[name], map[string]bool{}); len(found) > 0 {
			t.Errorf("%s reaches %v", name, found)
		}
	}
	if found := serverlessMembers(tunnel.Proxies()["Chain"], map[string]bool{}); len(found) != 1 {
		t.Errorf("Chain reaches %v, want the DIRECT Osaka dials its server through, as no pin reaches it", found)
	}
	if proxy := route(tcpTo("example.com")); exitOf(proxy).Name() != "Seattle" {
		t.Errorf("AI picked DIRECT and leaves through %s, want Seattle", exitOf(proxy).Name())
	}
	if proxy := route(tcpTo("nowhere.example")); exitOf(proxy).Type() != C.Reject {
		t.Errorf("an empty group leaves through %s, want REJECT over its DIRECT empty-fallback", exitOf(proxy).Name())
	}
}

func TestLockdownRejectsUDPAPinnedGroupCannotCarry(t *testing.T) {
	route := routeThroughProfile(t, pinningProfile, map[string]string{lockdownGroup: "Tokyo"})

	pinned := &C.Metadata{NetWork: C.UDP, Host: "example.com", DstPort: 443}
	if proxy := route(pinned); proxy.Type() != C.Reject {
		t.Errorf("UDP to the pinned example.com goes to %s, want REJECT rather than the UDP carrier", proxy.Name())
	}
	elsewhere := &C.Metadata{NetWork: C.UDP, Host: "other.example", DstPort: 443}
	if proxy := route(elsewhere); proxy.Name() != udpCarrierName {
		t.Errorf("UDP to other.example goes to %s, want %s", proxy.Name(), udpCarrierName)
	}
}

func TestLockdownDownloadsTheKeptProvidersThroughTheSelectedServer(t *testing.T) {
	withLockdown(t)
	t.Cleanup(func() { activePins.Store(nil) })
	raw := config.DefaultRawConfig()
	raw.Mode = tunnel.Global
	raw.Proxy = []map[string]any{{"name": "Seattle", "type": "http", "server": "192.0.2.3", "port": 443}}
	raw.ProxyGroup = []map[string]any{{"name": "AI", "type": "select", "proxies": []any{"Seattle"}}}
	raw.RuleProvider = map[string]map[string]any{
		"ai":     {"type": "http", "behavior": "domain", "url": "https://rules.example/ai.yaml", "proxy": "DIRECT"},
		"chat":   {"type": "http", "behavior": "domain", "url": "https://rules.example/chat.yaml"},
		"inline": {"type": "inline", "behavior": "domain", "payload": []any{"inline.example"}},
		"broken": {"type": "http", "behavior": "nonsense", "url": "https://rules.example/broken.yaml"},
		"unused": {"type": "http", "behavior": "domain", "url": "https://rules.example/unused.yaml"},
	}
	raw.ProxyProvider = map[string]map[string]any{
		"subscription": {"type": "http", "url": "https://subscription.example/", "proxy": "DIRECT"},
	}
	raw.Rule = []string{
		"RULE-SET,ai,AI",
		"AND,((RULE-SET,chat),(NETWORK,TCP)),AI",
		"RULE-SET,inline,AI",
		"RULE-SET,broken,AI",
		"RULE-SET,missing,AI",
		"RULE-SET,unused,DIRECT",
	}

	lockdownRaw(raw)

	want := []string{"RULE-SET,ai,AI", "AND,((RULE-SET,chat),(NETWORK,TCP)),AI", "RULE-SET,inline,AI"}
	if got := currentPins(); !slices.Equal(got, want) {
		t.Errorf("pinned rules = %q, want %q", got, want)
	}
	if got := slices.Sorted(maps.Keys(raw.RuleProvider)); !slices.Equal(got, []string{"ai", "chat", "inline"}) {
		t.Errorf("rule providers = %v, want only those the pinned rules use", got)
	}
	for _, provider := range []map[string]any{raw.RuleProvider["ai"], raw.RuleProvider["chat"], raw.ProxyProvider["subscription"]} {
		if provider["proxy"] != lockdownGroup {
			t.Errorf("%s downloads through %v, want %s", provider["url"], provider["proxy"], lockdownGroup)
		}
	}
	if _, err := config.ParseRawConfig(raw); err != nil {
		t.Errorf("ParseRawConfig = %v", err)
	}
}

func TestLockdownKeepsThePinsAcrossARoutingSwitch(t *testing.T) {
	withEmptyHomeDir(t)
	loadPinningProfile(t, pinningProfile)

	global := parsedLockdownRules(t, routingGlobal)
	if got, want := adaptersOf(global), targetsOf(routedRules(routingGlobal, pinnedByProfile)); !slices.Equal(got, want) {
		t.Errorf("switched rule targets = %v, want %v", got, want)
	}
	pinned := []string{"DOMAIN-SUFFIX,rumt-sg.com,AI", "DOMAIN-SUFFIX,example.com,AI"}
	activePins.Store(&pinned)
	china := parsedLockdownRules(t, routingChina)
	if got := routeOf(china, tcpTo("www.example.com")); got != "AI" {
		t.Errorf("china routes example.com to %q, want the pinned AI", got)
	}
	if got := routeOf(china, tcpTo("rumt-sg.com")); got != "DIRECT" {
		t.Errorf("china routes the pinned Tencent rumt-sg.com to %q, want the China-direct DIRECT ahead of the pin", got)
	}
	if got := routeOf(china, &C.Metadata{NetWork: C.UDP, Host: "other.example", DstPort: 443}); got != udpCarrierName {
		t.Errorf("china routes UDP to other.example to %q, want the pins to leave %s after them", got, udpCarrierName)
	}
}

const catchAllProfile = `
mode: global
proxies:
  - {name: Tokyo, type: http, server: 192.0.2.1, port: 443}
  - {name: Seattle, type: http, server: 192.0.2.3, port: 443}
proxy-groups:
  - {name: Final, type: select, proxies: [Proxy, DIRECT]}
  - {name: Proxy, type: select, proxies: [Auto, Tokyo, Seattle, DIRECT]}
  - {name: Auto, type: url-test, proxies: [Tokyo, Seattle]}
  - {name: US, type: url-test, proxies: [Seattle]}
  - {name: AI, type: select, proxies: [US, Proxy]}
  - {name: Video, type: select, proxies: [Proxy, US]}
rules:
  - DOMAIN-SUFFIX,example.com,AI
  - DOMAIN-SUFFIX,video.example,Video
  - DOMAIN-SUFFIX,proxied.example,Proxy
  - DOMAIN-SUFFIX,auto.example,Auto
  - DOMAIN-SUFFIX,us.example,US
  - MATCH,Final
`

func TestLockdownLeavesRulesThatFollowTheProfilesMainPickToTheSelectedServer(t *testing.T) {
	route := routeThroughProfile(t, catchAllProfile, map[string]string{lockdownGroup: "Tokyo"})

	want := []string{"DOMAIN-SUFFIX,example.com,AI", "DOMAIN-SUFFIX,us.example,US"}
	if got := currentPins(); !slices.Equal(got, want) {
		t.Errorf("pinned rules = %q, want %q", got, want)
	}
	if proxy := route(tcpTo("example.com")); exitOf(proxy).Name() != "Seattle" {
		t.Errorf("example.com leaves through %s, want AI's Seattle", exitOf(proxy).Name())
	}
	for _, host := range []string{"video.example", "proxied.example", "auto.example"} {
		if proxy := route(tcpTo(host)); proxy.Name() != lockdownGroup {
			t.Errorf("%s goes to %s, want the selected server rather than the profile's main pick", host, proxy.Name())
		}
	}
}

func TestLockdownSkipsExternalGeoPinnedRulesWithoutDiskFiles(t *testing.T) {
	withEmptyHomeDir(t)
	profile := `
mode: rule
proxies:
  - {name: Tokyo, type: http, server: 192.0.2.1, port: 443}
  - {name: Seattle, type: http, server: 192.0.2.3, port: 443}
proxy-groups:
  - {name: AI, type: select, proxies: [Seattle]}
rules:
  - GEOSITE,ads,REJECT
  - GEOIP,US,AI
  - IP-ASN,13335,REJECT
  - AND,((GEOSITE,ads),(NETWORK,TCP)),REJECT
  - GEOIP,LAN,REJECT
  - DOMAIN-SUFFIX,example.com,AI
  - MATCH,Tokyo
`
	loadPinningProfile(t, profile)
	want := []string{"GEOIP,LAN,REJECT", "DOMAIN-SUFFIX,example.com,AI"}
	if got := currentPins(); !slices.Equal(got, want) {
		t.Errorf("pinned rules = %q, want %q", got, want)
	}
}

func TestLockdownKeepsLogicPinsThatNeedNoGeoDatabase(t *testing.T) {
	withEmptyHomeDir(t)
	// With the LAN open, as on Android, the lockdown's own rule sends it DIRECT,
	// which tells it apart from the REJECT pin below.
	previous := lanRejected
	t.Cleanup(func() { lanRejected = previous })
	lanRejected = false
	profile := `
mode: rule
proxies:
  - {name: Tokyo, type: http, server: 192.0.2.1, port: 443}
  - {name: Seattle, type: http, server: 192.0.2.3, port: 443}
proxy-groups:
  - {name: AI, type: select, proxies: [Seattle]}
rules:
  - AND,((GEOIP,LAN,no-resolve),(NETWORK,UDP)),REJECT
  - OR,((SRC-GEOIP,lan),(DOMAIN,lan.example)),AI
  - NOT,((NOT,((GEOIP,LAN)))),REJECT
  - OR,((DOMAIN,a.example),(AND,((NETWORK,TCP),(GEOSITE,ads)))),REJECT
  - NOT,((OR,((DOMAIN,b.example),(SRC-IP-ASN,13335)))),AI
  - AND,((DOMAIN,c.example),(GEOIP,CN)),AI
  - OR,((DOMAIN,d.example),(IP-ASN,13335,no-resolve)),REJECT
  - MATCH,Tokyo
`
	cfg := loadPinningProfile(t, profile)
	want := []string{
		"AND,((GEOIP,LAN,no-resolve),(NETWORK,UDP)),REJECT",
		"OR,((SRC-GEOIP,lan),(DOMAIN,lan.example)),AI",
		"NOT,((NOT,((GEOIP,LAN)))),REJECT",
	}
	if got := currentPins(); !slices.Equal(got, want) {
		t.Errorf("pinned rules = %q, want %q", got, want)
	}
	udpToLAN := &C.Metadata{NetWork: C.UDP, DstIP: netip.MustParseAddr("192.168.1.2"), DstPort: 53}
	if got := routeOf(cfg.Rules, udpToLAN); got != "DIRECT" {
		t.Errorf("UDP to the LAN goes to %q, want the lockdown's own DIRECT ahead of the pins", got)
	}
	if got := routeOf(cfg.Rules, tcpTo("lan.example")); got != "AI" {
		t.Errorf("lan.example goes to %q, want the kept OR pin's AI", got)
	}
}
