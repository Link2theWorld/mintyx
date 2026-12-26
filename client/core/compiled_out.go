package core

import (
	"fmt"
	"maps"
	"slices"

	"core/naive"

	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant/features"
	"github.com/metacubex/mihomo/log"
)

// mihomo parses such a node into an error that rejects the whole profile.
var compiledOutTypes = func() (types []string) {
	if features.NoEasyTier {
		types = append(types, "easytier")
	}
	if features.NoZeroTier {
		types = append(types, "zerotier")
	}
	if !naive.Built {
		types = append(types, "naive")
	}
	return types
}()

var compiledOutFakeTCP = features.NoFakeTCP

var nodeCollectingKeys = []string{"include-all", "include-all-proxies"}

func compiledOutKind(proxy map[string]any) string {
	kind, _ := proxy["type"].(string)
	if slices.Contains(compiledOutTypes, kind) {
		return kind
	}
	if !compiledOutFakeTCP || kind != "hysteria" {
		return ""
	}
	// mihomo dials over a non-empty obfs-protocol in place of protocol.
	protocol, _ := proxy["obfs-protocol"].(string)
	if protocol == "" {
		protocol, _ = proxy["protocol"].(string)
	}
	if protocol == "faketcp" {
		return "hysteria over faketcp"
	}
	return ""
}

func skipCompiledOutNodes(raw *config.RawConfig) {
	skipped := map[string]bool{}
	for found := true; found; {
		found = false
		raw.Proxy = slices.DeleteFunc(raw.Proxy, func(proxy map[string]any) bool {
			name, _ := proxy["name"].(string)
			kind := compiledOutKind(proxy)
			chain, _ := proxy["dialer-proxy"].(string)
			switch {
			case kind != "":
				log.Warnln("[APP] proxy %s skipped: %s is not built into this core", name, kind)
			case chain != "" && skipped[chain]:
				log.Warnln("[APP] proxy %s skipped: its dialer-proxy %s was skipped", name, chain)
			default:
				return false
			}
			skipped[name], found = true, true
			return true
		})
	}
	if len(skipped) == 0 {
		return
	}
	for i, group := range raw.ProxyGroup {
		members := stringsOf(group["proxies"])
		dropsMember := slices.ContainsFunc(members, func(name string) bool { return skipped[name] })
		// Left empty, such a group falls back to COMPATIBLE, which dials direct.
		fallback, _ := group["empty-fallback"].(string)
		fallsBackDirect := fallback == "" && slices.ContainsFunc(nodeCollectingKeys, func(key string) bool {
			return fmt.Sprint(group[key]) == "true"
		})
		if !dropsMember && !fallsBackDirect {
			continue
		}
		group = maps.Clone(group)
		if dropsMember {
			members = slices.DeleteFunc(members, func(name string) bool { return skipped[name] })
			if len(members) == 0 && !takesMembersAtRuntime(group) {
				members = []string{"REJECT"}
			}
			group["proxies"] = members
		}
		if fallsBackDirect {
			group["empty-fallback"] = "REJECT"
		}
		raw.ProxyGroup[i] = group
	}
}
