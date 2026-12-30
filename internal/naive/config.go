// Package naive turns Naive lines into a config for Caddy with the forwardproxy plugin, which
// serves NaiveProxy where Xray cannot. Caddy only terminates the tunnels: each visitor's traffic
// goes on to Xray over loopback SOCKS, so counting, quotas and exits stay in one place.
package naive

import (
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"net/url"
	"sort"
	"strconv"
	"strings"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// Options carries what the config needs besides lines and clients.
type Options struct {
	// StorageDir is where Caddy keeps its state; it is set so Caddy writes nothing outside the
	// panel's data directory. The built-in websites live there too, see SiteDir.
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
// to the cover site, or to Caddy's empty answer, and never learns there is a proxy. A public
// cover's answers lose what a CDN in front of it adds (see CDNHeaders) and say they come from
// Caddy; a website on this server is passed on as it is (see localCoverHandler). The built-in
// website is served by Caddy itself, from SiteDir.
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
			cover, err := ParseCover(p.Cover)
			if err != nil {
				return nil, bad("Cover", err.Error())
			}
			switch {
			case cover.Builtin:
				routes = append(routes, obj{"handle": []any{obj{"handler": "file_server", "root": SiteDir(opt.StorageDir, l.ID)}}})
			case cover.Local:
				routes = append(routes, obj{"handle": []any{localCoverHeaders(), localCoverHandler(cover, p.Domain)}})
			default:
				routes = append(routes, obj{"handle": []any{coverHeaders(), coverHandler(cover.Host)}})
			}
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

// coverHandler reverse-proxies to the https:// site at host, so a visitor who is not one of ours
// sees that site under this line's domain. coverHeaders goes in front of it.
func coverHandler(host string) obj {
	return obj{
		"handler":   "reverse_proxy",
		"upstreams": []any{obj{"dial": net.JoinHostPort(host, "443")}},
		"transport": obj{"protocol": "http", "tls": obj{"server_name": host}},
		"headers":   obj{"request": obj{"set": obj{"Host": []string{host}}}},
	}
}

// localCoverHandler reverse-proxies to a website on this server, usually the one a REALITY line
// handed probes to before it handed them to this line. The site gets each request as the visitor
// sent it, Host, path and query untouched, as it did through REALITY, so its sites and files under
// the domain keep working. reverse_proxy would set Host to the site's address over TLS and add Via
// and X-Forwarded-*, none of which came through REALITY; they are put back or taken off. Over
// https the SNI is the line's domain and the certificate goes unchecked: the connection never
// leaves this server, and such a site often has a self-signed certificate or one for another name.
// localCoverHeaders goes in front of it.
func localCoverHandler(c Cover, domain string) obj {
	transport := obj{"protocol": "http"}
	if c.TLS {
		transport["tls"] = obj{"server_name": domain, "insecure_skip_verify": true}
	}
	return obj{
		"handler":   "reverse_proxy",
		"upstreams": []any{obj{"dial": c.Addr.String()}},
		"transport": transport,
		"headers": obj{"request": obj{
			"set":    obj{"Host": []string{"{http.request.hostport}"}},
			"delete": []string{"Via", "X-Forwarded-For", "X-Forwarded-Host", "X-Forwarded-Proto"},
		}},
	}
}

// localCoverHeaders takes off the Via reverse_proxy puts on every answer, so a local cover's
// answers reach the visitor as the site wrote them, its own Server header included, which
// reverse_proxy already passes on in place of Caddy's. Deferred like coverHeaders, to come after
// that Via. A headers handler takes a field off whole, so a Via of the site's own goes too; a site
// that sat behind REALITY seldom sends one, and Caddy's would give the proxy away to every visitor.
func localCoverHeaders() obj {
	return obj{"handler": "headers", "response": obj{"deferred": true, "delete": []string{"Via"}}}
}

// BuiltinCover is the cover site that stands for the website the panel makes itself, see EnsureSite.
// It is one label, which no address of a site can be.
const BuiltinCover = "builtin"

// Cover is a checked cover site: the built-in website, a public site reached over https on port
// 443, or a website on this server reached on loopback.
type Cover struct {
	// Builtin is the website Caddy serves from SiteDir; nothing else is set then.
	Builtin bool
	// Host is a public site's host name, in lower case; empty for the others.
	Host string
	// Local is a website on this server, at Addr, over https when TLS is set and plain http otherwise.
	Local bool
	TLS   bool
	Addr  netip.AddrPort
}

// String is the cover site's address as the panel stores it: "https://host" for a public site,
// "https://127.0.0.1:9443" or "http://[::1]:8080" for a local one, BuiltinCover for the built-in.
func (c Cover) String() string {
	if c.Builtin {
		return BuiltinCover
	}
	if !c.Local {
		return "https://" + c.Host
	}
	if c.TLS {
		return "https://" + c.Addr.String()
	}
	return "http://" + c.Addr.String()
}

// The ways a cover site address can be wrong, each saying what to give instead.
var (
	errCoverShape = errors.New("cover site must be https:// and a domain, such as https://www.example.com, " +
		"or a website on this server, such as https://127.0.0.1:9443")
	errCoverPath = errors.New("cover site takes no path or query: give https:// and a domain, such as https://www.example.com, " +
		"or a website on this server, such as https://127.0.0.1:9443")
	errCoverHTTPS = errors.New("a cover site elsewhere must be https://, such as https://www.example.com; " +
		"only a website on this server may be http://, such as http://127.0.0.1:8080")
	errCoverPort = errors.New("a cover site elsewhere is reached on port 443: give https:// and its domain only, such as https://www.example.com; " +
		"only a website on this server takes a port, such as https://127.0.0.1:9443")
	errCoverNotLocal = errors.New("only a website on this server may be given by address, as 127.0.0.1 or [::1] with its port, " +
		"such as https://127.0.0.1:9443; give any other site as https:// and its domain")
	errCoverLocalPort = errors.New("give the website on this server with https:// or http:// and its port, " +
		"such as https://127.0.0.1:9443")
)

// ParseCover checks a cover site address. BuiltinCover is the built-in website. A public site is "https://host", with an optional
// trailing slash, or a bare host name. A website on this server is "https://" or "http://", a
// loopback address (127.0.0.0/8 or ::1) and a port; no other address is taken, since Caddy's
// requests to it come from this server, past the firewall.
func ParseCover(cover string) (Cover, error) {
	s := strings.TrimSpace(cover)
	if strings.EqualFold(s, BuiltinCover) {
		return Cover{Builtin: true}, nil
	}
	scheme, rest, ok := strings.Cut(s, "://")
	if !ok {
		scheme, rest = "", s
	}
	scheme, rest = strings.ToLower(scheme), strings.TrimSuffix(rest, "/")
	switch {
	case scheme != "" && scheme != "https" && scheme != "http", rest == "", strings.ContainsAny(rest, "@ \t"):
		return Cover{}, errCoverShape
	case strings.ContainsAny(rest, "/?#"):
		return Cover{}, errCoverPath
	}
	host, port, err := net.SplitHostPort(rest)
	hasPort := err == nil
	if !hasPort {
		host = strings.TrimSuffix(strings.TrimPrefix(rest, "["), "]")
	}
	if a, err := netip.ParseAddr(host); err == nil {
		a = a.Unmap()
		if !a.IsLoopback() || a.Zone() != "" {
			return Cover{}, errCoverNotLocal
		}
		n, err := strconv.Atoi(port)
		if scheme == "" || !hasPort || err != nil || n < 1 || n > 65535 {
			return Cover{}, errCoverLocalPort
		}
		return Cover{Local: true, TLS: scheme == "https", Addr: netip.AddrPortFrom(a, uint16(n))}, nil
	}
	switch {
	case scheme == "http":
		return Cover{}, errCoverHTTPS
	case hasPort:
		return Cover{}, errCoverPort
	}
	name := strings.ToLower(strings.TrimSuffix(host, "."))
	if strings.ContainsAny(rest, ":[]") || !hostName(name) {
		return Cover{}, errCoverShape
	}
	return Cover{Host: name}, nil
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
