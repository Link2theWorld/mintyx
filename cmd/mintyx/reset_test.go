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

func TestResetPasswordRemovesLoginKeysFirst(t *testing.T) {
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

	// A database that refuses to drop the keys leaves the old password in force.
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if _, err := db.Exec(`CREATE TRIGGER keep_keys BEFORE DELETE ON login_keys BEGIN SELECT RAISE(ABORT, 'refused'); END`); err != nil {
		t.Fatal(err)
	}
	if err := resetPassword([]string{"-data", dir, "-remove-login-keys"}); err == nil {
		t.Fatal("reset-password succeeded although the login keys stayed")
	}
	if hash, keys := state(); hash != before || keys != 1 {
		t.Fatalf("after a refused removal: password changed %v, %d keys", hash != before, keys)
	}

	if _, err := db.Exec(`DROP TRIGGER keep_keys`); err != nil {
		t.Fatal(err)
	}
	if err := resetPassword([]string{"-data", dir, "-remove-login-keys"}); err != nil {
		t.Fatal(err)
	}
	if hash, keys := state(); hash == before || keys != 0 {
		t.Fatalf("after the reset: password changed %v, %d keys", hash != before, keys)
	}
}
