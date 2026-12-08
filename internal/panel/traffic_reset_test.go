package panel

import (
	"context"
	"errors"
	"net/http"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func TestResetTrafficDiscardsUndrainedBytesForThisClientOnly(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	client := f.createClient(c, "phone", 100)
	other := f.createClient(c, "tablet", 0)
	ctx := t.Context()
	if err := f.st.AddTraffic(ctx, map[int64]model.Traffic{client.ID: {Down: 20}}, *f.clock); err != nil {
		t.Fatal(err)
	}
	tag := (model.Client{ID: client.ID}).StatsTag()
	batch := map[string]model.Traffic{tag: {Down: 110}, (model.Client{ID: other.ID}).StatsTag(): {Up: 25}}
	f.eng.traffic = func(ctx context.Context) (map[string]model.Traffic, error) {
		if _, ok := ctx.Deadline(); ok {
			t.Error("manual reset should not impose a deadline on the destructive stats query")
		}
		traffic := batch
		batch = nil
		return traffic, nil
	}
	runner := f.srv.NewRunner(time.Minute)
	expectStatus(t, f.do("POST", "/api/clients/"+itoa(client.ID)+"/reset-traffic", nil, withCookie(c)), http.StatusNoContent)
	if err := runner.Tick(ctx); err != nil {
		t.Fatal(err)
	}
	if got, err := f.st.GetClient(ctx, client.ID); err != nil || got.UsedDown != 0 || got.Disabled != model.NotDisabled {
		t.Fatalf("reset client: down=%d, disabled=%q, err=%v; want zero and enabled", got.UsedDown, got.Disabled, err)
	}
	if got, err := f.st.GetClient(ctx, other.ID); err != nil || got.UsedUp != 25 {
		t.Fatalf("other client: up=%d, err=%v; want 25", got.UsedUp, err)
	}
	batch = map[string]model.Traffic{tag: {Down: 5}}
	if err := runner.Tick(ctx); err != nil {
		t.Fatal(err)
	}
	if got, err := f.st.GetClient(ctx, client.ID); err != nil || got.UsedDown != 5 {
		t.Fatalf("post-reset traffic: down=%d, err=%v; want 5", got.UsedDown, err)
	}
}

func TestResetTrafficKeepsUsageWhenCountersCannotBeRead(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	client := f.createClient(c, "phone", 0)
	ctx := t.Context()
	if err := f.st.AddTraffic(ctx, map[int64]model.Traffic{client.ID: {Down: 20}}, *f.clock); err != nil {
		t.Fatal(err)
	}
	tag := (model.Client{ID: client.ID}).StatsTag()
	f.eng.traffic = func(context.Context) (map[string]model.Traffic, error) {
		return map[string]model.Traffic{tag: {Down: 5}}, errors.New("Xray unavailable")
	}
	path := "/api/clients/" + itoa(client.ID) + "/reset-traffic"
	expectStatus(t, f.do("POST", path, nil, withCookie(c)), http.StatusServiceUnavailable)
	if got, err := f.st.GetClient(ctx, client.ID); err != nil || got.UsedDown != 20 {
		t.Fatalf("after failed reset: down=%d, err=%v; want 20", got.UsedDown, err)
	}
	f.eng.traffic = nil
	if err := f.srv.NewRunner(time.Minute).Tick(ctx); err != nil {
		t.Fatal(err)
	}
	if got, err := f.st.GetClient(ctx, client.ID); err != nil || got.UsedDown != 25 {
		t.Fatalf("after next tick: down=%d, err=%v; want 25 including the drained batch", got.UsedDown, err)
	}
}

func TestResetTrafficPreservesOtherClientsNewCycleTraffic(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	client := f.createClient(c, "phone", 0)
	w := f.do("POST", "/api/clients", map[string]any{"name": "monthly", "quotaBytes": 100, "quotaResetDay": 15}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	other := decodeBody[clientDTO](t, w)
	ctx := t.Context()
	if err := f.st.AddTraffic(ctx, map[int64]model.Traffic{other.ID: {Down: 20}}, *f.clock); err != nil {
		t.Fatal(err)
	}
	*f.clock = other.NextResetAt.Add(time.Minute)
	c = sessionCookieOf(t, f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}))
	batch := map[string]model.Traffic{(model.Client{ID: other.ID}).StatsTag(): {Down: 5}}
	f.eng.traffic = func(context.Context) (map[string]model.Traffic, error) {
		traffic := batch
		batch = nil
		return traffic, nil
	}
	expectStatus(t, f.do("POST", "/api/clients/"+itoa(client.ID)+"/reset-traffic", nil, withCookie(c)), http.StatusNoContent)
	if err := f.srv.NewRunner(time.Minute).Tick(ctx); err != nil {
		t.Fatal(err)
	}
	if got, err := f.st.GetClient(ctx, other.ID); err != nil || got.UsedDown != 5 {
		t.Fatalf("monthly client after rollover: down=%d, err=%v; want 5", got.UsedDown, err)
	}
}
