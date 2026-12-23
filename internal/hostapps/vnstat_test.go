package hostapps

import (
	"context"
	"errors"
	"fmt"
	"io"
	"reflect"
	"slices"
	"testing"
	"time"
)

func toolHost(run Run) *Manager {
	return New(Options{
		Exec: func(context.Context, string, ...string) ([]byte, error) {
			return []byte("installed\n1.0"), nil
		},
		Run:         run,
		Unsupported: func() string { return "" },
		Accounts:    func() []Account { return nil },
		Now:         func() time.Time { return time.Date(2026, 12, 23, 7, 40, 0, 0, time.Local) },
	})
}

func at(month, day, hour int) time.Time {
	return time.Date(2026, time.Month(month), day, hour, 0, 0, 0, time.Local)
}

func vnstatOf(t *testing.T, stdout string) []TrafficInterface {
	t.Helper()
	got, err := toolHost(func(_ context.Context, _ io.Reader, name string, args ...string) ([]byte, []byte, error) {
		if name != "vnstat" || len(args) != 1 || args[0] != "--json" {
			t.Errorf("ran %s %q", name, args)
		}
		return []byte(stdout), nil, nil
	}).Vnstat(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	return got
}

// The shape of vnStat 2.13's JSON on Debian 13, in bytes.
func TestVnstatVersion2(t *testing.T) {
	id := 0
	hour := func(month, day, hour, rx, tx int) string {
		id++
		return fmt.Sprintf(`{"id":%d,"date":{"year":2026,"month":%d,"day":%d},"time":{"hour":%d,"minute":0},"timestamp":%d,"rx":%d,"tx":%d}`,
			id, month, day, hour, at(month, day, hour).Unix(), rx, tx)
	}
	got := vnstatOf(t, `{"vnstatversion":"2.13","jsonversion":"2","interfaces":[
{"name":"docker0","alias":"","created":{"date":{"year":2026,"month":12,"day":23}},"traffic":{"total":{"rx":0,"tx":0},"fiveminute":[],"hour":[],"day":[],"month":[],"year":[],"top":[]}},
{"name":"eth0","alias":"","created":{"date":{"year":2026,"month":12,"day":23},"timestamp":1798039925},"updated":{"date":{"year":2026,"month":12,"day":23},"time":{"hour":7,"minute":40},"timestamp":1798040400},"traffic":{"total":{"rx":6553858,"tx":72617},
"fiveminute":[{"id":2,"date":{"year":2026,"month":12,"day":23},"time":{"hour":7,"minute":30},"rx":6155436,"tx":69846}],
"hour":[`+hour(12, 22, 7, 9, 9)+`,`+hour(12, 22, 8, 1, 2)+`,`+hour(12, 23, 7, 3, 4)+`],
"day":[{"id":1,"date":{"year":2026,"month":11,"day":22},"rx":9,"tx":9},{"id":2,"date":{"year":2026,"month":11,"day":23},"rx":3,"tx":4},{"id":3,"date":{"year":2026,"month":12,"day":23},"rx":6553858,"tx":72617}],
"month":[{"id":1,"date":{"year":2025,"month":12},"rx":9,"tx":9},{"id":2,"date":{"year":2026,"month":1},"rx":5,"tx":6},{"id":3,"date":{"year":2026,"month":12},"rx":6553858,"tx":72617}],
"year":[{"id":1,"date":{"year":2026},"rx":6553858,"tx":72617}],"top":[]}}]}`)
	want := []TrafficInterface{
		{
			Name: "eth0", RX: 6553858, TX: 72617,
			Hours:  []TrafficSlot{{at(12, 22, 8), 1, 2}, {at(12, 23, 7), 3, 4}},
			Days:   []TrafficSlot{{at(11, 23, 0), 3, 4}, {at(12, 23, 0), 6553858, 72617}},
			Months: []TrafficSlot{{at(1, 1, 0), 5, 6}, {at(12, 1, 0), 6553858, 72617}},
		},
		{Name: "docker0", Hours: []TrafficSlot{}, Days: []TrafficSlot{}, Months: []TrafficSlot{}},
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("got %+v", got)
	}
}

// vnStat before 2.10, Ubuntu 22.04's, has no timestamps, and an hour's id is a number in its database.
func TestVnstatWithoutTimestamps(t *testing.T) {
	got := vnstatOf(t, `{"vnstatversion":"2.9","jsonversion":"2","interfaces":[{"name":"eth0","alias":"","traffic":{"total":{"rx":4,"tx":6},
"hour":[{"id":812,"date":{"year":2026,"month":12,"day":22},"time":{"hour":23,"minute":0},"rx":1,"tx":2},{"id":813,"date":{"year":2026,"month":12,"day":23},"time":{"hour":0,"minute":0},"rx":3,"tx":4}],
"day":[],"month":[]}}]}`)
	if len(got) != 1 || !slices.Equal(got[0].Hours, []TrafficSlot{{at(12, 22, 23), 1, 2}, {at(12, 23, 0), 3, 4}}) {
		t.Fatalf("got %+v", got)
	}
}

// Version 1, vnStat 1.18's: KiB, other names, the newest day and month first and hours by id.
func TestVnstatVersion1(t *testing.T) {
	got := vnstatOf(t, `{"vnstatversion":"1.18","jsonversion":"1","interfaces":[{"id":"ens3","nick":"ens3","created":{"date":{"year":2026,"month":12,"day":1}},"updated":{"date":{"year":2026,"month":12,"day":23},"time":{"hour":7,"minutes":40}},"traffic":{"total":{"rx":2048,"tx":1024},
"days":[{"id":0,"date":{"year":2026,"month":12,"day":23},"rx":3,"tx":4},{"id":1,"date":{"year":2026,"month":12,"day":22},"rx":1,"tx":2}],
"months":[{"id":0,"date":{"year":2026,"month":12},"rx":2048,"tx":1024}],"tops":[],
"hours":[{"id":0,"date":{"year":2026,"month":12,"day":23},"rx":5,"tx":6},{"id":7,"date":{"year":2026,"month":12,"day":23},"rx":7,"tx":8},{"id":23,"date":{"year":2026,"month":12,"day":22},"rx":1,"tx":1}]}}]}`)
	if len(got) != 1 {
		t.Fatalf("got %+v", got)
	}
	i := got[0]
	if i.Name != "ens3" || i.RX != 2<<20 || i.TX != 1<<20 {
		t.Fatalf("interface = %+v", i)
	}
	if !slices.Equal(i.Hours, []TrafficSlot{{at(12, 22, 23), 1024, 1024}, {at(12, 23, 0), 5120, 6144}, {at(12, 23, 7), 7168, 8192}}) {
		t.Errorf("hours = %+v", i.Hours)
	}
	if !slices.Equal(i.Days, []TrafficSlot{{at(12, 22, 0), 1024, 2048}, {at(12, 23, 0), 3072, 4096}}) {
		t.Errorf("days = %+v", i.Days)
	}
	if !slices.Equal(i.Months, []TrafficSlot{{at(12, 1, 0), 2 << 20, 1 << 20}}) {
		t.Errorf("months = %+v", i.Months)
	}
}

func TestVnstatBeforeItsFirstCount(t *testing.T) {
	failed := errors.New("exit status 1")
	for name, tc := range map[string]struct {
		stdout string
		err    error
		fails  bool
	}{
		"no database":       {"Error: Failed to open database \"/var/lib/vnstat/vnstat.db\" in read-only mode: No such file or directory\nThe vnStat daemon should have created the database when started.\n", failed, false},
		"no interface":      {"Error: Database is empty.\n", failed, false},
		"version 1":         {"No database found, nothing to do. Use --help for help.\n", nil, false},
		"a broken database": {"Error: Exec prepare failed (11: database disk image is malformed)\n", failed, true},
		"not JSON":          {"hello\n", nil, true},
		"another version":   {`{"jsonversion":"3","interfaces":[]}`, nil, true},
	} {
		t.Run(name, func(t *testing.T) {
			got, err := toolHost(func(context.Context, io.Reader, string, ...string) ([]byte, []byte, error) {
				return []byte(tc.stdout), nil, tc.err
			}).Vnstat(context.Background())
			if tc.fails != (err != nil) || (err == nil && (got == nil || len(got) != 0)) {
				t.Fatalf("got %+v, %v", got, err)
			}
		})
	}
}
