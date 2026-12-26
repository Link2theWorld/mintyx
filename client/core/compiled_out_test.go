package core

import (
	"context"
	"slices"
	"testing"
	"time"

	"core/naive"

	"github.com/metacubex/mihomo/adapter/outboundgroup"
	C "github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/constant/features"
	"github.com/metacubex/mihomo/tunnel"
)

func withCompiledOut(t *testing.T, types ...string) {
	t.Helper()
	previous := compiledOutTypes
	compiledOutTypes = types
	t.Cleanup(func() { compiledOutTypes = previous })
}

func withCompiledOutFakeTCP(t *testing.T, leftOut bool) {
	t.Helper()
	previous := compiledOutFakeTCP
	compiledOutFakeTCP = leftOut
	t.Cleanup(func() { compiledOutFakeTCP = previous })
}

func memberNames(t *testing.T, name string) []string {
	t.Helper()
	group, ok := adapterAs[outboundgroup.ProxyGroup](tunnel.Proxies()[name])
	if !ok {
		t.Fatalf("%s is not a running group", name)
	}
	var names []string
	for _, member := range group.Proxies() {
		names = append(names, member.Name())
	}
	return names
}

func TestCompiledOutTypesFollowTheBuildTags(t *testing.T) {
	if got := slices.Contains(compiledOutTypes, "easytier"); got != features.NoEasyTier {
		t.Errorf("easytier left out = %v, want %v under no_easytier", got, features.NoEasyTier)
	}
	if got := slices.Contains(compiledOutTypes, "zerotier"); got != features.NoZeroTier {
		t.Errorf("zerotier left out = %v, want %v under no_zerotier", got, features.NoZeroTier)
	}
	if got := slices.Contains(compiledOutTypes, "naive"); got == naive.Built {
		t.Errorf("naive left out = %v, want %v", got, !naive.Built)
	}
	if compiledOutFakeTCP != features.NoFakeTCP {
		t.Errorf("faketcp left out = %v, want %v under no_fake_tcp", compiledOutFakeTCP, features.NoFakeTCP)
	}
}

const meshProfile = `
mode: global
proxies:
  - {name: Tokyo, type: http, server: 192.0.2.1, port: 443}
  - {name: mesh, type: easytier, network-name: net, peers: [tcp://127.0.0.1:11010]}
  - {name: lan, type: zerotier, network: 0123456789abcdef}
  - {name: Osaka, type: http, server: 192.0.2.2, port: 443, dialer-proxy: Kyoto}
  - {name: Kyoto, type: http, server: 192.0.2.3, port: 443, dialer-proxy: mesh}
  - {name: Nara, type: http, server: 192.0.2.5, port: 443, dialer-proxy: Mesh}
proxy-groups:
  - {name: Proxy, type: select, proxies: [mesh, Tokyo, Osaka]}
  - {name: Mesh, type: select, proxies: [mesh, lan]}
rules:
  - DOMAIN-SUFFIX,mesh.example,Mesh
  - DOMAIN,node.example,mesh
  - MATCH,Proxy
`

func TestLoadSkipsTheNodesThisCoreLeavesOut(t *testing.T) {
	withCompiledOut(t, "easytier", "zerotier")
	route := routeThroughProfile(t, meshProfile, nil)

	for _, name := range []string{"mesh", "lan", "Kyoto", "Osaka"} {
		if _, ok := tunnel.Proxies()[name]; ok {
			t.Errorf("%s is running, want it skipped", name)
		}
	}
	if got := memberNames(t, lockdownGroup); !slices.Equal(got, []string{"Tokyo", "Nara"}) {
		t.Errorf("%s holds %v, want Tokyo and Nara", lockdownGroup, got)
	}
	if got := memberNames(t, "Proxy"); !slices.Equal(got, []string{"Tokyo"}) {
		t.Errorf("Proxy holds %v, want Tokyo", got)
	}
	if proxy := route(tcpTo("mesh.example")); exitOf(proxy).Type() != C.Reject {
		t.Errorf("a group of skipped nodes leaves through %s, want REJECT", exitOf(proxy).Name())
	}
	if proxy := route(tcpTo("node.example")); exitOf(proxy).Name() != "Tokyo" {
		t.Errorf("a rule naming a skipped node leaves through %s, want the selected Tokyo", exitOf(proxy).Name())
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if conn, err := tunnel.Proxies()["Nara"].DialContext(ctx, tcpTo("example.com")); err == nil {
		_ = conn.Close()
		t.Error("Nara dialed through Mesh, a group of skipped nodes")
	}
}

func TestLockdownRejectsAProfileWhoseNodesAreAllLeftOut(t *testing.T) {
	withCompiledOut(t, "easytier")
	for _, mode := range []string{"global", "rule"} {
		t.Run(mode, func(t *testing.T) {
			profile := "mode: " + mode + `
proxies:
  - {name: mesh, type: easytier, network-name: net, peers: [tcp://127.0.0.1:11010]}
proxy-groups:
  - {name: Proxy, type: select, proxies: [mesh]}
rules:
  - MATCH,Proxy
`
			route := routeThroughProfile(t, profile, nil)

			if proxy := route(tcpTo("example.com")); exitOf(proxy).Type() != C.Reject {
				t.Errorf("TCP leaves through %s, want REJECT", exitOf(proxy).Name())
			}
			if carrier, err := currentUDPCarrier(); err == nil {
				t.Errorf("UDP is carried by %s, want no carrier", carrier.Name())
			}
		})
	}
}

// The phones' cores carry no Chromium stack.
func TestLoadKeepsTheOtherNodesBesideANaiveOne(t *testing.T) {
	withCompiledOut(t, "naive")
	routeThroughProfile(t, `
mode: global
proxies:
  - {name: Tokyo Naive, type: naive, server: 192.0.2.1, port: 443, username: a, password: b}
  - {name: Tokyo HY2, type: hysteria2, server: 192.0.2.1, port: 443, password: b}
  - {name: Osaka, type: http, server: 192.0.2.2, port: 443}
proxy-groups:
  - {name: Proxy, type: select, proxies: [Tokyo Naive, Tokyo HY2, Osaka]}
rules:
  - MATCH,Proxy
`, nil)

	for _, name := range []string{lockdownGroup, "Proxy"} {
		if got := memberNames(t, name); !slices.Equal(got, []string{"Tokyo HY2", "Osaka"}) {
			t.Errorf("%s holds %v, want the nodes this core can dial", name, got)
		}
	}
}

const fakeTCPProfile = `
mode: global
proxies:
  - {name: Tokyo 01 HTTP, type: http, server: 192.0.2.6, port: 443}
  - {name: Tokyo 01 Hysteria, type: hysteria, server: 192.0.2.6, port: 443, protocol: faketcp, auth-str: a, up: 10, down: 50}
  - {name: Tokyo 01 Obfs, type: hysteria, server: 192.0.2.6, port: 443, protocol: udp, obfs-protocol: faketcp, auth-str: a, up: 10, down: 50}
  - {name: Tokyo 01 UDP, type: hysteria, server: 192.0.2.7, port: 443, protocol: faketcp, obfs-protocol: udp, auth-str: a, up: 10, down: 50}
  - {name: Tokyo 02 Hy2, type: hysteria2, server: 192.0.2.6, port: 443, password: a}
rules:
  - MATCH,Tokyo 01 HTTP
`

func TestLoadSkipsTheFakeTCPNodesThisCoreLeavesOut(t *testing.T) {
	withCompiledOutFakeTCP(t, true)
	routeThroughProfile(t, fakeTCPProfile, map[string]string{lockdownGroup: "Tokyo 01 HTTP"})

	want := []string{"Tokyo 01 HTTP", "Tokyo 01 UDP", "Tokyo 02 Hy2"}
	if got := memberNames(t, lockdownGroup); !slices.Equal(got, want) {
		t.Errorf("%s holds %v, want %v without the nodes that dial over faketcp", lockdownGroup, got, want)
	}
	carrier, err := currentUDPCarrier()
	if err != nil {
		t.Fatalf("no UDP carrier: %v", err)
	}
	if carrier.Name() != "Tokyo 02 Hy2" {
		t.Errorf("UDP is carried by %s, want Tokyo 02 Hy2 of the selected server", carrier.Name())
	}
}

func TestLoadKeepsTheFakeTCPNodesWhenTheCoreHasFakeTCP(t *testing.T) {
	withCompiledOutFakeTCP(t, false)
	routeThroughProfile(t, fakeTCPProfile, nil)

	if got := memberNames(t, lockdownGroup); len(got) != 5 {
		t.Errorf("%s holds %v, want all five nodes", lockdownGroup, got)
	}
}

func TestLoadRejectsInAGroupThatCollectedOnlyLeftOutNodes(t *testing.T) {
	withCompiledOut(t, "easytier")
	profile := `
mode: rule
proxies:
  - {name: Tokyo, type: http, server: 192.0.2.1, port: 443}
  - {name: mesh, type: easytier, network-name: net, peers: [tcp://127.0.0.1:11010]}
  - {name: Nara, type: http, server: 192.0.2.5, port: 443, dialer-proxy: Mesh}
proxy-groups:
  - {name: Mesh, type: select, include-all-proxies: true, filter: mesh}
  - {name: Open, type: select, include-all: true, filter: mesh, empty-fallback: DIRECT}
rules:
  - MATCH,Tokyo
`
	routeThroughProfile(t, profile, nil)

	if got := memberNames(t, "Mesh"); !slices.Equal(got, []string{"REJECT"}) {
		t.Errorf("Mesh holds %v, want REJECT rather than a direct dial", got)
	}
	if got := memberNames(t, "Open"); !slices.Equal(got, []string{"DIRECT"}) {
		t.Errorf("Open holds %v, want the DIRECT its profile names", got)
	}
}
