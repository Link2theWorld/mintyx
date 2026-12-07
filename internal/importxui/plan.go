package importxui

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"math"
	"net/netip"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/panel"
)

// Plan is what an import would write. Ids are the plan's own, from 1 in each list; rules and
// exits refer to one another by them, and Apply maps them to the store's.
type Plan struct {
	Lines   []model.Line
	Clients []model.Client
	Exits   []model.Exit
	Rules   []model.Rule
	// FallbackExitID is the exit traffic no rule claims leaves through; 0 is straight out.
	FallbackExitID int64
	// Notes are what was not carried over, or not as it was.
	Notes []Note
	// SubTokensKept counts visitors whose 3x-ui subscription ID became their token.
	SubTokensKept int
}

// Note is one thing the import could not carry over as it was. Where names it in 3x-ui's terms
// (an inbound, a client's email, an outbound's tag, a rule's place).
type Note struct {
	Where string
	What  string
}

// Keys makes what an import has to make up: random UUIDs and tokens, and REALITY public keys.
type Keys = panel.KeyGen

// Options are what Load needs besides the database.
type Options struct {
	Keys Keys
	// Now dates expiry that 3x-ui counted from first use, which Mintyx counts from the import.
	Now time.Time
	// Resolve looks up a WireGuard endpoint given by name, as the panel does when such an exit
	// is saved: Xray resolving it while starting races its own DNS. nil leaves those exits out.
	Resolve func(ctx context.Context, host string) ([]netip.Addr, error)
}

// Load reads x-ui.db at path and works out the plan.
func Load(ctx context.Context, path string, opt Options) (*Plan, error) {
	src, err := read(ctx, path)
	if err != nil {
		return nil, err
	}
	return build(ctx, src, opt), nil
}

type builder struct {
	ctx     context.Context
	p       *Plan
	keys    Keys
	now     time.Time
	resolve func(ctx context.Context, host string) ([]netip.Addr, error)
	// lineOf maps an inbound's tag to its line's plan id.
	lineOf map[string]int64
	people []*person
	// byKey finds a person by subscription ID ("sub:") or merged email ("email:").
	byKey map[string]*person
	// clientOf maps every imported email to its visitor's plan id.
	clientOf map[string]int64
}

// person is one Mintyx visitor gathered from one or more 3x-ui clients.
type person struct {
	name      string
	emails    []string
	secret    string // VLESS UUID, "" until a VLESS client gives one
	hy2       string // Hysteria2 password, "" until a Hysteria2 client gives one
	subID     string
	quota     int64
	expires   *time.Time
	enabled   []bool
	noVision  bool
	where     string // the first client's email, for notes
	usedUp    int64
	usedDown  int64
	limitIP   bool
	resetDays int
	lines     []int64 // plan ids of the lines its clients were on
}

func (b *builder) note(where, format string, args ...any) {
	b.p.Notes = append(b.p.Notes, Note{Where: where, What: fmt.Sprintf(format, args...)})
}

func build(ctx context.Context, src source, opt Options) *Plan {
	b := &builder{ctx: ctx, p: &Plan{}, keys: opt.Keys, now: opt.Now.UTC(), resolve: opt.Resolve,
		lineOf: map[string]int64{}, byKey: map[string]*person{}, clientOf: map[string]int64{}}
	// VLESS inbounds first, so a person's UUID is known before its Hysteria2 password is matched.
	var vless, hy []parsedInbound
	for _, in := range src.inbounds {
		pi, ok := b.line(in)
		if !ok {
			continue
		}
		if pi.line.Protocol == model.Hysteria2 {
			hy = append(hy, pi)
		} else {
			vless = append(vless, pi)
		}
	}
	for _, pi := range vless {
		b.clients(pi)
	}
	for _, pi := range hy {
		b.clients(pi)
	}
	b.visitors(src.traffic)
	b.routing(src.template)
	return b.p
}

type parsedInbound struct {
	in      inbound
	line    model.Line
	clients []xClient
}

type xClient struct {
	ID         string  `json:"id"`
	Auth       string  `json:"auth"`
	Password   string  `json:"password"`
	Flow       string  `json:"flow"`
	Email      string  `json:"email"`
	Enable     *bool   `json:"enable"`
	TotalGB    float64 `json:"totalGB"`
	ExpiryTime float64 `json:"expiryTime"`
	SubID      string  `json:"subId"`
	LimitIP    float64 `json:"limitIp"`
	Reset      float64 `json:"reset"`
}

type xSettings struct {
	Clients    []xClient         `json:"clients"`
	Decryption string            `json:"decryption"`
	Fallbacks  []json.RawMessage `json:"fallbacks"`
	Version    int               `json:"version"`
}

// xForward is a dokodemo-door inbound's settings, under the old names and Xray's newer ones for
// the same inbound, tunnel.
type xForward struct {
	Address        string `json:"address"`
	Port           int    `json:"port"`
	Network        string `json:"network"`
	RewriteAddress string `json:"rewriteAddress"`
	RewritePort    int    `json:"rewritePort"`
	AllowedNetwork string `json:"allowedNetwork"`
	FollowRedirect bool   `json:"followRedirect"`
}

type xStream struct {
	Network  string `json:"network"`
	Security string `json:"security"`
	Reality  *struct {
		Target      string          `json:"target"`
		Dest        json.RawMessage `json:"dest"`
		ServerNames []string        `json:"serverNames"`
		PrivateKey  string          `json:"privateKey"`
		ShortIDs    []string        `json:"shortIds"`
		Xver        int             `json:"xver"`
	} `json:"realitySettings"`
	TLS *struct {
		ServerName   string `json:"serverName"`
		Certificates []struct {
			CertificateFile string   `json:"certificateFile"`
			KeyFile         string   `json:"keyFile"`
			Certificate     []string `json:"certificate"`
		} `json:"certificates"`
	} `json:"tlsSettings"`
	XHTTP *struct {
		Path string `json:"path"`
		Host string `json:"host"`
	} `json:"xhttpSettings"`
	TCP *struct {
		Header struct {
			Type string `json:"type"`
		} `json:"header"`
	} `json:"tcpSettings"`
	FinalMask *struct {
		UDP []struct {
			Type     string `json:"type"`
			Settings struct {
				Password string `json:"password"`
			} `json:"settings"`
		} `json:"udp"`
	} `json:"finalmask"`
}

func inboundName(in inbound) string {
	if in.remark != "" {
		return fmt.Sprintf("inbound %d %q (%s, port %d)", in.id, in.remark, in.protocol, in.port)
	}
	return fmt.Sprintf("inbound %d (%s, port %d)", in.id, in.protocol, in.port)
}

// line turns an inbound into a line, or notes why it cannot.
func (b *builder) line(in inbound) (parsedInbound, bool) {
	where := inboundName(in)
	pi := parsedInbound{in: in}
	var set xSettings
	var st xStream
	if err := json.Unmarshal([]byte(orEmpty(in.settings)), &set); err != nil {
		b.note(where, "skipped: its settings are not readable JSON (%v)", err)
		return pi, false
	}
	if err := json.Unmarshal([]byte(orEmpty(in.stream)), &st); err != nil {
		b.note(where, "skipped: its stream settings are not readable JSON (%v)", err)
		return pi, false
	}
	l := model.Line{Name: b.lineName(in), Port: in.port, Enabled: in.enable}
	network := st.Network
	if network == "tcp" {
		network = "raw"
	}
	switch {
	case in.protocol == "vless" && network == "raw" && st.Security == "reality" && st.Reality != nil:
		r := st.Reality
		target := r.Target
		if target == "" && len(r.Dest) > 0 && json.Unmarshal(r.Dest, &target) != nil {
			b.note(where, "skipped: its REALITY target is a bare port; Mintyx needs host:port")
			return pi, false
		}
		if r.Xver != 0 {
			b.note(where, "the REALITY target no longer gets PROXY protocol (xver %d)", r.Xver)
		}
		priv, err := rawURLKey(r.PrivateKey)
		if err != nil {
			b.note(where, "skipped: its REALITY private key is not a 32-byte key")
			return pi, false
		}
		ids := r.ShortIDs
		if len(ids) == 0 {
			ids = []string{""}
		}
		l.Protocol = model.VLESSReality
		l.Reality = &model.RealityParams{PrivateKey: priv, ShortIDs: ids, ServerNames: r.ServerNames, Target: target}
		if st.TCP != nil && st.TCP.Header.Type != "" && st.TCP.Header.Type != "none" {
			b.note(where, "skipped: TCP header %q is not supported", st.TCP.Header.Type)
			return pi, false
		}
	case in.protocol == "vless" && (network == "xhttp" || network == "splithttp") && (st.Security == "tls" || st.Security == "none" || st.Security == ""):
		p := &model.XHTTPParams{Security: model.XHTTPPlain}
		if st.XHTTP != nil {
			p.Path, p.Domain = st.XHTTP.Path, st.XHTTP.Host
		}
		if st.Security == "tls" {
			p.Security = model.XHTTPTLS
			cert, key, name, ok := b.certFiles(where, st)
			if !ok {
				return pi, false
			}
			p.CertFile, p.KeyFile = cert, key
			if p.Domain == "" {
				p.Domain = name
			}
		}
		if p.Domain == "" {
			b.note(where, "skipped: an XHTTP line needs the domain clients dial, and the inbound names none (host or TLS server name)")
			return pi, false
		}
		l.Protocol, l.XHTTP = model.VLESSXHTTP, p
	case in.protocol == "hysteria" || in.protocol == "hysteria2":
		if set.Version != 0 && set.Version != 2 {
			b.note(where, "skipped: Hysteria version %d is not supported; Mintyx serves Hysteria2", set.Version)
			return pi, false
		}
		cert, key, name, ok := b.certFiles(where, st)
		if !ok {
			return pi, false
		}
		p := &model.Hysteria2Params{Domain: name, CertFile: cert, KeyFile: key}
		if st.FinalMask != nil {
			for _, m := range st.FinalMask.UDP {
				if m.Type == "salamander" {
					p.ObfsPassword = m.Settings.Password
				} else {
					b.note(where, "UDP mask %q is not carried over", m.Type)
				}
			}
		}
		l.Protocol, l.Hysteria2 = model.Hysteria2, p
	case in.protocol == "dokodemo-door" || in.protocol == "tunnel":
		p, ok := b.forward(where, in)
		if !ok {
			return pi, false
		}
		l.Protocol, l.Forward = model.Forward, p
	case in.protocol == "vless":
		b.note(where, "skipped: VLESS over %s with security %q is not a line Mintyx serves (REALITY over TCP, or XHTTP with TLS or none)", orDash(st.Network), st.Security)
		return pi, false
	default:
		b.note(where, "skipped: %s inbounds are not supported", orDash(in.protocol))
		return pi, false
	}
	if in.protocol == "vless" && set.Decryption != "" && set.Decryption != "none" {
		b.note(where, "skipped: VLESS Encryption is not supported")
		return pi, false
	}
	if len(set.Fallbacks) > 0 {
		b.note(where, "its %d fallbacks are not carried over", len(set.Fallbacks))
	}
	// 0.0.0.0 and :: bind every address in Xray, as an empty listen does.
	if a, err := netip.ParseAddr(in.listen); err == nil && !a.IsUnspecified() {
		l.Listen = a.String()
	} else if in.listen != "" && err != nil {
		b.note(where, "skipped: it listened on %s, which is not an IP address; Mintyx lines listen on an IP address or on all of them", in.listen)
		return pi, false
	}
	l.ID = int64(len(b.p.Lines) + 1)
	checked, err := panel.CheckLine(l, b.keys)
	if err != nil {
		b.note(where, "skipped: %v", err)
		return pi, false
	}
	checked.ID = l.ID
	for _, o := range b.p.Lines {
		if o.Port == checked.Port && o.Network() == checked.Network() {
			b.note(where, "skipped: line %q already uses port %d/%s", o.Name, o.Port, o.Network())
			return pi, false
		}
	}
	b.p.Lines = append(b.p.Lines, checked)
	// Routing rules never apply to a forward line: its traffic goes straight to its target.
	if in.tag != "" && checked.Protocol.ForVisitors() {
		b.lineOf[in.tag] = checked.ID
	}
	pi.line, pi.clients = checked, set.Clients
	return pi, true
}

// certFiles reads the first certificate's files and the TLS server name.
// forward reads a dokodemo-door inbound as a forward line's target.
func (b *builder) forward(where string, in inbound) (*model.ForwardParams, bool) {
	var x xForward
	if err := json.Unmarshal([]byte(orEmpty(in.settings)), &x); err != nil {
		b.note(where, "skipped: its settings are not readable JSON (%v)", err)
		return nil, false
	}
	if x.FollowRedirect {
		b.note(where, "skipped: it is a transparent proxy (followRedirect); a Mintyx forward line goes to one fixed target")
		return nil, false
	}
	p := &model.ForwardParams{Host: x.Address, Port: x.Port, Sources: []string{}}
	if x.RewriteAddress != "" {
		p.Host = x.RewriteAddress
	}
	if x.RewritePort != 0 {
		p.Port = x.RewritePort
	}
	network := x.Network
	if x.AllowedNetwork != "" {
		network = x.AllowedNetwork
	}
	var tcp, udp bool
	for _, n := range strings.Split(network, ",") {
		switch strings.TrimSpace(n) {
		case "tcp":
			tcp = true
		case "udp":
			udp = true
		}
	}
	switch {
	case udp && !tcp:
		p.Network = model.UDP
	case udp:
		p.Network = model.TCP
		b.note(where, "it forwarded TCP and UDP; a Mintyx forward line carries one, so this one carries TCP. Add a UDP forward line on the same port if UDP is needed")
	default:
		p.Network = model.TCP
	}
	return p, true
}

func (b *builder) certFiles(where string, st xStream) (cert, key, name string, ok bool) {
	if st.TLS == nil || len(st.TLS.Certificates) == 0 {
		b.note(where, "skipped: it has no certificate")
		return "", "", "", false
	}
	c := st.TLS.Certificates[0]
	if c.CertificateFile == "" || c.KeyFile == "" {
		b.note(where, "skipped: its certificate is pasted into the panel rather than kept in files; save it to files and point the inbound at them first")
		return "", "", "", false
	}
	if len(st.TLS.Certificates) > 1 {
		b.note(where, "only the first of its %d certificates is carried over", len(st.TLS.Certificates))
	}
	return c.CertificateFile, c.KeyFile, st.TLS.ServerName, true
}

func (b *builder) lineName(in inbound) string {
	name := cleanName(in.remark)
	if name == "" {
		name = fmt.Sprintf("%s %d", in.protocol, in.port)
	}
	return unique(name, func(n string) bool {
		return slices.ContainsFunc(b.p.Lines, func(l model.Line) bool { return l.Name == n })
	})
}

// mergeKey is the email a client is matched by: "name-hy2@host" is the Hysteria2 client of the
// person "name@host".
func mergeKey(email string) string {
	local, host, found := strings.Cut(strings.ToLower(strings.TrimSpace(email)), "@")
	local = strings.TrimSuffix(local, "-hy2")
	if !found {
		return local
	}
	return local + "@" + host
}

// clients gathers an inbound's clients into people. Clients sharing a subscription ID, a
// merged email or a UUID are one person.
func (b *builder) clients(pi parsedInbound) {
	isHy := pi.line.Protocol == model.Hysteria2
	for _, c := range pi.clients {
		where := "client " + c.Email
		if c.Email == "" {
			where = fmt.Sprintf("a client without email in %s", inboundName(pi.in))
		}
		cred := strings.ToLower(strings.TrimSpace(c.ID))
		if isHy {
			cred = c.Auth
			if cred == "" {
				cred = c.Password
			}
			if cred == "" {
				b.note(where, "skipped: it has no password")
				continue
			}
		} else if !uuidPattern.MatchString(cred) {
			b.note(where, "skipped: its ID is not a UUID, which Mintyx needs")
			continue
		}
		p := b.find(c, cred, isHy)
		if p == nil {
			p = &person{where: c.Email}
			b.people = append(b.people, p)
		}
		if !slices.Contains(p.lines, pi.line.ID) {
			p.lines = append(p.lines, pi.line.ID)
		}
		if isHy {
			p.hy2 = cred
		} else {
			p.secret = cred
			if pi.line.Protocol == model.VLESSReality && c.Flow != "xtls-rprx-vision" {
				p.noVision = true
			}
		}
		b.addClient(p, c)
	}
}

// find returns the person this client belongs to, or nil for a new one. A match whose
// credential for this protocol is already another value is no match: Mintyx gives a visitor one.
func (b *builder) find(c xClient, cred string, isHy bool) *person {
	fits := func(p *person) bool {
		if isHy {
			return p.hy2 == "" || p.hy2 == cred
		}
		return p.secret == "" || p.secret == cred
	}
	for _, p := range b.people {
		// A Hysteria2 password that is someone's UUID is that person's: Hysteria2 takes the UUID
		// when there is no password of its own.
		if (!isHy && p.secret == cred) || (isHy && (p.hy2 == cred || (p.hy2 == "" && p.secret == cred))) {
			return p
		}
	}
	var candidates []*person
	if c.SubID != "" {
		candidates = append(candidates, b.byKey["sub:"+c.SubID])
	}
	if c.Email != "" {
		candidates = append(candidates, b.byKey["email:"+mergeKey(c.Email)])
	}
	for _, p := range candidates {
		if p == nil {
			continue
		}
		if fits(p) {
			return p
		}
		b.note("client "+c.Email, "kept as a visitor of its own: it belongs with %s, which already has another %s", p.where, map[bool]string{true: "Hysteria2 password", false: "UUID"}[isHy])
		return nil
	}
	return nil
}

func (b *builder) addClient(p *person, c xClient) {
	if c.Email != "" {
		if !slices.Contains(p.emails, c.Email) {
			p.emails = append(p.emails, c.Email)
		}
		if _, ok := b.byKey["email:"+mergeKey(c.Email)]; !ok {
			b.byKey["email:"+mergeKey(c.Email)] = p
		}
	}
	if c.SubID != "" {
		if _, ok := b.byKey["sub:"+c.SubID]; !ok {
			b.byKey["sub:"+c.SubID] = p
		}
		if p.subID == "" {
			p.subID = c.SubID
		} else if p.subID != c.SubID {
			b.note("client "+c.Email, "its subscription ID is dropped; the visitor keeps %s's", p.where)
		}
	}
	p.enabled = append(p.enabled, c.Enable == nil || *c.Enable)
	if total := int64(math.Max(c.TotalGB, 0)); total > 0 {
		if p.quota != 0 && p.quota != total {
			b.note("client "+c.Email, "its quota differs from %s's; the visitor gets the larger", p.where)
		}
		p.quota = max(p.quota, total)
	}
	switch exp := int64(c.ExpiryTime); {
	case exp > 0:
		t := time.UnixMilli(exp).UTC()
		if p.expires != nil && !p.expires.Equal(t) {
			b.note("client "+c.Email, "its expiry differs from %s's; the visitor gets the later", p.where)
		}
		if p.expires == nil || t.After(*p.expires) {
			p.expires = &t
		}
	case exp < 0:
		days := -exp / int64(24*time.Hour/time.Millisecond)
		t := b.now.Add(time.Duration(-exp) * time.Millisecond)
		b.note("client "+c.Email, "it expired %d days after first use; Mintyx counts them from the import, to %s", days, t.Format("2006-01-02"))
		if p.expires == nil || t.After(*p.expires) {
			p.expires = &t
		}
	}
	if c.LimitIP > 0 {
		p.limitIP = true
	}
	if c.Reset > 0 {
		p.resetDays = int(c.Reset)
	}
}

var uuidPattern = regexp.MustCompile(`^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$`)

const minSubTokenLength = 16

// subTokenPattern is what a subscription ID must look like to stay the token in /sub/ URLs.
var subTokenPattern = regexp.MustCompile(`^[A-Za-z0-9_.~-]{1,128}$`)

// visitors turns the people into visitors.
func (b *builder) visitors(traffic map[string]usage) {
	visitorLines := 0
	for _, l := range b.p.Lines {
		if l.Protocol.ForVisitors() {
			visitorLines++
		}
	}
	tokens := map[string]bool{}
	for _, p := range b.people {
		c := model.Client{ID: int64(len(b.p.Clients) + 1), Secret: p.secret, QuotaBytes: p.quota, ExpiresAt: p.expires}
		if c.Secret == "" {
			c.Secret = b.keys.NewUUID()
		}
		if p.hy2 != "" && p.hy2 != c.Secret {
			c.HY2Secret = p.hy2
		}
		if clash := b.hy2Clash(c); clash != "" {
			b.note("client "+p.where, "skipped: its Hysteria2 password is %s's too, and Hysteria2 tells visitors apart by password alone", clash)
			continue
		}
		c.Name = b.clientName(p)
		// A person on every imported line is on every line, the ones added later too.
		if len(p.lines) < visitorLines {
			c.LineIDs = slices.Sorted(slices.Values(p.lines))
		}
		if len(p.subID) >= minSubTokenLength && subTokenPattern.MatchString(p.subID) && !tokens[p.subID] {
			c.SubToken = p.subID
			tokens[p.subID] = true
			b.p.SubTokensKept++
		} else {
			c.SubToken = newToken()
			switch {
			case p.subID != "" && len(p.subID) < minSubTokenLength:
				b.note("client "+p.where, "its subscription ID is too short to be a Mintyx token; it gets a new subscription link")
			case p.subID != "":
				b.note("client "+p.where, "its subscription ID cannot be a Mintyx token; it gets a new subscription link")
			}
		}
		for _, e := range p.emails {
			t := traffic[e]
			c.UsedUp += t.up
			c.UsedDown += t.down
		}
		if !slices.Contains(p.enabled, true) {
			c.Disabled = model.DisabledManual
		} else if slices.Contains(p.enabled, false) {
			b.note("client "+p.where, "one of its clients was switched off; the visitor is on")
		}
		if p.noVision {
			b.note("client "+p.where, "it had no xtls-rprx-vision flow; Mintyx's REALITY lines need it, so set it in the device's config")
		}
		if p.limitIP {
			b.note("client "+p.where, "its limit on device addresses is not carried over")
		}
		if p.resetDays > 0 {
			b.note("client "+p.where, "its traffic reset every %d days; set a monthly reset day in Mintyx if you want one", p.resetDays)
		}
		b.p.Clients = append(b.p.Clients, c)
		for _, e := range p.emails {
			b.clientOf[e] = c.ID
		}
	}
}

func (b *builder) hy2Clash(c model.Client) string {
	for _, o := range b.p.Clients {
		if o.HysteriaPassword() == c.HysteriaPassword() {
			return o.Name
		}
	}
	return ""
}

// clientName is the merged email's local part, or the whole email when that is taken.
func (b *builder) clientName(p *person) string {
	key := mergeKey(p.where)
	local, _, _ := strings.Cut(key, "@")
	taken := func(n string) bool {
		return slices.ContainsFunc(b.p.Clients, func(c model.Client) bool { return c.Name == n })
	}
	for _, n := range []string{cleanName(local), cleanName(key)} {
		if n != "" && !taken(n) {
			return n
		}
	}
	base := cleanName(key)
	if base == "" {
		base = "visitor"
	}
	return unique(base, taken)
}

// maxName is the panel's limit on names.
const maxName = 64

// cleanName drops control characters and cuts a name to the panel's length.
func cleanName(s string) string {
	s = strings.TrimSpace(strings.Map(func(r rune) rune {
		if unicode.IsControl(r) {
			return -1
		}
		return r
	}, s))
	for utf8.RuneCountInString(s) > maxName {
		_, size := utf8.DecodeLastRuneInString(s)
		s = s[:len(s)-size]
	}
	return s
}

// unique adds " (2)", " (3)" and so on to name until taken says no.
func unique(name string, taken func(string) bool) string {
	if !taken(name) {
		return name
	}
	for i := 2; ; i++ {
		suffix := " (" + strconv.Itoa(i) + ")"
		n := name
		for utf8.RuneCountInString(n+suffix) > maxName {
			_, size := utf8.DecodeLastRuneInString(n)
			n = n[:len(n)-size]
		}
		if !taken(n + suffix) {
			return n + suffix
		}
	}
}

// rawURLKey rewrites a 32-byte key in any base64 alphabet as unpadded base64url, the form
// Xray's REALITY settings and Mintyx keep.
func rawURLKey(s string) (string, error) {
	s = strings.NewReplacer("+", "-", "/", "_").Replace(strings.TrimRight(strings.TrimSpace(s), "="))
	raw, err := base64.RawURLEncoding.DecodeString(s)
	if err != nil || len(raw) != 32 {
		return "", fmt.Errorf("not a 32-byte key")
	}
	return base64.RawURLEncoding.EncodeToString(raw), nil
}

func orEmpty(s string) string {
	if strings.TrimSpace(s) == "" {
		return "{}"
	}
	return s
}

func orDash(s string) string {
	if s == "" {
		return "-"
	}
	return s
}
