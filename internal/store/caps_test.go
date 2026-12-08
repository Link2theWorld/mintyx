package store

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// Identical entries in a row become one entry with a count, for an hour from the first of them.
func TestAuditMergesRepeats(t *testing.T) {
	s, ctx := openTest(t), context.Background()
	at := time.Date(2026, 12, 1, 10, 0, 0, 0, time.UTC)
	fail := func(d time.Duration, ip string) int64 {
		t.Helper()
		e := &model.AuditEntry{At: at.Add(d), Action: "login.fail", Target: "admin", RemoteIP: ip}
		if err := s.AppendAudit(ctx, e); err != nil {
			t.Fatal(err)
		}
		return e.ID
	}
	first := fail(0, "203.0.113.7")
	for i := 1; i < 30; i++ {
		if id := fail(time.Duration(i)*time.Minute, "203.0.113.7"); id != first {
			t.Fatalf("repeat %d got an entry of its own", i)
		}
	}
	other := fail(30*time.Minute, "203.0.113.8")
	again := fail(31*time.Minute, "203.0.113.7")
	later := fail(time.Hour+31*time.Minute, "203.0.113.7")
	if other == first || again == other || later == again {
		t.Fatal("an entry that is no repeat of the one before it was merged into it")
	}

	es, err := s.ListAudit(ctx, 10, 0)
	if err != nil {
		t.Fatal(err)
	}
	if len(es) != 4 {
		t.Fatalf("%d entries, want 4", len(es))
	}
	e := es[3]
	if e.ID != first || e.Count != 30 || !e.At.Equal(at) || !e.LastAt.Equal(at.Add(29*time.Minute)) {
		t.Errorf("merged entry = %+v; want 30 times from %v to %v", e, at, at.Add(29*time.Minute))
	}
	if e := es[0]; e.ID != later || e.Count != 1 || !e.LastAt.Equal(e.At) {
		t.Errorf("single entry = %+v; want once, lastAt = at", e)
	}
}

// The log keeps its newest entries: a number of failed sign-ins and refused calls, and apart from
// them a number of everything else, so a flood of failures cannot push out what was done.
func TestAuditKeepsNewestEntries(t *testing.T) {
	s, ctx := openTest(t), context.Background()
	s.auditMaxRows, s.auditMaxFailures = 20, 5
	at := time.Date(2026, 12, 1, 10, 0, 0, 0, time.UTC)
	add := func(i int, action string) {
		t.Helper()
		e := &model.AuditEntry{At: at.Add(time.Duration(i) * time.Second), Action: action, Target: fmt.Sprint(i)}
		if err := s.AppendAudit(ctx, e); err != nil {
			t.Fatal(err)
		}
	}
	kept := func() map[string][]string {
		t.Helper()
		es, err := s.ListAudit(ctx, 1000, 0)
		if err != nil {
			t.Fatal(err)
		}
		out := map[string][]string{}
		for _, e := range es {
			out[e.Action] = append(out[e.Action], e.Target)
		}
		return out
	}
	for i := range 10 {
		add(i, "client.create")
	}
	for i := 10; i < 110; i++ {
		add(i, []string{"login.fail", "token.refused"}[i%2])
	}
	got := kept()
	if n := len(got["client.create"]); n != 10 {
		t.Errorf("%d of 10 changes kept after a flood of failures", n)
	}
	if n := len(got["login.fail"]) + len(got["token.refused"]); n != 5 {
		t.Errorf("%d failures kept, want 5", n)
	}
	if fails := got["login.fail"]; len(fails) == 0 || fails[0] != "108" {
		t.Errorf("failures kept = %v, want the newest", got)
	}
	for i := 110; i < 130; i++ {
		add(i, "client.update")
	}
	got = kept()
	if n := len(got["client.update"]); n != 20 || len(got["client.create"]) != 0 {
		t.Errorf("kept %v; want the newest 20 changes", got)
	}
	if n := len(got["login.fail"]) + len(got["token.refused"]); n != 5 {
		t.Errorf("%d failures kept after more changes, want 5", n)
	}
}

// The attack log keeps the sources seen most recently, and the owner's own addresses.
func TestAttackersKeepTheMostRecentlySeen(t *testing.T) {
	s, ctx := openTest(t), context.Background()
	s.maxAttackers = 5
	if err := s.RecordAttacks(ctx, nil, []string{"192.0.2.1"}, attackT0); err != nil {
		t.Fatal(err)
	}
	var hits []model.AttackHit
	for i := range 8 {
		hits = append(hits, hit(fmt.Sprintf("2001:db8:%x::1", i), "line_probe", attackT0.Add(time.Duration(i)*time.Minute), 1, "x"))
	}
	if err := s.RecordAttacks(ctx, hits, nil, attackT0.Add(10*time.Minute)); err != nil {
		t.Fatal(err)
	}
	sum, err := s.AttackSummary(ctx, "2026-01-01")
	if err != nil {
		t.Fatal(err)
	}
	if sum.Sources != 5 {
		t.Errorf("%d sources kept, want 5", sum.Sources)
	}
	if _, err := s.GetAttacker(ctx, "2001:db8:2::1"); !errors.Is(err, ErrNotFound) {
		t.Errorf("the least recently seen source is still kept: %v", err)
	}
	if _, err := s.GetAttacker(ctx, "2001:db8:7::1"); err != nil {
		t.Errorf("the most recently seen source: %v", err)
	}
	var trusted, kinds int
	if err := s.db.QueryRowContext(ctx, `SELECT COUNT(*) FROM attackers WHERE trusted = 1`).Scan(&trusted); err != nil {
		t.Fatal(err)
	}
	if err := s.db.QueryRowContext(ctx, `SELECT COUNT(*) FROM attacker_kinds`).Scan(&kinds); err != nil {
		t.Fatal(err)
	}
	if trusted != 1 || kinds != 5 {
		t.Errorf("%d trusted addresses and %d kinds rows kept, want 1 and 5", trusted, kinds)
	}
}

// A database from before the caps, or holding more than they allow, is brought within them when
// it is opened, before anything new is written.
func TestOpeningTrimsWhatIsOverTheCaps(t *testing.T) {
	path := filepath.Join(t.TempDir(), "mintyx.db")
	s, err := Open(path)
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	fill := func(n int, insert string, args ...any) {
		t.Helper()
		if _, err := s.db.ExecContext(ctx, `WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < ?) `+insert,
			append([]any{n}, args...)...); err != nil {
			t.Fatal(err)
		}
	}
	const others, failures, sources = auditMaxRows + 3, auditMaxFailures + 5, maxAttackers + 4
	stamp := formatTime(attackT0)
	fill(others, `INSERT INTO audit_log (at, last_at, action, target, detail, remote_ip)
		SELECT ?, ?, 'client.update', 'c' || i, '', '' FROM n`, stamp, stamp)
	fill(failures, `INSERT INTO audit_log (at, last_at, action, target, detail, remote_ip)
		SELECT ?, ?, 'login.fail', 'admin', i, '' FROM n`, stamp, stamp)
	// Source i was seen last i nanoseconds into the year.
	seen := func(i int) string { return fmt.Sprintf("2026-01-01T00:00:00.%09dZ", i) }
	fill(sources, `INSERT INTO attackers (ip, first_at, last_at, hits)
		SELECT printf('2001:db8::%x', i), ?, printf('2026-01-01T00:00:00.%09dZ', i), 1 FROM n`, seen(0))
	if err := s.RecordAttacks(ctx, nil, []string{"198.51.100.1"}, attackT0); err != nil {
		t.Fatal(err)
	}
	if err := s.Close(); err != nil {
		t.Fatal(err)
	}

	if s, err = Open(path); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = s.Close() })
	var n int
	var oldest string
	query := func(q string) {
		t.Helper()
		if err := s.db.QueryRowContext(ctx, q).Scan(&n, &oldest); err != nil {
			t.Fatal(err)
		}
	}
	query(`SELECT COUNT(*), MIN(id) FROM audit_log WHERE action = 'client.update'`)
	if want := fmt.Sprint(others - auditMaxRows + 1); n != auditMaxRows || oldest != want {
		t.Errorf("%d other entries kept from id %s, want %d from id %s", n, oldest, auditMaxRows, want)
	}
	query(`SELECT COUNT(*), MIN(id) FROM audit_log WHERE action = 'login.fail'`)
	if want := fmt.Sprint(others + failures - auditMaxFailures + 1); n != auditMaxFailures || oldest != want {
		t.Errorf("%d failures kept from id %s, want %d from id %s", n, oldest, auditMaxFailures, want)
	}
	query(`SELECT COUNT(*), MIN(last_at) FROM attackers WHERE trusted = 0`)
	if want := seen(sources - maxAttackers + 1); n != maxAttackers || oldest != want {
		t.Errorf("%d sources kept, the least recently seen at %s; want %d from %s", n, oldest, maxAttackers, want)
	}
	query(`SELECT COUNT(*), '' FROM attackers WHERE trusted = 1`)
	if n != 1 {
		t.Errorf("%d of the owner's addresses kept, want 1", n)
	}
}
