package panel

import (
	"context"
	"database/sql"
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
	w := f.do("POST", "/api/tokens", map[string]string{"name": "monitor", "scope": "read", "password": testPassword}, withCookie(c))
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

// Resetting a visitor's usage reads Xray's counters first. The bytes the reset drops still show
// that the visitor was active then, and every other visitor's bytes count as read then, even when
// storing them has to wait for a later tick.
func TestResetTrafficRecordsWhoWasActive(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	ctx := t.Context()
	phone := f.createClient(c, "phone", 0)
	tablet := f.createClient(c, "tablet", 0)
	laptop := f.createClient(c, "laptop", 0)
	raw, err := sql.Open("sqlite", f.dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer raw.Close()
	// Storing new upload fails for now; zeroing usage still works.
	if _, err := raw.Exec(`CREATE TRIGGER fail_upload BEFORE UPDATE OF used_up ON clients
		WHEN NEW.used_up > OLD.used_up BEGIN SELECT RAISE(FAIL, 'injected traffic store failure'); END`); err != nil {
		t.Fatal(err)
	}
	batch := map[string]model.Traffic{
		model.Client{ID: phone.ID}.StatsTag():  {Down: 2_000_000},
		model.Client{ID: tablet.ID}.StatsTag(): {Up: 25},
		// Xray keeps listing a visitor it has seen, with zeros while it is idle.
		model.Client{ID: laptop.ID}.StatsTag(): {},
	}
	f.eng.traffic = func(context.Context) (map[string]model.Traffic, error) {
		out := batch
		batch = nil // Xray drains its counters when read.
		return out, nil
	}
	*f.clock = f.clock.Add(10 * time.Second)
	read := *f.clock
	// The reset is saved, but the tablet's bytes are not stored yet: the panel answers that it
	// could not finish applying the change.
	expectStatus(t, f.do("POST", "/api/clients/"+itoa(phone.ID)+"/reset-traffic", nil, withCookie(c)), http.StatusBadGateway)
	if _, err := raw.Exec(`DROP TRIGGER fail_upload`); err != nil {
		t.Fatal(err)
	}
	*f.clock = f.clock.Add(time.Minute)
	if err := f.srv.NewRunner(time.Minute).Tick(ctx); err != nil {
		t.Fatal(err)
	}
	for _, want := range []struct {
		name     string
		id       int64
		up, down int64
		active   *time.Time
	}{
		{"phone", phone.ID, 0, 0, &read},
		{"tablet", tablet.ID, 25, 0, &read},
		{"laptop", laptop.ID, 0, 0, nil},
	} {
		got, err := f.st.GetClient(ctx, want.id)
		if err != nil {
			t.Fatal(err)
		}
		if got.UsedUp != want.up || got.UsedDown != want.down {
			t.Errorf("%s: used %d up, %d down; want %d, %d", want.name, got.UsedUp, got.UsedDown, want.up, want.down)
		}
		if (got.LastActiveAt == nil) != (want.active == nil) || got.LastActiveAt != nil && !got.LastActiveAt.Equal(*want.active) {
			t.Errorf("%s: last active %v, want %v", want.name, got.LastActiveAt, want.active)
		}
	}
}

// Resetting a visitor that Xray lists only with zeros drops no bytes, so it does not count as
// activity: a visitor never active stays never active.
func TestResetWithNothingDroppedRecordsNoActivity(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	ctx := t.Context()
	laptop := f.createClient(c, "laptop", 0)
	f.eng.traffic = func(context.Context) (map[string]model.Traffic, error) {
		return map[string]model.Traffic{model.Client{ID: laptop.ID}.StatsTag(): {}}, nil
	}
	*f.clock = f.clock.Add(time.Minute)
	expectStatus(t, f.do("POST", "/api/clients/"+itoa(laptop.ID)+"/reset-traffic", nil, withCookie(c)), http.StatusNoContent)
	got, err := f.st.GetClient(ctx, laptop.ID)
	if err != nil || got.LastActiveAt != nil {
		t.Fatalf("last active %v, err %v; want never", got.LastActiveAt, err)
	}
}
