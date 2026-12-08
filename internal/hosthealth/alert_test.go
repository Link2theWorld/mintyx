package hosthealth

import (
	"encoding/json"
	"reflect"
	"slices"
	"strings"
	"testing"
	"time"
)

var t0 = time.Date(2026, 6, 1, 12, 0, 0, 0, time.UTC)

// root is a report with only the root filesystem, free bytes left of 20 GiB.
func root(free uint64) Report {
	return Report{Disks: []Disk{{Mount: "/", Total: 20 * gib, Free: free}}}
}

const (
	rootOK     = 10 * gib
	rootWarn   = 2 * gib   // 10%: a warning
	rootDanger = 800 * mib // 3.9%
)

// run applies reports five minutes apart and returns the state after each.
func run(s AlertState, reports ...Report) []AlertState {
	var out []AlertState
	for i, r := range reports {
		s = s.Apply(r, t0.Add(time.Duration(i)*5*time.Minute))
		out = append(out, s)
	}
	return out
}

func TestAlertNeedsTwoChecksInARow(t *testing.T) {
	states := run(AlertState{}, root(rootDanger), root(rootDanger), root(rootDanger), root(rootDanger))
	if n := len(states[0].Unsent); n != 0 {
		t.Fatalf("one check in danger made %d changes", n)
	}
	want := []Change{{Kind: KindDisk, Target: "/", Danger: true, Free: rootDanger, Total: 20 * gib}}
	if !reflect.DeepEqual(states[1].Unsent, want) {
		t.Fatalf("after two checks: unsent %+v, want %+v", states[1].Unsent, want)
	}
	// Still in danger: nothing more, as long as nobody takes the unsent change away.
	if got := states[3].Unsent; !reflect.DeepEqual(got, want) {
		t.Errorf("staying in danger added changes: %+v", got)
	}
}

func TestRecoveryNeedsTwoChecksInARow(t *testing.T) {
	alerted := run(AlertState{}, root(rootDanger), root(rootDanger))[1]
	alerted.Unsent = nil // mailed
	for _, tc := range []struct {
		name string
		free uint64
	}{{"back to plenty", rootOK}, {"down to a warning", rootWarn}} {
		states := run(alerted, root(tc.free), root(tc.free), root(tc.free))
		if n := len(states[0].Unsent); n != 0 {
			t.Errorf("%s: one check made %d changes", tc.name, n)
		}
		want := []Change{{Kind: KindDisk, Target: "/", Free: tc.free, Total: 20 * gib}}
		if !reflect.DeepEqual(states[1].Unsent, want) || !reflect.DeepEqual(states[2].Unsent, want) {
			t.Errorf("%s: unsent %+v then %+v, want one recovery %+v", tc.name, states[1].Unsent, states[2].Unsent, want)
		}
		if states[2].Items != nil {
			t.Errorf("%s: recovered state still remembers %+v", tc.name, states[2].Items)
		}
	}
}

func TestFlappingMailsNothing(t *testing.T) {
	states := run(AlertState{}, root(rootDanger), root(rootOK), root(rootDanger), root(rootWarn), root(rootDanger))
	if got := states[len(states)-1]; len(got.Unsent) != 0 {
		t.Errorf("alternating checks made changes: %+v", got.Unsent)
	}
}

func TestChecksFarApartAreNotInARow(t *testing.T) {
	s := AlertState{}.Apply(root(rootDanger), t0)
	s = s.Apply(root(rootDanger), t0.Add(20*time.Minute))
	if len(s.Unsent) != 0 {
		t.Fatalf("checks 20 minutes apart confirmed a change: %+v", s.Unsent)
	}
	s = s.Apply(root(rootDanger), t0.Add(25*time.Minute))
	if len(s.Unsent) != 1 {
		t.Errorf("the next check 5 minutes on should confirm it: %+v", s.Unsent)
	}
	// Exactly 15 minutes still counts.
	s = AlertState{}.Apply(root(rootDanger), t0)
	if s = s.Apply(root(rootDanger), t0.Add(15*time.Minute)); len(s.Unsent) != 1 {
		t.Errorf("checks 15 minutes apart should count as in a row: %+v", s.Unsent)
	}
}

// Two checks in a row means two checks next to each other: one that cannot read the item between
// them breaks the run.
func TestACheckThatCannotReadAnItemBreaksItsRun(t *testing.T) {
	states := run(AlertState{}, root(rootDanger), Report{}, root(rootDanger), root(rootDanger))
	if n := len(states[1].Unsent); n != 0 {
		t.Fatalf("a check that read nothing made %d changes", n)
	}
	if n := len(states[2].Unsent); n != 0 {
		t.Fatalf("danger, unreadable, danger made %d changes", n)
	}
	if n := len(states[3].Unsent); n != 1 {
		t.Errorf("a second danger right after made %d changes, want 1", n)
	}
}

// An alerted item stays alerted while it cannot be read: read in danger again it mails nothing
// more, and its recovery still takes two checks in a row.
func TestAnAlertOutlastsAnUnreadableCheck(t *testing.T) {
	total, low, plenty := 2000*mib, 50*mib, 1000*mib
	memory := func(available uint64) Report {
		r := root(rootOK)
		r.MemTotal, r.MemAvailable = &total, &available
		return r
	}
	unread := root(rootOK) // the root disk read, the memory not
	states := run(AlertState{}, memory(low), memory(low), unread, memory(low), memory(low),
		memory(plenty), unread, memory(plenty), memory(plenty))
	alert := Change{Kind: KindMemory, Danger: true, Free: low, Total: total}
	if got := states[2]; !reflect.DeepEqual(got.Unsent, []Change{alert}) || !got.Items["memory"].Alerted {
		t.Fatalf("after an unreadable check: unsent %+v, items %+v; want the alert standing", got.Unsent, got.Items)
	}
	if got := states[4].Unsent; !reflect.DeepEqual(got, []Change{alert}) {
		t.Errorf("in danger again: unsent %+v, want only the first alert", got)
	}
	if got := states[7].Unsent; !reflect.DeepEqual(got, []Change{alert}) {
		t.Errorf("fine, unreadable, fine: unsent %+v, want no recovery yet", got)
	}
	recovery := Change{Kind: KindMemory, Free: plenty, Total: total}
	if got := states[8].Unsent; !reflect.DeepEqual(got, []Change{alert, recovery}) {
		t.Errorf("unsent %+v, want the alert, then one recovery", got)
	}

	// A check that read no disk at all, not even the root, forgets no disk either.
	disk := run(AlertState{}, root(rootDanger), root(rootDanger), Report{}, root(rootDanger), root(rootDanger))
	if got := disk[4]; len(got.Unsent) != 1 || !got.Items["disk:/"].Alerted {
		t.Errorf("unsent %+v, items %+v; want the one alert, still standing", got.Unsent, got.Items)
	}
}

// A disk no longer listed while the root is read is not watched any more, as when the data
// directory moved to another filesystem: it is forgotten without a recovery, and should it come
// back it starts afresh.
func TestADiskNoLongerListedIsForgotten(t *testing.T) {
	const dataLow = gib // 1% of 100 GiB
	both := Report{Disks: []Disk{{Mount: "/", Total: 20 * gib, Free: rootOK}, {Mount: "/data", Total: 100 * gib, Free: dataLow}}}
	anHourUnlisted := slices.Repeat([]Report{root(rootOK)}, 12)
	states := run(AlertState{}, slices.Concat([]Report{both, both}, anHourUnlisted, []Report{both, both})...)
	alert := Change{Kind: KindDisk, Target: "/data", Danger: true, Free: dataLow, Total: 100 * gib}
	if got := states[1].Unsent; !reflect.DeepEqual(got, []Change{alert}) {
		t.Fatalf("after two checks: unsent %+v, want %+v", got, alert)
	}
	if got := states[2]; !reflect.DeepEqual(got.Unsent, []Change{alert}) || got.Items != nil {
		t.Errorf("once /data is gone: unsent %+v, items %+v; want no recovery and nothing remembered", got.Unsent, got.Items)
	}
	if got := states[len(states)-1].Unsent; !reflect.DeepEqual(got, []Change{alert, alert}) {
		t.Errorf("back, still in danger: unsent %+v, want a fresh alert", got)
	}

	// One reading in danger, gone for an hour, then another one: not two checks in a row.
	states = run(AlertState{}, slices.Concat([]Report{both}, anHourUnlisted, []Report{both})...)
	if got := states[len(states)-1].Unsent; len(got) != 0 {
		t.Errorf("danger, unlisted for an hour, danger made changes: %+v", got)
	}
}

func TestDiskAndMemoryChangeInTheSameCheck(t *testing.T) {
	total, low := 2000*mib, 50*mib
	r := root(rootDanger)
	r.MemTotal, r.MemAvailable = &total, &low
	s := run(AlertState{}, r, r)[1]
	want := []Change{
		{Kind: KindDisk, Target: "/", Danger: true, Free: rootDanger, Total: 20 * gib},
		{Kind: KindMemory, Danger: true, Free: low, Total: total},
	}
	if !reflect.DeepEqual(s.Unsent, want) {
		t.Errorf("unsent %+v, want %+v", s.Unsent, want)
	}
}

func TestLoadNeverAlerts(t *testing.T) {
	r := Report{Load: []float64{99, 99, 99}, CPUs: 1}
	if s := run(AlertState{}, r, r, r)[2]; len(s.Unsent) != 0 || s.Items != nil {
		t.Errorf("load made state %+v", s)
	}
}

func TestUnsentKeepsTheNewestChanges(t *testing.T) {
	s := AlertState{}
	for i := range maxUnsent + 1 {
		s.Unsent = append(s.Unsent, Change{Kind: KindDisk, Target: strings.Repeat("x", i+1)})
	}
	s = s.Apply(Report{}, t0)
	if len(s.Unsent) != maxUnsent || s.Unsent[0].Target != "xx" {
		t.Errorf("kept %d changes starting with %q, want %d starting with the second", len(s.Unsent), s.Unsent[0].Target, maxUnsent)
	}
}

func TestApplyLeavesItsInputAlone(t *testing.T) {
	before := run(AlertState{}, root(rootDanger))[0]
	before.Unsent = []Change{{Kind: KindMemory, Danger: true}}
	encoded, _ := json.Marshal(before)
	before.Apply(root(rootDanger), t0.Add(5*time.Minute))
	if again, _ := json.Marshal(before); string(again) != string(encoded) {
		t.Errorf("Apply changed its receiver: %s, was %s", again, encoded)
	}
}

func TestAlertStateJSON(t *testing.T) {
	if b, _ := json.Marshal(AlertState{}); string(b) != "{}" {
		t.Errorf("empty state = %s", b)
	}
	s := run(AlertState{}, root(rootDanger))[0]
	b, _ := json.Marshal(s)
	if want := `{"lastCheckAt":"2026-06-01T12:00:00Z","items":{"disk:/":{"streak":1}}}`; string(b) != want {
		t.Errorf("state = %s, want %s", b, want)
	}
	var back AlertState
	if err := json.Unmarshal(b, &back); err != nil || !reflect.DeepEqual(back, s) {
		t.Errorf("round trip = %+v, %v; want %+v", back, err, s)
	}
}

func TestAlertMail(t *testing.T) {
	diskDanger := Change{Kind: KindDisk, Target: "/", Danger: true, Free: 820 * mib, Total: 20 * gib}
	memDanger := Change{Kind: KindMemory, Danger: true, Free: 60 * mib, Total: 2 * gib}
	diskBack := Change{Kind: KindDisk, Target: "/srv", Free: 30 * gib, Total: 100 * gib}
	memBack := Change{Kind: KindMemory, Free: 1536 * mib, Total: 2 * gib}
	rootBack := Change{Kind: KindDisk, Target: "/", Free: 10 * gib, Total: 20 * gib}
	// Out of danger, though still flagged as a warning.
	rootLow := Change{Kind: KindDisk, Target: "/", Free: 5 * gib / 2, Total: 20 * gib}
	memLow := Change{Kind: KindMemory, Free: 200 * mib, Total: 2 * gib}
	for _, tc := range []struct {
		name    string
		changes []Change
		subject string
		body    []string
		notBody []string
	}{
		{"disk", []Change{diskDanger}, "Mintyx：vps.example.com 的磁盘快满了 / vps.example.com: disk almost full", []string{
			"服务器：vps.example.com",
			"- 磁盘 /：只剩 820 MB（4%），共 20 GB。",
			"journalctl --vacuum-size=200M", "apt-get clean",
			"Server: vps.example.com",
			"- Disk /: only 820 MB (4%) left of 20 GB.",
		}, nil},
		{"memory", []Change{memDanger}, "Mintyx：vps.example.com 的内存快用完了 / vps.example.com: memory running out", []string{
			"- 内存：可用内存只剩 60 MB（2%），共 2 GB。", "「应用」里装上 htop", "交换分区（swap）",
			"- Memory: only 60 MB (2%) available of 2 GB.", "htop under Apps", "add swap",
		}, nil},
		{"both", []Change{diskDanger, memDanger}, "Mintyx：vps.example.com 的磁盘和内存都快用完了 / vps.example.com: disk and memory running out", []string{
			"- 磁盘 /：", "- 内存：",
		}, nil},
		{"an alert outweighs a recovery in the subject", []Change{diskBack, memDanger}, "Mintyx：vps.example.com 的内存快用完了 / vps.example.com: memory running out", []string{
			"- 磁盘 /srv：已恢复，剩余 30 GB（30%），共 100 GB。",
			"- Disk /srv: recovered, 30 GB (30%) free of 100 GB.",
		}, nil},
		{"recoveries only", []Change{diskBack, memBack}, "Mintyx：vps.example.com 的磁盘和内存都已恢复 / vps.example.com: disk and memory recovered", []string{
			"- 内存：已恢复，可用 1.5 GB（75%），共 2 GB。",
			"- Memory: recovered, 1.5 GB (75%) available of 2 GB.",
			"这封邮件由你自己的 Mintyx 面板通过你填写的 SMTP 服务器发出。",
		}, []string{"偏少", "still low"}},
		// Another item alerted before may still be in danger: a recovery speaks for itself only.
		{"a disk recovery", []Change{diskBack}, "Mintyx：vps.example.com 的磁盘已恢复 / vps.example.com: disk recovered", nil, nil},
		{"a memory recovery", []Change{memBack}, "Mintyx：vps.example.com 的内存已恢复 / vps.example.com: memory recovered", nil, nil},
		{"recovered only down to a warning", []Change{rootLow, memLow}, "Mintyx：vps.example.com 的磁盘和内存都已恢复 / vps.example.com: disk and memory recovered", []string{
			"- 磁盘 /：已恢复，剩余 2.5 GB（12%），共 20 GB，仍然偏少。",
			"- Disk /: recovered, 2.5 GB (12%) free of 20 GB, still low.",
			"- 内存：已恢复，可用 200 MB（9%），共 2 GB，仍然偏少。",
			"- Memory: recovered, 200 MB (9%) available of 2 GB, still low.",
		}, nil},
		// After mail failed for a while: the subject goes by where each item ended up.
		{"an alert and then its recovery", []Change{diskDanger, rootBack}, "Mintyx：vps.example.com 的磁盘已恢复 / vps.example.com: disk recovered", []string{
			"- 磁盘 /：只剩 820 MB（4%），共 20 GB。请尽快清理：journalctl --vacuum-size=200M 清理系统日志，apt-get clean 清理软件包缓存。\n" +
				"- 磁盘 /：已恢复，剩余 10 GB（50%），共 20 GB。\n",
		}, nil},
		{"a recovery and then a new alert", []Change{rootBack, diskDanger}, "Mintyx：vps.example.com 的磁盘快满了 / vps.example.com: disk almost full", nil, nil},
	} {
		subject, body := AlertMail(tc.changes, "vps.example.com")
		if subject != tc.subject {
			t.Errorf("%s: subject %q, want %q", tc.name, subject, tc.subject)
		}
		for _, want := range tc.body {
			if !strings.Contains(body, want) {
				t.Errorf("%s: body lacks %q:\n%s", tc.name, want, body)
			}
		}
		for _, unwanted := range tc.notBody {
			if strings.Contains(body, unwanted) {
				t.Errorf("%s: body has %q:\n%s", tc.name, unwanted, body)
			}
		}
		diskAdvice := slices.ContainsFunc(tc.changes, func(c Change) bool { return c.Kind == KindDisk && c.Danger })
		memoryAdvice := slices.ContainsFunc(tc.changes, func(c Change) bool { return c.Kind == KindMemory && c.Danger })
		if diskAdvice != strings.Contains(body, "journalctl") || memoryAdvice != strings.Contains(body, "htop") {
			t.Errorf("%s: advice missing or where it does not belong:\n%s", tc.name, body)
		}
	}
}

func TestFormatBytesAndPercent(t *testing.T) {
	for n, want := range map[uint64]string{0: "0 B", 1023: "1023 B", 1024: "1 KB", 1536 * mib: "1.5 GB", 500 * mib: "500 MB",
		20 * gib: "20 GB", 15*gib + 300*mib: "15.3 GB", 1 << 40: "1 TB"} {
		if got := formatBytes(n); got != want {
			t.Errorf("formatBytes(%d) = %q, want %q", n, got, want)
		}
	}
	for _, tc := range []struct {
		part, whole uint64
		want        string
	}{{4, 100, "4%"}, {499, 10000, "4%"}, {41, 10000, "0.4%"}, {0, 100, "0%"}, {1, 0, "0%"}, {100, 100, "100%"}} {
		if got := percent(tc.part, tc.whole); got != tc.want {
			t.Errorf("percent(%d, %d) = %q, want %q", tc.part, tc.whole, got, tc.want)
		}
	}
}
