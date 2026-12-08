package panel

import (
	"context"
	"fmt"
	"net/http"
	"slices"
	"strconv"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/quota"
)

// clientDTO deliberately leaves out Secret and SubToken; only the share endpoint reveals them.
type clientDTO struct {
	ID         int64                `json:"id"`
	Name       string               `json:"name"`
	Disabled   model.DisabledReason `json:"disabled"`
	QuotaBytes int64                `json:"quotaBytes"`
	ExpiresAt  *time.Time           `json:"expiresAt"`
	UsedUp     int64                `json:"usedUp"`
	UsedDown   int64                `json:"usedDown"`
	CreatedAt  time.Time            `json:"createdAt"`
	// QuotaResetDay is 0 for a quota that never resets; NextResetAt is then null.
	QuotaResetDay int        `json:"quotaResetDay"`
	NextResetAt   *time.Time `json:"nextResetAt"`
	// ExitID is the exit this visitor's traffic leaves through on every line, ahead of the
	// line's own; null leaves it to the line.
	ExitID *int64 `json:"exitId"`
	// HasHY2Secret tells whether Hysteria2 lines take a password of the visitor's own rather
	// than its secret. Neither value is shown here.
	HasHY2Secret bool `json:"hasHy2Secret"`
	// LineIDs are the lines the visitor may use; null is every line, [] none (its lines were
	// all deleted).
	LineIDs []int64 `json:"lineIds"`
	// LastActiveAt is when a traffic collection last found the visitor carrying traffic; null
	// until one does. Read-only: clientInput has no such field.
	LastActiveAt *time.Time `json:"lastActiveAt"`
}

func (s *Server) clientToDTO(c model.Client, loc *time.Location) clientDTO {
	d := clientDTO{ID: c.ID, Name: c.Name, Disabled: c.Disabled, QuotaBytes: c.QuotaBytes, ExpiresAt: c.ExpiresAt,
		UsedUp: c.UsedUp, UsedDown: c.UsedDown, CreatedAt: c.CreatedAt, QuotaResetDay: c.QuotaResetDay,
		ExitID: optionalID(c.ExitID), HasHY2Secret: c.HY2Secret != "", LineIDs: c.LineIDs, LastActiveAt: c.LastActiveAt}
	if c.QuotaResetDay > 0 {
		next := quota.NextReset(c.QuotaResetDay, s.now(), loc).UTC()
		d.NextResetAt = &next
	}
	return d
}

type clientInput struct {
	Name          string     `json:"name"`
	QuotaBytes    int64      `json:"quotaBytes"`
	ExpiresAt     *time.Time `json:"expiresAt"`
	QuotaResetDay int        `json:"quotaResetDay"`
	// ExitID null or absent leaves the visitor's traffic to each line's exit.
	ExitID *int64 `json:"exitId"`
	// Secret is the visitor's UUID: its VLESS ID and, without an HY2Secret, its password on the
	// other lines. Empty makes a random one on create and keeps the current one on update, so a
	// visitor moved from another panel keeps working without touching its devices.
	Secret string `json:"secret"`
	// HY2Secret is a Hysteria2 password of the visitor's own. Null or absent keeps the current
	// one; "" drops it, so Hysteria2 takes Secret again.
	HY2Secret *string `json:"hy2Secret"`
	// LineIDs keeps the visitor to these lines' inbounds and subscription; null or absent is
	// every line, the ones added later included.
	LineIDs []int64 `json:"lineIds"`
}

// checkClientLines refuses a line list naming a line that does not exist.
func (s *Server) checkClientLines(ctx context.Context, ids []int64) error {
	if ids == nil {
		return nil
	}
	lines, err := s.st.ListLines(ctx)
	if err != nil {
		return err
	}
	for _, id := range ids {
		i := slices.IndexFunc(lines, func(l model.Line) bool { return l.ID == id })
		if i < 0 {
			return invalid("lineIds", fmt.Sprintf("no line %d", id))
		}
		if !lines[i].Protocol.ForVisitors() {
			return invalid("lineIds", fmt.Sprintf("%s is a forward line, which has no visitors", lines[i].Name))
		}
	}
	return nil
}

// linesChange says in the audit log which lines a visitor is now kept to.
func (s *Server) linesChange(ctx context.Context, ids []int64) string {
	if ids == nil {
		return "lines → all"
	}
	names := make([]string, 0, len(ids))
	lines, _ := s.st.ListLines(ctx)
	for _, id := range ids {
		name := strconv.FormatInt(id, 10)
		if i := slices.IndexFunc(lines, func(l model.Line) bool { return l.ID == id }); i >= 0 {
			name = lines[i].Name
		}
		names = append(names, name)
	}
	if len(names) == 0 {
		return "lines → none"
	}
	return "lines → " + strings.Join(names, ", ")
}

// maxHY2Secret bounds a Hysteria2 password; it travels in every share link.
const maxHY2Secret = 128

// setResetDay changes a client's monthly reset day. A new or changed day starts its cycle at
// the current period without touching usage: the admin is choosing a calendar, not resetting.
func (s *Server) setResetDay(c *model.Client, day int, loc *time.Location) {
	if day == c.QuotaResetDay && (day == 0 || c.CycleStart != nil) {
		return
	}
	c.QuotaResetDay = day
	c.CycleStart = nil
	if day > 0 {
		start := quota.CycleStart(day, s.now(), loc).UTC()
		c.CycleStart = &start
	}
}

func (in *clientInput) validate() error {
	in.Name = strings.TrimSpace(in.Name)
	if err := validateName("name", in.Name); err != nil {
		return err
	}
	if in.QuotaBytes < 0 {
		return invalid("quotaBytes", "quota must not be negative")
	}
	if in.QuotaResetDay < 0 || in.QuotaResetDay > 31 {
		return invalid("quotaResetDay", "reset day must be 0 (never) or a day of the month from 1 to 31")
	}
	if in.ExpiresAt != nil {
		t := in.ExpiresAt.UTC()
		in.ExpiresAt = &t
	}
	if in.Secret = strings.ToLower(strings.TrimSpace(in.Secret)); in.Secret != "" && !isUUID(in.Secret) {
		return invalid("secret", "must be a UUID such as b831381d-6324-4d53-ad4f-8cda48b30811")
	}
	if in.HY2Secret != nil {
		v := *in.HY2Secret
		if len(v) > maxHY2Secret {
			return invalid("hy2Secret", fmt.Sprintf("must be at most %d characters", maxHY2Secret))
		}
		if strings.ContainsFunc(v, func(r rune) bool { return unicode.IsSpace(r) || unicode.IsControl(r) }) || !utf8.ValidString(v) {
			return invalid("hy2Secret", "must not contain spaces or control characters")
		}
	}
	return nil
}

// isUUID reports whether s is a UUID in its lower-case 8-4-4-4-12 form.
func isUUID(s string) bool {
	if len(s) != 36 {
		return false
	}
	for i, r := range s {
		switch i {
		case 8, 13, 18, 23:
			if r != '-' {
				return false
			}
		default:
			if (r < '0' || r > '9') && (r < 'a' || r > 'f') {
				return false
			}
		}
	}
	return true
}

// setCredentials puts the input's credentials on c. A Hysteria2 password equal to the secret is
// stored as none: it is what Hysteria2 takes anyway.
func (in *clientInput) setCredentials(c *model.Client) {
	if in.Secret != "" {
		c.Secret = in.Secret
	}
	if in.HY2Secret != nil {
		c.HY2Secret = *in.HY2Secret
	}
	if c.HY2Secret == c.Secret {
		c.HY2Secret = ""
	}
}

// checkCredentials refuses credentials another visitor already has. Hysteria2 tells visitors
// apart by password alone, so no two may end up with the same one there, whichever field it
// comes from; the store's unique indexes catch the rest.
func (s *Server) checkCredentials(ctx context.Context, c model.Client) error {
	all, err := s.st.ListClients(ctx)
	if err != nil {
		return err
	}
	for _, o := range all {
		if o.ID == c.ID {
			continue
		}
		if o.Secret == c.Secret {
			return conflict("secret", "another visitor already has this secret")
		}
		if o.HysteriaPassword() == c.HysteriaPassword() {
			field := "secret"
			if c.HY2Secret != "" {
				field = "hy2Secret"
			}
			return conflict(field, "another visitor already uses this as its Hysteria2 password")
		}
	}
	return nil
}

// credentialChanges names, for the audit log, which credentials changed; never their values.
func credentialChanges(prev, c model.Client) []string {
	var out []string
	if c.Secret != prev.Secret {
		out = append(out, "secret changed")
	}
	switch {
	case c.HY2Secret == prev.HY2Secret:
	case c.HY2Secret == "":
		out = append(out, "Hysteria2 password removed")
	default:
		out = append(out, "Hysteria2 password set")
	}
	return out
}

// reconcile moves a client to the block state quota.Desired gives now, so a raised quota,
// a later expiry or a traffic reset lifts the block at once instead of on the next tick.
func (s *Server) reconcile(ctx context.Context, id int64) (model.Client, error) {
	c, err := s.st.GetClient(ctx, id)
	if err != nil {
		return c, err
	}
	if want := quota.Desired(c, s.now()); want != c.Disabled {
		if err := s.st.SetClientDisabled(ctx, id, want); err != nil {
			return c, err
		}
		c.Disabled = want
	}
	return c, nil
}

func (s *Server) listClients(w http.ResponseWriter, r *http.Request) {
	clients, err := s.st.ListClients(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	loc, err := s.location(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	out := make([]clientDTO, 0, len(clients))
	for _, c := range clients {
		out = append(out, s.clientToDTO(c, loc))
	}
	writeJSON(w, http.StatusOK, map[string]any{"clients": out})
}

func (s *Server) createClient(w http.ResponseWriter, r *http.Request) {
	var in clientInput
	if !decodeJSON(w, r, &in) {
		return
	}
	if err := in.validate(); err != nil {
		s.writeFail(w, err)
		return
	}
	ids, err := ruleIDs("lineIds", "line", in.LineIDs)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	loc, err := s.location(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	wasRefused := s.configRefused
	ctx := context.WithoutCancel(r.Context())
	c := model.Client{Name: in.Name, Secret: s.keys.NewUUID(), SubToken: newToken(), QuotaBytes: in.QuotaBytes, ExpiresAt: in.ExpiresAt,
		ExitID: derefID(in.ExitID), LineIDs: ids}
	in.setCredentials(&c)
	if err := s.checkCredentials(ctx, c); err != nil {
		s.writeFail(w, err)
		return
	}
	if err := s.checkClientLines(ctx, c.LineIDs); err != nil {
		s.writeFail(w, err)
		return
	}
	if c.ExitID != 0 {
		if err := s.checkExitTarget(ctx, "exitId", c.ExitID); err != nil {
			s.writeFail(w, err)
			return
		}
	}
	s.setResetDay(&c, in.QuotaResetDay, loc)
	c.Disabled = quota.Desired(c, s.now())
	if err := s.st.CreateClient(ctx, &c); err != nil {
		s.writeFail(w, err)
		return
	}
	// Only a visitor with an exit can be refused: that exit may not have been in use yet.
	saved := c
	syncErr, ok := s.syncOrUndo(w, ctx, wasRefused, "exitId", "this visitor's exit",
		func(ctx context.Context) error { return s.st.DeleteClient(ctx, saved.ID) },
		func(ctx context.Context) error { c := saved; return s.st.CreateClient(ctx, &c) })
	if !ok {
		return
	}
	changes := credentialChanges(model.Client{Secret: c.Secret}, c)
	if c.LineIDs != nil {
		changes = append(changes, s.linesChange(ctx, c.LineIDs))
	}
	s.audit(r, "client.create", c.Name, strings.Join(changes, "; "))
	respondSynced(w, syncErr, http.StatusCreated, s.clientToDTO(c, loc))
}

func (s *Server) updateClient(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r)
	if !ok {
		return
	}
	var in clientInput
	if !decodeJSON(w, r, &in) {
		return
	}
	if err := in.validate(); err != nil {
		s.writeFail(w, err)
		return
	}
	loc, err := s.location(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	wasRefused := s.configRefused
	ctx := context.WithoutCancel(r.Context())
	prev, err := s.st.GetClient(ctx, id)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	c := prev
	c.Name, c.QuotaBytes, c.ExpiresAt, c.ExitID = in.Name, in.QuotaBytes, in.ExpiresAt, derefID(in.ExitID)
	c.LineIDs, err = ruleScopeIDs("lineIds", "line", in.LineIDs, prev.LineIDs)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	in.setCredentials(&c)
	if c.Secret != prev.Secret || c.HY2Secret != prev.HY2Secret {
		if err := s.checkCredentials(ctx, c); err != nil {
			s.writeFail(w, err)
			return
		}
	}
	if err := s.checkClientLines(ctx, c.LineIDs); err != nil {
		s.writeFail(w, err)
		return
	}
	if c.ExitID != 0 && c.ExitID != prev.ExitID {
		if err := s.checkExitTarget(ctx, "exitId", c.ExitID); err != nil {
			s.writeFail(w, err)
			return
		}
	}
	s.setResetDay(&c, in.QuotaResetDay, loc)
	if err := s.st.UpdateClient(ctx, &c); err != nil {
		s.writeFail(w, err)
		return
	}
	if c, err = s.reconcile(ctx, id); err != nil {
		s.writeFail(w, err)
		return
	}
	// The usual refusal here is a new exit; the visitor's other fields go back with it.
	next := c
	syncErr, ok := s.syncOrUndo(w, ctx, wasRefused, "exitId", "this visitor's exit",
		func(ctx context.Context) error {
			if err := s.st.UpdateClient(ctx, &prev); err != nil {
				return err
			}
			return s.st.SetClientDisabled(ctx, id, prev.Disabled)
		},
		func(ctx context.Context) error {
			if err := s.st.UpdateClient(ctx, &next); err != nil {
				return err
			}
			return s.st.SetClientDisabled(ctx, id, next.Disabled)
		})
	if !ok {
		return
	}
	changes := credentialChanges(prev, c)
	if c.ExitID != prev.ExitID {
		exit := "exit → the line's"
		if c.ExitID != 0 {
			exit = "exit → " + strconv.FormatInt(c.ExitID, 10)
			if e, err := s.st.GetExit(ctx, c.ExitID); err == nil {
				exit = "exit → " + e.Name
			}
		}
		changes = append(changes, exit)
	}
	if !slices.Equal(c.LineIDs, prev.LineIDs) || (c.LineIDs == nil) != (prev.LineIDs == nil) {
		changes = append(changes, s.linesChange(ctx, c.LineIDs))
	}
	s.audit(r, "client.update", c.Name, strings.Join(changes, "; "))
	respondSynced(w, syncErr, http.StatusOK, s.clientToDTO(c, loc))
}

func (s *Server) deleteClient(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r)
	if !ok {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	c, err := s.st.GetClient(r.Context(), id)
	if err == nil {
		err = s.st.DeleteClient(r.Context(), id)
	}
	if err != nil {
		s.writeFail(w, err)
		return
	}
	s.audit(r, "client.delete", c.Name, "")
	s.applyAndRespond(w, r, http.StatusNoContent, nil)
}

// clientAction runs one state change on a client under s.mu, then audits and syncs.
func (s *Server) clientAction(action string, change func(ctx context.Context, c model.Client) error) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		id, ok := pathID(w, r)
		if !ok {
			return
		}
		s.mu.Lock()
		defer s.mu.Unlock()
		c, err := s.st.GetClient(r.Context(), id)
		if err == nil {
			err = change(r.Context(), c)
		}
		if err != nil {
			s.writeFail(w, err)
			return
		}
		s.audit(r, action, c.Name, "")
		s.applyAndRespond(w, r, http.StatusNoContent, nil)
	}
}

func (s *Server) disableClient(w http.ResponseWriter, r *http.Request) {
	s.clientAction("client.disable", func(ctx context.Context, c model.Client) error {
		return s.st.SetClientDisabled(ctx, c.ID, model.DisabledManual)
	})(w, r)
}

// enableClient only lifts a manual block; a quota or expiry block stays until renewal or reset.
func (s *Server) enableClient(w http.ResponseWriter, r *http.Request) {
	s.clientAction("client.enable", func(ctx context.Context, c model.Client) error {
		was := c.Disabled
		c.Disabled = model.NotDisabled
		if want := quota.Desired(c, s.now()); want != was {
			return s.st.SetClientDisabled(ctx, c.ID, want)
		}
		return nil
	})(w, r)
}

func (s *Server) resetClientTraffic(w http.ResponseWriter, r *http.Request) {
	s.clientAction("client.reset-traffic", func(ctx context.Context, c model.Client) error {
		ctx = context.WithoutCancel(ctx)
		// Pending traffic belongs to an earlier collection; apply it before rolling over.
		if err := s.storePendingTraffic(ctx); err != nil {
			return err
		}
		loc, err := s.location(ctx)
		if err != nil {
			return err
		}
		clients, err := s.st.ListClients(ctx)
		if err != nil {
			return err
		}
		now := s.now()
		resets, err := quota.StartDueCycles(ctx, s.st, clients, now, loc)
		s.auditCycleResets(ctx, resets)
		if err != nil {
			return err
		}
		// The Xray CLI bounds its RPC. Do not kill it while it is returning already-drained counters.
		batch, err := s.eng.Traffic(ctx)
		// The read drains every visitor; the engine has stored anything an earlier restart drained,
		// as of when that was read. Keep these bytes even if the query or the database write
		// fails. Any earlier pending batch was stored above, so everything pending was read at now.
		for id, traffic := range quota.ByClientID(batch) {
			if s.unstoredTraffic == nil {
				s.unstoredTraffic = make(map[int64]model.Traffic)
			}
			prev := s.unstoredTraffic[id]
			prev.Up += traffic.Up
			prev.Down += traffic.Down
			s.unstoredTraffic[id] = prev
		}
		s.unstoredAt = now
		if err != nil {
			return fmt.Errorf("%w: %w", errTrafficRead, err)
		}
		// The reset drops this visitor's drained bytes, but not that it carried them.
		var activeAt time.Time
		if d := s.unstoredTraffic[c.ID]; d.Up != 0 || d.Down != 0 {
			activeAt = now
		}
		if err := s.st.ResetTraffic(ctx, c.ID, activeAt); err != nil {
			return err
		}
		delete(s.unstoredTraffic, c.ID)
		if err := s.storePendingTraffic(ctx); err != nil {
			s.log.Warn("panel: storing drained traffic after reset; will retry", "err", err)
		}
		_, err = s.reconcile(ctx, c.ID)
		return err
	})(w, r)
}

func (s *Server) rotateClient(w http.ResponseWriter, r *http.Request) {
	s.clientAction("client.rotate", func(ctx context.Context, c model.Client) error {
		// The own Hysteria2 password goes too: rotating is how an admin cuts off old links.
		c.Secret, c.HY2Secret, c.SubToken = s.keys.NewUUID(), "", newToken()
		return s.st.UpdateClient(ctx, &c)
	})(w, r)
}
