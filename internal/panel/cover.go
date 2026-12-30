package panel

import (
	"context"
	"encoding/json"
	"sync"
	"time"

	"github.com/Link2theWorld/mintyx/internal/probe"
	"github.com/Link2theWorld/mintyx/internal/reach"
)

// settingCoverCache holds what mainland probes said about cover sites, as a reach.CoverCache.
const settingCoverCache = "reach.coverCache"

const (
	// coverChecksPerPick caps the fresh mainland checks one cover-site choice may start.
	coverChecksPerPick = 3
	// coverVetBudget bounds all the mainland checks of one cover-site choice an admin waits for.
	// The deployers give up on a draft after a minute, and picking the candidates takes its share.
	coverVetBudget = 30 * time.Second
)

// CoverPicker finds REALITY cover sites from this server; *probe.Prober is the real one.
type CoverPicker interface {
	// Pick returns a usable site for region that accept keeps, or "" when there is none.
	// accept of nil keeps every site.
	Pick(ctx context.Context, region string, accept func(context.Context, string) bool) string
	// Check says whether host still qualifies as a cover site, as seen from this server.
	Check(ctx context.Context, host string) probe.Result
}

// coverAccept is the filter cover-site choices for a draft go through: a site mainland probes
// turned down is skipped. Clients in mainland China are what the site has to convince, so this
// does not wait for the reachability check to be switched on. A site without a verdict (no
// budget or time left, the API failing) is kept, so the choice is never worse than without it.
func (s *Server) coverAccept() func(context.Context, string) bool {
	vet := s.coverVetter()
	var once sync.Once
	var deadline time.Time
	return func(ctx context.Context, host string) bool {
		once.Do(func() { deadline = time.Now().Add(coverVetBudget) })
		ctx, cancel := context.WithDeadline(ctx, deadline)
		defer cancel()
		return vet(ctx, host, time.Time{}) == ""
	}
}

// coverVetter is coverAccept saying why: it returns what mainland probes hold against a site,
// "" when nothing or when there is no verdict. One vetter starts at most coverChecksPerPick
// fresh checks.
func (s *Server) coverVetter() func(context.Context, string, time.Time) string {
	var mu sync.Mutex
	checks := 0
	return func(ctx context.Context, host string, failureSince time.Time) string {
		mu.Lock()
		defer mu.Unlock()
		v, known, checked := s.vetCover(ctx, host, checks < coverChecksPerPick, failureSince)
		if checked {
			checks++
		}
		if !known || v.OK {
			return ""
		}
		return "mainland China probes: " + v.Problem
	}
}

func (s *Server) loadCoverCache(ctx context.Context) (reach.CoverCache, error) {
	var c reach.CoverCache
	raw, found, err := s.st.GetSetting(ctx, settingCoverCache)
	if err != nil || !found {
		return c, err
	}
	if err := json.Unmarshal([]byte(raw), &c); err != nil {
		// Losing the cache only costs checks that run again.
		s.log.Warn("panel: stored cover-site cache unreadable, starting over", "err", err)
		return reach.CoverCache{}, nil
	}
	return c, nil
}

// vetCover asks reach.VetCover about host and stores the cache it updates. A rate-limit pause the
// line checks are in holds cover-site checks back too.
func (s *Server) vetCover(ctx context.Context, host string, mayCheck bool, failureSince time.Time) (v reach.CoverVerdict, known, checked bool) {
	if s.coverCheck == nil {
		return reach.CoverVerdict{}, false, false
	}
	select {
	case s.coverTurn <- struct{}{}:
	default:
		// Another check may be under way for longer than this caller can wait.
		select {
		case s.coverTurn <- struct{}{}:
		case <-ctx.Done():
			return reach.CoverVerdict{}, false, false
		}
	}
	defer func() { <-s.coverTurn }()
	// Out of time, a verdict already known still counts; only a new check is out of the question.
	mayCheck = mayCheck && ctx.Err() == nil
	stored := context.WithoutCancel(ctx)
	cache, err := s.loadCoverCache(stored)
	if err != nil {
		s.log.Warn("panel: load cover-site cache", "err", err)
		return reach.CoverVerdict{}, false, false
	}
	if rec, err := s.loadReachRecord(stored); err == nil && rec.RetryAt.After(cache.RetryAt) {
		cache.RetryAt = rec.RetryAt
	}
	v, known, checked, err = reach.VetCover(ctx, s.coverCheck, &cache, host, mayCheck, s.now(), failureSince)
	if err != nil {
		s.log.Warn("panel: mainland cover-site check", "host", host, "err", err)
	}
	if checked {
		raw, err := json.Marshal(cache)
		if err == nil {
			err = s.st.SetSetting(stored, settingCoverCache, string(raw))
		}
		if err != nil {
			s.log.Warn("panel: save cover-site cache", "err", err)
		}
	}
	return v, known, checked
}
