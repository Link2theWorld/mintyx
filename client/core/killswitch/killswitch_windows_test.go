package killswitch

import (
	"errors"
	"net/netip"
	"slices"
	"testing"

	"github.com/tailscale/wf"
)

type fakeSession struct {
	t      *testing.T
	rules  []*wf.Rule
	adds   int
	failAt int
	guard  bool
}

func (s *fakeSession) Rules() ([]*wf.Rule, error) { return slices.Clone(s.rules), nil }

func (s *fakeSession) AddProvider(*wf.Provider) error { return errAlreadyExists }

func (s *fakeSession) AddSublayer(*wf.Sublayer) error { return errAlreadyExists }

func (s *fakeSession) AddRule(rule *wf.Rule) error {
	s.adds++
	if s.adds == s.failAt {
		return errors.New("filter engine full")
	}
	s.rules = append(s.rules, rule)
	s.checkBlocked()
	return nil
}

func (s *fakeSession) DeleteRule(id wf.RuleID) error {
	s.rules = slices.DeleteFunc(s.rules, func(rule *wf.Rule) bool { return rule.ID == id })
	s.checkBlocked()
	return nil
}

func (s *fakeSession) DeleteSublayer(wf.SublayerID) error { return nil }

func (s *fakeSession) DeleteProvider(wf.ProviderID) error { return nil }

func (s *fakeSession) blocks(layer wf.LayerID) bool {
	return slices.ContainsFunc(s.rules, func(rule *wf.Rule) bool {
		return rule.Layer == layer && rule.Action == wf.ActionBlock && len(rule.Conditions) == 0
	})
}

func (s *fakeSession) checkBlocked() {
	if !s.guard {
		return
	}
	for _, layer := range layers(both, dirBoth) {
		if !s.blocks(layer) {
			s.t.Fatalf("after %d adds, layer %v has no block", s.adds, layer)
		}
	}
}

func ruleSet(lan ...string) func(*filters) {
	return func(f *filters) {
		f.add("loopback", weightOwn, wf.ActionPermit, both, dirBoth, &wf.Match{Field: wf.FieldFlags, Op: wf.MatchTypeFlagsAllSet, Value: wf.ConditionFlagIsLoopback})
		for _, entry := range lan {
			prefix := netip.MustParsePrefix(entry)
			f.add("lan "+entry, weightKnown, wf.ActionPermit, familyOf(prefix), dirBoth, match(wf.FieldIPRemoteAddress, prefix))
		}
		f.add("everything else", weightBlock, wf.ActionBlock, both, dirBoth)
	}
}

func ids(rules []*wf.Rule) []wf.RuleID {
	out := make([]wf.RuleID, len(rules))
	for i, rule := range rules {
		out[i] = rule.ID
	}
	return out
}

func TestConcordsBlockIsToldApart(t *testing.T) {
	session := &fakeSession{t: t}
	if err := swap(session, ruleSet()); err != nil {
		t.Fatal(err)
	}
	if set, err := setByConcord(session); set || err != nil {
		t.Fatalf("own rules read as Concord's: %v %v", set, err)
	}
	session.rules = append(session.rules, &wf.Rule{Sublayer: sublayerID, Name: concordRule})
	if set, err := setByConcord(session); !set || err != nil {
		t.Fatalf("Concord's rules not recognized: %v %v", set, err)
	}
}

func TestSwapNeverLeavesTheMachineWithoutABlock(t *testing.T) {
	session := &fakeSession{t: t}
	if err := swap(session, ruleSet("192.168.1.10/32")); err != nil {
		t.Fatal(err)
	}
	session.guard = true
	if err := swap(session, ruleSet("192.168.1.0/24", "10.0.0.0/8", "fe80::/10")); err != nil {
		t.Fatal(err)
	}
	if got := len(session.rules); got != 4+6+4 {
		t.Fatalf("%d rules after the swap, want only the new set of 14", got)
	}
}

func TestBuildRulesCoversOutboundAndInboundLayers(t *testing.T) {
	session := &fakeSession{t: t}
	luid := uint64(42)
	lan := []netip.Prefix{
		netip.MustParsePrefix("192.168.1.0/24"),
		netip.MustParsePrefix("fd00::/64"),
	}
	if err := swap(session, buildRules(&luid, true, lan, coreUntilRestart, "core.exe", nil)); err != nil {
		t.Fatal(err)
	}
	has := func(name string, layer wf.LayerID, action wf.Action, persistent bool) bool {
		return slices.ContainsFunc(session.rules, func(rule *wf.Rule) bool {
			return rule.Name == "Myntra: "+name && rule.Layer == layer && rule.Action == action && rule.Persistent == persistent
		})
	}
	for _, layer := range layers(both, dirBoth) {
		if !has("core", layer, wf.ActionPermit, false) {
			t.Errorf("core permit missing on %v", layer)
		}
		if !has("tun", layer, wf.ActionPermit, false) {
			t.Errorf("tun permit missing on %v", layer)
		}
		if !has("open", layer, wf.ActionPermit, false) {
			t.Errorf("open permit missing on %v", layer)
		}
		if !has("loopback", layer, wf.ActionPermit, true) {
			t.Errorf("loopback permit missing on %v", layer)
		}
		if !has("dns outside the tun", layer, wf.ActionBlock, true) {
			t.Errorf("dns remote-port block missing on %v", layer)
		}
		if !has("everything else", layer, wf.ActionBlock, true) {
			t.Errorf("catch-all block missing on %v", layer)
		}
	}
	for _, name := range []string{"dhcp reply", "dhcp guest", "dns guest 10.0.0.0/8", "dns guest 172.16.0.0/12", "dns guest 192.168.0.0/16"} {
		if !has(name, wf.LayerALEAuthRecvAcceptV4, wf.ActionPermit, true) ||
			has(name, wf.LayerALEAuthConnectV4, wf.ActionPermit, true) {
			t.Errorf("%s must be inbound only", name)
		}
	}
	if !has("dhcp 255.255.255.255/32", wf.LayerALEAuthConnectV4, wf.ActionPermit, true) ||
		has("dhcp 255.255.255.255/32", wf.LayerALEAuthRecvAcceptV4, wf.ActionPermit, true) {
		t.Error("broadcast DHCPv4 must be outbound only")
	}
	for _, prefix := range []string{"10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"} {
		if !has("dhcp "+prefix, wf.LayerALEAuthConnectV4, wf.ActionPermit, true) {
			t.Errorf("dhcp %s missing", prefix)
		}
	}
	if !has("dhcp ff02::1:2/128", wf.LayerALEAuthConnectV6, wf.ActionPermit, true) ||
		has("dhcp ff02::1:2/128", wf.LayerALEAuthRecvAcceptV6, wf.ActionPermit, true) {
		t.Error("multicast DHCPv6 must be outbound only")
	}
	for _, layer := range layers(v6, dirBoth) {
		if !has("dhcp fe80::/10", layer, wf.ActionPermit, true) {
			t.Errorf("dhcp fe80::/10 missing on %v", layer)
		}
		if !has("ndp 135", layer, wf.ActionPermit, true) || !has("ndp 136", layer, wf.ActionPermit, true) {
			t.Errorf("ndp 135/136 missing on %v", layer)
		}
		if !has("lan fd00::/64", layer, wf.ActionPermit, true) {
			t.Errorf("lan fd00::/64 missing on %v", layer)
		}
	}
	for _, layer := range layers(v4, dirBoth) {
		if !has("lan 192.168.1.0/24", layer, wf.ActionPermit, true) {
			t.Errorf("lan 192.168.1.0/24 missing on %v", layer)
		}
	}
	if !has("ndp 133", wf.LayerALEAuthConnectV6, wf.ActionPermit, true) ||
		has("ndp 133", wf.LayerALEAuthRecvAcceptV6, wf.ActionPermit, true) {
		t.Error("ndp 133 must be outbound only")
	}
	if !has("ndp 134", wf.LayerALEAuthRecvAcceptV6, wf.ActionPermit, true) ||
		has("ndp 134", wf.LayerALEAuthConnectV6, wf.ActionPermit, true) {
		t.Error("ndp 134 must be inbound only")
	}
}

func TestSwapThatFailsKeepsTheOldRules(t *testing.T) {
	session := &fakeSession{t: t}
	if err := swap(session, ruleSet("192.168.1.10/32")); err != nil {
		t.Fatal(err)
	}
	before := ids(session.rules)
	session.guard = true
	session.failAt = session.adds + 3
	if err := swap(session, ruleSet("192.168.1.0/24", "10.0.0.0/8")); err == nil {
		t.Fatal("a failed add was not reported")
	}
	if after := ids(session.rules); !slices.Equal(after, before) {
		t.Fatalf("rules after a failed swap = %v, want the old %v", after, before)
	}
}
