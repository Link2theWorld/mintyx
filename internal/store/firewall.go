package store

import (
	"context"
	"database/sql"
	"errors"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// AddFirewallRule records that the panel let port/network in through backend's firewall.
func (s *Store) AddFirewallRule(ctx context.Context, port int, network model.Network, backend string) error {
	_, err := s.db.ExecContext(ctx,
		`INSERT INTO firewall_rules (port, network, backend) VALUES (?, ?, ?) ON CONFLICT (port, network) DO UPDATE SET backend = excluded.backend`,
		port, string(network), backend)
	return mapErr(err)
}

// FirewallRule is the backend the panel let port/network in through, if it did.
func (s *Store) FirewallRule(ctx context.Context, port int, network model.Network) (backend string, found bool, err error) {
	err = s.rdb.QueryRowContext(ctx, `SELECT backend FROM firewall_rules WHERE port = ? AND network = ?`, port, string(network)).Scan(&backend)
	if errors.Is(err, sql.ErrNoRows) {
		return "", false, nil
	}
	return backend, err == nil, err
}

// DeleteFirewallRule forgets port/network; one already gone is not an error.
func (s *Store) DeleteFirewallRule(ctx context.Context, port int, network model.Network) error {
	_, err := s.db.ExecContext(ctx, `DELETE FROM firewall_rules WHERE port = ? AND network = ?`, port, string(network))
	return err
}
