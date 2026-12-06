package main

import (
	"bytes"
	"context"
	"encoding/json"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"golang.org/x/crypto/bcrypt"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/store"
)

func setupTestPanelDB(t *testing.T) string {
	t.Helper()
	dir := t.TempDir()
	st, err := store.Open(filepath.Join(dir, "mintyx.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()
	hash, err := bcrypt.GenerateFromPassword([]byte("very-secret-admin-pass"), bcrypt.MinCost)
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	if err := st.SetSetting(ctx, "admin.username", "admin"); err != nil {
		t.Fatal(err)
	}
	if err := st.SetSetting(ctx, "admin.passwordHash", string(hash)); err != nil {
		t.Fatal(err)
	}
	return dir
}

func TestTokenCreateCLI(t *testing.T) {
	dir := setupTestPanelDB(t)

	var out, errBuf bytes.Buffer
	if err := tokenCmd([]string{"create", "-data", dir, "-name", "Myntra", "-scope", "write", "-json"}, &out, &errBuf); err != nil {
		t.Fatalf("token create -json: %v (stderr %q)", err, errBuf.String())
	}
	if strings.Count(out.String(), "\n") != 1 {
		t.Fatalf("stdout is not one JSON line: %q", out.String())
	}
	var first cliTokenOut
	if err := json.Unmarshal(out.Bytes(), &first); err != nil {
		t.Fatalf("decode %q: %v", out.String(), err)
	}
	if first.ID <= 0 || first.Name != "Myntra" || first.Scope != model.TokenWrite || !strings.HasPrefix(first.Token, "mtx_") {
		t.Fatalf("first = %+v", first)
	}

	// Second call with the same name auto-increments to "Myntra 2".
	out.Reset()
	errBuf.Reset()
	if err := tokenCmd([]string{"create", "-data", dir, "-name", "Myntra", "-scope", "write", "-json"}, &out, &errBuf); err != nil {
		t.Fatalf("second token create: %v", err)
	}
	var second cliTokenOut
	if err := json.Unmarshal(out.Bytes(), &second); err != nil {
		t.Fatalf("decode %q: %v", out.String(), err)
	}
	if second.Name != "Myntra 2" || second.ID == first.ID || second.Token == first.Token {
		t.Fatalf("second = %+v, want Myntra 2 with new id and token", second)
	}

	// Plain-text output works too.
	out.Reset()
	if err := tokenCmd([]string{"create", "-data", dir, "-name", "Myntra", "-scope", "read"}, &out, &errBuf); err != nil {
		t.Fatalf("plain token create: %v", err)
	}
	if !strings.Contains(out.String(), "name: Myntra 3\nscope: read\ntoken: mtx_") {
		t.Fatalf("plain stdout = %q", out.String())
	}

	// Missing database directory fails without creating a database file.
	missing := filepath.Join(t.TempDir(), "absent")
	if err := tokenCmd([]string{"create", "-data", missing, "-json"}, &out, &errBuf); err == nil || !strings.Contains(err.Error(), "no panel database") {
		t.Fatalf("missing db err = %v, want no panel database", err)
	}

	// Unknown or missing subcommand fails cleanly.
	if err := tokenCmd(nil, &out, &errBuf); err == nil {
		t.Fatal("missing subcommand succeeded")
	}
	if err := tokenCmd([]string{"bogus"}, &out, &errBuf); err == nil {
		t.Fatal("unknown subcommand succeeded")
	}
}

func TestTokenRevokeCLI(t *testing.T) {
	dir := setupTestPanelDB(t)

	var out, errBuf bytes.Buffer
	if err := tokenCmd([]string{"create", "-data", dir, "-name", "Myntra", "-json"}, &out, &errBuf); err != nil {
		t.Fatalf("token create: %v (stderr %q)", err, errBuf.String())
	}
	var created cliTokenOut
	if err := json.Unmarshal(out.Bytes(), &created); err != nil {
		t.Fatal(err)
	}

	out.Reset()
	if err := tokenCmd([]string{"revoke", "-data", dir, "-id", strconv.FormatInt(created.ID, 10)}, &out, &errBuf); err != nil {
		t.Fatalf("token revoke: %v (stderr %q)", err, errBuf.String())
	}
	if out.String() != "revoked: Myntra\n" {
		t.Fatalf("stdout = %q", out.String())
	}

	st, err := store.Open(filepath.Join(dir, "mintyx.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()
	ctx := context.Background()
	if ts, err := st.ListAPITokens(ctx); err != nil || len(ts) != 0 {
		t.Fatalf("tokens after revoke = %v, %v", ts, err)
	}
	entries, err := st.ListAudit(ctx, 10, 0)
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, e := range entries {
		if e.Action == "token.revoke" && e.Target == "Myntra" && e.Actor == "cli" {
			found = true
		}
	}
	if !found {
		t.Fatalf("no token.revoke audit entry in %+v", entries)
	}

	if err := tokenCmd([]string{"revoke", "-data", dir, "-id", strconv.FormatInt(created.ID, 10)}, &out, &errBuf); err == nil {
		t.Fatal("revoking a missing token succeeded")
	}
	if err := tokenCmd([]string{"revoke", "-data", dir}, &out, &errBuf); err == nil || !strings.Contains(err.Error(), "-id") {
		t.Fatalf("revoke without -id err = %v", err)
	}
}
