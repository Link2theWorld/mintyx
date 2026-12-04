package store

import (
	"context"
	"encoding/json"
	"fmt"

	"github.com/Link2theWorld/mintyx/internal/model"
)

const settingTrafficPolicy = "traffic.policy"

type trafficPolicyJSON struct {
	BlockChina      bool     `json:"blockChina"`
	BlockBitTorrent bool     `json:"blockBitTorrent"`
	BlockIPv6       bool     `json:"blockIPv6"`
	IPv4Only        bool     `json:"ipv4Only"`
	DNSServers      []string `json:"dnsServers"`
}

// TrafficPolicy is the stored policy, or model.DefaultTrafficPolicy when none was saved yet.
func (s *Store) TrafficPolicy(ctx context.Context) (model.TrafficPolicy, error) {
	raw, found, err := s.GetSetting(ctx, settingTrafficPolicy)
	if err != nil {
		return model.TrafficPolicy{}, err
	}
	if !found {
		return model.DefaultTrafficPolicy(), nil
	}
	var j trafficPolicyJSON
	if err := json.Unmarshal([]byte(raw), &j); err != nil {
		return model.TrafficPolicy{}, fmt.Errorf("store: stored traffic policy: %w", err)
	}
	return model.TrafficPolicy(j), nil
}

func (s *Store) SetTrafficPolicy(ctx context.Context, p model.TrafficPolicy) error {
	if p.DNSServers == nil {
		p.DNSServers = []string{}
	}
	raw, err := json.Marshal(trafficPolicyJSON(p))
	if err != nil {
		return err
	}
	return s.SetSetting(ctx, settingTrafficPolicy, string(raw))
}
