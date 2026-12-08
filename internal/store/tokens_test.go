package store

import (
	"context"
	"database/sql"
	"fmt"
	"path/filepath"
	"reflect"
	"testing"
)

func TestMigrationMakesPairingTokens(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "mintyx.db")
	old, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	const before = 13
	stmts := append([]string{`CREATE TABLE schema_version (version INTEGER NOT NULL)`}, migrations[:before]...)
	stmts = append(stmts, fmt.Sprintf(`INSERT INTO schema_version (version) VALUES (%d)`, before))
	tokens := []struct {
		name, scope string
		pairing     bool
	}{
		{"deployed", "write", true},
		{"backup script", "write", false},
		{"reused", "write", false},
		{"unaudited", "write", false},
		// What the settings page's Myntra card and Myntra's "connect another device" made.
		{"Myntra", "write", true},
		{"Myntra 2", "write", true},
		{"Myntra 10", "write", true},
		// Myntra never makes a read token, nor any other name.
		{"Myntra", "read", false},
		{"Myntra 1", "write", false},
		{"Myntra 0", "write", false},
		{"Myntra 02", "write", false},
		{"Myntra x", "write", false},
		{"Myntra 2x", "write", false},
		{"Myntrax", "write", false},
		{"myntra", "write", false},
		{"Myntra  2", "write", false},
	}
	for i, tok := range tokens {
		stmts = append(stmts, fmt.Sprintf(`INSERT INTO api_tokens (name, hash, scope, created_at)
			VALUES ('%s', 'h%d', '%s', '2026-01-01T00:00:00.000000000Z')`, tok.name, i, tok.scope))
	}
	audit := func(action, name, actor string) string {
		return fmt.Sprintf(`INSERT INTO audit_log (at, action, target, detail, remote_ip, actor)
			VALUES ('2026-01-01T00:00:00.000000000Z', '%s', '%s', 'write', '', '%s')`, action, name, actor)
	}
	stmts = append(stmts,
		audit("token.create", "deployed", "cli"),
		audit("token.create", "backup script", ""),
		// The CLI's token of this name was revoked, and the name went to one made in the browser.
		audit("token.create", "reused", "cli"),
		audit("token.revoke", "reused", "cli"),
		audit("token.create", "reused", ""),
		audit("token.revoke", "unaudited", "cli"),
		audit("token.create", "Myntra", ""),
		audit("token.create", "Myntra 2", ""),
		audit("token.create", "Myntra x", ""),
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
	ts, err := s.ListAPITokens(ctx)
	if err != nil {
		t.Fatal(err)
	}
	got := map[string]bool{}
	for _, tok := range ts {
		got[tok.Hash] = tok.Pairing
	}
	want := map[string]bool{}
	for i, tok := range tokens {
		want[fmt.Sprintf("h%d", i)] = tok.pairing
	}
	if !reflect.DeepEqual(got, want) {
		for i, tok := range tokens {
			if p := got[fmt.Sprintf("h%d", i)]; p != tok.pairing {
				t.Errorf("%s token %q: pairing %v, want %v", tok.scope, tok.name, p, tok.pairing)
			}
		}
		t.Fatalf("pairing after migration = %v, want %v", got, want)
	}
}
