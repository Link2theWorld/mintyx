package panel

import (
	"context"
	"encoding/json"
	"net/http"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// A visitor's last activity is when a traffic collection found its usage grown. It starts as
// never, follows the runner's clock while the visitor carries traffic and stays put once it
// stops, as it does when the visitor is paused. No write sets it, and a read-only token reads it.
func TestVisitorLastActiveFollowsTraffic(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	ctx := t.Context()
	created := f.createClient(c, "phone", 0)
	if created.LastActiveAt != nil {
		t.Fatalf("a new visitor was last active at %v, want never", created.LastActiveAt)
	}
	path := "/api/clients/" + itoa(created.ID)
	w := f.do("POST", "/api/tokens", map[string]string{"name": "monitor", "scope": "read"}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	reader := bearer(decodeBody[tokenDTO](t, w).Token)
	// lastActive is the visitor's lastActiveAt in the list a read-only token gets, as raw JSON.
	lastActive := func() string {
		t.Helper()
		w := f.do("GET", "/api/clients", nil, reader)
		expectStatus(t, w, http.StatusOK)
		list := decodeBody[struct{ Clients []map[string]json.RawMessage }](t, w)
		for _, v := range list.Clients {
			if string(v["id"]) == itoa(created.ID) {
				raw, ok := v["lastActiveAt"]
				if !ok {
					t.Fatalf("visitor without lastActiveAt: %s", w.Body)
				}
				return string(raw)
			}
		}
		t.Fatalf("visitor %d not listed: %s", created.ID, w.Body)
		return ""
	}
	var batch map[string]model.Traffic
	f.eng.traffic = func(context.Context) (map[string]model.Traffic, error) {
		out := batch
		batch = nil // Xray drains its counters when read.
		return out, nil
	}
	runner := f.srv.NewRunner(time.Minute)
	tick := func(traffic map[string]model.Traffic) {
		t.Helper()
		batch = traffic
		if err := runner.Tick(ctx); err != nil {
			t.Fatal(err)
		}
	}
	tag := model.Client{ID: created.ID}.StatsTag()

	tick(nil)
	if got := lastActive(); got != "null" {
		t.Fatalf("before it connects = %s, want null", got)
	}
	tick(map[string]model.Traffic{tag: {Up: 300, Down: 4000}})
	if got := lastActive(); got != `"2026-06-01T12:00:00Z"` {
		t.Fatalf("after its first traffic = %s, want the tick's time", got)
	}
	// Xray keeps listing a visitor it has seen, with zeros while it is idle.
	*f.clock = f.clock.Add(30 * time.Second)
	tick(map[string]model.Traffic{tag: {}})
	if got := lastActive(); got != `"2026-06-01T12:00:00Z"` {
		t.Fatalf("after an idle tick = %s, want the time kept", got)
	}
	*f.clock = f.clock.Add(30 * time.Second)
	tick(map[string]model.Traffic{tag: {Down: 10}})
	const last = `"2026-06-01T12:01:00Z"`
	if got := lastActive(); got != last {
		t.Fatalf("after more traffic = %s, want %s", got, last)
	}

	// Paused, the visitor leaves Xray's config and carries nothing more.
	expectStatus(t, f.do("POST", path+"/disable", nil, withCookie(c)), http.StatusNoContent)
	*f.clock = f.clock.Add(time.Hour)
	tick(map[string]model.Traffic{tag: {}})
	tick(nil)
	if got := lastActive(); got != last {
		t.Fatalf("while paused = %s, want %s kept", got, last)
	}
	// Resetting its usage, new keys and resuming do not touch it, and writes cannot set it.
	for _, op := range []string{"/reset-traffic", "/rotate", "/enable"} {
		expectStatus(t, f.do("POST", path+op, nil, withCookie(c)), http.StatusNoContent)
	}
	w = f.do("PUT", path, map[string]any{"name": "phone", "lastActiveAt": "2030-01-01T00:00:00Z"}, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	if got := decodeBody[clientDTO](t, w).LastActiveAt; got == nil || !got.Equal(time.Date(2026, 6, 1, 12, 1, 0, 0, time.UTC)) {
		t.Fatalf("update answered last active %v, want 12:01 kept", got)
	}
	if got := lastActive(); got != last {
		t.Fatalf("after reset, rotate, resume and update = %s, want %s kept", got, last)
	}
	w = f.do("POST", "/api/clients", map[string]any{"name": "tablet", "lastActiveAt": "2030-01-01T00:00:00Z"}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	other := decodeBody[clientDTO](t, w)
	if stored, err := f.st.GetClient(ctx, other.ID); err != nil || other.LastActiveAt != nil || stored.LastActiveAt != nil {
		t.Fatalf("created with lastActiveAt: answered %v, stored %v, %v; want never", other.LastActiveAt, stored.LastActiveAt, err)
	}
}
