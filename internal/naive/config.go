// Package naive turns Naive lines into a config for Caddy with the forwardproxy plugin, which
// serves NaiveProxy where Xray cannot. Caddy only terminates the tunnels: each visitor's traffic
// goes on to Xray over loopback SOCKS, so counting, quotas and exits stay in one place.
package naive

import (
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net"
	"net/url"
	"sort"
	"strconv"
	"strings"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// Options carries what the config needs besides lines and clients.
type Options struct {
	// StorageDir is where Caddy keeps its state; it is set so Caddy writes nothing outside the
	// panel's data directory.
	StorageDir string
	// AdminSocket, when set, is the unix socket Caddy's admin API listens on, for Reload. Empty
	// turns the admin API off, and a changed config then needs a restart.
	AdminSocket string
}

// LineError reports a line whose fields cannot form a Caddy server.
type LineError struct {
	LineID  int64
	Field   string
	Problem string
}

func (e *LineError) Error() string {
	return fmt.Sprintf("line %d: %s: %s", e.LineID, e.Field, e.Problem)
}

// ServerName is the Caddy server (and certificate tag) of a line; it matches Xray's inbound tag.
func ServerName(lineID int64) string { return "line-" + strconv.FormatInt(lineID, 10) }

// Needed says whether any enabled line is served by Caddy.
func Needed(lines []model.Line) bool {
	for _, l := range lines {
		if l.Enabled && l.Protocol == model.Naive {
			return true
		}
	}
	return false
}

type obj = map[string]any

// proxyHandler is forwardproxy's http.handlers.forward_proxy. A struct rather than a map so
// encoding/json writes AuthCredentials as the module expects: base64 of the bytes, which are
// themselves the base64 "user:password" a client sends in Proxy-Authorization.
type proxyHandler struct {
	Handler         string   `json:"handler"`
	AuthCredentials [][]byte `json:"auth_credentials"`
	ProbeResistance obj      `json:"probe_resistance"`
	HideIP          bool     `json:"hide_ip"`
	HideVia         bool     `json:"hide_via"`
	Upstream        string   `json:"upstream"`
}

// BuildConfig returns Caddy's JSON config for the enabled Naive lines and clients. Output is
// deterministic: lines and clients are ordered by ID and objects are maps or structs.
//
// Every line is one Caddy server whose first route chains one forward_proxy handler per
// visitor. A handler that does not recognise the request's credentials passes it on, thanks
// to probe_resistance, so a visitor reaches their own handler and anyone else falls through
// to the cover site, or to Caddy's empty answer, and never learns there is a proxy. The cover's
// answers lose what a CDN in front of it adds (see CDNHeaders) and say they come from Caddy.
//
// Only CONNECT reaches the proxies. For any other request forwardproxy writes its upstream's
// credentials into Proxy-Authorization and sends the request on to the destination, which over
// the SOCKS relay would hand the visitor's password to the website. NaiveProxy clients only
// ever CONNECT; other requests get the cover site, whose proxy drops that header.
func BuildConfig(lines []model.Line, clients []model.Client, opt Options) ([]byte, error) {
	if opt.StorageDir == "" {
		return nil, fmt.Errorf("naive: StorageDir is required")
	}
	var naive []model.Line
	for _, l := range lines {
		if l.Enabled && l.Protocol == model.Naive {
			naive = append(naive, l)
		}
	}
	sort.Slice(naive, func(i, j int) bool { return naive[i].ID < naive[j].ID })
	var active []model.Client
	for _, c := range clients {
		if c.Enabled() {
			active = append(active, c)
		}
	}
	sort.Slice(active, func(i, j int) bool { return active[i].ID < active[j].ID })

	servers := obj{}
	certs := []any{}
	for _, l := range naive {
		p := l.Naive
		bad := func(field, problem string) error {
			return &LineError{LineID: l.ID, Field: "Naive." + field, Problem: problem}
		}
		switch {
		case p == nil:
			return nil, &LineError{LineID: l.ID, Field: "Naive", Problem: "missing for protocol naive"}
		case l.Port < 1 || l.Port > 65535:
			return nil, &LineError{LineID: l.ID, Field: "Port", Problem: fmt.Sprintf("%d is not a port number", l.Port)}
		case p.RelayPort < 1 || p.RelayPort > 65535:
			return nil, bad("RelayPort", fmt.Sprintf("%d is not a port number", p.RelayPort))
		case p.CertFile == "":
			return nil, bad("CertFile", "empty")
		case p.KeyFile == "":
			return nil, bad("KeyFile", "empty")
		}
		name := ServerName(l.ID)
		proxies := make([]any, 0, len(active))
		for _, c := range active {
			if !c.OnLine(l.ID) {
				continue
			}
			if c.Secret == "" {
				return nil, fmt.Errorf("client %d: Secret: empty", c.ID)
			}
			user := c.StatsTag()
			cred := base64.StdEncoding.EncodeToString([]byte(user + ":" + c.Secret))
			upstream := url.URL{Scheme: "socks5", User: url.UserPassword(user, c.Secret),
				Host: net.JoinHostPort("127.0.0.1", strconv.Itoa(p.RelayPort))}
			proxies = append(proxies, proxyHandler{
				Handler:         "forward_proxy",
				AuthCredentials: [][]byte{[]byte(cred)},
				ProbeResistance: obj{},
				HideIP:          true,
				HideVia:         true,
				Upstream:        upstream.String(),
			})
		}
		routes := []any{}
		if len(proxies) > 0 {
			routes = append(routes, obj{"match": []any{obj{"method": []string{"CONNECT"}}}, "handle": proxies})
		}
		if p.Cover != "" {
			cover, err := coverHandler(p.Cover)
			if err != nil {
				return nil, bad("Cover", err.Error())
			}
			routes = append(routes, obj{"handle": []any{coverHeaders(), cover}})
		}
		servers[name] = obj{
			// A line a REALITY line fronts takes only what REALITY hands it, on loopback.
			"listen": []string{net.JoinHostPort(model.NaiveListen(lines, l), strconv.Itoa(l.Port))},
			// HTTP/3 would also take the port on UDP, where a Hysteria2 line may be listening.
			"protocols": []string{"h1", "h2"},
			// The certificate is the admin's; Caddy must not ask a CA for one or open port 80.
			"automatic_https":         obj{"disable": true},
			"tls_connection_policies": []any{obj{"certificate_selection": obj{"any_tag": []string{name}}}},
			"routes":                  routes,
		}
		certs = append(certs, obj{"certificate": p.CertFile, "key": p.KeyFile, "tags": []string{name}})
	}

	// The admin API never goes on TCP: localhost:2019, its default, is where a Caddy installed
	// from the Apps page listens, and any local program could reach it there.
	admin := obj{"disabled": true, "config": obj{"persist": false}}
	if opt.AdminSocket != "" {
		admin = obj{"listen": "unix/" + opt.AdminSocket, "config": obj{"persist": false}}
	}
	cfg := obj{
		"admin":   admin,
		"storage": obj{"module": "file_system", "root": opt.StorageDir},
		"apps": obj{
			"http": obj{"servers": servers},
			"tls":  obj{"certificates": obj{"load_files": certs}},
		},
	}
	return json.MarshalIndent(cfg, "", "  ")
}

// coverHandler reverse-proxies to an https:// site, so a visitor who is not one of ours sees
// that site under this line's domain. coverHeaders goes in front of it.
func coverHandler(cover string) (obj, error) {
	host, err := CoverHost(cover)
	if err != nil {
		return nil, err
	}
	return obj{
		"handler":   "reverse_proxy",
		"upstreams": []any{obj{"dial": net.JoinHostPort(host, "443")}},
		"transport": obj{"protocol": "http", "tls": obj{"server_name": host}},
		"headers":   obj{"request": obj{"set": obj{"Host": []string{host}}}},
	}, nil
}

// CoverHost checks a cover site address and returns its host name. It takes "https://host",
// with an optional trailing slash, or a bare host name.
func CoverHost(cover string) (string, error) {
	s := strings.TrimSuffix(strings.TrimSpace(cover), "/")
	if rest, ok := strings.CutPrefix(s, "https://"); ok {
		s = rest
	} else if strings.Contains(s, "://") {
		return "", fmt.Errorf("%q must be an https:// address", cover)
	}
	if s == "" || strings.ContainsAny(s, "/?#@:[] \t") || net.ParseIP(s) != nil {
		return "", fmt.Errorf("%q must be https:// and a host name, with no port or path", cover)
	}
	host := strings.ToLower(strings.TrimSuffix(s, "."))
	if !hostName(host) {
		return "", fmt.Errorf("%q is not a valid host name", cover)
	}
	return host, nil
}

// hostName says whether s is a DNS name of at least two labels, each 1-63 letters, digits or
// inner hyphens.
func hostName(s string) bool {
	labels := strings.Split(s, ".")
	if len(s) > 253 || len(labels) < 2 {
		return false
	}
	for _, l := range labels {
		if l == "" || len(l) > 63 || l[0] == '-' || l[len(l)-1] == '-' {
			return false
		}
		for _, r := range l {
			if !(r >= 'a' && r <= 'z' || r >= '0' && r <= '9' || r == '-') {
				return false
			}
		}
	}
	return true
}
