package engine

import (
	"fmt"
	"slices"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// RuleError reports a rule that cannot be expressed as an Xray routing rule.
type RuleError struct {
	RuleID  int64
	Field   string
	Problem string
}

func (e *RuleError) Error() string {
	return fmt.Sprintf("rule %d: %s: %s", e.RuleID, e.Field, e.Problem)
}

var ruleNetworks = map[string]bool{"tcp": true, "udp": true, "tcp,udp": true}

// ruleMatch is the conditions of rule r as an Xray rule, without its outboundTag. ok is false
// for a rule limited to visitors or lines that no longer exist: it matches no one.
func ruleMatch(r model.Rule) (rule obj, ok bool, err error) {
	bad := func(field, problem string) error { return &RuleError{RuleID: r.ID, Field: field, Problem: problem} }
	rule = obj{}
	if r.ClientIDs != nil {
		if len(r.ClientIDs) == 0 {
			return nil, false, nil
		}
		ids := slices.Sorted(slices.Values(r.ClientIDs))
		tags := make([]string, 0, len(ids))
		for _, id := range slices.Compact(ids) {
			tags = append(tags, model.Client{ID: id}.StatsTag())
		}
		rule["user"] = tags
	}
	if r.LineIDs != nil {
		if len(r.LineIDs) == 0 {
			return nil, false, nil
		}
		ids := slices.Sorted(slices.Values(r.LineIDs))
		tags := make([]string, 0, len(ids))
		for _, id := range slices.Compact(ids) {
			tags = append(tags, InboundTag(id))
		}
		rule["inboundTag"] = tags
	}
	if len(r.Domains) > 0 {
		rule["domain"] = slices.Clone(r.Domains)
	}
	if len(r.IPs) > 0 {
		rule["ip"] = slices.Clone(r.IPs)
	}
	if r.Network != "" {
		if !ruleNetworks[r.Network] {
			return nil, false, bad("Network", fmt.Sprintf("%q is not tcp, udp or tcp,udp", r.Network))
		}
		rule["network"] = r.Network
	}
	if len(r.Protocols) > 0 {
		rule["protocol"] = slices.Clone(r.Protocols)
	}
	if len(r.Sources) > 0 {
		rule["source"] = slices.Clone(r.Sources)
	}
	if len(rule) == 0 {
		return nil, false, bad("match", "no condition; it would catch all traffic")
	}
	return rule, true, nil
}
