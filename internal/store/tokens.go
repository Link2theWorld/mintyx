package store

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// CreateAPIToken stores t, whose Hash must be set; it fills ID and CreatedAt.
func (s *Store) CreateAPIToken(ctx context.Context, t *model.APIToken) error {
	if t.Scope != model.TokenRead && t.Scope != model.TokenWrite {
		return fmt.Errorf("%w: token scope %q", ErrInvalid, t.Scope)
	}
	created := now()
	res, err := s.db.ExecContext(ctx, `INSERT INTO api_tokens (name, hash, scope, pairing, created_at) VALUES (?, ?, ?, ?, ?)`,
		t.Name, t.Hash, string(t.Scope), t.Pairing, formatTime(created))
	if err != nil {
		return mapErr(err)
	}
	id, err := res.LastInsertId()
	if err != nil {
		return err
	}
	t.ID, t.CreatedAt = id, created
	return nil
}

const tokenCols = `id, name, hash, scope, pairing, created_at, last_used_at`

func scanToken(row interface{ Scan(...any) error }) (model.APIToken, error) {
	var t model.APIToken
	var scope, created string
	var used sql.NullString
	if err := row.Scan(&t.ID, &t.Name, &t.Hash, &scope, &t.Pairing, &created, &used); err != nil {
		return model.APIToken{}, err
	}
	t.Scope = model.TokenScope(scope)
	var err error
	if t.CreatedAt, err = parseTime(created); err != nil {
		return model.APIToken{}, err
	}
	if t.LastUsedAt, err = parseNullableTime(used); err != nil {
		return model.APIToken{}, err
	}
	return t, nil
}

// APITokenByHash finds the token whose hash is hash.
func (s *Store) APITokenByHash(ctx context.Context, hash string) (model.APIToken, error) {
	t, err := scanToken(s.rdb.QueryRowContext(ctx, `SELECT `+tokenCols+` FROM api_tokens WHERE hash = ?`, hash))
	if errors.Is(err, sql.ErrNoRows) {
		return model.APIToken{}, ErrNotFound
	}
	return t, err
}

// ListAPITokens returns every token, oldest first.
func (s *Store) ListAPITokens(ctx context.Context) ([]model.APIToken, error) {
	rows, err := s.rdb.QueryContext(ctx, `SELECT `+tokenCols+` FROM api_tokens ORDER BY id`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []model.APIToken{}
	for rows.Next() {
		t, err := scanToken(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, t)
	}
	return out, rows.Err()
}

func (s *Store) DeleteAPIToken(ctx context.Context, id int64) error {
	return expectOneRow(s.db.ExecContext(ctx, `DELETE FROM api_tokens WHERE id = ?`, id))
}

// TouchAPIToken records that token id was used at.
func (s *Store) TouchAPIToken(ctx context.Context, id int64, at time.Time) error {
	_, err := s.db.ExecContext(ctx, `UPDATE api_tokens SET last_used_at = ? WHERE id = ?`, formatTime(at.UTC()), id)
	return err
}
