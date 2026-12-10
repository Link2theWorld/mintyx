package store

import (
	"context"
	"fmt"
)

// migrations are append-only: entry i moves the schema from version i to i+1.
var migrations = []string{
	`
CREATE TABLE lines (
	id         INTEGER PRIMARY KEY AUTOINCREMENT,
	name       TEXT    NOT NULL,
	protocol   TEXT    NOT NULL,
	port       INTEGER NOT NULL UNIQUE,
	enabled    INTEGER NOT NULL,
	host       TEXT    NOT NULL,
	params     TEXT    NOT NULL,
	created_at TEXT    NOT NULL
);
CREATE TABLE clients (
	id          INTEGER PRIMARY KEY AUTOINCREMENT,
	name        TEXT    NOT NULL UNIQUE,
	secret      TEXT    NOT NULL UNIQUE,
	sub_token   TEXT    NOT NULL UNIQUE,
	disabled    TEXT    NOT NULL DEFAULT '',
	quota_bytes INTEGER NOT NULL DEFAULT 0,
	expires_at  TEXT,
	used_up     INTEGER NOT NULL DEFAULT 0,
	used_down   INTEGER NOT NULL DEFAULT 0,
	created_at  TEXT    NOT NULL
);
CREATE TABLE audit_log (
	id        INTEGER PRIMARY KEY AUTOINCREMENT,
	at        TEXT NOT NULL,
	action    TEXT NOT NULL,
	target    TEXT NOT NULL,
	detail    TEXT NOT NULL,
	remote_ip TEXT NOT NULL
);
CREATE TABLE settings (
	key   TEXT PRIMARY KEY,
	value TEXT NOT NULL
);
`,
	`
CREATE TABLE attackers (
	ip          TEXT PRIMARY KEY,
	first_at    TEXT    NOT NULL,
	last_at     TEXT    NOT NULL,
	hits        INTEGER NOT NULL,
	trusted     INTEGER NOT NULL DEFAULT 0,
	whois_at    TEXT    NOT NULL DEFAULT '',
	whois_error TEXT    NOT NULL DEFAULT '',
	country     TEXT    NOT NULL DEFAULT '',
	network     TEXT    NOT NULL DEFAULT '',
	net_range   TEXT    NOT NULL DEFAULT '',
	abuse_email TEXT    NOT NULL DEFAULT '',
	registry    TEXT    NOT NULL DEFAULT ''
) WITHOUT ROWID;
CREATE INDEX attackers_last_at ON attackers (last_at);
CREATE TABLE attacker_kinds (
	ip       TEXT    NOT NULL REFERENCES attackers (ip) ON DELETE CASCADE,
	kind     TEXT    NOT NULL,
	hits     INTEGER NOT NULL,
	first_at TEXT    NOT NULL,
	last_at  TEXT    NOT NULL,
	samples  TEXT    NOT NULL,
	PRIMARY KEY (ip, kind)
) WITHOUT ROWID;
CREATE TABLE attack_daily (
	day  TEXT    NOT NULL,
	kind TEXT    NOT NULL,
	hits INTEGER NOT NULL,
	PRIMARY KEY (day, kind)
) WITHOUT ROWID;
`,
	`
ALTER TABLE clients ADD COLUMN quota_reset_day INTEGER NOT NULL DEFAULT 0;
ALTER TABLE clients ADD COLUMN cycle_start TEXT;
`,
	`
CREATE TABLE exits (
	id         INTEGER PRIMARY KEY AUTOINCREMENT,
	name       TEXT    NOT NULL UNIQUE,
	region     TEXT    NOT NULL DEFAULT '',
	protocol   TEXT    NOT NULL,
	params     TEXT    NOT NULL,
	next_id    INTEGER REFERENCES exits(id) ON DELETE SET NULL,
	created_at TEXT    NOT NULL,
	CHECK (next_id IS NULL OR next_id <> id)
);
ALTER TABLE lines ADD COLUMN exit_id INTEGER REFERENCES exits(id) ON DELETE SET NULL;
`,
	// A port number is unique per transport only: REALITY on 443/tcp and Hysteria2 on 443/udp
	// coexist. SQLite cannot drop a column's UNIQUE, so the table is rebuilt; its AUTOINCREMENT
	// counter moves along, so a deleted line's ID is never handed out again.
	`
CREATE TABLE lines_new (
	id         INTEGER PRIMARY KEY AUTOINCREMENT,
	name       TEXT    NOT NULL,
	protocol   TEXT    NOT NULL,
	port       INTEGER NOT NULL,
	network    TEXT    NOT NULL,
	enabled    INTEGER NOT NULL,
	host       TEXT    NOT NULL,
	params     TEXT    NOT NULL,
	created_at TEXT    NOT NULL,
	exit_id    INTEGER REFERENCES exits(id) ON DELETE SET NULL,
	UNIQUE (port, network)
);
INSERT INTO lines_new (id, name, protocol, port, network, enabled, host, params, created_at, exit_id)
	SELECT id, name, protocol, port, CASE protocol WHEN 'hysteria2' THEN 'udp' ELSE 'tcp' END,
	       enabled, host, params, created_at, exit_id
	FROM lines;
DELETE FROM sqlite_sequence WHERE name = 'lines_new';
UPDATE sqlite_sequence SET name = 'lines_new' WHERE name = 'lines';
DROP TABLE lines;
ALTER TABLE lines_new RENAME TO lines;
`,
	// Lines from other servers merged into a visitor's subscription.
	`
CREATE TABLE remote_lines (
	id         INTEGER PRIMARY KEY AUTOINCREMENT,
	client_id  INTEGER NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
	name       TEXT    NOT NULL,
	protocol   TEXT    NOT NULL,
	params     TEXT    NOT NULL,
	created_at TEXT    NOT NULL
);
CREATE INDEX remote_lines_client ON remote_lines (client_id);
`,
	// Visitors' own exits and the rules table. A rule limited to some visitors or lines lists
	// them in rule_clients and rule_lines; any_client/any_line tell "every one" apart from a list
	// that deleting its last member emptied, which matches no one. Rebuilding clients or lines
	// later would cascade into these lists unless foreign keys are off for the rebuild.
	`
ALTER TABLE clients ADD COLUMN exit_id INTEGER REFERENCES exits(id) ON DELETE SET NULL;
CREATE TABLE rules (
	id         INTEGER PRIMARY KEY AUTOINCREMENT,
	position   INTEGER NOT NULL,
	name       TEXT    NOT NULL,
	enabled    INTEGER NOT NULL,
	any_client INTEGER NOT NULL,
	any_line   INTEGER NOT NULL,
	match      TEXT    NOT NULL,
	action     TEXT    NOT NULL,
	exit_id    INTEGER REFERENCES exits(id) ON DELETE SET NULL,
	created_at TEXT    NOT NULL
);
CREATE TABLE rule_clients (
	rule_id   INTEGER NOT NULL REFERENCES rules(id) ON DELETE CASCADE,
	client_id INTEGER NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
	PRIMARY KEY (rule_id, client_id)
) WITHOUT ROWID;
CREATE INDEX rule_clients_client ON rule_clients (client_id);
CREATE TABLE rule_lines (
	rule_id INTEGER NOT NULL REFERENCES rules(id) ON DELETE CASCADE,
	line_id INTEGER NOT NULL REFERENCES lines(id) ON DELETE CASCADE,
	PRIMARY KEY (rule_id, line_id)
) WITHOUT ROWID;
CREATE INDEX rule_lines_line ON rule_lines (line_id);
`,
	// A visitor's own Hysteria2 password, unique when set; a REALITY line's short IDs and server
	// names become lists, each existing value a list of one.
	`
ALTER TABLE clients ADD COLUMN hy2_secret TEXT NOT NULL DEFAULT '';
CREATE UNIQUE INDEX clients_hy2_secret ON clients (hy2_secret) WHERE hy2_secret <> '';
UPDATE lines SET params = json_set(json_remove(params, '$.short_id', '$.server_name'),
	'$.short_ids', json_array(json_extract(params, '$.short_id')),
	'$.server_names', json_array(json_extract(params, '$.server_name')))
WHERE protocol = 'vless-reality';
`,
	// A line may bind one address instead of all of them; a visitor may be kept to some lines.
	// all_lines = 1 is every line, as before; otherwise client_lines lists them, and a visitor
	// whose lines were all deleted is on none.
	`
ALTER TABLE lines ADD COLUMN listen TEXT NOT NULL DEFAULT '';
ALTER TABLE clients ADD COLUMN all_lines INTEGER NOT NULL DEFAULT 1;
CREATE TABLE client_lines (
	client_id INTEGER NOT NULL REFERENCES clients(id) ON DELETE CASCADE,
	line_id   INTEGER NOT NULL REFERENCES lines(id) ON DELETE CASCADE,
	PRIMARY KEY (client_id, line_id)
) WITHOUT ROWID;
CREATE INDEX client_lines_line ON client_lines (line_id);
`,
	// API tokens for scripts, kept as SHA-256 hashes, and who made each audited change: "" for
	// the admin's browser session, otherwise the token.
	`
CREATE TABLE api_tokens (
	id           INTEGER PRIMARY KEY AUTOINCREMENT,
	name         TEXT NOT NULL,
	hash         TEXT NOT NULL UNIQUE,
	scope        TEXT NOT NULL CHECK (scope IN ('read', 'write')),
	created_at   TEXT NOT NULL,
	last_used_at TEXT
);
ALTER TABLE audit_log ADD COLUMN actor TEXT NOT NULL DEFAULT '';
`,
	// Host firewall rules the panel added for its lines, so it takes back only its own. Two lines
	// never share a port of one network, so the port names the rule.
	`
CREATE TABLE firewall_rules (
	port    INTEGER NOT NULL,
	network TEXT    NOT NULL CHECK (network IN ('tcp', 'udp')),
	backend TEXT    NOT NULL,
	PRIMARY KEY (port, network)
);
`,
	// TCP options for dialling an exit, as JSON; '' for none.
	`
ALTER TABLE exits ADD COLUMN sockopt TEXT NOT NULL DEFAULT '';
`,
	// Keys that sign the admin in from a device, kept as public keys.
	`
CREATE TABLE login_keys (
	id           INTEGER PRIMARY KEY AUTOINCREMENT,
	name         TEXT    NOT NULL,
	algorithm    TEXT    NOT NULL CHECK (algorithm IN ('ed25519', 'p256')),
	hardware     INTEGER NOT NULL,
	scope        TEXT    NOT NULL CHECK (scope IN ('read', 'write')),
	public_key   TEXT    NOT NULL UNIQUE,
	created_at   TEXT    NOT NULL,
	last_used_at TEXT
);
`,
	// Pairing tokens, the only ones that can be exchanged for login keys, are those that paired
	// a device. Of the tokens made before, these are the CLI's, by who the audit log says made
	// the last token of the name, and the read-write tokens named "Myntra" or "Myntra <n>",
	// n from 2: the names the settings page's Myntra card and Myntra's "connect another
	// device" give the tokens they make in a session, logged with no actor. POST /api/tokens
	// keeps to the same names (panel.myntraTokenName) when "pairing" is left out.
	`
ALTER TABLE api_tokens ADD COLUMN pairing INTEGER NOT NULL DEFAULT 0;
UPDATE api_tokens SET pairing = 1 WHERE (
	SELECT actor FROM audit_log WHERE action = 'token.create' AND target = api_tokens.name ORDER BY id DESC LIMIT 1
) = 'cli' OR (scope = 'write' AND (
	name = 'Myntra'
	OR (name GLOB 'Myntra [1-9]*' AND substr(name, 8) NOT GLOB '*[^0-9]*' AND name <> 'Myntra 1')
));
`,
	// When a traffic collection last found a visitor carrying traffic. NULL until one does,
	// which is where every visitor from before starts.
	`
ALTER TABLE clients ADD COLUMN last_active_at TEXT;
`,
	// An entry repeated in a row is stored once with how many times and when last. The indexes
	// find the newest entries of each kind the log keeps a number of: failed sign-ins and refused
	// calls, and everything else.
	`
ALTER TABLE audit_log ADD COLUMN count INTEGER NOT NULL DEFAULT 1;
ALTER TABLE audit_log ADD COLUMN last_at TEXT NOT NULL DEFAULT '';
UPDATE audit_log SET last_at = at;
CREATE INDEX audit_log_failures ON audit_log (id) WHERE action IN ('login.fail', 'token.refused');
CREATE INDEX audit_log_others ON audit_log (id) WHERE action NOT IN ('login.fail', 'token.refused');
`,
	// The default traffic policy no longer blocks mainland China. A panel already in use that
	// never saved its policy keeps the one it ran with, which did; a new database, with no
	// settings and no lines yet, starts on the new default.
	`
INSERT INTO settings (key, value)
SELECT 'traffic.policy', '{"blockChina":true,"blockBitTorrent":true,"blockIPv6":true,"ipv4Only":true,"dnsServers":["https+local://1.1.1.1/dns-query","https+local://8.8.8.8/dns-query"]}'
WHERE NOT EXISTS (SELECT 1 FROM settings WHERE key = 'traffic.policy')
AND (EXISTS (SELECT 1 FROM settings) OR EXISTS (SELECT 1 FROM lines));
`,
}

func (s *Store) migrate(ctx context.Context) error {
	if _, err := s.db.ExecContext(ctx, `CREATE TABLE IF NOT EXISTS schema_version (version INTEGER NOT NULL)`); err != nil {
		return fmt.Errorf("store: create schema_version: %w", err)
	}
	for {
		done, err := s.migrateOne(ctx)
		if err != nil {
			return err
		}
		if done {
			return nil
		}
	}
}

// migrateOne applies the next pending migration, re-reading the version inside
// the write transaction so two processes opening the same file cannot both apply it.
func (s *Store) migrateOne(ctx context.Context) (done bool, err error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return false, fmt.Errorf("store: migrate: %w", err)
	}
	defer func() { _ = tx.Rollback() }()

	var version, rows int
	if err := tx.QueryRowContext(ctx, `SELECT COALESCE(MAX(version), 0), COUNT(*) FROM schema_version`).Scan(&version, &rows); err != nil {
		return false, fmt.Errorf("store: read schema version: %w", err)
	}
	switch {
	case version > len(migrations):
		return false, fmt.Errorf("%w: database at %d, build knows %d", ErrSchemaTooNew, version, len(migrations))
	case version == len(migrations):
		return true, nil
	}
	if _, err := tx.ExecContext(ctx, migrations[version]); err != nil {
		return false, fmt.Errorf("store: migration %d: %w", version+1, err)
	}
	if rows == 0 {
		_, err = tx.ExecContext(ctx, `INSERT INTO schema_version (version) VALUES (?)`, version+1)
	} else {
		_, err = tx.ExecContext(ctx, `UPDATE schema_version SET version = ?`, version+1)
	}
	if err != nil {
		return false, fmt.Errorf("store: record schema version: %w", err)
	}
	if err := tx.Commit(); err != nil {
		return false, fmt.Errorf("store: commit migration %d: %w", version+1, err)
	}
	return false, nil
}
