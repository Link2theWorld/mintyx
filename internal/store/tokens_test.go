package store

import (
	"context"
	"database/sql"
	"fmt"
	"path/filepath"
	"reflect"
	"testing"
)

func TestMigrationMakesTheCLIsTokensPairing(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "mintyx.db")
	old, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	const before = 13
	stmts := append([]string{`CREATE TABLE schema_version (version INTEGER NOT NULL)`}, migrations[:before]...)
	stmts = append(stmts, fmt.Sprintf(`INSERT INTO schema_version (version) VALUES (%d)`, before))
	for i, name := range []string{"Myntra", "backup script", "reused", "unaudited"} {
		stmts = append(stmts, fmt.Sprintf(`INSERT INTO api_tokens (name, hash, scope, created_at)
			VALUES ('%s', 'h%d', 'write', '2026-01-01T00:00:00.000000000Z')`, name, i))
	}
	audit := func(action, name, actor string) string {
		return fmt.Sprintf(`INSERT INTO audit_log (at, action, target, detail, remote_ip, actor)
			VALUES ('2026-01-01T00:00:00.000000000Z', '%s', '%s', 'write', '', '%s')`, action, name, actor)
	}
	stmts = append(stmts,
		audit("token.create", "Myntra", "cli"),
		audit("token.create", "backup script", ""),
		// The CLI's token of this name was revoked, and the name went to one made in the browser.
		audit("token.create", "reused", "cli"),
		audit("token.revoke", "reused", "cli"),
		audit("token.create", "reused", ""),
		audit("token.revoke", "unaudited", "cli"),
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
		got[tok.Name] = tok.Pairing
	}
	want := map[string]bool{"Myntra": true, "backup script": false, "reused": false, "unaudited": false}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("pairing after migration = %v, want %v", got, want)
	}
}
