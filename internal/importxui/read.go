// Package importxui turns a 3x-ui database (x-ui.db) into Mintyx lines, visitors, exits and
// rules, keeping every credential as it was so devices set up from 3x-ui connect unchanged.
//
// It reads the user's own database by its table, column and JSON field names, and nothing of
// 3x-ui beyond that (see CLAUDE.md); Mintyx's own model keeps its own names. Anything it cannot
// carry over is listed in the plan's notes, never dropped silently.
package importxui

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"io/fs"
	"net/url"
	"os"
	"strconv"
	"strings"

	_ "modernc.org/sqlite" // the database/sql driver
)

// source is what is read from x-ui.db.
type source struct {
	inbounds []inbound
	// traffic is each client's usage, by email.
	traffic map[string]usage
	// template is the Xray template the panel keeps in its settings ("" when it keeps none),
	// which holds the outbounds and routing rules.
	template string
}

type inbound struct {
	id       int64
	remark   string
	enable   bool
	listen   string
	port     int
	protocol string
	settings string
	stream   string
	tag      string
}

type usage struct{ up, down int64 }

// read opens x-ui.db read-only and reads what the import needs. Columns are found by name, so a
// version that adds or reorders them still reads.
func read(ctx context.Context, path string) (source, error) {
	var src source
	if _, err := os.Stat(path); errors.Is(err, fs.ErrNotExist) {
		return src, fmt.Errorf("there is no database at %s; pass -db with the path of x-ui.db", path)
	} else if err != nil {
		return src, err
	}
	u := url.URL{Scheme: "file", Path: path, RawQuery: "mode=ro"}
	db, err := sql.Open("sqlite", u.String())
	if err != nil {
		return src, err
	}
	defer db.Close()

	rows, err := readTable(ctx, db, "inbounds")
	if err != nil {
		return src, err
	}
	for _, r := range rows {
		src.inbounds = append(src.inbounds, inbound{
			id: r.int("id"), remark: r.str("remark"), enable: r.int("enable") != 0, listen: r.str("listen"),
			port: int(r.int("port")), protocol: r.str("protocol"), settings: r.str("settings"),
			stream: r.str("stream_settings"), tag: r.str("tag"),
		})
	}
	src.traffic = map[string]usage{}
	if rows, err = readTable(ctx, db, "client_traffics"); err != nil {
		return src, err
	}
	for _, r := range rows {
		if email := r.str("email"); email != "" {
			t := src.traffic[email]
			t.up += r.int("up")
			t.down += r.int("down")
			src.traffic[email] = t
		}
	}
	if rows, err = readTable(ctx, db, "settings"); err != nil {
		return src, err
	}
	for _, r := range rows {
		if r.str("key") == "xrayTemplateConfig" {
			src.template = r.str("value")
		}
	}
	return src, nil
}

type row map[string]any

// readTable reads a whole table, each row keyed by lower-case column name. table is always one
// of the constant names above.
func readTable(ctx context.Context, db *sql.DB, table string) ([]row, error) {
	rows, err := db.QueryContext(ctx, "SELECT * FROM "+table)
	if err != nil {
		if strings.Contains(err.Error(), "no such table") {
			return nil, fmt.Errorf("the database has no %s table; is it a 3x-ui x-ui.db?", table)
		}
		if strings.Contains(err.Error(), "not a database") {
			return nil, errors.New("the file is not an SQLite database; pass -db with the path of x-ui.db")
		}
		return nil, err
	}
	defer rows.Close()
	cols, err := rows.Columns()
	if err != nil {
		return nil, err
	}
	var out []row
	for rows.Next() {
		vals := make([]any, len(cols))
		ptrs := make([]any, len(cols))
		for i := range vals {
			ptrs[i] = &vals[i]
		}
		if err := rows.Scan(ptrs...); err != nil {
			return nil, err
		}
		r := row{}
		for i, c := range cols {
			r[strings.ToLower(c)] = vals[i]
		}
		out = append(out, r)
	}
	return out, rows.Err()
}

func (r row) str(col string) string {
	switch v := r[col].(type) {
	case string:
		return v
	case []byte:
		return string(v)
	case int64:
		return strconv.FormatInt(v, 10)
	case float64:
		return strconv.FormatFloat(v, 'f', -1, 64)
	}
	return ""
}

func (r row) int(col string) int64 {
	switch v := r[col].(type) {
	case int64:
		return v
	case float64:
		return int64(v)
	case bool:
		if v {
			return 1
		}
	case string, []byte:
		n, _ := strconv.ParseFloat(strings.TrimSpace(r.str(col)), 64)
		return int64(n)
	}
	return 0
}
