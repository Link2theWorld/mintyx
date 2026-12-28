package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"slices"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// The params column holds one of these JSON shapes; explicit tags keep the stored
// format stable if model field names change.
type realityJSON struct {
	PrivateKey  string   `json:"private_key"`
	PublicKey   string   `json:"public_key"`
	ShortIDs    []string `json:"short_ids"`
	ServerNames []string `json:"server_names"`
	Target      string   `json:"target"`
	TargetLine  int64    `json:"target_line,omitempty"`
}

type xhttpJSON struct {
	Path     string `json:"path"`
	Domain   string `json:"domain"`
	Security string `json:"security"`
	CertFile string `json:"cert_file"`
	KeyFile  string `json:"key_file"`
}

type hysteria2JSON struct {
	Domain       string `json:"domain"`
	CertFile     string `json:"cert_file"`
	KeyFile      string `json:"key_file"`
	ObfsPassword string `json:"obfs_password"`
	AutoCert     bool   `json:"auto_cert,omitempty"`
}

type naiveJSON struct {
	Domain    string `json:"domain"`
	CertFile  string `json:"cert_file"`
	KeyFile   string `json:"key_file"`
	Cover     string `json:"cover"`
	RelayPort int    `json:"relay_port"`
	AutoCert  bool   `json:"auto_cert,omitempty"`
}

type forwardJSON struct {
	Host    string   `json:"host"`
	Port    int      `json:"port"`
	Network string   `json:"network"`
	Sources []string `json:"sources"`
}

type shadowsocksJSON struct {
	Method   string `json:"method"`
	Key      string `json:"key"`
	MatchRTT bool   `json:"match_rtt,omitempty"`
}

// socksJSON is stored as {} for now; it is a struct so fields can be added later.
type socksJSON struct{}

func encodeParams(l *model.Line) (string, error) {
	set := 0
	for _, p := range []bool{l.Reality != nil, l.XHTTP != nil, l.Hysteria2 != nil, l.Naive != nil, l.Forward != nil,
		l.Shadowsocks != nil, l.SOCKS != nil} {
		if p {
			set++
		}
	}
	if set != 1 {
		return "", fmt.Errorf("%w: line must carry exactly one params block, has %d", ErrInvalid, set)
	}
	var v any
	switch {
	case l.Protocol == model.VLESSReality && l.Reality != nil:
		r := l.Reality
		v = realityJSON{r.PrivateKey, r.PublicKey, slices.Clone(r.ShortIDs), slices.Clone(r.ServerNames), r.Target, r.TargetLineID}
	case l.Protocol == model.VLESSXHTTP && l.XHTTP != nil:
		x := l.XHTTP
		v = xhttpJSON{x.Path, x.Domain, string(x.Security), x.CertFile, x.KeyFile}
	case l.Protocol == model.Hysteria2 && l.Hysteria2 != nil:
		h := l.Hysteria2
		v = hysteria2JSON{h.Domain, h.CertFile, h.KeyFile, h.ObfsPassword, h.AutoCert}
	case l.Protocol == model.Naive && l.Naive != nil:
		n := l.Naive
		v = naiveJSON{n.Domain, n.CertFile, n.KeyFile, n.Cover, n.RelayPort, n.AutoCert}
	case l.Protocol == model.Forward && l.Forward != nil:
		f := l.Forward
		sources := slices.Clone(f.Sources)
		if sources == nil {
			sources = []string{}
		}
		v = forwardJSON{f.Host, f.Port, string(f.Network), sources}
	case l.Protocol == model.Shadowsocks && l.Shadowsocks != nil:
		v = shadowsocksJSON{l.Shadowsocks.Method, l.Shadowsocks.Key, l.Shadowsocks.MatchRTT}
	case l.Protocol == model.SOCKS && l.SOCKS != nil:
		v = socksJSON{}
	default:
		return "", fmt.Errorf("%w: params do not match protocol %q", ErrInvalid, l.Protocol)
	}
	b, err := json.Marshal(v)
	return string(b), err
}

func decodeParams(l *model.Line, raw string) error {
	var err error
	switch l.Protocol {
	case model.VLESSReality:
		var r realityJSON
		if err = json.Unmarshal([]byte(raw), &r); err == nil {
			l.Reality = &model.RealityParams{PrivateKey: r.PrivateKey, PublicKey: r.PublicKey, ShortIDs: r.ShortIDs, ServerNames: r.ServerNames, Target: r.Target, TargetLineID: r.TargetLine}
		}
	case model.VLESSXHTTP:
		var x xhttpJSON
		if err = json.Unmarshal([]byte(raw), &x); err == nil {
			l.XHTTP = &model.XHTTPParams{Path: x.Path, Domain: x.Domain, Security: model.XHTTPSecurity(x.Security), CertFile: x.CertFile, KeyFile: x.KeyFile}
		}
	case model.Hysteria2:
		var h hysteria2JSON
		if err = json.Unmarshal([]byte(raw), &h); err == nil {
			l.Hysteria2 = &model.Hysteria2Params{Domain: h.Domain, CertFile: h.CertFile, KeyFile: h.KeyFile, ObfsPassword: h.ObfsPassword, AutoCert: h.AutoCert}
		}
	case model.Naive:
		var n naiveJSON
		if err = json.Unmarshal([]byte(raw), &n); err == nil {
			l.Naive = &model.NaiveParams{Domain: n.Domain, CertFile: n.CertFile, KeyFile: n.KeyFile, Cover: n.Cover, RelayPort: n.RelayPort, AutoCert: n.AutoCert}
		}
	case model.Forward:
		var f forwardJSON
		if err = json.Unmarshal([]byte(raw), &f); err == nil {
			l.Forward = &model.ForwardParams{Host: f.Host, Port: f.Port, Network: model.Network(f.Network), Sources: f.Sources}
		}
	case model.Shadowsocks:
		var s shadowsocksJSON
		if err = json.Unmarshal([]byte(raw), &s); err == nil {
			l.Shadowsocks = &model.ShadowsocksParams{Method: s.Method, Key: s.Key, MatchRTT: s.MatchRTT}
		}
	case model.SOCKS:
		var s socksJSON
		if err = json.Unmarshal([]byte(raw), &s); err == nil {
			l.SOCKS = &model.SOCKSParams{}
		}
	default:
		return fmt.Errorf("store: line %d has unknown protocol %q", l.ID, l.Protocol)
	}
	if err != nil {
		return fmt.Errorf("store: line %d params: %w", l.ID, err)
	}
	return nil
}

func (s *Store) CreateLine(ctx context.Context, l *model.Line) error {
	params, err := encodeParams(l)
	if err != nil {
		return err
	}
	created := now()
	res, err := s.db.ExecContext(ctx,
		`INSERT INTO lines (name, protocol, port, network, enabled, host, listen, params, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		l.Name, string(l.Protocol), l.Port, string(l.Network()), l.Enabled, l.Host, l.Listen, params, formatTime(created))
	if err != nil {
		return mapErr(err)
	}
	id, err := res.LastInsertId()
	if err != nil {
		return err
	}
	l.ID, l.CreatedAt = id, created
	return nil
}

// UpdateLine rewrites every field except ID, CreatedAt and ExitID (see SetRouting).
func (s *Store) UpdateLine(ctx context.Context, l *model.Line) error {
	params, err := encodeParams(l)
	if err != nil {
		return err
	}
	return expectOneRow(s.db.ExecContext(ctx,
		`UPDATE lines SET name = ?, protocol = ?, port = ?, network = ?, enabled = ?, host = ?, listen = ?, params = ? WHERE id = ?`,
		l.Name, string(l.Protocol), l.Port, string(l.Network()), l.Enabled, l.Host, l.Listen, params, l.ID))
}

func (s *Store) DeleteLine(ctx context.Context, id int64) error {
	return expectOneRow(s.db.ExecContext(ctx, `DELETE FROM lines WHERE id = ?`, id))
}

// lineCols includes exit_id, which only SetRouting writes; UpdateLine leaves it alone.
const lineCols = `id, name, protocol, port, enabled, host, listen, params, created_at, exit_id`

func scanLine(row interface{ Scan(...any) error }) (model.Line, error) {
	var l model.Line
	var proto, params, created string
	var exitID sql.NullInt64
	if err := row.Scan(&l.ID, &l.Name, &proto, &l.Port, &l.Enabled, &l.Host, &l.Listen, &params, &created, &exitID); err != nil {
		return model.Line{}, err
	}
	l.ExitID = exitID.Int64
	l.Protocol = model.Protocol(proto)
	var err error
	if l.CreatedAt, err = parseTime(created); err != nil {
		return model.Line{}, err
	}
	if err := decodeParams(&l, params); err != nil {
		return model.Line{}, err
	}
	return l, nil
}

func (s *Store) GetLine(ctx context.Context, id int64) (model.Line, error) {
	l, err := scanLine(s.rdb.QueryRowContext(ctx, `SELECT `+lineCols+` FROM lines WHERE id = ?`, id))
	if errors.Is(err, sql.ErrNoRows) {
		return model.Line{}, ErrNotFound
	}
	return l, err
}

func (s *Store) ListLines(ctx context.Context) ([]model.Line, error) {
	rows, err := s.rdb.QueryContext(ctx, `SELECT `+lineCols+` FROM lines ORDER BY id`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []model.Line
	for rows.Next() {
		l, err := scanLine(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, l)
	}
	return out, rows.Err()
}
