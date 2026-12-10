package store

import (
	"context"
	"database/sql"
	"fmt"
	"path/filepath"
	"reflect"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func TestTrafficPolicyDefaultsUntilSaved(t *testing.T) {
	s := openTest(t)
	ctx := context.Background()
	got, err := s.TrafficPolicy(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(got, model.DefaultTrafficPolicy()) {
		t.Fatalf("fresh store: got %+v, want the default", got)
	}

	// Everything off must stay off: a saved false is not "unset".
	off := model.TrafficPolicy{DNSServers: []string{"8.8.8.8"}}
	if err := s.SetTrafficPolicy(ctx, off); err != nil {
		t.Fatal(err)
	}
	if got, err = s.TrafficPolicy(ctx); err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(got, off) {
		t.Fatalf("got %+v, want %+v", got, off)
	}

	if err := s.SetTrafficPolicy(ctx, model.TrafficPolicy{BlockIPv6: true}); err != nil {
		t.Fatal(err)
	}
	if got, err = s.TrafficPolicy(ctx); err != nil {
		t.Fatal(err)
	}
	if want := (model.TrafficPolicy{BlockIPv6: true, DNSServers: []string{}}); !reflect.DeepEqual(got, want) {
		t.Fatalf("got %+v, want %+v", got, want)
	}
}

func TestMigrationKeepsChinaBlockedOnPanelsInUse(t *testing.T) {
	ctx := context.Background()
	open := func(t *testing.T, setup ...string) *Store {
		t.Helper()
		path := filepath.Join(t.TempDir(), "mintyx.db")
		old, err := sql.Open("sqlite", path)
		if err != nil {
			t.Fatal(err)
		}
		const before = 16
		stmts := append([]string{`CREATE TABLE schema_version (version INTEGER NOT NULL)`}, migrations[:before]...)
		stmts = append(stmts, fmt.Sprintf(`INSERT INTO schema_version (version) VALUES (%d)`, before))
		for _, q := range append(stmts, setup...) {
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
		return s
	}
	policy := func(t *testing.T, s *Store) model.TrafficPolicy {
		t.Helper()
		p, err := s.TrafficPolicy(ctx)
		if err != nil {
			t.Fatal(err)
		}
		return p
	}
	before := model.DefaultTrafficPolicy()
	before.BlockChina = true

	t.Run("in use, never saved", func(t *testing.T) {
		s := open(t, `INSERT INTO settings (key, value) VALUES ('admin.username', 'admin')`)
		if got := policy(t, s); !reflect.DeepEqual(got, before) {
			t.Fatalf("got %+v, want the policy it ran with, %+v", got, before)
		}
	})
	t.Run("saved", func(t *testing.T) {
		s := open(t,
			`INSERT INTO settings (key, value) VALUES ('admin.username', 'admin')`,
			`INSERT INTO settings (key, value) VALUES ('traffic.policy', '{"blockChina":false,"blockBitTorrent":false,"blockIPv6":true,"ipv4Only":false,"dnsServers":[]}')`)
		if want := (model.TrafficPolicy{BlockIPv6: true, DNSServers: []string{}}); !reflect.DeepEqual(policy(t, s), want) {
			t.Fatalf("got %+v, want the saved %+v", policy(t, s), want)
		}
	})
	t.Run("empty", func(t *testing.T) {
		if got := policy(t, open(t)); !reflect.DeepEqual(got, model.DefaultTrafficPolicy()) {
			t.Fatalf("got %+v, want the default", got)
		}
	})
	t.Run("new", func(t *testing.T) {
		if got := policy(t, openTest(t)); got.BlockChina {
			t.Fatalf("a new panel blocks mainland China: %+v", got)
		}
	})
}
