package hosthealth

import (
	"slices"
	"strings"
	"time"
)

// ItemState is what the alert loop remembers about one disk, or memory, between checks and restarts.
type ItemState struct {
	// Alerted: its alert went out, or waits in Unsent, and its recovery has not come yet.
	Alerted bool `json:"alerted,omitempty"`
	// Streak counts checks in a row pointing the other way: danger while not alerted, anything
	// short of danger while alerted.
	Streak int `json:"streak,omitempty"`
}

// Change is a disk or memory entering danger, or leaving it, confirmed by checks in a row.
type Change struct {
	Kind   Kind   `json:"kind"`
	Target string `json:"target,omitempty"`
	// Danger is true for an alert and false for a recovery. Dropping to a warning is a recovery.
	Danger bool `json:"danger"`
	// Free and Total are the numbers at the check that confirmed it, in bytes: the space left on
	// a disk and its size, or the memory available and all of it.
	Free  uint64 `json:"free"`
	Total uint64 `json:"total"`
}

// level judges the numbers the change was confirmed with, as that check did.
func (c Change) level() Level {
	if c.Kind == KindDisk {
		return diskLevel(Disk{Total: c.Total, Free: c.Free})
	}
	return memoryLevel(c.Total, c.Free)
}

// AlertState is persisted as one JSON value, so a restart neither repeats an alert nor loses a
// recovery.
type AlertState struct {
	LastCheckAt time.Time            `json:"lastCheckAt,omitzero"`
	Items       map[string]ItemState `json:"items,omitempty"`
	// Unsent holds changes whose mail has not gone out, so a mail failure does not lose them.
	Unsent []Change `json:"unsent,omitempty"`
}

const (
	// confirmChecks in a row must agree before an item's state changes, both ways, so one bad
	// reading mails nothing and an item hovering at the line does not mail at every check.
	confirmChecks = 2
	// streakGap: checks further apart than this, as across a long stop, do not count as in a row.
	streakGap = 15 * time.Minute
	maxUnsent = 50
)

// diskKey starts the key of every disk item: "disk:" and its mount point.
const diskKey = "disk:"

// itemKey names an item in the state: "disk:<mount>" for a disk, "memory" for the memory.
func itemKey(kind Kind, target string) string {
	if kind == KindDisk {
		return diskKey + target
	}
	return string(kind)
}

// watched is one item alerts look at. Load is not one: it only ever warns, and warnings never mail.
type watched struct {
	key, target string
	kind        Kind
	danger      bool
	free, total uint64
}

func watchedItems(r Report) []watched {
	var out []watched
	for _, d := range r.Disks {
		out = append(out, watched{key: itemKey(KindDisk, d.Mount), target: d.Mount, kind: KindDisk,
			danger: diskLevel(d) == Danger, free: d.Free, total: d.Total})
	}
	if r.MemTotal != nil && r.MemAvailable != nil {
		total, avail := *r.MemTotal, *r.MemAvailable
		out = append(out, watched{key: itemKey(KindMemory, ""), kind: KindMemory,
			danger: memoryLevel(total, avail) == Danger, free: avail, total: total})
	}
	return out
}

// Apply folds one check into the state; the changes it confirms are added to Unsent.
//
// Only checks next to each other count as in a row, so a check that could not read an item
// starts that item's count over. An item already alerted stays alerted meanwhile: read in danger
// again, it mails nothing more. A disk the check no longer lists, though it read the root
// filesystem, is not watched any more, as when the data directory moved to another filesystem:
// it is forgotten without a recovery mail, since nobody knows whether it recovered, and should
// it come back it starts afresh.
func (s AlertState) Apply(r Report, now time.Time) AlertState {
	next := AlertState{LastCheckAt: now, Items: map[string]ItemState{}, Unsent: slices.Clone(s.Unsent)}
	stale := !s.LastCheckAt.IsZero() && now.Sub(s.LastCheckAt) > streakGap
	items := watchedItems(r)
	read := make(map[string]bool, len(items))
	for _, w := range items {
		read[w.key] = true
	}
	// The root is always listed when it can be read, so then the disks listed are all there are.
	disksListed := read[itemKey(KindDisk, "/")]
	for k, it := range s.Items {
		switch {
		case !read[k] && disksListed && strings.HasPrefix(k, diskKey):
			continue
		case !read[k] || stale:
			it.Streak = 0
		}
		next.Items[k] = it
	}
	for _, w := range items {
		it := next.Items[w.key]
		if w.danger != it.Alerted {
			it.Streak++
		} else {
			it.Streak = 0
		}
		if it.Streak >= confirmChecks {
			it.Alerted, it.Streak = w.danger, 0
			next.Unsent = append(next.Unsent, Change{Kind: w.kind, Target: w.target, Danger: w.danger, Free: w.free, Total: w.total})
		}
		next.Items[w.key] = it
	}
	// Items with nothing left to remember are dropped, so the state does not keep every disk it
	// ever saw.
	for k, it := range next.Items {
		if it == (ItemState{}) {
			delete(next.Items, k)
		}
	}
	if len(next.Items) == 0 {
		next.Items = nil
	}
	if over := len(next.Unsent) - maxUnsent; over > 0 {
		next.Unsent = next.Unsent[over:]
	}
	return next
}
