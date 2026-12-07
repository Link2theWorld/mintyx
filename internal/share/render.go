package share

import (
	"bytes"
	"encoding/base64"
	"fmt"
	"net/netip"
	"strconv"
	"strings"

	"gopkg.in/yaml.v3"

	"github.com/Link2theWorld/mintyx/internal/model"
)

type Format string

const (
	// FormatLinks is a base64-encoded, newline-separated list of share URIs.
	FormatLinks  Format = "links"
	FormatMihomo Format = "mihomo"
	// FormatMyntra is the mihomo format with Naive lines in it, as type: naive proxies, for
	// Myntra, whose mihomo core has them. Stock mihomo refuses a config that has one.
	FormatMyntra Format = "myntra"
)

const (
	selectGroupName  = "Proxy"
	balanceGroupName = "Load Balance"
	mihomoDirect     = "DIRECT"
	mihomoReject     = "REJECT"
	// balanceStrategy keeps every connection to one site (by its registrable domain) on one
	// server, so sites that tie a session to the visitor's IP do not see it jump around.
	balanceStrategy = "consistent-hashing"
	// The client, not the panel, fetches healthCheckURL every healthCheckInterval seconds to
	// leave out servers that stopped answering; both are the values the mihomo wiki's
	// load-balance example uses.
	healthCheckURL      = "https://www.gstatic.com/generate_204"
	healthCheckInterval = 300
)

// Omission is an enabled line a subscription format left out, with a reason the UI can show.
type Omission struct {
	LineID   int64
	LineName string
	Reason   string
}

// Omitted lists the enabled lines that Render leaves out of format for any enabled client.
func Omitted(format Format, lines []model.Line, defaultHost string) []Omission {
	// Any non-empty secret works here: the per-client part never decides whether a line is usable.
	eps, om := plan(lines, model.Client{Secret: "x"}, defaultHost)
	for _, ep := range eps {
		if reason := unsupported(format, ep.line.Protocol); reason != "" {
			om = append(om, Omission{LineID: ep.line.ID, LineName: ep.line.Name, Reason: reason})
		}
	}
	return om
}

// unsupported says why format cannot carry a line of protocol p, or "" when it can.
func unsupported(format Format, p model.Protocol) string {
	if p.ForServers() {
		// A phone would gain nothing but a line that is easy to spot, unencrypted for SOCKS5.
		return "lines for other servers to use as an exit are not put in subscriptions; copy the visitor's link into that server's exit"
	}
	if format == FormatMihomo && p == model.Naive {
		return "mihomo (Clash Meta) clients have no Naive support"
	}
	return ""
}

func plan(lines []model.Line, c model.Client, defaultHost string) ([]endpoint, []Omission) {
	var eps []endpoint
	var om []Omission
	for _, l := range lines {
		if !l.Enabled || !c.OnLine(l.ID) || !l.Protocol.ForVisitors() {
			continue
		}
		dialled, err := Fronted(lines, l)
		var ep endpoint
		if err == nil {
			ep, err = resolve(dialled, c, defaultHost)
		}
		if err != nil {
			om = append(om, Omission{LineID: l.ID, LineName: l.Name, Reason: err.Error()})
			continue
		}
		eps = append(eps, ep)
	}
	return eps, om
}

// Render builds client c's subscription body: this server's lines that c may use, then remotes,
// the client's lines on other servers. A disabled client or no usable lines yields a valid empty
// subscription; unusable lines are skipped (see Omitted), and so are remote lines CheckRemote
// refuses.
func Render(format Format, lines []model.Line, remotes []model.RemoteLine, c model.Client, defaultHost string) ([]byte, string, error) {
	var eps, local []endpoint
	merged := false
	if c.Enabled() {
		eps, _ = plan(lines, c, defaultHost)
		local = eps
		for _, r := range remotes {
			if ep, err := remoteEndpoint(r); err == nil {
				eps, merged = append(eps, ep), true
			}
		}
	}
	kept := eps[:0:0]
	for _, ep := range eps {
		if unsupported(format, ep.line.Protocol) == "" {
			kept = append(kept, ep)
		}
	}
	eps = kept
	switch format {
	case FormatLinks:
		uris := make([]string, len(eps))
		for i, ep := range eps {
			uris[i] = ep.uri()
		}
		body := base64.StdEncoding.EncodeToString([]byte(strings.Join(uris, "\n")))
		return []byte(body), "text/plain; charset=utf-8", nil
	case FormatMihomo:
		body, err := renderMihomo(eps, merged, nil)
		return body, "text/yaml; charset=utf-8", err
	case FormatMyntra:
		body, err := renderMihomo(eps, merged, local, myntraReserved...)
		return body, "text/yaml; charset=utf-8", err
	}
	return nil, "", fmt.Errorf("unknown format %q", format)
}

// uniqueNames gives each endpoint a display name distinct from the others and from reserved names,
// because mihomo rejects duplicate proxy names.
func uniqueNames(eps []endpoint, reserved ...string) []string {
	seen := map[string]bool{}
	for _, r := range reserved {
		seen[r] = true
	}
	out := make([]string, len(eps))
	for i, ep := range eps {
		base := ep.line.Name
		if base == "" {
			base = "line " + strconv.FormatInt(ep.line.ID, 10)
		}
		name := base
		for n := 2; seen[name]; n++ {
			name = fmt.Sprintf("%s (%d)", base, n)
		}
		seen[name] = true
		out[i] = name
	}
	return out
}

type mihomoRealityOpts struct {
	PublicKey string `yaml:"public-key"`
	ShortID   string `yaml:"short-id,omitempty"`
	// Xray 26.7.11+ rejects a REALITY ClientHello without this key share (XTLS/Xray-core#6477).
	SupportX25519MLKEM768 bool `yaml:"support-x25519mlkem768"`
}

type mihomoXHTTPOpts struct {
	Path string `yaml:"path"`
	Host string `yaml:"host,omitempty"`
	Mode string `yaml:"mode,omitempty"`
}

type mihomoProxy struct {
	Name     string `yaml:"name"`
	Type     string `yaml:"type"`
	Server   string `yaml:"server"`
	Port     int    `yaml:"port"`
	UUID     string `yaml:"uuid,omitempty"`
	Username string `yaml:"username,omitempty"`
	Password string `yaml:"password,omitempty"`
	// UDP is nil on a Naive proxy, which has no such option: Myntra carries its UDP over the
	// Hysteria2 proxy on the same server.
	UDP               *bool              `yaml:"udp,omitempty"`
	Network           string             `yaml:"network,omitempty"`
	TLS               bool               `yaml:"tls,omitempty"`
	ALPN              []string           `yaml:"alpn,omitempty"`
	Flow              string             `yaml:"flow,omitempty"`
	ServerName        string             `yaml:"servername,omitempty"`
	SNI               string             `yaml:"sni,omitempty"`
	ClientFingerprint string             `yaml:"client-fingerprint,omitempty"`
	RealityOpts       *mihomoRealityOpts `yaml:"reality-opts,omitempty"`
	XHTTPOpts         *mihomoXHTTPOpts   `yaml:"xhttp-opts,omitempty"`
	Obfs              string             `yaml:"obfs,omitempty"`
	ObfsPassword      string             `yaml:"obfs-password,omitempty"`
}

type mihomoGroup struct {
	Name    string   `yaml:"name"`
	Type    string   `yaml:"type"`
	Proxies []string `yaml:"proxies"`
	// The rest is for the load-balance group only.
	Strategy string `yaml:"strategy,omitempty"`
	URL      string `yaml:"url,omitempty"`
	Interval int    `yaml:"interval,omitempty"`
}

type mihomoDoc struct {
	Proxies []mihomoProxy `yaml:"proxies"`
	Groups  []mihomoGroup `yaml:"proxy-groups"`
	Rules   []string      `yaml:"rules"`
}

// myntraReserved are names Myntra gives things of its own when it loads a subscription: a group
// called Myntra, and its built-in UDP proxy, which replaces a proxy of that name.
var myntraReserved = []string{"Myntra", "Myntra UDP"}

// udpPairHost is the address a Naive endpoint's UDP partner dials: the first Hysteria2 endpoint
// of this server (among local) that is sure to reach the Naive line at that address too. Myntra
// pairs a Naive proxy with the Hysteria2 proxy that has the same server and sends the Naive
// proxy's UDP through it, so a Naive proxy names this address as its server. A Naive line that
// listens on every address is reached at any of this server's; one bound to a single address,
// only by a Hysteria2 line bound to the same one or listening everywhere and advertising that
// exact IP. "" when there is no such endpoint.
func udpPairHost(n endpoint, local []endpoint) string {
	bound, _ := netip.ParseAddr(n.line.Listen)
	for _, ep := range local {
		if ep.line.Protocol != model.Hysteria2 {
			continue
		}
		if n.line.Listen == "" || n.line.Listen == ep.line.Listen {
			return ep.host
		}
		if ep.line.Listen == "" && bound.IsValid() {
			if host, err := netip.ParseAddr(ep.host); err == nil && host.Unmap() == bound.Unmap() {
				return ep.host
			}
		}
	}
	return ""
}

// renderMihomo lists every endpoint in a select group. When the subscription merges lines from
// other servers (balance) and has more than one endpoint, a load-balance group over all of them
// comes first in the select group, so the client uses it unless the user picks a single line.
// A Naive endpoint, which only the Myntra format keeps, dials the address of a Hysteria2 endpoint
// among local it can pair with (see udpPairHost) and gives its domain as the SNI. Proxies are not
// given the names in reserved.
func renderMihomo(eps []endpoint, balance bool, local []endpoint, reserved ...string) ([]byte, error) {
	names := uniqueNames(eps, append([]string{selectGroupName, balanceGroupName, mihomoDirect, mihomoReject}, reserved...)...)
	doc := mihomoDoc{Proxies: []mihomoProxy{}, Rules: []string{"MATCH," + selectGroupName}}
	udp := true
	for i, ep := range eps {
		p := mihomoProxy{Name: names[i], Server: ep.host, Port: ep.port, UDP: &udp}
		switch ep.line.Protocol {
		case model.VLESSReality:
			p.Type, p.UUID, p.Network, p.TLS, p.Flow = "vless", ep.secret, realityTCPNet, true, ep.flow
			p.ServerName, p.ClientFingerprint = ep.serverName, ep.fp
			p.RealityOpts = &mihomoRealityOpts{PublicKey: ep.reality.PublicKey, ShortID: ep.reality.ShortID(), SupportX25519MLKEM768: true}
		case model.VLESSXHTTP:
			p.Type, p.UUID, p.Network, p.TLS = "vless", ep.secret, xhttpNetwork, true
			p.ALPN = ep.alpn
			p.ServerName, p.ClientFingerprint = ep.serverName, ep.fp
			p.XHTTPOpts = &mihomoXHTTPOpts{Path: ep.xhttpPath, Host: ep.xhttpHost, Mode: ep.xhttpMode}
		case model.Hysteria2:
			p.Type, p.Password, p.SNI = "hysteria2", ep.secret, ep.serverName
			if ep.obfsPass != "" {
				p.Obfs, p.ObfsPassword = salamander, ep.obfsPass
			}
		case model.Naive:
			p.Type, p.Username, p.Password, p.SNI, p.UDP = "naive", ep.user, ep.secret, ep.serverName, nil
			if pair := udpPairHost(ep, local); pair != "" {
				p.Server = pair
			}
		}
		doc.Proxies = append(doc.Proxies, p)
	}
	balance = balance && len(names) > 1
	members := make([]string, 0, len(names)+2)
	if balance {
		members = append(members, balanceGroupName)
	}
	members = append(append(members, names...), mihomoDirect)
	doc.Groups = []mihomoGroup{{Name: selectGroupName, Type: "select", Proxies: members}}
	if balance {
		doc.Groups = append(doc.Groups, mihomoGroup{Name: balanceGroupName, Type: "load-balance", Proxies: names,
			Strategy: balanceStrategy, URL: healthCheckURL, Interval: healthCheckInterval})
	}

	var buf bytes.Buffer
	enc := yaml.NewEncoder(&buf)
	enc.SetIndent(2)
	if err := enc.Encode(doc); err != nil {
		return nil, fmt.Errorf("encode mihomo yaml: %w", err)
	}
	if err := enc.Close(); err != nil {
		return nil, fmt.Errorf("encode mihomo yaml: %w", err)
	}
	return buf.Bytes(), nil
}

// UserInfoHeader is the Subscription-Userinfo header value; total and expire are left out
// when the client has no quota or never expires.
func UserInfoHeader(c model.Client) string {
	s := fmt.Sprintf("upload=%d; download=%d", c.UsedUp, c.UsedDown)
	if c.QuotaBytes > 0 {
		s += fmt.Sprintf("; total=%d", c.QuotaBytes)
	}
	if c.ExpiresAt != nil {
		s += fmt.Sprintf("; expire=%d", c.ExpiresAt.Unix())
	}
	return s
}
