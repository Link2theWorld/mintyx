package model

import "testing"

func TestFronts(t *testing.T) {
	naive := Line{ID: 1, Protocol: Naive, Port: 8443, Enabled: true, Naive: &NaiveParams{Domain: "n.example.com"}}
	front := func(id int64, port int, enabled bool) Line {
		return Line{ID: id, Protocol: VLESSReality, Port: port, Enabled: enabled, Reality: &RealityParams{TargetLineID: 1}}
	}
	other := Line{ID: 9, Protocol: VLESSReality, Port: 8444, Enabled: true, Reality: &RealityParams{Target: "www.example.com:443"}}

	alone := []Line{naive, other}
	if got := Fronts(alone, 1); len(got) != 0 {
		t.Fatalf("Fronts with no REALITY line pointing at it = %+v", got)
	}
	if got := NaiveListen(alone, naive); got != "" {
		t.Fatalf("NaiveListen of a line no one fronts = %q, want all addresses", got)
	}
	if got := NaiveTarget(alone, naive); got != "127.0.0.1:8443" {
		t.Fatalf("NaiveTarget = %q", got)
	}

	lines := []Line{naive, front(7, 443, false), other, front(5, 2443, true), front(3, 3443, true)}
	if got := Fronts(lines, 1); len(got) != 3 {
		t.Fatalf("Fronts = %+v, want the three REALITY lines pointing at line 1", got)
	}
	if f, ok := Front(lines, 1); !ok || f.ID != 3 {
		t.Fatalf("Front = %d %v, want the enabled one with the lowest ID, 3", f.ID, ok)
	}
	if _, ok := Front([]Line{naive, front(7, 443, false)}, 1); ok {
		t.Fatal("Front found a line when the only one pointing at it is off")
	}
	// Fronted, even by a line that is off: loopback only.
	if got := NaiveListen([]Line{naive, front(7, 443, false)}, naive); got != "127.0.0.1" {
		t.Fatalf("NaiveListen of a fronted line = %q, want 127.0.0.1", got)
	}
	// An address the admin chose is kept.
	own := naive
	own.Listen = "::1"
	if got := NaiveListen(lines, own); got != "::1" {
		t.Fatalf("NaiveListen with an address of its own = %q", got)
	}
	if got := NaiveTarget(lines, own); got != "[::1]:8443" {
		t.Fatalf("NaiveTarget = %q", got)
	}
	if got := Fronts(lines, 0); len(got) != 0 {
		t.Fatalf("Fronts(0) = %+v; lines without a target line must not match", got)
	}
}
