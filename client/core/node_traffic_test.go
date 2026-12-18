package core

import (
	"encoding/base64"
	"testing"
	"time"

	"github.com/metacubex/mihomo/adapter"
)

func TestNodeTrafficCountsEachByteOnceEvenWhenAReportIsDropped(t *testing.T) {
	tracker := newPipeTracker(t)
	ledger := nodeTrafficLedger{pending: map[string]nodeTrafficCount{}}
	watch := requestTrafficWatch{requests: map[string]*watchedRequest{}, nodes: &ledger}
	watch.add(tracker)
	isOpen := func(string) bool { return true }

	if _, err := tracker.Write([]byte("hello")); err != nil {
		t.Fatalf("write: %v", err)
	}
	watch.collect(isOpen, func([]RequestTraffic) bool { return false })
	if _, err := tracker.Write([]byte("bye")); err != nil {
		t.Fatalf("write: %v", err)
	}
	collectDelivered(&watch, isOpen)

	node := tracker.Info().Chain[0]
	traffic := ledger.drain(time.Now())
	if got := traffic[node]; got.Upload != 8 || got.Up != 3 {
		t.Fatalf("node traffic: %+v", traffic)
	}
	if got := ledger.drain(time.Now())[node]; got.Upload != 0 || got.Up != 3 {
		t.Fatalf("a second read: %+v", got)
	}
}

func TestNodeTrafficDropsRatesOnceTheWatchStopsTicking(t *testing.T) {
	ledger := nodeTrafficLedger{pending: map[string]nodeTrafficCount{}}
	at := time.Now()
	ledger.record(map[string]nodeTrafficCount{"hk": {upload: 4, download: 9}}, at)

	traffic := ledger.drain(at.Add(3 * requestTrafficInterval))
	if got := traffic["hk"]; got.Up != 0 || got.Down != 0 || got.Download != 9 {
		t.Fatalf("stale rates: %+v", got)
	}
}

func TestNodeTrafficDatesItsBytesByTheQuarterHourTheyMoved(t *testing.T) {
	ledger := nodeTrafficLedger{pending: map[string]nodeTrafficCount{}}
	slotEnd := time.Unix(1_780_000_000-1_780_000_000%quarterHour-1, 0)
	ledger.record(map[string]nodeTrafficCount{"hk": {upload: 4, download: 9}}, slotEnd)
	ledger.record(map[string]nodeTrafficCount{"hk": {download: 7}, "jp": {}}, slotEnd.Add(time.Second))

	traffic := ledger.drain(slotEnd.Add(time.Hour))
	start := slotEnd.Unix() + 1
	want := map[int64]int64{start - quarterHour: 13, start: 7}
	if got := traffic["hk"].QuarterHours; len(got) != 2 || got[start-quarterHour] != 13 || got[start] != 7 {
		t.Fatalf("quarter hours: %v, want %v", got, want)
	}
	if got := traffic["jp"].QuarterHours; got != nil {
		t.Fatalf("an idle node: %v", got)
	}
	if got := ledger.drain(slotEnd.Add(time.Hour))["hk"].QuarterHours; got != nil {
		t.Fatalf("a second read: %v", got)
	}
}

func TestProxyViewMarksRealityNodes(t *testing.T) {
	vless := func(withReality bool) map[string]any {
		mapping := map[string]any{
			"name":   "node",
			"type":   "vless",
			"server": "127.0.0.1",
			"port":   443,
			"uuid":   "b831381d-6324-4d53-ad4f-8cda48b30811",
			"tls":    true,
		}
		if withReality {
			mapping["reality-opts"] = map[string]any{
				"public-key": base64.RawURLEncoding.EncodeToString(make([]byte, 32)),
			}
		}
		return mapping
	}
	for _, withReality := range []bool{true, false} {
		proxy, err := adapter.ParseProxy(vless(withReality))
		if err != nil {
			t.Fatalf("parse: %v", err)
		}
		if got := proxyView(proxy).(nodeView).Reality; got != withReality {
			t.Fatalf("reality-opts %v: view reports %v", withReality, got)
		}
	}
}

func TestProxyViewCarriesTheServerAndTheSubscriptionsWarning(t *testing.T) {
	mappings := []map[string]any{
		{"name": "la", "type": "hysteria2", "server": "LA.Example.com.", "port": 443, "password": "p", nodeWarningKey: " Claude "},
		{"name": "tokyo", "type": "hysteria2", "server": "203.0.113.7", "port": 8443, "password": "p"},
	}
	noteNodeWarnings(mappings)
	t.Cleanup(func() { noteNodeWarnings(nil) })

	want := map[string]nodeView{
		"la":    {Name: "la", Type: "Hysteria2", Server: "la.example.com", Warning: "Claude"},
		"tokyo": {Name: "tokyo", Type: "Hysteria2", Server: "203.0.113.7"},
	}
	for _, mapping := range mappings {
		proxy, err := adapter.ParseProxy(mapping)
		if err != nil {
			t.Fatalf("parse %v: %v", mapping["name"], err)
		}
		if got := proxyView(proxy).(nodeView); got != want[proxy.Name()] {
			t.Fatalf("view of %s: %+v", proxy.Name(), got)
		}
	}
}
