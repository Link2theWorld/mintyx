package panel

import (
	"context"
	"errors"
	"net/http"
	"sync"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/probe"
	"github.com/Link2theWorld/mintyx/internal/reach"
)

// fakePicker offers its sites in order, as the real one does after ranking them.
type fakePicker struct {
	sites []string

	mu sync.Mutex
	// bad maps a site that fails Check to its problem.
	bad map[string]string
}

func (p *fakePicker) Check(_ context.Context, host string) probe.Result {
	p.mu.Lock()
	defer p.mu.Unlock()
	if problem, ok := p.bad[host]; ok {
		return probe.Result{Host: host, Problem: problem}
	}
	return probe.Result{Host: host, OK: true, Latency: time.Millisecond}
}

func (p *fakePicker) setBad(host, problem string) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.bad == nil {
		p.bad = map[string]string{}
	}
	if problem == "" {
		delete(p.bad, host)
	} else {
		p.bad[host] = problem
	}
}

func (p *fakePicker) Pick(ctx context.Context, _ string, accept func(context.Context, string) bool) string {
	for _, s := range p.sites {
		if p.Check(ctx, s).OK && (accept == nil || accept(ctx, s)) {
			return s
		}
	}
	return ""
}

type fakeCoverCheck struct {
	mu sync.Mutex
	// verdicts holds what is said about a site; one not in it passes.
	verdicts map[string]reach.CoverVerdict
	err      error
	calls    []string
	// left is how long each call was given; 0 for no limit.
	left []time.Duration
}

func (f *fakeCoverCheck) CheckCover(ctx context.Context, host string) (reach.CoverVerdict, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.calls = append(f.calls, host)
	left := time.Duration(0)
	if d, ok := ctx.Deadline(); ok {
		left = time.Until(d)
	}
	f.left = append(f.left, left)
	v, ok := f.verdicts[host]
	if !ok {
		v.OK = true
	}
	return v, f.err
}

func (f *fakeCoverCheck) count() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.calls)
}

func newCoverFixture(t *testing.T, sites ...string) (*fixture, *fakePicker, *fakeCoverCheck, *http.Cookie) {
	t.Helper()
	picker := &fakePicker{sites: sites}
	cc := &fakeCoverCheck{verdicts: map[string]reach.CoverVerdict{}}
	f := newFixture(t, func(c *Config) {
		c.Reach = &fakePinger{}
		c.Covers, c.CoverCheck = picker, cc
	})
	return f, picker, cc, f.setup()
}

func (f *fixture) enableReach(on bool) {
	f.t.Helper()
	raw := `{"enabled":false,"intervalMinutes":30,"confirmRounds":2,"smtp":{"port":587,"security":"starttls"}}`
	if on {
		raw = `{"enabled":true,"intervalMinutes":30,"confirmRounds":2,"smtp":{"port":587,"security":"starttls"}}`
	}
	if err := f.st.SetSetting(f.t.Context(), settingReachConfig, raw); err != nil {
		f.t.Fatal(err)
	}
}

func (f *fixture) draftCover(c *http.Cookie) string {
	f.t.Helper()
	w := f.do("POST", "/api/lines/draft", map[string]string{"protocol": "vless-reality", "region": "jp"}, withCookie(c))
	expectStatus(f.t, w, http.StatusOK)
	return decodeBody[map[string]any](f.t, w)["reality"].(map[string]any)["serverName"].(string)
}

// A new panel has the reachability check off, and that is when the first cover site is chosen.
func TestCoverSitesTurnedDownFromChinaAreSkipped(t *testing.T) {
	f, _, cc, c := newCoverFixture(t, "a.example", "b.example")
	cc.verdicts["a.example"] = reach.CoverVerdict{Problem: "resolves to a mainland China address"}
	cc.verdicts["b.example"] = reach.CoverVerdict{OK: true}

	if got := f.draftCover(c); got != "b.example" {
		t.Fatalf("draft cover = %q, want b.example: a.example was turned down", got)
	}
	if cc.count() != 2 {
		t.Fatalf("mainland checks = %d, want 2", cc.count())
	}
	// The verdicts are cached for days: a second draft asks nothing.
	*f.clock = f.clock.Add(24 * time.Hour)
	if got := f.draftCover(c); got != "b.example" || cc.count() != 2 {
		t.Fatalf("second draft = %q after %d checks, want b.example from the cache", got, cc.count())
	}
}

func TestCoverSiteWithoutAVerdictIsKept(t *testing.T) {
	f, _, cc, c := newCoverFixture(t, "a.example", "b.example")
	cc.err = errors.New("globalping: 500")
	if got := f.draftCover(c); got != "a.example" {
		t.Fatalf("draft cover = %q, want a.example: no verdict means choosing as without the check", got)
	}
}

func TestCoverChecksShareOneTimeBudget(t *testing.T) {
	f, _, cc, c := newCoverFixture(t, "a.example", "b.example")
	cc.verdicts["a.example"] = reach.CoverVerdict{Problem: "blocked"}
	cc.verdicts["b.example"] = reach.CoverVerdict{OK: true}
	f.draftCover(c)
	if len(cc.left) != 2 || cc.left[0] <= 0 || cc.left[0] > coverVetBudget || cc.left[1] >= cc.left[0] {
		t.Fatalf("the two checks were given %v; want both to end within one %v", cc.left, coverVetBudget)
	}
}

func TestAKnownVerdictCountsWhenTheTimeIsUp(t *testing.T) {
	f, _, cc, _ := newCoverFixture(t, "a.example")
	cc.verdicts["a.example"] = reach.CoverVerdict{Problem: "blocked"}
	if f.srv.coverAccept()(t.Context(), "a.example") {
		t.Fatal("a.example was kept though mainland probes turned it down")
	}
	late, cancel := context.WithCancel(t.Context())
	cancel()
	accept := f.srv.coverAccept()
	for range 20 { // often enough to catch a choice left to chance
		if accept(late, "a.example") {
			t.Fatal("a.example was kept once time was up, though its verdict is known")
		}
	}
	if !accept(late, "b.example") || cc.count() != 1 {
		t.Fatalf("%d checks; want b.example kept, and nothing asked about it", cc.count())
	}
}

func TestACoverChoiceDoesNotWaitForAnotherCheckPastItsTime(t *testing.T) {
	f, _, cc, _ := newCoverFixture(t, "a.example")
	f.srv.coverTurn <- struct{}{} // a recheck is asking about some other site
	defer func() { <-f.srv.coverTurn }()
	ctx, cancel := context.WithTimeout(t.Context(), 20*time.Millisecond)
	defer cancel()
	if !f.srv.coverAccept()(ctx, "a.example") || cc.count() != 0 {
		t.Fatalf("after %d checks a.example was turned down; want it kept, unchecked", cc.count())
	}
}

func TestOneCoverChoiceStartsAFewChecksAtMost(t *testing.T) {
	f, _, cc, c := newCoverFixture(t, "a.example", "b.example", "c.example", "d.example", "e.example")
	for _, s := range []string{"a.example", "b.example", "c.example", "d.example", "e.example"} {
		cc.verdicts[s] = reach.CoverVerdict{Problem: "blocked"}
	}
	if got := f.draftCover(c); got != "d.example" || cc.count() != coverChecksPerPick {
		t.Fatalf("draft cover = %q after %d checks; want d.example, unchecked, after %d", got, cc.count(), coverChecksPerPick)
	}
}
