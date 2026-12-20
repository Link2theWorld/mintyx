package core

import (
	"sync"
	"time"
)

const quarterHour = int64(15 * time.Minute / time.Second)

type NodeTraffic struct {
	Up       int64 `json:"up"`
	Down     int64 `json:"down"`
	Upload   int64 `json:"upload"`
	Download int64 `json:"download"`
	// Keyed by the Unix second each quarter hour starts at, to date late reads.
	QuarterHours map[int64]int64 `json:"quarterHours,omitempty"`
}

type nodeTrafficCount struct {
	upload, download int64
}

type nodeTrafficLedger struct {
	mu sync.Mutex
	// Bytes since the host last read them: one reader, so a read drains.
	pending      map[string]nodeTrafficCount
	quarterHours map[string]map[int64]int64
	rates        map[string]nodeTrafficCount
	ratesAt      time.Time
}

var currentNodeTraffic = nodeTrafficLedger{
	pending: map[string]nodeTrafficCount{},
}

func (l *nodeTrafficLedger) record(tick map[string]nodeTrafficCount, at time.Time) {
	l.mu.Lock()
	defer l.mu.Unlock()
	if l.quarterHours == nil {
		l.quarterHours = map[string]map[int64]int64{}
	}
	slot := at.Unix() - at.Unix()%quarterHour
	for node, count := range tick {
		total := l.pending[node]
		total.upload += count.upload
		total.download += count.download
		l.pending[node] = total
		if count.upload+count.download == 0 {
			continue
		}
		if l.quarterHours[node] == nil {
			l.quarterHours[node] = map[int64]int64{}
		}
		l.quarterHours[node][slot] += count.upload + count.download
	}
	l.rates = tick
	l.ratesAt = at
}

func (l *nodeTrafficLedger) drain(now time.Time) map[string]NodeTraffic {
	l.mu.Lock()
	defer l.mu.Unlock()
	// The watch stops ticking once nothing is open, leaving its last rates behind.
	fresh := now.Sub(l.ratesAt) <= 2*requestTrafficInterval
	result := map[string]NodeTraffic{}
	for node, count := range l.pending {
		result[node] = NodeTraffic{
			Upload:       count.upload,
			Download:     count.download,
			QuarterHours: l.quarterHours[node],
		}
	}
	if fresh {
		for node, rate := range l.rates {
			traffic := result[node]
			traffic.Up, traffic.Down = rate.upload, rate.download
			result[node] = traffic
		}
	}
	clear(l.pending)
	clear(l.quarterHours)
	return result
}

func handleGetNodeTraffic() map[string]NodeTraffic {
	return currentNodeTraffic.drain(time.Now())
}
