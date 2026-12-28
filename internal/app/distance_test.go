package app

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"runtime"
	"slices"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/panel"
	"github.com/Link2theWorld/mintyx/internal/pathrtt"
)

// journal is what happened, in order, to Xray and to the kernel's part.
type journal struct {
	*fakeProc
	notes  []string
	status pathrtt.Status
}

func (j *journal) Apply(config []byte) error {
	j.notes = append(j.notes, "xray")
	return j.fakeProc.Apply(config)
}

func (j *journal) Stop() {
	j.notes = append(j.notes, "xray stops")
	j.fakeProc.Stop()
}

type fakeDistance struct{ *journal }

func (d fakeDistance) Want(on bool) {
	if note := fmt.Sprint(on); on != d.status.Wanted {
		d.notes = append(d.notes, note)
	}
	d.status.Wanted = on
}

func (d fakeDistance) Status() pathrtt.Status { return d.status }

// The kernel's part is there before Xray marks the first connection and until it marked the last.
func TestDistanceIsWantedAroundXray(t *testing.T) {
	e, proc, st := newTestEngine(t)
	ctx := context.Background()
	j := &journal{fakeProc: proc}
	e.Proc, e.Distance = j, fakeDistance{j}
	expect := func(step string, want ...string) {
		t.Helper()
		if !slices.Equal(j.notes, want) {
			t.Errorf("%s: %q, want %q", step, j.notes, want)
		}
		j.notes = nil
	}
	sync := func() {
		t.Helper()
		if err := e.Sync(ctx); err != nil {
			t.Fatal(err)
		}
	}

	sync()
	expect("no line asks for it", "xray")
	line := &model.Line{Name: "landing", Protocol: model.Shadowsocks, Port: 23456, Enabled: true,
		Shadowsocks: &model.ShadowsocksParams{Method: model.SS2022AES128, Key: "AAAAAAAAAAAAAAAAAAAAAA==", MatchRTT: true}}
	if err := st.CreateLine(ctx, line); err != nil {
		t.Fatal(err)
	}
	sync()
	expect("a line asks for it", "true", "xray")
	sync()
	expect("nothing changed")

	// Xray keeps the config it has when it refuses the next one, and goes on marking connections.
	line.Shadowsocks.MatchRTT = false
	if err := st.UpdateLine(ctx, line); err != nil {
		t.Fatal(err)
	}
	accept := e.validate
	e.validate = func(context.Context, []byte) error { return &engine.ConfigTestError{ExitErr: "exit status 23"} }
	if err := e.Sync(ctx); !errors.Is(err, panel.ErrConfigRejected) {
		t.Fatalf("err = %v", err)
	}
	expect("Xray refused the change")
	e.validate = accept
	sync()
	expect("the line no longer asks", "xray", "false")

	line.Shadowsocks.MatchRTT, line.Enabled = true, false
	if err := st.UpdateLine(ctx, line); err != nil {
		t.Fatal(err)
	}
	sync()
	expect("the line that asks is switched off", "xray")
	line.Enabled = true
	if err := st.UpdateLine(ctx, line); err != nil {
		t.Fatal(err)
	}
	sync()
	expect("and on again", "true", "xray")
	e.Stop()
	expect("the panel stops", "xray stops", "false")
}

func TestRTTStatus(t *testing.T) {
	ours, theirs := engine.Release{Number: "26.11.9", Build: "676eaf6-mintyx1"}, engine.Release{Number: "26.11.9", Build: "676eaf6"}
	for _, tc := range []struct {
		name  string
		xray  engine.Release
		caddy *panel.NaiveStatus
		on    *pathrtt.Status
		want  panel.RTTStatus
	}{
		{"nothing of Mintyx's own", theirs, &panel.NaiveStatus{Version: "2.11.7"}, nil, panel.RTTStatus{}},
		{"no Caddy", ours, nil, &pathrtt.Status{}, panel.RTTStatus{Xray: true}},
		{"at work", ours, &panel.NaiveStatus{Version: "2.11.7-mintyx2"},
			&pathrtt.Status{Wanted: true, On: []string{"eth0"}, Counts: pathrtt.Counts{Conns: 7}},
			panel.RTTStatus{Xray: true, Caddy: true, Wanted: true, On: []string{"eth0"}, Conns: 7}},
		{"an old kernel", ours, nil, &pathrtt.Status{Wanted: true, Err: errors.Join(fmt.Errorf("interface eth0: %w", pathrtt.ErrUnsupported))},
			panel.RTTStatus{Xray: true, Wanted: true, Problem: panel.RTTUnsupported, Detail: "interface eth0: " + pathrtt.ErrUnsupported.Error()}},
		{"IPv6 through a tunnel", ours, nil, &pathrtt.Status{Wanted: true, On: []string{"eth0"}, Err: fmt.Errorf("%w: sit0", pathrtt.ErrInterface)},
			panel.RTTStatus{Xray: true, Wanted: true, On: []string{"eth0"}, Problem: panel.RTTInterface, Detail: pathrtt.ErrInterface.Error() + ": sit0"}},
		{"beside a traffic shaper, and with IPv6 through a tunnel", ours, nil, &pathrtt.Status{Wanted: true,
			Err: errors.Join(fmt.Errorf("%w: sit0", pathrtt.ErrInterface), fmt.Errorf("interface eth0: %w", pathrtt.ErrConflict))},
			panel.RTTStatus{Xray: true, Wanted: true, Problem: panel.RTTConflict,
				Detail: pathrtt.ErrInterface.Error() + ": sit0\ninterface eth0: " + pathrtt.ErrConflict.Error()}},
		{"in a container", ours, nil, &pathrtt.Status{Wanted: true, Err: errors.New("operation not permitted")},
			panel.RTTStatus{Xray: true, Wanted: true, Problem: panel.RTTRefused, Detail: "operation not permitted"}},
	} {
		var d Distance
		if tc.on != nil {
			d = fakeDistance{&journal{status: *tc.on}}
		}
		if got := rttStatus(tc.xray, tc.caddy, d); !reflect.DeepEqual(got, tc.want) {
			t.Errorf("%s: %+v, want %+v", tc.name, got, tc.want)
		}
	}
}

type startedProc struct {
	*fakeProc
	at time.Time
}

func (p *startedProc) Status() engine.Status { return engine.Status{Running: true, StartedAt: p.at} }

// A program replaced on disk runs from its next start on. Until then the old one does, and that is
// the one to go by.
func TestStatusGoesByTheProgramsThatRun(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("needs sh")
	}
	e, proc, _ := newTestEngine(t)
	dir := t.TempDir()
	install := func(name, says string) string {
		t.Helper()
		path := filepath.Join(dir, name)
		if err := os.WriteFile(path+".new", []byte("#!/bin/sh\necho '"+says+"'\n"), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.Rename(path+".new", path); err != nil {
			t.Fatal(err)
		}
		return path
	}
	started := &startedProc{proc, time.Now()}
	e.Proc, e.Bin = started, install("xray", "Xray 26.11.9 (Xray, Penetrates Everything.) 676eaf6 (go1.27.4 linux/arm64)")
	e.SetNaive(started, install("caddy", "v2.11.7 h1:x"), dir)
	expect := func(when string, own bool) {
		t.Helper()
		if s := e.Status(context.Background()); s.RTT.Xray != own || s.RTT.Caddy != own || s.Version != "26.11.9" {
			t.Errorf("%s: Xray %s, RTT %+v, want Mintyx's own: %v", when, s.Version, s.RTT, own)
		}
	}
	expect("the official ones", false)
	install("xray", "Xray 26.11.9 (Xray, Penetrates Everything.) 676eaf6-mintyx1 (go1.27.4 linux/arm64)")
	install("caddy", "v2.11.7-mintyx2 h1:x")
	expect("replaced, and the old ones still running", false)
	started.at = started.at.Add(time.Minute)
	expect("started again", true)
}
