package importxui

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/quota"
	"github.com/Link2theWorld/mintyx/internal/store"
)

// Config is the Xray config the panel would run with the plan written, for checking it.
func (p *Plan) Config(apiPort int) ([]byte, error) {
	return engine.BuildConfig(p.Lines, p.Clients, p.Exits, engine.Options{APIPort: apiPort, Rules: p.Rules, FallbackExitID: p.FallbackExitID})
}

// ErrNotEmpty is returned by Apply for a panel that already has lines, visitors, exits or rules.
var ErrNotEmpty = errors.New("the panel already has lines, visitors, exits or rules; import into a new panel")

// Apply writes the plan into a panel that has nothing yet. If a write fails, everything written
// so far is taken back.
func Apply(ctx context.Context, st *store.Store, p *Plan, now time.Time) (err error) {
	if empty, err := Empty(ctx, st); err != nil {
		return err
	} else if !empty {
		return ErrNotEmpty
	}
	var exits, lines, clients, rules []int64
	defer func() {
		if err == nil {
			return
		}
		// Taken back in the reverse order: rules refer to the rest, exits to one another.
		ctx := context.WithoutCancel(ctx)
		var undo []error
		undo = append(undo, st.SetFallbackExit(ctx, 0))
		for _, id := range rules {
			undo = append(undo, st.DeleteRule(ctx, id))
		}
		for _, id := range clients {
			undo = append(undo, st.DeleteClient(ctx, id))
		}
		for _, id := range lines {
			undo = append(undo, st.DeleteLine(ctx, id))
		}
		unlink := map[int64]int64{}
		for _, id := range exits {
			unlink[id] = 0
		}
		undo = append(undo, st.SetRouting(ctx, nil, unlink))
		for _, id := range exits {
			undo = append(undo, st.DeleteExit(ctx, id))
		}
		if u := errors.Join(undo...); u != nil {
			err = fmt.Errorf("%w; taking back what was written also failed: %v", err, u)
		}
	}()

	// Exits go in unchained first: a chain may point at an exit made after it.
	exitID := map[int64]int64{}
	for _, e := range p.Exits {
		planID := e.ID
		e.NextID = 0
		if err := st.CreateExit(ctx, &e); err != nil {
			return fmt.Errorf("exit %q: %w", e.Name, err)
		}
		exits = append(exits, e.ID)
		exitID[planID] = e.ID
	}
	next := map[int64]int64{}
	for _, e := range p.Exits {
		if e.NextID != 0 {
			next[exitID[e.ID]] = exitID[e.NextID]
		}
	}
	if len(next) > 0 {
		if err := st.SetRouting(ctx, nil, next); err != nil {
			return fmt.Errorf("exit chains: %w", err)
		}
	}
	lineID := map[int64]int64{}
	for _, l := range p.Lines {
		planID := l.ID
		l.ExitID = 0
		if err := st.CreateLine(ctx, &l); err != nil {
			return fmt.Errorf("line %q: %w", l.Name, err)
		}
		lines = append(lines, l.ID)
		lineID[planID] = l.ID
	}
	clientID := map[int64]int64{}
	for _, c := range p.Clients {
		planID := c.ID
		if c.Disabled != model.DisabledManual {
			c.Disabled = quota.Desired(c, now)
		}
		c.LineIDs = mapIDs(c.LineIDs, lineID)
		if err := st.CreateClient(ctx, &c); err != nil {
			return fmt.Errorf("visitor %q: %w", c.Name, err)
		}
		clients = append(clients, c.ID)
		clientID[planID] = c.ID
	}
	for _, r := range p.Rules {
		r.ClientIDs = mapIDs(r.ClientIDs, clientID)
		r.LineIDs = mapIDs(r.LineIDs, lineID)
		r.ExitID = exitID[r.ExitID]
		if err := st.CreateRule(ctx, &r); err != nil {
			return fmt.Errorf("rule %d: %w", len(rules)+1, err)
		}
		rules = append(rules, r.ID)
	}
	if p.FallbackExitID != 0 {
		if err := st.SetFallbackExit(ctx, exitID[p.FallbackExitID]); err != nil {
			return fmt.Errorf("fallback exit: %w", err)
		}
	}
	return nil
}

func mapIDs(ids []int64, to map[int64]int64) []int64 {
	if ids == nil {
		return nil
	}
	out := make([]int64, 0, len(ids))
	for _, id := range ids {
		out = append(out, to[id])
	}
	return out
}

// Empty reports whether the panel has no lines, visitors, exits or rules, as Apply needs.
func Empty(ctx context.Context, st *store.Store) (bool, error) {
	lines, err := st.ListLines(ctx)
	if err != nil {
		return false, err
	}
	clients, err := st.ListClients(ctx)
	if err != nil {
		return false, err
	}
	exits, err := st.ListExits(ctx)
	if err != nil {
		return false, err
	}
	rules, err := st.ListRules(ctx)
	if err != nil {
		return false, err
	}
	return len(lines)+len(clients)+len(exits)+len(rules) == 0, nil
}
