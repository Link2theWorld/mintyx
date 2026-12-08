package store

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func nullableTime(t *time.Time) any {
	if t == nil {
		return nil
	}
	return formatTime(*t)
}

func parseNullableTime(v sql.NullString) (*time.Time, error) {
	if !v.Valid {
		return nil, nil
	}
	t, err := parseTime(v.String)
	if err != nil {
		return nil, err
	}
	return &t, nil
}

func (s *Store) CreateClient(ctx context.Context, c *model.Client) error {
	if !validReason(c.Disabled) {
		return fmt.Errorf("%w: disabled reason %q", ErrInvalid, c.Disabled)
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	created := now()
	res, err := tx.ExecContext(ctx,
		`INSERT INTO clients (name, secret, hy2_secret, sub_token, disabled, quota_bytes, expires_at, quota_reset_day, cycle_start,
		 used_up, used_down, exit_id, all_lines, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		c.Name, c.Secret, c.HY2Secret, c.SubToken, string(c.Disabled), c.QuotaBytes, nullableTime(c.ExpiresAt), c.QuotaResetDay,
		nullableTime(c.CycleStart), c.UsedUp, c.UsedDown, nullableID(c.ExitID), c.LineIDs == nil, formatTime(created))
	if err != nil {
		return mapErr(err)
	}
	id, err := res.LastInsertId()
	if err != nil {
		return err
	}
	if err := writeClientLines(ctx, tx, id, c.LineIDs); err != nil {
		return err
	}
	if err := tx.Commit(); err != nil {
		return err
	}
	c.ID, c.CreatedAt = id, created
	return nil
}

// UpdateClient writes the admin-editable fields only, the cycle settings, the exit and the lines
// included. Usage counters belong to AddTraffic/ResetTraffic/StartCycle, LastActiveAt to
// AddTraffic/MarkActive/ResetTraffic and Disabled to SetClientDisabled.
func (s *Store) UpdateClient(ctx context.Context, c *model.Client) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	if err := expectOneRow(tx.ExecContext(ctx,
		`UPDATE clients SET name = ?, secret = ?, hy2_secret = ?, sub_token = ?, quota_bytes = ?, expires_at = ?, quota_reset_day = ?,
		 cycle_start = ?, exit_id = ?, all_lines = ? WHERE id = ?`,
		c.Name, c.Secret, c.HY2Secret, c.SubToken, c.QuotaBytes, nullableTime(c.ExpiresAt), c.QuotaResetDay, nullableTime(c.CycleStart),
		nullableID(c.ExitID), c.LineIDs == nil, c.ID)); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM client_lines WHERE client_id = ?`, c.ID); err != nil {
		return err
	}
	if err := writeClientLines(ctx, tx, c.ID, c.LineIDs); err != nil {
		return err
	}
	return tx.Commit()
}

// writeClientLines stores the lines a visitor is kept to; an unknown line is ErrInvalid.
func writeClientLines(ctx context.Context, tx *sql.Tx, id int64, lines []int64) error {
	for _, l := range lines {
		if _, err := tx.ExecContext(ctx, `INSERT OR IGNORE INTO client_lines (client_id, line_id) VALUES (?, ?)`, id, l); err != nil {
			return mapErr(err)
		}
	}
	return nil
}

// DeleteClient removes the client; rules limited to it lose it from their list, and a rule
// left with no visitors matches no one.
func (s *Store) DeleteClient(ctx context.Context, id int64) error {
	return expectOneRow(s.db.ExecContext(ctx, `DELETE FROM clients WHERE id = ?`, id))
}

func validReason(r model.DisabledReason) bool {
	switch r {
	case model.NotDisabled, model.DisabledManual, model.DisabledQuota, model.DisabledExpired:
		return true
	}
	return false
}

func (s *Store) SetClientDisabled(ctx context.Context, id int64, reason model.DisabledReason) error {
	if !validReason(reason) {
		return fmt.Errorf("%w: disabled reason %q", ErrInvalid, reason)
	}
	return expectOneRow(s.db.ExecContext(ctx, `UPDATE clients SET disabled = ? WHERE id = ?`, string(reason), id))
}

// AddTraffic increments counters in one transaction and records at, when the traffic was
// collected, as those clients' LastActiveAt unless a later time is stored. Xray lists every
// client it has counted since it started, idle ones with zeros: such entries change nothing, so
// a batch of only those writes nothing. Ids of since-deleted clients are skipped.
func (s *Store) AddTraffic(ctx context.Context, deltas map[int64]model.Traffic, at time.Time) error {
	grown := make(map[int64]model.Traffic, len(deltas))
	for id, d := range deltas {
		if d.Up != 0 || d.Down != 0 {
			grown[id] = d
		}
	}
	if len(grown) == 0 {
		return nil
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	// Stored times are fixed width, so the larger string is the later time: a batch stored late
	// never moves it back.
	stmt, err := tx.PrepareContext(ctx, `UPDATE clients SET used_up = used_up + ?, used_down = used_down + ?,
		last_active_at = MAX(COALESCE(last_active_at, ''), ?) WHERE id = ?`)
	if err != nil {
		return err
	}
	defer stmt.Close()
	active := formatTime(at)
	for id, d := range grown {
		if _, err := stmt.ExecContext(ctx, d.Up, d.Down, active, id); err != nil {
			return err
		}
	}
	return tx.Commit()
}

// MarkActive records at as the clients' LastActiveAt the way AddTraffic does, but leaves their
// usage alone: it is for traffic that is not billed, such as bytes read in a monthly cycle that
// has ended since. Ids of since-deleted clients are skipped.
func (s *Store) MarkActive(ctx context.Context, ids []int64, at time.Time) error {
	if len(ids) == 0 {
		return nil
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	stmt, err := tx.PrepareContext(ctx, `UPDATE clients SET last_active_at = MAX(COALESCE(last_active_at, ''), ?) WHERE id = ?`)
	if err != nil {
		return err
	}
	defer stmt.Close()
	active := formatTime(at)
	for _, id := range ids {
		if _, err := stmt.ExecContext(ctx, active, id); err != nil {
			return err
		}
	}
	return tx.Commit()
}

// ResetTraffic zeroes the client's usage. activeAt, unless zero, is when traffic that the reset
// leaves uncounted was collected: it is recorded as LastActiveAt the way AddTraffic records it.
func (s *Store) ResetTraffic(ctx context.Context, id int64, activeAt time.Time) error {
	if activeAt.IsZero() {
		return expectOneRow(s.db.ExecContext(ctx, `UPDATE clients SET used_up = 0, used_down = 0 WHERE id = ?`, id))
	}
	return expectOneRow(s.db.ExecContext(ctx, `UPDATE clients SET used_up = 0, used_down = 0,
		last_active_at = MAX(COALESCE(last_active_at, ''), ?) WHERE id = ?`, formatTime(activeAt), id))
}

// StartCycle moves the client into the monthly cycle that began at start, zeroing its usage
// when zeroUsage is set. It applies only if the stored cycle is older (or unset), so running it
// again for the same cycle, after a restart or a missed tick, does nothing; started reports
// whether it applied.
func (s *Store) StartCycle(ctx context.Context, id int64, start time.Time, zeroUsage bool) (started bool, err error) {
	query := `UPDATE clients SET cycle_start = ? WHERE id = ? AND (cycle_start IS NULL OR cycle_start < ?)`
	if zeroUsage {
		query = `UPDATE clients SET cycle_start = ?, used_up = 0, used_down = 0
		 WHERE id = ? AND (cycle_start IS NULL OR cycle_start < ?)`
	}
	at := formatTime(start)
	res, err := s.db.ExecContext(ctx, query, at, id, at)
	if err != nil {
		return false, err
	}
	n, err := res.RowsAffected()
	return n > 0, err
}

const clientCols = `id, name, secret, hy2_secret, sub_token, disabled, quota_bytes, expires_at, quota_reset_day, cycle_start,
	used_up, used_down, exit_id, all_lines, created_at, last_active_at`

// scanClient reads one row; a visitor kept to some lines comes back with an empty, non-nil
// LineIDs for the caller to fill.
func scanClient(row interface{ Scan(...any) error }) (model.Client, error) {
	var c model.Client
	var disabled, created string
	var expires, cycle, active sql.NullString
	var exitID sql.NullInt64
	var allLines bool
	if err := row.Scan(&c.ID, &c.Name, &c.Secret, &c.HY2Secret, &c.SubToken, &disabled, &c.QuotaBytes, &expires, &c.QuotaResetDay, &cycle,
		&c.UsedUp, &c.UsedDown, &exitID, &allLines, &created, &active); err != nil {
		return model.Client{}, err
	}
	if !allLines {
		c.LineIDs = []int64{}
	}
	c.ExitID = exitID.Int64
	c.Disabled = model.DisabledReason(disabled)
	var err error
	if c.CreatedAt, err = parseTime(created); err != nil {
		return model.Client{}, err
	}
	if c.ExpiresAt, err = parseNullableTime(expires); err != nil {
		return model.Client{}, err
	}
	if c.CycleStart, err = parseNullableTime(cycle); err != nil {
		return model.Client{}, err
	}
	if c.LastActiveAt, err = parseNullableTime(active); err != nil {
		return model.Client{}, err
	}
	return c, nil
}

func (s *Store) getClientWhere(ctx context.Context, where string, arg any) (model.Client, error) {
	c, err := scanClient(s.rdb.QueryRowContext(ctx, `SELECT `+clientCols+` FROM clients WHERE `+where, arg))
	if errors.Is(err, sql.ErrNoRows) {
		return model.Client{}, ErrNotFound
	}
	if err != nil || c.LineIDs == nil {
		return c, err
	}
	lines, err := s.ruleScope(ctx, `SELECT client_id, line_id FROM client_lines WHERE client_id = ? ORDER BY line_id`, c.ID)
	c.LineIDs = append(c.LineIDs, lines[c.ID]...)
	return c, err
}

func (s *Store) GetClient(ctx context.Context, id int64) (model.Client, error) {
	return s.getClientWhere(ctx, `id = ?`, id)
}

func (s *Store) GetClientBySubToken(ctx context.Context, token string) (model.Client, error) {
	return s.getClientWhere(ctx, `sub_token = ?`, token)
}

func (s *Store) ListClients(ctx context.Context) ([]model.Client, error) {
	rows, err := s.rdb.QueryContext(ctx, `SELECT `+clientCols+` FROM clients ORDER BY id`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []model.Client
	for rows.Next() {
		c, err := scanClient(rows)
		if err != nil {
			rows.Close()
			return nil, err
		}
		out = append(out, c)
	}
	rows.Close()
	if err := rows.Err(); err != nil {
		return nil, err
	}
	lines, err := s.ruleScope(ctx, `SELECT client_id, line_id FROM client_lines ORDER BY client_id, line_id`)
	if err != nil {
		return nil, err
	}
	for i := range out {
		if out[i].LineIDs != nil {
			out[i].LineIDs = append(out[i].LineIDs, lines[out[i].ID]...)
		}
	}
	return out, nil
}
