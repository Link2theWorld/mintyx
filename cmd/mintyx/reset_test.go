package main

import (
	"context"
	"database/sql"
	"encoding/base64"
	"path/filepath"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/store"
)

func TestResetPasswordRemovesLoginKeysWithThePassword(t *testing.T) {
	dir := setupTestPanelDB(t)
	path := filepath.Join(dir, "mintyx.db")
	ctx := context.Background()
	state := func() (hash string, keys int) {
		t.Helper()
		st, err := store.Open(path)
		if err != nil {
			t.Fatal(err)
		}
		defer st.Close()
		hash, _, err = st.GetSetting(ctx, "admin.passwordHash")
		if err != nil {
			t.Fatal(err)
		}
		ks, err := st.ListLoginKeys(ctx)
		if err != nil {
			t.Fatal(err)
		}
		return hash, len(ks)
	}
	st, err := store.Open(path)
	if err != nil {
		t.Fatal(err)
	}
	k := &model.LoginKey{Name: "lost Mac", Algorithm: model.LoginKeyEd25519, Scope: model.TokenWrite,
		PublicKey: base64.StdEncoding.EncodeToString(make([]byte, 32))}
	if err := st.CreateLoginKey(ctx, k); err != nil {
		t.Fatal(err)
	}
	_ = st.Close()
	before, _ := state()

	// Without -remove-login-keys the keys stay.
	if err := resetPassword([]string{"-data", dir}); err != nil {
		t.Fatal(err)
	}
	hash, keys := state()
	if hash == before || keys != 1 {
		t.Fatalf("after a reset alone: password changed %v, %d keys", hash != before, keys)
	}
	before = hash

	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	exec := func(q string) {
		t.Helper()
		if _, err := db.Exec(q); err != nil {
			t.Fatal(err)
		}
	}
	// Whichever of the two writes the database refuses, neither happens: no new password that
	// nobody saw, and no keys gone while the old password still lets their sessions in.
	refusals := map[string][]string{
		"login_keys": {`CREATE TRIGGER refuse BEFORE DELETE ON login_keys BEGIN SELECT RAISE(ABORT, 'refused'); END`},
		"password": {
			`CREATE TRIGGER refuse BEFORE UPDATE ON settings WHEN NEW.key = 'admin.passwordHash' BEGIN SELECT RAISE(ABORT, 'refused'); END`,
			`CREATE TRIGGER refuse_insert BEFORE INSERT ON settings WHEN NEW.key = 'admin.passwordHash' BEGIN SELECT RAISE(ABORT, 'refused'); END`,
		},
	}
	for what, triggers := range refusals {
		for _, q := range triggers {
			exec(q)
		}
		if err := resetPassword([]string{"-data", dir, "-remove-login-keys"}); err == nil {
			t.Fatalf("reset-password succeeded although the %s write was refused", what)
		}
		if hash, keys := state(); hash != before || keys != 1 {
			t.Fatalf("after a refused %s write: password changed %v, %d keys", what, hash != before, keys)
		}
		exec(`DROP TRIGGER refuse`)
		exec(`DROP TRIGGER IF EXISTS refuse_insert`)
	}

	if err := resetPassword([]string{"-data", dir, "-remove-login-keys"}); err != nil {
		t.Fatal(err)
	}
	if hash, keys := state(); hash == before || keys != 0 {
		t.Fatalf("after the reset: password changed %v, %d keys", hash != before, keys)
	}
}
