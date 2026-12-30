package panel

import (
	"context"
	cryptorand "crypto/rand"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"math/rand/v2"
	"net"
	"net/http"
	"net/netip"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostport"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/naive"
	"github.com/Link2theWorld/mintyx/internal/probe"
)

type realityDTO struct {
	PublicKey string `json:"publicKey"`
	// PrivateKey is write-only: a key pair made elsewhere, such as on the panel a line moves from.
	// The public key is worked out from it. It is never sent back.
	PrivateKey string `json:"privateKey,omitempty"`
	// ShortIDs and ServerNames are the lists clients may use; ShortID and ServerName repeat the
	// first of each, the ones share links carry. On write a list, when given, wins.
	ShortIDs    []string `json:"shortIds"`
	ServerNames []string `json:"serverNames"`
	ShortID     string   `json:"shortId"`
	ServerName  string   `json:"serverName"`
	Target      string   `json:"target"`
	// TargetLineID, when not 0, is a Naive line of this server that takes what REALITY does not
	// recognise, in place of Target: the panel then fills Target in with where that line listens.
	TargetLineID int64 `json:"targetLineId,omitempty"`
}

// maxRealityNames bounds each of a REALITY line's lists.
const maxRealityNames = 16

type xhttpDTO struct {
	Path     string `json:"path"`
	Domain   string `json:"domain"`
	Security string `json:"security"`
	CertFile string `json:"certFile"`
	KeyFile  string `json:"keyFile"`
}

type hysteria2DTO struct {
	Domain       string `json:"domain"`
	CertFile     string `json:"certFile"`
	KeyFile      string `json:"keyFile"`
	ObfsPassword string `json:"obfsPassword"`
	// AutoCert has the panel get and renew the certificate for Domain; certFile and keyFile are
	// then ignored on write and say where it is kept. A save that leaves it out keeps what the line
	// had: clients from before it send the rest of the line back without it. CertExpiresAt and
	// CertProblem are read-only, filled in by the line list for such a line.
	AutoCert      *bool      `json:"autoCert"`
	CertExpiresAt *time.Time `json:"certExpiresAt,omitempty"`
	CertProblem   string     `json:"certProblem,omitempty"`
}

// naiveDTO has no field for the relay port: the panel picks it and nothing outside uses it.
type naiveDTO struct {
	Domain   string `json:"domain"`
	CertFile string `json:"certFile"`
	KeyFile  string `json:"keyFile"`
	// AutoCert, CertExpiresAt and CertProblem are as for hysteria2DTO.
	AutoCert      *bool      `json:"autoCert"`
	CertExpiresAt *time.Time `json:"certExpiresAt,omitempty"`
	CertProblem   string     `json:"certProblem,omitempty"`
	Cover         string     `json:"cover"`
	// FrontLineID is read-only: the REALITY line that hands this line connections, whose port
	// visitors dial. Only the line list fills it in.
	FrontLineID int64 `json:"frontLineId,omitempty"`
}

// forwardDTO is where a forward line sends what reaches it, and who may use it.
type forwardDTO struct {
	Host    string   `json:"host"`
	Port    int      `json:"port"`
	Network string   `json:"network"`
	Sources []string `json:"sources"`
}

// maxForwardSources bounds a forward line's list of addresses let in.
const maxForwardSources = 64

// shadowsocksDTO is a Shadowsocks 2022 line's cipher. Key is write-only, as a REALITY private key
// is: the server's key made elsewhere, for a line moved from another panel. Left empty, a new line
// gets a fresh one and a saved line keeps its own, unless the method changes and needs a key of
// another size. It is never sent back; visitors' links carry it.
type shadowsocksDTO struct {
	Method string `json:"method"`
	Key    string `json:"key,omitempty"`
	// MatchRTT is model.ShadowsocksParams.MatchRTT. A save that leaves it out keeps what the line
	// had: clients from before it send the rest of the line back without it.
	MatchRTT *bool `json:"matchRtt"`
}

// socksDTO has no fields yet; a SOCKS5 line sends {} so the shape matches the other protocols.
type socksDTO struct{}

// lineDTO is the API shape of a line; it has no field for the REALITY private key by design.
type lineDTO struct {
	ID        int64          `json:"id,omitempty"`
	Name      string         `json:"name"`
	Protocol  model.Protocol `json:"protocol"`
	Port      int            `json:"port"`
	Enabled   *bool          `json:"enabled"`
	Host      string         `json:"host"`
	Listen    string         `json:"listen"`
	CreatedAt *time.Time     `json:"createdAt,omitempty"`
	Reality   *realityDTO    `json:"reality,omitempty"`
	XHTTP     *xhttpDTO      `json:"xhttp,omitempty"`
	Hysteria2 *hysteria2DTO  `json:"hysteria2,omitempty"`
	Naive     *naiveDTO      `json:"naive,omitempty"`
	Forward   *forwardDTO    `json:"forward,omitempty"`

	Shadowsocks *shadowsocksDTO `json:"shadowsocks,omitempty"`
	SOCKS       *socksDTO       `json:"socks,omitempty"`
	// ExitID is read-only here: wiring changes go through PUT /api/routing.
	ExitID *int64 `json:"exitId"`
	// Firewall is whether the host firewall lets the port in (open, closed or unknown); only
	// the line list fills it in.
	Firewall string `json:"firewall,omitempty"`
	// CoverCDN, in the answer to a save that gives a Naive line a new cover site, says the site
	// is behind a CDN whose headers Caddy takes off: the CDN's name, or "" for one not named.
	CoverCDN *string `json:"coverCdn,omitempty"`
}

func lineToDTO(l model.Line) lineDTO {
	enabled := l.Enabled
	d := lineDTO{ID: l.ID, Name: l.Name, Protocol: l.Protocol, Port: l.Port, Enabled: &enabled, Host: l.Host, Listen: l.Listen,
		ExitID: optionalID(l.ExitID)}
	if !l.CreatedAt.IsZero() {
		t := l.CreatedAt
		d.CreatedAt = &t
	}
	switch {
	case l.Protocol == model.VLESSReality && l.Reality != nil:
		r := l.Reality
		d.Reality = &realityDTO{PublicKey: r.PublicKey, ShortIDs: nonNil(r.ShortIDs), ServerNames: nonNil(r.ServerNames),
			ShortID: r.ShortID(), ServerName: r.ServerName(), Target: r.Target, TargetLineID: r.TargetLineID}
	case l.Protocol == model.VLESSXHTTP && l.XHTTP != nil:
		x := l.XHTTP
		d.XHTTP = &xhttpDTO{Path: x.Path, Domain: x.Domain, Security: string(x.Security), CertFile: x.CertFile, KeyFile: x.KeyFile}
	case l.Protocol == model.Hysteria2 && l.Hysteria2 != nil:
		h := l.Hysteria2
		d.Hysteria2 = &hysteria2DTO{Domain: h.Domain, CertFile: h.CertFile, KeyFile: h.KeyFile, ObfsPassword: h.ObfsPassword, AutoCert: new(h.AutoCert)}
	case l.Protocol == model.Naive && l.Naive != nil:
		n := l.Naive
		d.Naive = &naiveDTO{Domain: n.Domain, CertFile: n.CertFile, KeyFile: n.KeyFile, AutoCert: new(n.AutoCert), Cover: n.Cover}
	case l.Protocol == model.Forward && l.Forward != nil:
		f := l.Forward
		d.Forward = &forwardDTO{Host: f.Host, Port: f.Port, Network: string(f.Network), Sources: nonNil(f.Sources)}
	case l.Protocol == model.Shadowsocks && l.Shadowsocks != nil:
		d.Shadowsocks = &shadowsocksDTO{Method: l.Shadowsocks.Method, MatchRTT: new(l.Shadowsocks.MatchRTT)}
	case l.Protocol == model.SOCKS && l.SOCKS != nil:
		d.SOCKS = &socksDTO{}
	}
	return d
}

func validHostname(h string) bool {
	if h == "" || len(h) > 253 || strings.HasSuffix(h, ".") {
		return false
	}
	labels := strings.Split(h, ".")
	for i, label := range labels {
		if label == "" || len(label) > 63 || label[0] == '-' || label[len(label)-1] == '-' {
			return false
		}
		numeric := true
		for j := 0; j < len(label); j++ {
			c := label[j]
			switch {
			case c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c == '-':
				numeric = false
			case c >= '0' && c <= '9':
			default:
				return false
			}
		}
		// The top label must not be all digits: without that rule "123.456" is taken for a
		// host name instead of rejected as a bad IPv4 literal.
		if numeric && i == len(labels)-1 {
			return false
		}
	}
	return true
}

// validDialHost accepts a hostname or an IP literal, with or without IPv6 brackets.
func validDialHost(h string) bool {
	if strings.HasPrefix(h, "[") && strings.HasSuffix(h, "]") {
		return net.ParseIP(h[1:len(h)-1]) != nil
	}
	return net.ParseIP(h) != nil || validHostname(h)
}

func validPort(p int) bool { return p >= 1 && p <= 65535 }

func validShortID(s string) bool {
	if len(s) > 16 || len(s)%2 != 0 {
		return false
	}
	_, err := hex.DecodeString(s)
	return err == nil
}

// buildLine validates a request against prev (nil on create) and returns the line to store.
func (s *Server) buildLine(d lineDTO, prev *model.Line) (model.Line, error) {
	l := model.Line{Name: strings.TrimSpace(d.Name), Protocol: d.Protocol, Port: d.Port, Host: strings.TrimSpace(d.Host), Enabled: true}
	if prev != nil {
		l.ID, l.Enabled, l.CreatedAt = prev.ID, prev.Enabled, prev.CreatedAt
	}
	if d.Enabled != nil {
		l.Enabled = *d.Enabled
	}
	if err := validateName("name", l.Name); err != nil {
		return l, err
	}
	if !l.Protocol.Valid() {
		return l, invalid("protocol", "unknown protocol")
	}
	if prev != nil && prev.Protocol != l.Protocol {
		return l, invalid("protocol", "protocol cannot be changed")
	}
	if !validPort(l.Port) {
		return l, invalid("port", "port must be between 1 and 65535")
	}
	// The panel and Xray's API listen on TCP only; a UDP line may use the same number.
	network := l.Protocol.Network()
	if l.Protocol == model.Forward && d.Forward != nil {
		network = model.Network(d.Forward.Network)
	}
	if network == model.TCP && s.reserved[l.Port] {
		return l, invalid("port", "port is reserved by the panel")
	}
	if l.Host != "" && !validDialHost(l.Host) {
		return l, invalid("host", "host must be a domain name or IP address")
	}
	listen, err := s.checkListen(d.Listen)
	if err != nil {
		return l, err
	}
	l.Listen = listen

	switch l.Protocol {
	case model.VLESSReality:
		return l, s.buildReality(&l, d.Reality, prev)
	case model.VLESSXHTTP:
		x := d.XHTTP
		if x == nil {
			return l, invalid("xhttp", "xhttp parameters are required")
		}
		p := model.XHTTPParams{Path: strings.TrimSpace(x.Path), Domain: strings.TrimSpace(x.Domain),
			Security: model.XHTTPSecurity(x.Security), CertFile: strings.TrimSpace(x.CertFile), KeyFile: strings.TrimSpace(x.KeyFile)}
		if p.Path == "" {
			p.Path = "/"
		}
		if !validHostname(p.Domain) {
			return l, invalid("xhttp.domain", "domain is required")
		}
		if !strings.HasPrefix(p.Path, "/") || strings.ContainsAny(p.Path, " ?#\t\r\n") {
			return l, invalid("xhttp.path", "path must start with / and contain no spaces, ? or #")
		}
		switch p.Security {
		case model.XHTTPTLS:
			if p.CertFile == "" {
				return l, invalid("xhttp.certFile", "certificate file is required for TLS")
			}
			if p.KeyFile == "" {
				return l, invalid("xhttp.keyFile", "key file is required for TLS")
			}
		case model.XHTTPPlain:
		default:
			return l, invalid("xhttp.security", `security must be "tls" or "none"`)
		}
		l.XHTTP = &p
	case model.Hysteria2:
		h := d.Hysteria2
		if h == nil {
			return l, invalid("hysteria2", "hysteria2 parameters are required")
		}
		p := model.Hysteria2Params{Domain: strings.TrimSpace(h.Domain), CertFile: strings.TrimSpace(h.CertFile),
			KeyFile: strings.TrimSpace(h.KeyFile), ObfsPassword: h.ObfsPassword, AutoCert: autoCertOn(h.AutoCert, prev)}
		if p.Domain != "" && !validHostname(p.Domain) {
			return l, invalid("hysteria2.domain", "domain must be a domain name")
		}
		switch {
		case p.AutoCert:
			if err := s.autoCertPaths("hysteria2", p.Domain, &p.CertFile, &p.KeyFile); err != nil {
				return l, err
			}
		case p.CertFile == "":
			return l, invalid("hysteria2.certFile", "certificate file is required")
		case p.KeyFile == "":
			return l, invalid("hysteria2.keyFile", "key file is required")
		}
		l.Hysteria2 = &p
	case model.Naive:
		n := d.Naive
		if n == nil {
			return l, invalid("naive", "naive parameters are required")
		}
		// The client dials the domain and checks the certificate against it, so there is no
		// other address to give.
		if l.Host != "" {
			return l, invalid("host", "Naive lines are dialled by their domain; leave host empty")
		}
		p := model.NaiveParams{Domain: strings.TrimSpace(n.Domain), CertFile: strings.TrimSpace(n.CertFile),
			KeyFile: strings.TrimSpace(n.KeyFile), AutoCert: autoCertOn(n.AutoCert, prev), Cover: strings.TrimSpace(n.Cover)}
		if !validHostname(p.Domain) {
			return l, invalid("naive.domain", "domain is required")
		}
		switch {
		case p.AutoCert:
			if err := s.autoCertPaths("naive", p.Domain, &p.CertFile, &p.KeyFile); err != nil {
				return l, err
			}
		case p.CertFile == "":
			return l, invalid("naive.certFile", "certificate file is required")
		case p.KeyFile == "":
			return l, invalid("naive.keyFile", "key file is required")
		}
		if p.Cover != "" {
			cover, err := naive.ParseCover(p.Cover)
			if err != nil {
				return l, invalid("naive.cover", err.Error())
			}
			// Caddy would reach the line's own domain on this server, and come back to itself.
			if strings.EqualFold(cover.Host, p.Domain) {
				return l, invalid("naive.cover", "cover site must be another site than the line's own domain; "+
					"a website on this server under that domain is given by its address, such as https://127.0.0.1:9443")
			}
			p.Cover = cover.String()
		}
		if prev != nil && prev.Naive != nil {
			p.RelayPort = prev.Naive.RelayPort
		}
		l.Naive = &p
	case model.Forward:
		p, err := buildForward(d.Forward, l.Host)
		if err != nil {
			return l, err
		}
		l.Forward = &p
	case model.Shadowsocks:
		p, err := buildShadowsocks(d.Shadowsocks, prev)
		if err != nil {
			return l, err
		}
		l.Shadowsocks = &p
	case model.SOCKS:
		l.SOCKS = &model.SOCKSParams{}
	}
	return l, nil
}

// buildShadowsocks reads a Shadowsocks line's method and the server's key: the key given, else the
// line's own while its method stays, else a new one.
func buildShadowsocks(d *shadowsocksDTO, prev *model.Line) (model.ShadowsocksParams, error) {
	var p model.ShadowsocksParams
	if d == nil {
		return p, invalid("shadowsocks", "shadowsocks parameters are required")
	}
	p.Method = strings.ToLower(strings.TrimSpace(d.Method))
	if p.Method == "" {
		p.Method = model.SS2022AES128
	}
	switch {
	case d.MatchRTT != nil:
		p.MatchRTT = *d.MatchRTT
	case prev != nil && prev.Shadowsocks != nil:
		p.MatchRTT = prev.Shadowsocks.MatchRTT
	}
	size := model.SSKeySize(p.Method)
	if size == 0 {
		return p, invalid("shadowsocks.method", fmt.Sprintf("method must be %s or %s", model.SS2022AES128, model.SS2022AES256))
	}
	switch key := strings.TrimSpace(d.Key); {
	case key != "":
		raw, ok := decodeBase64Key(key)
		if !ok || len(raw) != size {
			return p, invalid("shadowsocks.key", fmt.Sprintf("key must be %d bytes in base64 for %s", size, p.Method))
		}
		p.Key = base64.StdEncoding.EncodeToString(raw)
	case prev != nil && prev.Shadowsocks != nil && prev.Shadowsocks.Method == p.Method && prev.Shadowsocks.Key != "":
		p.Key = prev.Shadowsocks.Key
	default:
		raw := make([]byte, size)
		if _, err := cryptorand.Read(raw); err != nil {
			return p, err
		}
		p.Key = base64.StdEncoding.EncodeToString(raw)
	}
	return p, nil
}

// buildForward reads a forward line's target and the sources it lets in.
func buildForward(f *forwardDTO, host string) (model.ForwardParams, error) {
	var p model.ForwardParams
	if f == nil {
		return p, invalid("forward", "forward parameters are required")
	}
	// Host is the address visitors are given; a forward line has none to give it to.
	if host != "" {
		return p, invalid("host", "forward lines have no visitors to give an address to; leave host empty")
	}
	p = model.ForwardParams{Host: strings.TrimSpace(f.Host), Port: f.Port, Network: model.Network(f.Network)}
	if strings.HasPrefix(p.Host, "[") && strings.HasSuffix(p.Host, "]") {
		p.Host = p.Host[1 : len(p.Host)-1]
	}
	if !validDialHost(p.Host) {
		return p, invalid("forward.host", "target must be a domain name or IP address")
	}
	// Things listening on this server's loopback only, Xray's API among them, would be open to
	// the internet.
	if a, err := netip.ParseAddr(p.Host); err == nil {
		if a = a.Unmap(); a.IsLoopback() || a.IsUnspecified() {
			return p, invalid("forward.host", "target must be another machine: forwarding to this server's own loopback would open what listens only there, such as Xray's API")
		}
		p.Host = a.String()
	} else if h := strings.ToLower(p.Host); h == "localhost" || strings.HasSuffix(h, ".localhost") {
		return p, invalid("forward.host", "target must be another machine: forwarding to this server's own loopback would open what listens only there, such as Xray's API")
	}
	if !validPort(p.Port) {
		return p, invalid("forward.port", "target port must be between 1 and 65535")
	}
	if p.Network != model.TCP && p.Network != model.UDP {
		return p, invalid("forward.network", `network must be "tcp" or "udp"`)
	}
	p.Sources = []string{}
	for _, src := range f.Sources {
		if src = strings.TrimSpace(src); src == "" {
			continue
		}
		var norm string
		if pre, err := netip.ParsePrefix(src); err == nil {
			norm = pre.Masked().String()
		} else if a, err := netip.ParseAddr(src); err == nil && a.Zone() == "" {
			norm = a.Unmap().String()
		} else {
			return p, invalid("forward.sources", fmt.Sprintf("%q is not an IP address or range such as 203.0.113.0/24", src))
		}
		if !slices.Contains(p.Sources, norm) {
			p.Sources = append(p.Sources, norm)
		}
	}
	if len(p.Sources) > maxForwardSources {
		return p, invalid("forward.sources", fmt.Sprintf("at most %d addresses or ranges", maxForwardSources))
	}
	return p, nil
}

// lineDetail is the audit log's description of a line.
func lineDetail(l model.Line) string {
	d := string(l.Protocol) + " port " + strconv.Itoa(l.Port)
	if f := l.Forward; f != nil {
		d += "/" + string(f.Network) + " → " + net.JoinHostPort(f.Host, strconv.Itoa(f.Port))
		if len(f.Sources) > 0 {
			d += " from " + strings.Join(f.Sources, ", ")
		}
	}
	if s := l.Shadowsocks; s != nil && s.MatchRTT {
		d += ", websites see visitors' distance"
	}
	return d
}

// realityList reads one of a REALITY line's lists: the list when given, else the single field.
// Entries are trimmed (and lower-cased, for short IDs) and repeats dropped; the field named in
// errors is the one the request used.
func realityList(list []string, single, listField, singleField string, lower bool) ([]string, string) {
	field := listField
	if list == nil {
		list, field = []string{single}, singleField
	}
	var out []string
	for _, v := range list {
		v = strings.TrimSpace(v)
		if lower {
			// Hex is case-insensitive, but the config builder only takes the lowercase form.
			v = strings.ToLower(v)
		}
		if !slices.Contains(out, v) {
			out = append(out, v)
		}
	}
	return out, field
}

// buildReality keeps the stored private key while the public key is echoed back unchanged;
// an empty public key asks for a fresh pair, and a private key given uses that pair. Any other
// public key has no private key to go with it.
func (s *Server) buildReality(l *model.Line, r *realityDTO, prev *model.Line) error {
	if r == nil {
		return invalid("reality", "reality parameters are required")
	}
	p := model.RealityParams{PublicKey: strings.TrimSpace(r.PublicKey), Target: strings.TrimSpace(r.Target), TargetLineID: r.TargetLineID}
	names, field := realityList(r.ServerNames, r.ServerName, "reality.serverNames", "reality.serverName", false)
	names = slices.DeleteFunc(names, func(n string) bool { return n == "" })
	if len(names) == 0 {
		return invalid(field, "server name is required")
	}
	if len(names) > maxRealityNames {
		return invalid(field, fmt.Sprintf("at most %d server names", maxRealityNames))
	}
	for _, n := range names {
		if !validHostname(n) {
			return invalid(field, fmt.Sprintf("%q is not a domain name", n))
		}
	}
	p.ServerNames = names
	switch {
	case p.TargetLineID < 0:
		return invalid("reality.targetLineId", "target line must be a Naive line of this server")
	case p.TargetLineID > 0:
		// checkFront fills it in, from the lines stored.
		p.Target = ""
	default:
		host, port, err := net.SplitHostPort(p.Target)
		n, perr := strconv.Atoi(port)
		if err != nil || host == "" || perr != nil || !validPort(n) ||
			(!validDialHost(host) && !validHostname(strings.TrimSuffix(host, "."))) {
			return invalid("reality.target", "target must be host:port")
		}
	}
	var err error
	ids, field := realityList(r.ShortIDs, r.ShortID, "reality.shortIds", "reality.shortId", true)
	if len(ids) == 0 {
		// An empty list is a client presenting no short ID, which Xray spells as one empty one.
		ids = []string{""}
	}
	if len(ids) > maxRealityNames {
		return invalid(field, fmt.Sprintf("at most %d short IDs", maxRealityNames))
	}
	for _, id := range ids {
		if !validShortID(id) {
			return invalid(field, "short ID must be up to 16 hex digits, even length")
		}
	}
	p.ShortIDs = ids
	switch {
	case strings.TrimSpace(r.PrivateKey) != "":
		raw, ok := decodeBase64Key(strings.TrimSpace(r.PrivateKey))
		if !ok || len(raw) != 32 {
			return invalid("reality.privateKey", "private key must be 32 bytes in base64, as xray x25519 prints it")
		}
		p.PrivateKey = base64.RawURLEncoding.EncodeToString(raw)
		if p.PublicKey, err = s.keys.RealityPublicKey(p.PrivateKey); err != nil {
			return invalid("reality.privateKey", "not an X25519 private key")
		}
	case prev != nil && prev.Reality != nil && prev.Reality.PrivateKey != "" && p.PublicKey == prev.Reality.PublicKey:
		p.PrivateKey = prev.Reality.PrivateKey
	case p.PublicKey == "":
		if p.PrivateKey, p.PublicKey, err = s.keys.NewRealityKeyPair(); err != nil {
			return err
		}
	default:
		return invalid("reality.publicKey", "public key can only be kept or left empty to generate a new pair")
	}
	l.Reality = &p
	return nil
}

func (s *Server) listLines(w http.ResponseWriter, r *http.Request) {
	lines, err := s.st.ListLines(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	fw := s.firewallSnapshot(r.Context())
	out := make([]lineDTO, 0, len(lines))
	for _, l := range lines {
		d := lineToDTO(l)
		d.Firewall = lineFirewall(fw, l)
		s.fillCert(&d, l)
		if f, ok := frontOf(lines, l.ID); ok && d.Naive != nil {
			// Visitors come in through the REALITY line's port; this one listens on loopback.
			d.Naive.FrontLineID, d.Firewall = f.ID, ""
		}
		if d.Reality != nil && d.Reality.TargetLineID != 0 {
			if i := slices.IndexFunc(lines, func(t model.Line) bool { return t.ID == d.Reality.TargetLineID }); i >= 0 {
				d.Reality.Target = model.NaiveTarget(lines, lines[i])
			}
		}
		out = append(out, d)
	}
	writeJSON(w, http.StatusOK, map[string]any{"lines": out, "firewall": fw.Backend})
}

// realityPort is the port REALITY lines are drafted with: a TLS server on any other port stands
// out, and the cover site it borrows answers on 443 too. Another port is allowed, for a second
// REALITY line or one only other servers dial.
const realityPort = 443

// xhttpPorts are offered to new XHTTP lines first: HTTPS ports that CDNs pass through.
var xhttpPorts = []int{8443, 2053, 2083, 2087, 2096}

// naivePorts are offered to new Naive lines first. 443/tcp is left to REALITY.
var naivePorts = []int{8443, 9443}

// portKey is a port as the kernel sees it: 443/tcp and 443/udp are two different ports.
type portKey struct {
	port    int
	network model.Network
}

// suggestPort picks the port a new line of protocol p is drafted with. REALITY gets 443 unless a
// line holds 443/tcp, even when another program does: saving the line frees 443/tcp from it.
// Hysteria2 also asks for 443, on UDP, so it sits next to REALITY's 443/tcp. Other ports, a
// further REALITY line's included, are offered only if no program on this server holds them.
func (s *Server) suggestPort(ctx context.Context, p model.Protocol) (int, error) {
	lines, err := s.st.ListLines(ctx)
	if err != nil {
		return 0, err
	}
	used := usedPorts(lines)
	if p == model.VLESSReality && !used[portKey{realityPort, model.TCP}] {
		return realityPort, nil
	}
	// A Shadowsocks or SOCKS5 line needs the number free on UDP as well as TCP.
	networks := model.Line{Protocol: p}.Networks()
	free := func(port int) bool {
		for _, network := range networks {
			if used[portKey{port, network}] || network == model.TCP && s.reserved[port] || !s.portFree("", port, network) {
				return false
			}
		}
		return true
	}
	preferred := []int{realityPort}
	switch p {
	case model.VLESSXHTTP:
		preferred = xhttpPorts
	case model.Naive:
		preferred = naivePorts
	case model.Forward, model.Shadowsocks, model.SOCKS:
		// Any free port: nothing about a forward line suggests one, and the well-known ports of
		// Shadowsocks and SOCKS5 (8388, 1080) are the first ones scanners try.
		preferred = nil
	}
	for _, port := range preferred {
		if free(port) {
			return port, nil
		}
	}
	for range 1000 {
		if port := 10000 + rand.IntN(50000); free(port) {
			return port, nil
		}
	}
	for port := 1024; port <= 65535; port++ {
		if free(port) {
			return port, nil
		}
	}
	return 0, invalid("port", "no free port left")
}

// usedPorts are the ports the lines hold, Naive lines' relay ports included.
func usedPorts(lines []model.Line) map[portKey]bool {
	used := map[portKey]bool{}
	for _, l := range lines {
		for _, network := range l.Networks() {
			used[portKey{l.Port, network}] = true
		}
		if l.Naive != nil && l.Naive.RelayPort > 0 {
			used[portKey{l.Naive.RelayPort, model.TCP}] = true
		}
	}
	return used
}

// relayPortRange is where Naive relay ports are picked from.
const relayPortMin, relayPortMax = 20000, 29999

// pickRelayPort finds a loopback TCP port for a new Naive line's relay: not the line's own
// port, not held by a line or reserved, and nothing listening on it now.
func (s *Server) pickRelayPort(ctx context.Context, own int) (int, error) {
	lines, err := s.st.ListLines(ctx)
	if err != nil {
		return 0, err
	}
	used := usedPorts(lines)
	free := func(port int) bool {
		return port != own && !used[portKey{port, model.TCP}] && !s.reserved[port] && s.loopbackFree(port)
	}
	for range 200 {
		if port := relayPortMin + rand.IntN(relayPortMax-relayPortMin+1); free(port) {
			return port, nil
		}
	}
	return 0, conflict("port", "no free loopback port left for the Naive relay")
}

// loopbackPortFree says whether nothing listens on 127.0.0.1:port right now.
func loopbackPortFree(port int) bool {
	l, err := net.Listen("tcp", net.JoinHostPort("127.0.0.1", strconv.Itoa(port)))
	if err != nil {
		return false
	}
	l.Close()
	return true
}

// hostPortFree binds the same address and transport as the line. An unspecified address
// uses the dual-stack wildcard where the host supports it.
func hostPortFree(listen string, port int, network model.Network) bool {
	if wildcardListen(listen) {
		listen = ""
	}
	addr := net.JoinHostPort(listen, strconv.Itoa(port))
	if network == model.UDP {
		c, err := net.ListenPacket("udp", addr)
		if err != nil {
			return false
		}
		c.Close()
		return true
	}
	l, err := net.Listen("tcp", addr)
	if err != nil {
		return false
	}
	l.Close()
	// BSD/macOS SO_REUSEADDR lets a wildcard TCP bind succeed alongside a specific listener.
	if listen == "" && runtime.GOOS != "linux" {
		return loopbackPortFree(port) && hostPortFreeOffLoopback(port)
	}
	return true
}

func wildcardListen(listen string) bool {
	return listen == "" || listen == "0.0.0.0" || listen == "::"
}

// checkLinePorts refuses a line on a port number another line holds on the same transport. The
// store holds each line to one port and transport, its first; a Shadowsocks or SOCKS5 line also
// holds the number on UDP, which only this sees.
func checkLinePorts(lines []model.Line, l model.Line) error {
	for _, other := range lines {
		if other.ID == l.ID || other.Port != l.Port {
			continue
		}
		for _, network := range l.Networks() {
			if slices.Contains(other.Networks(), network) {
				return conflict("port", fmt.Sprintf("port %d/%s is used by the line %s", l.Port, network, other.Name))
			}
		}
	}
	return nil
}

// checkRelayPorts refuses a TCP line on a port a Naive line relays through, its own included;
// the store only knows about the lines' own ports.
func (s *Server) checkRelayPorts(ctx context.Context, l model.Line) error {
	if l.Network() != model.TCP {
		return nil
	}
	if l.Naive != nil && l.Naive.RelayPort == l.Port {
		return conflict("port", "port "+strconv.Itoa(l.Port)+" is used inside the panel by this line's relay")
	}
	lines, err := s.st.ListLines(ctx)
	if err != nil {
		return err
	}
	for _, other := range lines {
		if other.ID != l.ID && other.Naive != nil && other.Naive.RelayPort == l.Port {
			return conflict("port", "port "+strconv.Itoa(l.Port)+" is used inside the panel by the Naive line "+other.Name)
		}
	}
	return nil
}

// localCover is the website on this server that Naive line l shows as its cover site, if it has one.
func localCover(l model.Line) (naive.Cover, bool) {
	if l.Protocol != model.Naive || l.Naive == nil || l.Naive.Cover == "" {
		return naive.Cover{}, false
	}
	c, err := naive.ParseCover(l.Naive.Cover)
	return c, err == nil && c.Local
}

// checkCoverLoops refuses a cover site on this server that would loop: Caddy's requests to a port
// a line, a Naive relay or the panel holds would reach Xray, Caddy or the panel instead of a
// website, and through a REALITY line in front of l come back to l itself. It also refuses a TCP
// line put on the port of a website some Naive line shows. Lines switched off count too, since
// switching one on would close the loop.
func (s *Server) checkCoverLoops(lines []model.Line, l model.Line) error {
	if c, ok := localCover(l); ok {
		port := int(c.Addr.Port())
		bad := func(why string) error {
			return invalid("naive.cover", fmt.Sprintf("port %d %s, so Caddy would reach that instead of a website; give the port the website itself listens on", port, why))
		}
		switch {
		case port == l.Port:
			return bad("is this line's own port")
		case port == l.Naive.RelayPort:
			return bad("is used inside the panel by this line's relay")
		case s.reserved[port]:
			return bad("is the panel's own")
		}
		for _, o := range lines {
			switch {
			case o.ID == l.ID:
			case o.Port == port && slices.Contains(o.Networks(), model.TCP):
				return bad("is the port of the line " + o.Name)
			case o.Naive != nil && o.Naive.RelayPort == port:
				return bad("is used inside the panel by the Naive line " + o.Name)
			}
		}
	}
	if !slices.Contains(l.Networks(), model.TCP) {
		return nil
	}
	for _, o := range lines {
		if c, ok := localCover(o); ok && o.ID != l.ID && int(c.Addr.Port()) == l.Port {
			return conflict("port", fmt.Sprintf("port %d/tcp is the website on this server that the Naive line %s shows as its cover site", l.Port, o.Name))
		}
	}
	return nil
}

// checkHostPort refuses an enabled line on a port another program on this server holds. Xray
// (or Caddy, for Naive lines) could not bind it and would exit, taking every other line it
// serves down too; `xray run -test` does not bind ports, so nothing else would catch it. prev is
// the line before an update. REALITY on 443 is left to claimRealityPort.
func (s *Server) checkHostPort(ctx context.Context, lines []model.Line, l model.Line, prev *model.Line) error {
	if !l.Enabled || l.Protocol == model.VLESSReality && l.Port == realityPort {
		return nil
	}
	for _, network := range l.Networks() {
		if err := s.checkHostPortOn(ctx, lines, l, prev, network); err != nil {
			return err
		}
	}
	return nil
}

// checkHostPortOn is checkHostPort for one of the transports line l listens on.
func (s *Server) checkHostPortOn(ctx context.Context, lines []model.Line, l model.Line, prev *model.Line, network model.Network) error {
	listen := l.Listen
	if l.Protocol == model.Naive {
		listen = model.NaiveListen(lines, l)
	}
	samePort := prev != nil && prev.Enabled && prev.Port == l.Port && slices.Contains(prev.Networks(), network)
	var prevListen string
	if samePort {
		prevListen = prev.Listen
		if prev.Protocol == model.Naive {
			prevListen = model.NaiveListen(lines, *prev)
		}
		if prevListen == listen {
			return nil
		}
	}
	if s.portFree(listen, l.Port, network) {
		return nil
	}
	// Switching to or from a wildcard overlaps our own old socket until the engine restarts.
	if samePort && (wildcardListen(prevListen) || wildcardListen(listen)) {
		st := s.eng.Status(ctx)
		pid := st.PID
		if l.Protocol == model.Naive {
			if st.Naive == nil {
				pid = 0
			} else {
				pid = st.Naive.PID
			}
		}
		if hostport.SoleBindOwnedBy(pid, l.Port, string(network)) {
			return nil
		}
	}
	return conflict("port", "port "+strconv.Itoa(l.Port)+"/"+string(network)+" is in use by another program on this server")
}

// checkListen reads a line's listen address: empty for every address, else one IP address of
// this server, which Xray (or Caddy) binds alone. An address the server does not have would make
// Xray exit on start, taking every line down with it.
func (s *Server) checkListen(listen string) (string, error) {
	listen = strings.TrimSpace(listen)
	if listen == "" {
		return "", nil
	}
	a, err := netip.ParseAddr(strings.TrimSuffix(strings.TrimPrefix(listen, "["), "]"))
	if err != nil || a.Zone() != "" {
		return "", invalid("listen", "listen must be one IP address of this server, such as 203.0.113.7, or empty for all of them")
	}
	a = a.Unmap()
	if a.IsUnspecified() {
		return "", invalid("listen", a.String()+" listens on every address, IPv6 included; leave listen empty for that, or give one address of this server")
	}
	if s.localAddr != nil && !s.localAddr(a) {
		return "", invalid("listen", a.String()+" is not an address of this server's network interfaces; behind NAT, give the interface's own address, not the public one")
	}
	return a.String(), nil
}

// hostHasAddr says whether one of this server's network interfaces has address a.
func hostHasAddr(a netip.Addr) bool {
	addrs, err := net.InterfaceAddrs()
	if err != nil {
		return false
	}
	for _, n := range addrs {
		if ipn, ok := n.(*net.IPNet); ok {
			if b, ok := netip.AddrFromSlice(ipn.IP); ok && b.Unmap() == a {
				return true
			}
		}
	}
	return false
}

// naiveAvailable says whether this server has the Caddy that Naive lines need.
func (s *Server) naiveAvailable(ctx context.Context) bool {
	n := s.eng.Status(ctx).Naive
	return n != nil && n.BinaryFound
}

var protocolLabels = map[model.Protocol]string{
	model.VLESSReality: "REALITY",
	model.VLESSXHTTP:   "XHTTP",
	model.Hysteria2:    "Hysteria2",
	model.Naive:        "Naive",
	model.Forward:      "Forward",
	model.Shadowsocks:  "SS2022",
	model.SOCKS:        "SOCKS5",
}

func (s *Server) draftLine(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Protocol model.Protocol `json:"protocol"`
		Region   string         `json:"region"`
	}
	if !decodeJSON(w, r, &in) {
		return
	}
	if !in.Protocol.Valid() {
		s.writeFail(w, invalid("protocol", "unknown protocol"))
		return
	}
	if in.Region != "" && !probe.KnownRegion(in.Region) {
		s.writeFail(w, invalid("region", "unknown region"))
		return
	}
	if in.Region == "" {
		// The admin may have said once in Settings where this server is.
		region, _, err := s.st.GetSetting(r.Context(), settingServerRegion)
		if err != nil {
			s.writeFail(w, err)
			return
		}
		in.Region = region
	}
	port, err := s.suggestPort(r.Context(), in.Protocol)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	l := model.Line{Name: protocolLabels[in.Protocol] + " " + strconv.Itoa(port), Protocol: in.Protocol, Port: port, Enabled: true}
	switch in.Protocol {
	case model.VLESSReality:
		l.Reality = &model.RealityParams{ShortIDs: []string{s.keys.NewShortID()}}
		if s.coverSite != nil {
			if site := s.coverSite(r.Context(), in.Region); site != "" {
				l.Reality.ServerNames, l.Reality.Target = []string{site}, site+":443"
			}
		}
	case model.VLESSXHTTP:
		l.XHTTP = &model.XHTTPParams{Path: "/" + s.keys.NewShortID(), Security: model.XHTTPTLS}
	case model.Hysteria2:
		// The panel getting the certificate is the way that needs nothing from the admin but a domain.
		l.Hysteria2 = &model.Hysteria2Params{AutoCert: s.certs != nil}
	case model.Naive:
		// The built-in website needs nothing from the admin either, and unlike another site's pages
		// it cannot be used to reach that site through this server.
		l.Naive = &model.NaiveParams{AutoCert: s.certs != nil, Cover: naive.BuiltinCover}
	case model.Forward:
		l.Forward = &model.ForwardParams{Network: model.TCP}
	case model.Shadowsocks:
		// The key is made when the line is saved, as a REALITY key pair is.
		l.Shadowsocks = &model.ShadowsocksParams{Method: model.SS2022AES128}
	case model.SOCKS:
		l.SOCKS = &model.SOCKSParams{}
	}
	writeJSON(w, http.StatusOK, lineToDTO(l))
}

func (s *Server) createLine(w http.ResponseWriter, r *http.Request) {
	var d lineDTO
	if !decodeJSON(w, r, &d) {
		return
	}
	if err := s.prepareCert(r, d, nil); err != nil {
		s.writeFail(w, err)
		return
	}
	cdn := s.coverCDN(r.Context(), d, "")
	s.mu.Lock()
	defer s.mu.Unlock()
	wasRefused := s.configRefused
	lines, err := s.st.ListLines(r.Context())
	if err != nil {
		s.writeFail(w, err)
		return
	}
	before := fronted(lines)
	l, err := s.buildLine(d, nil)
	if err == nil {
		err = checkLinePorts(lines, l)
	}
	if err == nil {
		err = checkFront(lines, &l)
	}
	if err == nil {
		err = s.prepareNaive(r.Context(), &l)
	}
	if err == nil {
		err = s.checkRelayPorts(r.Context(), l)
	}
	if err == nil {
		err = s.checkCoverLoops(lines, l)
	}
	if err == nil {
		err = s.checkHostPort(r.Context(), lines, l, nil)
	}
	if err == nil {
		err = s.st.CreateLine(r.Context(), &l)
	}
	if err != nil {
		s.writeFail(w, err)
		return
	}
	ctx := context.WithoutCancel(r.Context())
	if err := s.claimRealityPort(r, l); err != nil {
		if derr := s.st.DeleteLine(ctx, l.ID); derr != nil {
			s.log.Error("panel: undo line create", "line", l.ID, "err", derr)
		}
		s.writeFail(w, err)
		return
	}
	syncErr := s.syncLocked(ctx)
	if errors.Is(syncErr, ErrConfigRejected) {
		undone, err := s.undoRefused(ctx, wasRefused,
			func(ctx context.Context) error { return s.st.DeleteLine(ctx, l.ID) },
			func(ctx context.Context) error { l.ID = 0; return s.st.CreateLine(ctx, &l) })
		if err != nil {
			s.writeFail(w, errors.Join(syncErr, err))
			return
		}
		if undone {
			s.writeFail(w, invalid("line", "Xray refused this line, so it was not saved: "+syncErr.Error()))
			return
		}
	}
	s.audit(r, "line.create", l.Name, lineDetail(l))
	s.openFirewall(r, l)
	s.refront(r, before)
	out := lineToDTO(l)
	out.CoverCDN = cdn
	respondSynced(w, syncErr, http.StatusCreated, out)
}

func (s *Server) updateLine(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r)
	if !ok {
		return
	}
	var d lineDTO
	if !decodeJSON(w, r, &d) {
		return
	}
	prevCover := ""
	if prev, err := s.st.GetLine(r.Context(), id); err == nil {
		if prev.Naive != nil {
			prevCover = prev.Naive.Cover
		}
		if err := s.prepareCert(r, d, &prev); err != nil {
			s.writeFail(w, err)
			return
		}
	}
	cdn := s.coverCDN(r.Context(), d, prevCover)
	s.mu.Lock()
	defer s.mu.Unlock()
	wasRefused := s.configRefused
	prev, lines, err := s.lineAmong(r.Context(), id)
	if err != nil {
		s.writeFail(w, err)
		return
	}
	l, err := s.buildLine(d, &prev)
	var syncErr error
	if err == nil {
		syncErr, err = s.replaceLine(r, lines, prev, &l, wasRefused, "line.update")
	}
	if err != nil {
		s.writeFail(w, err)
		return
	}
	out := lineToDTO(l)
	out.CoverCDN = cdn
	respondSynced(w, syncErr, http.StatusOK, out)
}

// setLineEnabled switches a line on or off as a PUT of the stored line with only enabled changed
// would, without a read-modify-write that could undo someone else's edit. A line already so is
// left alone.
func (s *Server) setLineEnabled(on bool) http.HandlerFunc {
	action := "line.disable"
	if on {
		action = "line.enable"
	}
	return func(w http.ResponseWriter, r *http.Request) {
		id, ok := pathID(w, r)
		if !ok {
			return
		}
		s.mu.Lock()
		defer s.mu.Unlock()
		wasRefused := s.configRefused
		prev, lines, err := s.lineAmong(r.Context(), id)
		if err != nil {
			s.writeFail(w, err)
			return
		}
		if prev.Enabled == on {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		d := lineToDTO(prev)
		d.Enabled = &on
		l, err := s.buildLine(d, &prev)
		var syncErr error
		if err == nil {
			syncErr, err = s.replaceLine(r, lines, prev, &l, wasRefused, action)
		}
		if err != nil {
			s.writeFail(w, err)
			return
		}
		respondSynced(w, syncErr, http.StatusNoContent, nil)
	}
}

// lineAmong reads line id and all the lines beside it.
func (s *Server) lineAmong(ctx context.Context, id int64) (model.Line, []model.Line, error) {
	l, err := s.st.GetLine(ctx, id)
	if err != nil {
		return l, nil, err
	}
	lines, err := s.st.ListLines(ctx)
	return l, lines, err
}

// replaceLine checks l against the stored lines, saves it over prev and gives Xray the result,
// taking the change back when Xray refuses it; then it audits the change as action and brings
// the firewall and fronted Naive lines in line. The caller holds s.mu and read lines and
// wasRefused under it. err means nothing changed; syncErr is an engine failure after the save.
func (s *Server) replaceLine(r *http.Request, lines []model.Line, prev model.Line, l *model.Line, wasRefused bool, action string) (syncErr, err error) {
	before := fronted(lines)
	if l.Enabled && !prev.Enabled && l.Protocol == model.Naive && !s.naiveAvailable(r.Context()) {
		err = conflict("protocol", noCaddyText)
	}
	if err == nil {
		err = checkLinePorts(lines, *l)
	}
	if err == nil {
		err = checkFront(lines, l)
	}
	if err == nil {
		err = checkFronted(lines, *l)
	}
	if err == nil {
		err = s.checkUnfronting(lines, withLine(lines, *l), "reality.targetLineId")
	}
	if err == nil {
		err = s.checkRelayPorts(r.Context(), *l)
	}
	if err == nil {
		err = s.checkCoverLoops(lines, *l)
	}
	if err == nil {
		err = s.checkHostPort(r.Context(), lines, *l, &prev)
	}
	if err == nil {
		l.ExitID = prev.ExitID // wiring belongs to PUT /api/routing
		err = s.st.UpdateLine(r.Context(), l)
	}
	if err != nil {
		return nil, err
	}
	ctx := context.WithoutCancel(r.Context())
	if err := s.claimRealityPort(r, *l); err != nil {
		if uerr := s.st.UpdateLine(ctx, &prev); uerr != nil {
			s.log.Error("panel: undo line update", "line", l.ID, "err", uerr)
		}
		return nil, err
	}
	syncErr = s.syncLocked(ctx)
	if errors.Is(syncErr, ErrConfigRejected) {
		// E.g. enabling a line wired to an exit Xray cannot use: put the line back as it was.
		undone, err := s.undoRefused(ctx, wasRefused,
			func(ctx context.Context) error { return s.st.UpdateLine(ctx, &prev) },
			func(ctx context.Context) error { return s.st.UpdateLine(ctx, l) })
		if err != nil {
			return nil, errors.Join(syncErr, err)
		}
		if undone {
			return nil, invalid("line", "Xray refused this change, so the line was left as it was: "+syncErr.Error())
		}
	}
	detail := ""
	switch now, was := l.Shadowsocks, prev.Shadowsocks; {
	case l.Forward != nil && lineDetail(*l) != lineDetail(prev):
		detail = lineDetail(*l)
	case now != nil && was != nil && now.MatchRTT != was.MatchRTT:
		detail = "websites see this server's distance"
		if now.MatchRTT {
			detail = "websites see visitors' distance"
		}
	}
	s.audit(r, action, l.Name, detail)
	if !slices.Equal(lineRules(prev), lineRules(*l)) {
		s.closeLineFirewall(r, l.Name, prev)
	}
	if lineCertDomain(prev) != "" && lineCertDomain(*l) == "" {
		s.closeCertPort(r)
	}
	// Also for a line kept on its port: saving one made before the panel opened ports opens its
	// own. A Naive line a REALITY line fronts is reached through that line's port instead.
	if !before[l.ID] {
		s.openFirewall(r, *l)
	}
	s.refront(r, before)
	return syncErr, nil
}

func (s *Server) deleteLine(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r)
	if !ok {
		return
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	prev, err := s.st.GetLine(r.Context(), id)
	var lines []model.Line
	if err == nil {
		lines, err = s.st.ListLines(r.Context())
	}
	if err == nil {
		err = checkUnfronted(lines, prev)
	}
	if err == nil {
		err = s.checkUnfronting(lines, withoutLine(lines, prev.ID), "line")
	}
	if err == nil {
		err = s.st.DeleteLine(r.Context(), id)
	}
	if err != nil {
		s.writeFail(w, err)
		return
	}
	s.audit(r, "line.delete", prev.Name, "")
	s.closeLineFirewall(r, prev.Name, prev)
	if lineCertDomain(prev) != "" {
		s.closeCertPort(r)
	}
	s.refront(r, fronted(lines))
	s.applyAndRespond(w, r, http.StatusNoContent, nil)
}

// claimRealityPort makes room on 443/tcp for an enabled REALITY line: whatever else listens there,
// other than the panel and its Xray, is stopped, and what was stopped goes into the audit log.
// It runs once the line is saved and before Xray is given it, so a change rejected as invalid
// stops nothing. An error means 443 is still taken; Xray could then start none of the lines,
// so the caller takes the change back.
func (s *Server) claimRealityPort(r *http.Request, l model.Line) error {
	if l.Protocol != model.VLESSReality || !l.Enabled || l.Port != realityPort {
		return nil
	}
	ctx := context.WithoutCancel(r.Context())
	var keep []int
	st := s.eng.Status(ctx)
	if st.PID > 0 {
		keep = append(keep, st.PID)
	}
	if st.Naive != nil && st.Naive.PID > 0 {
		keep = append(keep, st.Naive.PID)
	}
	stopped, err := s.ports.FreeTCP(ctx, realityPort, keep)
	if len(stopped) > 0 {
		names := make([]string, len(stopped))
		for i, x := range stopped {
			names[i] = x.String()
		}
		s.audit(r, "port.free", "443/tcp", strings.Join(names, ", "))
	}
	if err != nil {
		s.log.Warn("panel: could not free 443/tcp for a REALITY line", "line", l.Name, "err", err)
		return conflict("port", "port 443/tcp is in use and the panel could not free it: "+err.Error())
	}
	return nil
}

const noCaddyText = "Naive lines need Caddy with the forwardproxy plugin, and this server does not have it; run the deployer again to install it"

// prepareNaive gives a new Naive line its relay port, once it is known Caddy can serve it.
func (s *Server) prepareNaive(ctx context.Context, l *model.Line) error {
	if l.Protocol != model.Naive {
		return nil
	}
	if !s.naiveAvailable(ctx) {
		return conflict("protocol", noCaddyText)
	}
	port, err := s.pickRelayPort(ctx, l.Port)
	if err != nil {
		return err
	}
	l.Naive.RelayPort = port
	return nil
}

// coverCDN asks the cover site a save gives a Naive line, when it is not the one the line had,
// whether it is behind a CDN, and returns what Caddy will strip as lineDTO.CoverCDN: nil when
// the site is behind none, or could not be asked. Caddy strips CDN headers either way; this only
// tells the admin. It waits on the network, so it runs before the save takes the lock.
func (s *Server) coverCDN(ctx context.Context, d lineDTO, prevCover string) *string {
	if d.Protocol != model.Naive || d.Naive == nil {
		return nil
	}
	// A website on this server is passed on as it is, CDN headers and all, and no CDN is in front of
	// it, nor of the built-in one.
	cover, err := naive.ParseCover(d.Naive.Cover)
	if err != nil || cover.Host == "" || cover.String() == prevCover {
		return nil
	}
	h, err := s.coverHeaders(ctx, cover.Host)
	if err != nil {
		s.log.Info("panel: could not ask the cover site whether it is behind a CDN", "host", cover.Host, "err", err)
		return nil
	}
	if name, ok := naive.DetectCDN(h); ok {
		return &name
	}
	return nil
}

// decodeBase64Key reads a key in the standard or URL-safe base64 alphabet, padded or not.
func decodeBase64Key(s string) ([]byte, bool) {
	s = strings.NewReplacer("+", "-", "/", "_").Replace(strings.TrimRight(s, "="))
	b, err := base64.RawURLEncoding.DecodeString(s)
	return b, err == nil
}
