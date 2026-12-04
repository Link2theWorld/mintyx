package store

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"path/filepath"
	"reflect"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func TestRulesKeepTheirOrderAndScope(t *testing.T) {
	ctx := context.Background()
	s := openTest(t)
	a, b := newClient("a"), newClient("b")
	for _, c := range []*model.Client{a, b} {
		if err := s.CreateClient(ctx, c); err != nil {
			t.Fatal(err)
		}
	}
	line := realityLine(443)
	if err := s.CreateLine(ctx, line); err != nil {
		t.Fatal(err)
	}
	exit := vlessExit("osaka")
	if err := s.CreateExit(ctx, exit); err != nil {
		t.Fatal(err)
	}

	ai := &model.Rule{Name: "ai", Enabled: true, ClientIDs: []int64{b.ID, a.ID}, Domains: []string{"geosite:openai", "domain:claude.ai"},
		IPs: []string{"160.79.104.0/23"}, Action: model.RuleExit, ExitID: exit.ID}
	udp := &model.Rule{Enabled: true, ClientIDs: []int64{b.ID}, LineIDs: []int64{line.ID}, Network: "udp", Action: model.RuleBlock}
	bulk := &model.Rule{Enabled: false, Domains: []string{"geosite:youtube"}, Protocols: []string{"tls"}, Sources: []string{"198.51.100.0/24"}, Action: model.RuleDirect}
	for _, r := range []*model.Rule{ai, udp, bulk} {
		if err := s.CreateRule(ctx, r); err != nil {
			t.Fatal(err)
		}
	}
	got, err := s.ListRules(ctx)
	if err != nil {
		t.Fatal(err)
	}
	ai.ClientIDs = []int64{a.ID, b.ID} // stored sets come back sorted
	for i, want := range []*model.Rule{ai, udp, bulk} {
		if !reflect.DeepEqual(got[i], *want) {
			t.Fatalf("rule %d = %+v\nwant %+v", i, got[i], *want)
		}
	}
	if got[2].ClientIDs != nil || got[2].LineIDs != nil {
		t.Fatal("a rule for every visitor and line came back limited")
	}

	if err := s.SetRuleOrder(ctx, []int64{bulk.ID, ai.ID, udp.ID}); err != nil {
		t.Fatal(err)
	}
	if got, _ = s.ListRules(ctx); got[0].ID != bulk.ID || got[1].ID != ai.ID || got[2].ID != udp.ID {
		t.Fatalf("order = %d %d %d", got[0].ID, got[1].ID, got[2].ID)
	}
	for _, bad := range [][]int64{{bulk.ID, ai.ID}, {bulk.ID, ai.ID, udp.ID, 99}, {bulk.ID, ai.ID, ai.ID}} {
		if err := s.SetRuleOrder(ctx, bad); !errors.Is(err, ErrInvalid) {
			t.Errorf("order %v err = %v, want ErrInvalid", bad, err)
		}
	}
	// A new rule goes last.
	last := &model.Rule{Enabled: true, Network: "tcp", Action: model.RuleDirect}
	if err := s.CreateRule(ctx, last); err != nil {
		t.Fatal(err)
	}
	if got, _ = s.ListRules(ctx); got[3].ID != last.ID {
		t.Fatalf("new rule at %d", got[3].ID)
	}

	// Deleting the only visitor a rule names leaves it matching no one, not everyone.
	if err := s.DeleteClient(ctx, b.ID); err != nil {
		t.Fatal(err)
	}
	if err := s.DeleteLine(ctx, line.ID); err != nil {
		t.Fatal(err)
	}
	r, err := s.GetRule(ctx, udp.ID)
	if err != nil {
		t.Fatal(err)
	}
	if r.ClientIDs == nil || len(r.ClientIDs) != 0 || r.LineIDs == nil || len(r.LineIDs) != 0 {
		t.Fatalf("after deleting its visitor and line: clients %#v lines %#v, want empty lists", r.ClientIDs, r.LineIDs)
	}
	if r, _ = s.GetRule(ctx, ai.ID); !reflect.DeepEqual(r.ClientIDs, []int64{a.ID}) {
		t.Fatalf("ai rule clients = %v", r.ClientIDs)
	}

	upd := r
	upd.ClientIDs, upd.Domains, upd.Action, upd.ExitID = nil, []string{"full:api.openai.com"}, model.RuleBlock, 0
	if err := s.UpdateRule(ctx, &upd); err != nil {
		t.Fatal(err)
	}
	if r, _ = s.GetRule(ctx, ai.ID); r.ClientIDs != nil || r.Action != model.RuleBlock || r.ExitID != 0 || r.Domains[0] != "full:api.openai.com" {
		t.Fatalf("updated rule = %+v", r)
	}
	if err := s.SetRuleEnabled(ctx, ai.ID, false); err != nil {
		t.Fatal(err)
	}
	if err := s.DeleteRule(ctx, ai.ID); err != nil {
		t.Fatal(err)
	}
	if _, err := s.GetRule(ctx, ai.ID); !errors.Is(err, ErrNotFound) {
		t.Fatalf("deleted rule: %v", err)
	}
}

func TestRuleValidation(t *testing.T) {
	ctx := context.Background()
	s := openTest(t)
	for _, r := range []*model.Rule{
		{Network: "tcp", Action: "elsewhere"},
		{Network: "tcp", Action: model.RuleExit},
		{Network: "tcp", Action: model.RuleDirect, ExitID: 3},
	} {
		if err := s.CreateRule(ctx, r); !errors.Is(err, ErrInvalid) {
			t.Errorf("%+v: err = %v, want ErrInvalid", r, err)
		}
	}
	if err := s.CreateRule(ctx, &model.Rule{ClientIDs: []int64{42}, Action: model.RuleBlock}); !errors.Is(err, ErrInvalid) {
		t.Errorf("a rule for a visitor that does not exist: err = %v, want ErrInvalid", err)
	}
	if err := s.CreateRule(ctx, &model.Rule{Action: model.RuleExit, ExitID: 42}); !errors.Is(err, ErrInvalid) {
		t.Errorf("a rule to an exit that does not exist: err = %v, want ErrInvalid", err)
	}
	if rules, _ := s.ListRules(ctx); len(rules) != 0 {
		t.Fatalf("refused rules were stored: %+v", rules)
	}
}

// Deleting an exit must not send what went through it straight out without the admin seeing:
// rules to it are switched off, visitors fall back to their line, and the fallback goes direct.
func TestDeletingAnExitUnhooksVisitorsRulesAndFallback(t *testing.T) {
	ctx := context.Background()
	s := openTest(t)
	exit, other := vlessExit("osaka"), vlessExit("seoul")
	for _, e := range []*model.Exit{exit, other} {
		if err := s.CreateExit(ctx, e); err != nil {
			t.Fatal(err)
		}
	}
	c := newClient("a")
	c.ExitID = exit.ID
	if err := s.CreateClient(ctx, c); err != nil {
		t.Fatal(err)
	}
	if got, _ := s.GetClient(ctx, c.ID); got.ExitID != exit.ID {
		t.Fatalf("client exit = %d", got.ExitID)
	}
	keep := &model.Rule{Enabled: true, Network: "udp", Action: model.RuleExit, ExitID: other.ID}
	gone := &model.Rule{Enabled: true, Domains: []string{"domain:example.com"}, Action: model.RuleExit, ExitID: exit.ID}
	for _, r := range []*model.Rule{keep, gone} {
		if err := s.CreateRule(ctx, r); err != nil {
			t.Fatal(err)
		}
	}
	if err := s.SetFallbackExit(ctx, exit.ID); err != nil {
		t.Fatal(err)
	}
	if id, _ := s.FallbackExit(ctx); id != exit.ID {
		t.Fatalf("fallback = %d", id)
	}

	if err := s.DeleteExit(ctx, exit.ID); err != nil {
		t.Fatal(err)
	}
	if got, _ := s.GetClient(ctx, c.ID); got.ExitID != 0 {
		t.Errorf("client exit after delete = %d", got.ExitID)
	}
	if r, _ := s.GetRule(ctx, gone.ID); r.Enabled || r.ExitID != 0 || r.Action != model.RuleDirect {
		t.Errorf("rule to the deleted exit = %+v, want switched off", r)
	}
	if r, _ := s.GetRule(ctx, keep.ID); !r.Enabled || r.ExitID != other.ID {
		t.Errorf("rule to another exit = %+v", r)
	}
	if id, err := s.FallbackExit(ctx); id != 0 || err != nil {
		t.Errorf("fallback after delete = %d, %v", id, err)
	}

	if err := s.SetFallbackExit(ctx, 99); !errors.Is(err, ErrNotFound) {
		t.Errorf("fallback to a missing exit: %v", err)
	}
	if err := s.SetFallbackExit(ctx, other.ID); err != nil {
		t.Fatal(err)
	}
	if err := s.SetFallbackExit(ctx, 0); err != nil {
		t.Fatal(err)
	}
	if id, _ := s.FallbackExit(ctx); id != 0 {
		t.Errorf("fallback after clearing = %d", id)
	}
}

func TestMigrationGivesClientsNoExit(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "mintyx.db")
	old, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	const before = 6
	stmts := append([]string{`CREATE TABLE schema_version (version INTEGER NOT NULL)`}, migrations[:before]...)
	stmts = append(stmts,
		fmt.Sprintf(`INSERT INTO schema_version (version) VALUES (%d)`, before),
		`INSERT INTO clients (id, name, secret, sub_token, created_at) VALUES (3, 'phone', 's', 't', '2026-01-01T00:00:00.000000000Z')`,
	)
	for _, q := range stmts {
		if _, err := old.Exec(q); err != nil {
			t.Fatalf("%s: %v", q, err)
		}
	}
	_ = old.Close()
	s, err := Open(path)
	if err != nil {
		t.Fatalf("Open after migration: %v", err)
	}
	t.Cleanup(func() { _ = s.Close() })
	c, err := s.GetClient(ctx, 3)
	if err != nil || c.ExitID != 0 || c.Name != "phone" {
		t.Fatalf("client after migration = %+v, %v", c, err)
	}
	if rules, err := s.ListRules(ctx); err != nil || len(rules) != 0 {
		t.Fatalf("rules after migration = %v, %v", rules, err)
	}
}
