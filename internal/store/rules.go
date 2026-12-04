package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"slices"
	"strconv"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// ruleMatchJSON is the stored match column; the visitor and line lists live in their own tables.
type ruleMatchJSON struct {
	Domains   []string `json:"domains,omitempty"`
	IPs       []string `json:"ips,omitempty"`
	Network   string   `json:"network,omitempty"`
	Protocols []string `json:"protocols,omitempty"`
	Sources   []string `json:"sources,omitempty"`
}

const settingFallbackExit = "routing.fallbackExit"

func checkRule(r *model.Rule) error {
	if !r.Action.Valid() {
		return fmt.Errorf("%w: rule action %q", ErrInvalid, r.Action)
	}
	if (r.Action == model.RuleExit) != (r.ExitID != 0) {
		return fmt.Errorf("%w: rule exit %d with action %q", ErrInvalid, r.ExitID, r.Action)
	}
	return nil
}

func encodeRuleMatch(r *model.Rule) (string, error) {
	b, err := json.Marshal(ruleMatchJSON{Domains: r.Domains, IPs: r.IPs, Network: r.Network, Protocols: r.Protocols, Sources: r.Sources})
	return string(b), err
}

// CreateRule adds r after every other rule.
func (s *Store) CreateRule(ctx context.Context, r *model.Rule) error {
	if err := checkRule(r); err != nil {
		return err
	}
	match, err := encodeRuleMatch(r)
	if err != nil {
		return err
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	created := now()
	res, err := tx.ExecContext(ctx,
		`INSERT INTO rules (position, name, enabled, any_client, any_line, match, action, exit_id, created_at)
		 VALUES ((SELECT COALESCE(MAX(position), 0) + 1 FROM rules), ?, ?, ?, ?, ?, ?, ?, ?)`,
		r.Name, r.Enabled, r.ClientIDs == nil, r.LineIDs == nil, match, string(r.Action), nullableID(r.ExitID), formatTime(created))
	if err != nil {
		return mapErr(err)
	}
	id, err := res.LastInsertId()
	if err != nil {
		return err
	}
	if err := writeRuleScope(ctx, tx, id, r); err != nil {
		return err
	}
	if err := tx.Commit(); err != nil {
		return err
	}
	r.ID, r.CreatedAt = id, created
	return nil
}

// UpdateRule rewrites everything about rule r.ID but its place in the order.
func (s *Store) UpdateRule(ctx context.Context, r *model.Rule) error {
	if err := checkRule(r); err != nil {
		return err
	}
	match, err := encodeRuleMatch(r)
	if err != nil {
		return err
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	if err := expectOneRow(tx.ExecContext(ctx,
		`UPDATE rules SET name = ?, enabled = ?, any_client = ?, any_line = ?, match = ?, action = ?, exit_id = ? WHERE id = ?`,
		r.Name, r.Enabled, r.ClientIDs == nil, r.LineIDs == nil, match, string(r.Action), nullableID(r.ExitID), r.ID)); err != nil {
		return err
	}
	for _, q := range []string{`DELETE FROM rule_clients WHERE rule_id = ?`, `DELETE FROM rule_lines WHERE rule_id = ?`} {
		if _, err := tx.ExecContext(ctx, q, r.ID); err != nil {
			return err
		}
	}
	if err := writeRuleScope(ctx, tx, r.ID, r); err != nil {
		return err
	}
	return tx.Commit()
}

// writeRuleScope stores the rule's visitor and line lists; an unknown id is ErrInvalid.
func writeRuleScope(ctx context.Context, tx *sql.Tx, id int64, r *model.Rule) error {
	for _, c := range r.ClientIDs {
		if _, err := tx.ExecContext(ctx, `INSERT OR IGNORE INTO rule_clients (rule_id, client_id) VALUES (?, ?)`, id, c); err != nil {
			return mapErr(err)
		}
	}
	for _, l := range r.LineIDs {
		if _, err := tx.ExecContext(ctx, `INSERT OR IGNORE INTO rule_lines (rule_id, line_id) VALUES (?, ?)`, id, l); err != nil {
			return mapErr(err)
		}
	}
	return nil
}

func (s *Store) DeleteRule(ctx context.Context, id int64) error {
	return expectOneRow(s.db.ExecContext(ctx, `DELETE FROM rules WHERE id = ?`, id))
}

// SetRuleEnabled switches one rule on or off.
func (s *Store) SetRuleEnabled(ctx context.Context, id int64, enabled bool) error {
	return expectOneRow(s.db.ExecContext(ctx, `UPDATE rules SET enabled = ? WHERE id = ?`, enabled, id))
}

// SetRuleOrder puts the rules in the order of ids, which must name every rule exactly once.
func (s *Store) SetRuleOrder(ctx context.Context, ids []int64) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	var have []int64
	rows, err := tx.QueryContext(ctx, `SELECT id FROM rules ORDER BY id`)
	if err != nil {
		return err
	}
	for rows.Next() {
		var id int64
		if err := rows.Scan(&id); err != nil {
			rows.Close()
			return err
		}
		have = append(have, id)
	}
	rows.Close()
	if err := rows.Err(); err != nil {
		return err
	}
	want := slices.Clone(ids)
	slices.Sort(want)
	if !slices.Equal(have, want) {
		return fmt.Errorf("%w: the order must list every rule once", ErrInvalid)
	}
	for i, id := range ids {
		if _, err := tx.ExecContext(ctx, `UPDATE rules SET position = ? WHERE id = ?`, i+1, id); err != nil {
			return err
		}
	}
	return tx.Commit()
}

const ruleCols = `id, name, enabled, any_client, any_line, match, action, exit_id, created_at`

func (s *Store) GetRule(ctx context.Context, id int64) (model.Rule, error) {
	rules, err := s.listRules(ctx, ` WHERE id = ?`, id)
	if err != nil {
		return model.Rule{}, err
	}
	if len(rules) == 0 {
		return model.Rule{}, ErrNotFound
	}
	return rules[0], nil
}

// ListRules returns the rules in the order they apply.
func (s *Store) ListRules(ctx context.Context) ([]model.Rule, error) {
	return s.listRules(ctx, ``)
}

func (s *Store) listRules(ctx context.Context, where string, args ...any) ([]model.Rule, error) {
	rows, err := s.rdb.QueryContext(ctx, `SELECT `+ruleCols+` FROM rules`+where+` ORDER BY position, id`, args...)
	if err != nil {
		return nil, err
	}
	var out []model.Rule
	anyClient, anyLine := map[int64]bool{}, map[int64]bool{}
	for rows.Next() {
		var r model.Rule
		var match, action, created string
		var allClients, allLines bool
		var exitID sql.NullInt64
		if err := rows.Scan(&r.ID, &r.Name, &r.Enabled, &allClients, &allLines, &match, &action, &exitID, &created); err != nil {
			rows.Close()
			return nil, err
		}
		var m ruleMatchJSON
		if err := json.Unmarshal([]byte(match), &m); err != nil {
			rows.Close()
			return nil, fmt.Errorf("store: rule %d match: %w", r.ID, err)
		}
		r.Domains, r.IPs, r.Network, r.Protocols, r.Sources = m.Domains, m.IPs, m.Network, m.Protocols, m.Sources
		r.Action, r.ExitID = model.RuleAction(action), exitID.Int64
		if r.CreatedAt, err = parseTime(created); err != nil {
			rows.Close()
			return nil, err
		}
		anyClient[r.ID], anyLine[r.ID] = allClients, allLines
		out = append(out, r)
	}
	rows.Close()
	if err := rows.Err(); err != nil {
		return nil, err
	}
	if len(out) == 0 {
		return out, nil
	}
	clients, err := s.ruleScope(ctx, `SELECT rule_id, client_id FROM rule_clients ORDER BY rule_id, client_id`)
	if err != nil {
		return nil, err
	}
	lines, err := s.ruleScope(ctx, `SELECT rule_id, line_id FROM rule_lines ORDER BY rule_id, line_id`)
	if err != nil {
		return nil, err
	}
	for i := range out {
		r := &out[i]
		if !anyClient[r.ID] {
			r.ClientIDs = append([]int64{}, clients[r.ID]...)
		}
		if !anyLine[r.ID] {
			r.LineIDs = append([]int64{}, lines[r.ID]...)
		}
	}
	return out, nil
}

// ruleScope reads (owner, member) pairs into lists by owner.
func (s *Store) ruleScope(ctx context.Context, query string, args ...any) (map[int64][]int64, error) {
	rows, err := s.rdb.QueryContext(ctx, query, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[int64][]int64{}
	for rows.Next() {
		var rule, member int64
		if err := rows.Scan(&rule, &member); err != nil {
			return nil, err
		}
		out[rule] = append(out[rule], member)
	}
	return out, rows.Err()
}

// FallbackExit is the first exit of the chain that traffic no rule, visitor or line sends
// elsewhere leaves through; 0 means straight out of this server.
func (s *Store) FallbackExit(ctx context.Context) (int64, error) {
	raw, found, err := s.GetSetting(ctx, settingFallbackExit)
	if err != nil || !found || raw == "" {
		return 0, err
	}
	id, err := strconv.ParseInt(raw, 10, 64)
	if err != nil {
		return 0, fmt.Errorf("store: stored fallback exit %q: %w", raw, err)
	}
	return id, nil
}

// SetFallbackExit sets FallbackExit; an id that is not an exit is ErrNotFound.
func (s *Store) SetFallbackExit(ctx context.Context, id int64) error {
	if id != 0 {
		if _, err := s.GetExit(ctx, id); err != nil {
			return err
		}
	}
	if id == 0 {
		_, err := s.db.ExecContext(ctx, `DELETE FROM settings WHERE key = ?`, settingFallbackExit)
		return err
	}
	return s.SetSetting(ctx, settingFallbackExit, strconv.FormatInt(id, 10))
}
