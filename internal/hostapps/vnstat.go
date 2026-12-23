package hostapps

import (
	"bytes"
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"
)

// TrafficInterface is what vnStat counted on one network interface, in bytes.
type TrafficInterface struct {
	Name   string
	RX, TX uint64
	// The last 24 hours, 30 days and 12 months, oldest first; one without traffic may be missing.
	Hours, Days, Months []TrafficSlot
}

// TrafficSlot is the hour, day or month that starts at At, in the server's zone.
type TrafficSlot struct {
	At     time.Time
	RX, TX uint64
}

const vnstatWait = 20 * time.Second

// noTraffic are what vnStat says, in place of its JSON, until it has an interface to count.
var noTraffic = []string{"Database is empty", "No database found", "No such file or directory"}

// Vnstat reports every interface vnStat counts, the busiest first; none before its first count.
// What it counted can also be read while its service is stopped.
func (m *Manager) Vnstat(ctx context.Context) ([]TrafficInterface, error) {
	ctx, cancel := context.WithTimeout(ctx, vnstatWait)
	defer cancel()
	out, err := m.tool(ctx, nil, "vnstat", "--json")
	var te *ToolError
	switch {
	case errors.As(err, &te):
		if saysNoTraffic(te.Output) {
			return []TrafficInterface{}, nil
		}
		return nil, err
	case err != nil:
		return nil, err
	case !bytes.HasPrefix(bytes.TrimSpace(out), []byte("{")) && saysNoTraffic(string(out)):
		// Version 1 says so and exits with 0.
		return []TrafficInterface{}, nil
	}
	return parseVnstat(out, m.now().Local())
}

func saysNoTraffic(text string) bool {
	return slices.ContainsFunc(noTraffic, func(s string) bool { return strings.Contains(text, s) })
}

type vnstatCount struct {
	RX uint64 `json:"rx"`
	TX uint64 `json:"tx"`
}

type vnstatSlot struct {
	vnstatCount
	ID   int `json:"id"`
	Date struct {
		Year  int `json:"year"`
		Month int `json:"month"`
		Day   int `json:"day"`
	} `json:"date"`
	// Time is version 2's; version 1 has the hour in ID.
	Time *struct {
		Hour int `json:"hour"`
	} `json:"time"`
	// Timestamp is there from vnStat 2.10 on, and tells the two hours apart that a clock set back
	// repeats.
	Timestamp int64 `json:"timestamp"`
}

// parseVnstat reads both versions of the JSON: 2, from vnStat 2.0 on, counts bytes; 1 counts KiB,
// calls the interface and the lists by other names and gives an hour as the entry's id.
func parseVnstat(data []byte, now time.Time) ([]TrafficInterface, error) {
	var doc struct {
		Version    string `json:"jsonversion"`
		Interfaces []struct {
			ID      string `json:"id"`
			Name    string `json:"name"`
			Traffic struct {
				Total  vnstatCount  `json:"total"`
				Hour   []vnstatSlot `json:"hour"`
				Day    []vnstatSlot `json:"day"`
				Month  []vnstatSlot `json:"month"`
				Hours  []vnstatSlot `json:"hours"`
				Days   []vnstatSlot `json:"days"`
				Months []vnstatSlot `json:"months"`
			} `json:"traffic"`
		} `json:"interfaces"`
	}
	if err := json.Unmarshal(data, &doc); err != nil {
		return nil, fmt.Errorf("hostapps: read vnstat's JSON: %w", err)
	}
	unit := uint64(1)
	switch doc.Version {
	case "1":
		unit = 1024
	case "2":
	default:
		return nil, fmt.Errorf("hostapps: vnstat's JSON is version %q", doc.Version)
	}
	slots := func(list []vnstatSlot, after time.Time, start func(vnstatSlot) time.Time) []TrafficSlot {
		out := []TrafficSlot{}
		for _, e := range list {
			if at := start(e); at.After(after) {
				out = append(out, TrafficSlot{At: at, RX: e.RX * unit, TX: e.TX * unit})
			}
		}
		slices.SortFunc(out, func(a, b TrafficSlot) int { return a.At.Compare(b.At) })
		return out
	}
	midnight := func(month time.Month, day int) time.Time {
		return time.Date(now.Year(), month, day, 0, 0, 0, 0, now.Location())
	}
	hour := func(e vnstatSlot) time.Time {
		if e.Timestamp > 0 {
			return time.Unix(e.Timestamp, 0).In(now.Location())
		}
		h := e.ID
		if e.Time != nil {
			h = e.Time.Hour
		}
		return time.Date(e.Date.Year, time.Month(e.Date.Month), e.Date.Day, h, 0, 0, 0, now.Location())
	}
	// A month has no day.
	date := func(e vnstatSlot) time.Time {
		return time.Date(e.Date.Year, time.Month(e.Date.Month), max(e.Date.Day, 1), 0, 0, 0, 0, now.Location())
	}
	out := []TrafficInterface{}
	for _, i := range doc.Interfaces {
		t := i.Traffic
		out = append(out, TrafficInterface{
			Name: cmp.Or(i.Name, i.ID), RX: t.Total.RX * unit, TX: t.Total.TX * unit,
			Hours:  slots(append(t.Hour, t.Hours...), now.Add(-24*time.Hour), hour),
			Days:   slots(append(t.Day, t.Days...), midnight(now.Month(), now.Day()-30), date),
			Months: slots(append(t.Month, t.Months...), midnight(now.Month()-12, 1), date),
		})
	}
	slices.SortStableFunc(out, func(a, b TrafficInterface) int { return cmp.Compare(b.RX+b.TX, a.RX+a.TX) })
	return out, nil
}
