package naive

import (
	"context"
	"encoding/json"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func TestBuildConfigAdminOnlyOnASocket(t *testing.T) {
	raw, err := BuildConfig([]model.Line{line(5, 8443, 20005)}, []model.Client{alice},
		Options{StorageDir: "/var/lib/mintyx/caddy", AdminSocket: "/var/lib/mintyx/caddy/admin.sock"})
	if err != nil {
		t.Fatal(err)
	}
	var c config
	if err := json.Unmarshal(raw, &c); err != nil {
		t.Fatal(err)
	}
	if c.Admin.Disabled || c.Admin.Listen != "unix//var/lib/mintyx/caddy/admin.sock" || c.Admin.Config.Persist {
		t.Fatalf("admin = %+v, want on the unix socket only, not persisting", c.Admin)
	}
}

// A Naive line a REALITY line fronts listens on loopback, unless it has an address of its own.
func TestBuildConfigFrontedLineListensOnLoopback(t *testing.T) {
	fronted, own := line(5, 18443, 20005), line(6, 18444, 20006)
	own.Listen = "10.0.0.5"
	front := func(id, target int64, enabled bool) model.Line {
		return model.Line{ID: id, Protocol: model.VLESSReality, Port: 443, Enabled: enabled,
			Reality: &model.RealityParams{TargetLineID: target}}
	}
	c := build(t, []model.Line{fronted, own, front(1, 5, false), front(2, 6, true)}, []model.Client{alice})
	if got := c.Apps.HTTP.Servers["line-5"].Listen; strings.Join(got, ",") != "127.0.0.1:18443" {
		t.Errorf("fronted line listens on %v, want loopback only", got)
	}
	if got := c.Apps.HTTP.Servers["line-6"].Listen; strings.Join(got, ",") != "10.0.0.5:18444" {
		t.Errorf("fronted line with its own address listens on %v", got)
	}
}

func TestReload(t *testing.T) {
	// Unix socket paths are short; t.TempDir's can be too long for one.
	dir, err := os.MkdirTemp("", "admin")
	if err != nil {
		t.Fatal(err)
	}
	defer os.RemoveAll(dir)
	sock := filepath.Join(dir, "a.sock")
	ln, err := net.Listen("unix", sock)
	if err != nil {
		t.Skipf("no unix sockets here: %v", err)
	}
	type call struct{ method, path, cache, ctype, body string }
	calls := make(chan call, 2)
	var refuse atomic.Bool
	srv := &http.Server{Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := io.ReadAll(r.Body)
		if refuse.Load() {
			http.Error(w, `{"error":"loading new config: bad"}`, http.StatusBadRequest)
		}
		calls <- call{r.Method, r.URL.Path, r.Header.Get("Cache-Control"), r.Header.Get("Content-Type"), string(b)}
	})}
	go srv.Serve(ln)
	defer srv.Close()

	if err := Reload(context.Background(), sock, []byte(`{"apps":{}}`)); err != nil {
		t.Fatal(err)
	}
	got := <-calls
	if got != (call{"POST", "/load", "must-revalidate", "application/json", `{"apps":{}}`}) {
		t.Fatalf("request = %+v", got)
	}
	refuse.Store(true)
	if err := Reload(context.Background(), sock, []byte(`{}`)); err == nil || !strings.Contains(err.Error(), "loading new config: bad") {
		t.Fatalf("refused load: err = %v, want Caddy's reason", err)
	}
	<-calls
	if err := Reload(context.Background(), filepath.Join(dir, "none.sock"), []byte(`{}`)); err == nil {
		t.Fatal("Reload with no Caddy listening did not fail")
	}
}
