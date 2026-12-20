package core

import (
	"slices"
	"testing"

	"github.com/metacubex/mihomo/config"
	C "github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
)

type stubNode struct {
	C.Proxy
	name string
	tp   C.AdapterType
	addr string
	udp  bool
}

func (s stubNode) Name() string        { return s.name }
func (s stubNode) Type() C.AdapterType { return s.tp }
func (s stubNode) Addr() string        { return s.addr }
func (s stubNode) SupportUDP() bool    { return s.udp }

var (
	naiveA = stubNode{name: "A naive", tp: C.Naive, addr: "a.example:443"}
	tuicA  = stubNode{name: "A tuic", tp: C.Tuic, addr: "a.example:8443", udp: true}
	hy2A   = stubNode{name: "A hy2", tp: C.Hysteria2, addr: "A.Example.:443", udp: true}
	hy2B   = stubNode{name: "B hy2", tp: C.Hysteria2, addr: "b.example:443", udp: true}
	direct = stubNode{name: "DIRECT", tp: C.Direct, addr: "", udp: true}
)

func TestPairUDPTakesTheHy2NodeOfTheSelectedServer(t *testing.T) {
	carrier, err := pairUDP(naiveA, []C.Proxy{direct, tuicA, hy2B, hy2A, naiveA})

	if err != nil || carrier.Name() != hy2A.name {
		t.Fatalf("pairUDP = %v, %v, want %s", carrier, err, hy2A.name)
	}
}

func TestPairUDPKeepsToTheLineOfTheSelectedNode(t *testing.T) {
	const server = "192.0.2.7:443"
	tcpOnly := stubNode{name: "N Tokyo L66", tp: C.Http, addr: server}
	otherLine := stubNode{name: "H Tokyo L172", tp: C.Hysteria2, addr: server, udp: true}
	sameLine := stubNode{name: "H Tokyo L66", tp: C.Hysteria2, addr: server, udp: true}
	sameLineVless := stubNode{name: "R Tokyo L66", tp: C.Vless, addr: server, udp: true}

	carrier, err := pairUDP(tcpOnly, []C.Proxy{otherLine, sameLineVless, sameLine})

	if err != nil || carrier.Name() != sameLine.name {
		t.Fatalf("pairUDP = %v, %v, want the hy2 node of the same line %s", carrier, err, sameLine.name)
	}
}

func TestPairUDPMatchesTheLineBeforeThePlace(t *testing.T) {
	const server = "192.0.2.7:443"
	tcpOnly := stubNode{name: "JP Tokyo L66 Naive", tp: C.Naive, addr: server}
	sameLine := stubNode{name: "L66 Hysteria2", tp: C.Hysteria2, addr: server, udp: true}
	samePlace := stubNode{name: "JP Tokyo L172 TUIC", tp: C.Tuic, addr: server, udp: true}

	carrier, err := pairUDP(tcpOnly, []C.Proxy{samePlace, sameLine})

	if err != nil || carrier.Name() != sameLine.name {
		t.Fatalf("pairUDP = %v, %v, want the node of the same line %s", carrier, err, sameLine.name)
	}
}

func TestPairUDPTellsLinesWithoutNumbersApartByName(t *testing.T) {
	const server = "192.0.2.7:443"
	tcpOnly := stubNode{name: "N Galaxy 2x", tp: C.Http, addr: server}
	numbered := stubNode{name: "H L66 2x", tp: C.Hysteria2, addr: server, udp: true}
	named := stubNode{name: "H Galaxy 1x", tp: C.Hysteria2, addr: server, udp: true}

	carrier, err := pairUDP(tcpOnly, []C.Proxy{numbered, named})

	if err != nil || carrier.Name() != named.name {
		t.Fatalf("pairUDP = %v, %v, want the node named for the same line %s", carrier, err, named.name)
	}
}

func TestPairUDPKeepsANodeThatCarriesUDPItself(t *testing.T) {
	if carrier, err := pairUDP(hy2B, []C.Proxy{hy2A}); err != nil || carrier.Name() != hy2B.name {
		t.Fatalf("pairUDP = %v, %v, want the selected %s", carrier, err, hy2B.name)
	}
}

func TestPairUDPRefusesRatherThanLeaving(t *testing.T) {
	for name, selected := range map[string]C.Proxy{
		"no node on the same server": stubNode{name: "C naive", tp: C.Naive, addr: "c.example:443"},
		"nothing selected":           nil,
		"a reject selected":          stubNode{name: "REJECT", tp: C.Reject, udp: true},
	} {
		if carrier, err := pairUDP(selected, []C.Proxy{direct, hy2A, hy2B}); err == nil {
			t.Errorf("%s: UDP went to %s, want a refusal", name, carrier.Name())
		}
	}
}

func TestLockdownFoldsAServersHy2NodeIntoItsNaiveNode(t *testing.T) {
	raw := &config.RawConfig{Proxy: []map[string]any{
		{"name": "A naive", "type": "naive", "server": "a.example"},
		{"name": "A hy2", "type": "hysteria2", "server": "a.example"},
		{"name": "B hy2", "type": "hysteria2", "server": "b.example"},
		{"name": udpCarrierName, "type": udpCarrierType},
	}}

	members, _ := lockdownGroupMapping(raw)["proxies"].([]string)

	if !slices.Equal(members, []string{"A naive", "B hy2"}) {
		t.Errorf("members = %v, want the naive node of A and the only node of B", members)
	}
}

func TestLockdownSendsUDPToItsCarrierBeforeTheGroup(t *testing.T) {
	for _, r := range []routing{routingGlobal, routingChina} {
		rules := lockdownRules(r)
		tail := rules[len(rules)-2:]
		if !slices.Equal(tail, []string{"NETWORK,UDP," + udpCarrierName, "MATCH," + lockdownGroup}) {
			t.Errorf("routing %d ends with %v", r, tail)
		}
	}
	if _, err := parseLockdownRules(routingGlobal); err != nil {
		t.Errorf("global rules: %v", err)
	}
}

const pairedProfile = `
mode: global
proxies:
  - {name: Osaka hy2, type: hysteria2, server: 192.0.2.2, port: 443, password: test}
  - {name: Tokyo http, type: http, server: 192.0.2.1, port: 443}
  - {name: Tokyo hy2, type: hysteria2, server: 192.0.2.1, port: 443, password: test}
  - {name: Kyoto hy2, type: hysteria2, server: 192.0.2.3, port: 443, password: test}
`

func applyLockedProxies(t *testing.T, selectedMap map[string]string) {
	t.Helper()
	cfg := loadLockedProfile(t, pairedProfile)
	tunnel.UpdateProxies(cfg.Proxies, cfg.Providers)
	patchSelectGroup(selectedMap)
}

func lockdownPick(t *testing.T) string {
	t.Helper()
	selector, err := selectableGroup(lockdownGroup)
	if err != nil {
		t.Fatalf("selectableGroup = %v", err)
	}
	return selector.Now()
}

func TestASavedPickOutlivesTheRebuiltGroupAndUDPFollowsIt(t *testing.T) {
	withLockdown(t)
	keepTunnel(t)
	recordRoutes(t)

	applyLockedProxies(t, map[string]string{lockdownGroup: "Tokyo http"})
	if pick, udp := lockdownPick(t), udpCarrierFor(); pick != "Tokyo http" || udp != "Tokyo hy2" {
		t.Fatalf("pick %q with UDP via %q, want the saved Tokyo http paired with Tokyo hy2", pick, udp)
	}

	if result := handleChangeProxy(&ChangeProxyParams{GroupName: lockdownGroup, ProxyName: "Kyoto hy2"}); result.Message != "" {
		t.Fatalf("handleChangeProxy = %+v", result)
	}
	if udp := udpCarrierFor(); udp != "Kyoto hy2" {
		t.Fatalf("UDP via %q after switching to Kyoto hy2", udp)
	}

	applyLockedProxies(t, map[string]string{lockdownGroup: "Kyoto hy2"})
	if pick, udp := lockdownPick(t), udpCarrierFor(); pick != "Kyoto hy2" || udp != "Kyoto hy2" {
		t.Errorf("after a rebuild: pick %q with UDP via %q, want the saved Kyoto hy2 for both", pick, udp)
	}
}
