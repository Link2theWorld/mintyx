package store

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func validLoginKey(k *model.LoginKey) error {
	if k.Algorithm != model.LoginKeyEd25519 && k.Algorithm != model.LoginKeyP256 {
		return fmt.Errorf("%w: login key algorithm %q", ErrInvalid, k.Algorithm)
	}
	if k.Scope != model.TokenRead && k.Scope != model.TokenWrite {
		return fmt.Errorf("%w: login key scope %q", ErrInvalid, k.Scope)
	}
	return nil
}

func insertLoginKey(ctx context.Context, ex interface {
	ExecContext(context.Context, string, ...any) (sql.Result, error)
}, k *model.LoginKey, created time.Time) error {
	if err := validLoginKey(k); err != nil {
		return err
	}
	res, err := ex.ExecContext(ctx,
		`INSERT INTO login_keys (name, algorithm, hardware, scope, public_key, created_at) VALUES (?, ?, ?, ?, ?, ?)`,
		k.Name, string(k.Algorithm), k.Hardware, string(k.Scope), k.PublicKey, formatTime(created))
	if err != nil {
		return mapErr(err)
	}
	id, err := res.LastInsertId()
	if err != nil {
		return err
	}
	k.ID, k.CreatedAt = id, created
	return nil
}

// CreateLoginKey stores k and fills its ID and CreatedAt.
func (s *Store) CreateLoginKey(ctx context.Context, k *model.LoginKey) error {
	return insertLoginKey(ctx, s.db, k, now())
}

// ExchangeAPIToken stores keys and deletes token tokenID in one step: either the keys replace
// the token or nothing changes.
func (s *Store) ExchangeAPIToken(ctx context.Context, tokenID int64, keys []*model.LoginKey) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()
	if err := expectOneRow(tx.ExecContext(ctx, `DELETE FROM api_tokens WHERE id = ?`, tokenID)); err != nil {
		return err
	}
	created := now()
	for _, k := range keys {
		if err := insertLoginKey(ctx, tx, k, created); err != nil {
			return err
		}
	}
	if err := tx.Commit(); err != nil {
		for _, k := range keys {
			k.ID = 0
		}
		return err
	}
	return nil
}

const loginKeyCols = `id, name, algorithm, hardware, scope, public_key, created_at, last_used_at`

func scanLoginKey(row interface{ Scan(...any) error }) (model.LoginKey, error) {
	var k model.LoginKey
	var algorithm, scope, created string
	var used sql.NullString
	if err := row.Scan(&k.ID, &k.Name, &algorithm, &k.Hardware, &scope, &k.PublicKey, &created, &used); err != nil {
		return model.LoginKey{}, err
	}
	k.Algorithm, k.Scope = model.LoginKeyAlgorithm(algorithm), model.TokenScope(scope)
	var err error
	if k.CreatedAt, err = parseTime(created); err != nil {
		return model.LoginKey{}, err
	}
	if k.LastUsedAt, err = parseNullableTime(used); err != nil {
		return model.LoginKey{}, err
	}
	return k, nil
}

// LoginKeyByPublicKey finds the key whose public key is pub.
func (s *Store) LoginKeyByPublicKey(ctx context.Context, pub string) (model.LoginKey, error) {
	k, err := scanLoginKey(s.rdb.QueryRowContext(ctx, `SELECT `+loginKeyCols+` FROM login_keys WHERE public_key = ?`, pub))
	if errors.Is(err, sql.ErrNoRows) {
		return model.LoginKey{}, ErrNotFound
	}
	return k, err
}

// LoginKeyByID finds key id.
func (s *Store) LoginKeyByID(ctx context.Context, id int64) (model.LoginKey, error) {
	k, err := scanLoginKey(s.rdb.QueryRowContext(ctx, `SELECT `+loginKeyCols+` FROM login_keys WHERE id = ?`, id))
	if errors.Is(err, sql.ErrNoRows) {
		return model.LoginKey{}, ErrNotFound
	}
	return k, err
}

// ListLoginKeys returns every login key, oldest first.
func (s *Store) ListLoginKeys(ctx context.Context) ([]model.LoginKey, error) {
	rows, err := s.rdb.QueryContext(ctx, `SELECT `+loginKeyCols+` FROM login_keys ORDER BY id`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []model.LoginKey{}
	for rows.Next() {
		k, err := scanLoginKey(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, k)
	}
	return out, rows.Err()
}

func (s *Store) SetLoginKeyScope(ctx context.Context, id int64, scope model.TokenScope) error {
	if scope != model.TokenRead && scope != model.TokenWrite {
		return fmt.Errorf("%w: login key scope %q", ErrInvalid, scope)
	}
	return expectOneRow(s.db.ExecContext(ctx, `UPDATE login_keys SET scope = ? WHERE id = ?`, string(scope), id))
}

func (s *Store) DeleteLoginKey(ctx context.Context, id int64) error {
	return expectOneRow(s.db.ExecContext(ctx, `DELETE FROM login_keys WHERE id = ?`, id))
}

// DeleteLoginKeysAndSetSetting removes every login key and sets key to value in one
// transaction, and says how many keys there were: either both happen or neither does.
func (s *Store) DeleteLoginKeysAndSetSetting(ctx context.Context, key, value string) (int64, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer func() { _ = tx.Rollback() }()
	res, err := tx.ExecContext(ctx, `DELETE FROM login_keys`)
	if err != nil {
		return 0, err
	}
	n, err := res.RowsAffected()
	if err != nil {
		return 0, err
	}
	if _, err := tx.ExecContext(ctx,
		`INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value`,
		key, value); err != nil {
		return 0, err
	}
	if err := tx.Commit(); err != nil {
		return 0, err
	}
	return n, nil
}

// TouchLoginKey records that key id signed in at.
func (s *Store) TouchLoginKey(ctx context.Context, id int64, at time.Time) error {
	_, err := s.db.ExecContext(ctx, `UPDATE login_keys SET last_used_at = ? WHERE id = ?`, formatTime(at.UTC()), id)
	return err
}
