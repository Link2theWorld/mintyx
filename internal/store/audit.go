package store

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"math"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

const (
	// auditMaxFailures is how many failed sign-ins and refused calls the audit log keeps, the
	// newest. They are what others can cause, so they are kept apart from the other entries,
	// of which it keeps auditMaxRows: a flood of failures cannot push out what was done.
	auditMaxFailures = 10_000
	auditMaxRows     = 100_000
	// auditMergeWindow is how long after an entry identical ones in a row still merge into it.
	auditMergeWindow = time.Hour
)

// auditFailures and auditOthers match the entries each cap counts. The audit_log_failures and
// audit_log_others indexes have the same conditions, so the newest of each are found in them.
const (
	auditFailures = `action IN ('login.fail', 'token.refused')`
	auditOthers   = `action NOT IN ('login.fail', 'token.refused')`
)

func isAuditFailure(action string) bool { return action == "login.fail" || action == "token.refused" }

// AppendAudit fills ID, Count and LastAt, and At when it is zero. An entry identical to the newest
// one, within auditMergeWindow after it first happened, is counted in that one instead.
func (s *Store) AppendAudit(ctx context.Context, e *model.AuditEntry) error {
	if e.At.IsZero() {
		e.At = now()
	} else {
		e.At = e.At.UTC().Round(0)
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	var last model.AuditEntry
	var at, lastAt string
	err = tx.QueryRowContext(ctx,
		`SELECT id, at, last_at, count, action, target, detail, remote_ip, actor FROM audit_log ORDER BY id DESC LIMIT 1`).
		Scan(&last.ID, &at, &lastAt, &last.Count, &last.Action, &last.Target, &last.Detail, &last.RemoteIP, &last.Actor)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return err
	}
	if err == nil && last.Action == e.Action && last.Target == e.Target && last.Detail == e.Detail &&
		last.RemoteIP == e.RemoteIP && last.Actor == e.Actor {
		if last.At, err = parseTime(at); err != nil {
			return err
		}
		if last.LastAt, err = parseTime(lastAt); err != nil {
			return err
		}
		if since := e.At.Sub(last.At); since >= 0 && since < auditMergeWindow {
			if e.At.After(last.LastAt) {
				last.LastAt = e.At
			}
			if _, err := tx.ExecContext(ctx, `UPDATE audit_log SET count = count + 1, last_at = ? WHERE id = ?`,
				formatTime(last.LastAt), last.ID); err != nil {
				return err
			}
			if err := tx.Commit(); err != nil {
				return err
			}
			e.ID, e.At, e.LastAt, e.Count = last.ID, last.At, last.LastAt, last.Count+1
			return nil
		}
	}

	stamp := formatTime(e.At)
	res, err := tx.ExecContext(ctx,
		`INSERT INTO audit_log (at, last_at, action, target, detail, remote_ip, actor) VALUES (?, ?, ?, ?, ?, ?, ?)`,
		stamp, stamp, e.Action, e.Target, e.Detail, e.RemoteIP, e.Actor)
	if err != nil {
		return err
	}
	id, err := res.LastInsertId()
	if err != nil {
		return err
	}
	if err := s.capAudit(ctx, tx, e.Action, id); err != nil {
		return err
	}
	if err := tx.Commit(); err != nil {
		return err
	}
	e.ID, e.LastAt, e.Count = id, e.At, 1
	return nil
}

// capAudit keeps the newest entries of the kind just added as id: past the cap, the oldest go.
func (s *Store) capAudit(ctx context.Context, tx *sql.Tx, action string, id int64) error {
	kind, max := auditOthers, s.auditMaxRows
	if isAuditFailure(action) {
		kind, max = auditFailures, s.auditMaxFailures
	}
	// Ids only grow, so a kind whose oldest entry is fewer than max ids back has no more than max
	// entries; only a kind that may have more is counted, by walking its index.
	var oldest int64
	if err := tx.QueryRowContext(ctx, `SELECT id FROM audit_log WHERE `+kind+` ORDER BY id LIMIT 1`).Scan(&oldest); err != nil {
		return err
	}
	if id-oldest < int64(max) {
		return nil
	}
	return trimAudit(ctx, tx, kind, max)
}

// trimAudit deletes the entries of kind past the newest max.
func trimAudit(ctx context.Context, tx *sql.Tx, kind string, max int) error {
	_, err := tx.ExecContext(ctx,
		`DELETE FROM audit_log WHERE `+kind+` AND id <= (SELECT id FROM audit_log WHERE `+kind+` ORDER BY id DESC LIMIT 1 OFFSET ?)`,
		max)
	return err
}

// keepWithinCaps brings the audit log and the attack log within their caps. Open runs it, for a
// database from before the caps or one holding more than they allow; from then on every write
// keeps them there.
func (s *Store) keepWithinCaps(ctx context.Context) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	if err := trimAudit(ctx, tx, auditFailures, s.auditMaxFailures); err != nil {
		return err
	}
	if err := trimAudit(ctx, tx, auditOthers, s.auditMaxRows); err != nil {
		return err
	}
	if err := trimAttackers(ctx, tx, s.maxAttackers); err != nil {
		return err
	}
	return tx.Commit()
}

// ListAudit returns up to limit entries newest first, strictly older than beforeID
// (0 starts at the newest). Ordering by id, not At, keeps paging stable under clock skew.
func (s *Store) ListAudit(ctx context.Context, limit int, beforeID int64) ([]model.AuditEntry, error) {
	if limit <= 0 {
		return nil, fmt.Errorf("%w: audit limit %d", ErrInvalid, limit)
	}
	if beforeID <= 0 {
		beforeID = math.MaxInt64
	}
	rows, err := s.rdb.QueryContext(ctx,
		`SELECT id, at, last_at, count, action, target, detail, remote_ip, actor FROM audit_log WHERE id < ? ORDER BY id DESC LIMIT ?`,
		beforeID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []model.AuditEntry
	for rows.Next() {
		var e model.AuditEntry
		var at, lastAt string
		if err := rows.Scan(&e.ID, &at, &lastAt, &e.Count, &e.Action, &e.Target, &e.Detail, &e.RemoteIP, &e.Actor); err != nil {
			return nil, err
		}
		if e.At, err = parseTime(at); err != nil {
			return nil, err
		}
		if e.LastAt, err = parseTime(lastAt); err != nil {
			return nil, err
		}
		out = append(out, e)
	}
	return out, rows.Err()
}
