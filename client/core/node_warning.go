package core

import (
	"strings"
	"sync/atomic"
)

// mihomo's decoder skips keys a proxy type does not declare, so nodes carry it.
const nodeWarningKey = "myntra-warning"

var nodeWarnings atomic.Pointer[map[string]string]

func noteNodeWarnings(proxies []map[string]any) {
	warnings := map[string]string{}
	for _, proxy := range proxies {
		name, _ := proxy["name"].(string)
		warning, _ := proxy[nodeWarningKey].(string)
		if warning = strings.TrimSpace(warning); name != "" && warning != "" {
			warnings[name] = warning
		}
	}
	nodeWarnings.Store(&warnings)
}

func nodeWarning(name string) string {
	if warnings := nodeWarnings.Load(); warnings != nil {
		return (*warnings)[name]
	}
	return ""
}
