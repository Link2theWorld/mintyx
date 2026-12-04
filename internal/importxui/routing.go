package importxui

import (
	"context"
	"crypto/rand"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/netip"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/Link2theWorld/mintyx/internal/exitlink"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/panel"
)

type xTemplate struct {
	Outbounds []xOutbound `json:"outbounds"`
	Routing   struct {
		Rules []xRule `json:"rules"`
	} `json:"routing"`
}

type xOutbound struct {
	Tag            string          `json:"tag"`
	Protocol       string          `json:"protocol"`
	SendThrough    string          `json:"sendThrough"`
	Settings       json.RawMessage `json:"settings"`
	StreamSettings json.RawMessage `json:"streamSettings"`
	ProxySettings  *struct {
		Tag string `json:"tag"`
	} `json:"proxySettings"`
}

type xRule struct {
	Type        string     `json:"type"`
	RuleTag     string     `json:"ruleTag"`
	InboundTag  stringList `json:"inboundTag"`
	User        stringList `json:"user"`
	Domain      stringList `json:"domain"`
	IP          stringList `json:"ip"`
	Network     string     `json:"network"`
	Protocol    stringList `json:"protocol"`
	Source      stringList `json:"source"`
	OutboundTag string     `json:"outboundTag"`
	BalancerTag string     `json:"balancerTag"`
	// Conditions Mintyx has no field for.
	Port       json.RawMessage `json:"port"`
	SourcePort json.RawMessage `json:"sourcePort"`
	LocalIP    json.RawMessage `json:"localIP"`
	LocalPort  json.RawMessage `json:"localPort"`
	Attrs      json.RawMessage `json:"attrs"`
	VlessRoute json.RawMessage `json:"vlessRoute"`
	Process    json.RawMessage `json:"process"`
}

// stringList reads a JSON list of strings, or one string, as Xray does for some fields.
type stringList []string

func (l *stringList) UnmarshalJSON(b []byte) error {
	var one string
	if json.Unmarshal(b, &one) == nil {
		*l = strings.Split(one, ",")
		return nil
	}
	var many []string
	if err := json.Unmarshal(b, &many); err != nil {
		return err
	}
	*l = many
	return nil
}

// target is where a rule or the fallback sends traffic.
type target struct {
	action model.RuleAction
	exitID int64
}

// routing reads the outbounds and rules from the Xray template.
func (b *builder) routing(raw string) {
	if strings.TrimSpace(raw) == "" {
		return
	}
	var t xTemplate
	if err := json.Unmarshal([]byte(raw), &t); err != nil {
		b.note("Xray template", "not carried over: it is not readable JSON (%v)", err)
		return
	}
	r := routes{b: b, outbounds: map[string]xOutbound{}, exitFor: map[[2]string]int64{}, targets: map[string]*target{},
		sockopts: map[string]model.ExitSockopt{}}
	for _, o := range t.Outbounds {
		if o.Tag != "" {
			r.outbounds[o.Tag] = o
		}
	}
	// Xray sends what no rule claims to the first outbound.
	if len(t.Outbounds) > 0 {
		first := t.Outbounds[0]
		if tg := r.target(first.Tag); tg != nil {
			switch tg.action {
			case model.RuleExit:
				b.p.FallbackExitID = tg.exitID
			case model.RuleBlock:
				b.note("outbound "+first.Tag, "traffic no rule claims was blocked; Mintyx sends it straight out instead. Add a rule if that matters")
			}
		}
	}
	for i, xr := range t.Routing.Rules {
		r.rule(i+1, xr)
	}
	for _, o := range t.Outbounds {
		if _, used := r.targets[o.Tag]; !used && o.Tag != "api" {
			b.note("outbound "+o.Tag, "not carried over: no rule sends traffic to it")
		}
	}
}

type routes struct {
	b         *builder
	outbounds map[string]xOutbound
	// exitFor is the exit made for an outbound followed by the next one, ("", "") for the
	// internet; an outbound in two chains becomes two exits.
	exitFor map[[2]string]int64
	// targets caches what each outbound tag became; nil means it could not be carried over.
	targets map[string]*target
	// sockopts caches each outbound's TCP options, so a note about one is made once.
	sockopts map[string]model.ExitSockopt
}

// target turns an outbound, and the outbounds it dials through, into a rule action.
func (r *routes) target(tag string) *target {
	if t, ok := r.targets[tag]; ok {
		return t
	}
	t := r.makeTarget(tag)
	r.targets[tag] = t
	return t
}

func (r *routes) makeTarget(tag string) *target {
	o, ok := r.outbounds[tag]
	where := "outbound " + tag
	if !ok {
		r.b.note(where, "not found among the outbounds")
		return nil
	}
	switch o.Protocol {
	case "blackhole":
		return &target{action: model.RuleBlock}
	case "freedom":
		if plainFreedom(o) {
			return &target{action: model.RuleDirect}
		}
	case "dns":
		r.b.note(where, "not carried over: Mintyx has no DNS outbound")
		return nil
	}
	// The chain this outbound dials through, nearest the server first.
	chain := []string{tag}
	for next := dialerProxy(o); next != ""; next = dialerProxy(r.outbounds[next]) {
		if slices.Contains(chain, next) {
			r.b.note(where, "not carried over: its dialer proxies go round in a circle")
			return nil
		}
		chain = append([]string{next}, chain...)
		if _, ok := r.outbounds[next]; !ok {
			r.b.note(where, "not carried over: it dials through %s, which is not among the outbounds", next)
			return nil
		}
	}
	if len(chain) > model.MaxExitHops {
		r.b.note(where, "not carried over: it dials through %d outbounds; Mintyx chains at most %d", len(chain)-1, model.MaxExitHops)
		return nil
	}
	// Every hop must carry over, or none is made.
	for _, t := range chain {
		if _, err := r.params(t); err != nil {
			r.b.note(where, "not carried over: %s: %v", map[bool]string{true: "it", false: "the outbound it dials through, " + t}[t == tag], err)
			return nil
		}
	}
	var first int64
	for i, t := range chain {
		next := ""
		if i+1 < len(chain) {
			next = chain[i+1]
		}
		id := r.exit(t, next)
		if id == 0 {
			return nil
		}
		if i == 0 {
			first = id
		}
	}
	// Each hop now points at the next.
	for i := 0; i+1 < len(chain); i++ {
		id := r.exitFor[[2]string{chain[i], chain[i+1]}]
		r.b.p.Exits[id-1].NextID = r.exitFor[[2]string{chain[i+1], nextOf(chain, i+1)}]
	}
	return &target{action: model.RuleExit, exitID: first}
}

func nextOf(chain []string, i int) string {
	if i+1 < len(chain) {
		return chain[i+1]
	}
	return ""
}

// exit makes, once, the exit for outbound tag followed by next ("" for the internet).
func (r *routes) exit(tag, next string) int64 {
	key := [2]string{tag, next}
	if id, ok := r.exitFor[key]; ok {
		return id
	}
	p, err := r.params(tag)
	if err != nil {
		return 0
	}
	name := cleanName(tag)
	if next != "" {
		name = cleanName(tag + " → " + next)
	}
	if name == "" {
		name = string(p.Protocol)
	}
	name = unique(name, func(n string) bool {
		return slices.ContainsFunc(r.b.p.Exits, func(e model.Exit) bool { return e.Name == n })
	})
	id := int64(len(r.b.p.Exits) + 1)
	r.b.p.Exits = append(r.b.p.Exits, model.Exit{ID: id, Name: name, Params: p, Sockopt: r.sockopt(tag, p.Protocol)})
	r.exitFor[key] = id
	return id
}

// params reads an outbound into an exit's parameters, a WireGuard endpoint name resolved.
func (r *routes) params(tag string) (model.ExitParams, error) {
	p, err := exitParams(r.outbounds[tag])
	if err != nil || p.Protocol != model.ExitWireGuard {
		return p, err
	}
	if _, err := netip.ParseAddr(p.Host); err == nil {
		return p, nil
	}
	if r.b.resolve == nil {
		return p, fmt.Errorf("its endpoint %s is a name, which was not looked up", p.Host)
	}
	ctx, cancel := context.WithTimeout(r.b.ctx, 5*time.Second)
	defer cancel()
	addrs, err := r.b.resolve(ctx, p.Host)
	if err != nil || len(addrs) == 0 {
		return p, fmt.Errorf("could not resolve its endpoint %s from this server", p.Host)
	}
	pick := addrs[0].Unmap()
	for _, a := range addrs {
		if a.Unmap().Is4() {
			pick = a.Unmap()
			break
		}
	}
	p.WireGuard.EndpointName, p.Host = p.Host, pick.String()
	return p, nil
}

// sockopt reads the TCP options outbound tag dials with. Those Mintyx cannot take are noted
// and left to the system; on an outbound that dials over UDP they do nothing, so they go quietly.
func (r *routes) sockopt(tag string, proto model.ExitProtocol) model.ExitSockopt {
	if o, ok := r.sockopts[tag]; ok {
		return o
	}
	var st struct {
		Sockopt struct {
			TCPFastOpen          any    `json:"tcpFastOpen"`
			TCPKeepAliveIdle     int    `json:"tcpKeepAliveIdle"`
			TCPKeepAliveInterval int    `json:"tcpKeepAliveInterval"`
			TCPCongestion        string `json:"tcpcongestion"`
		} `json:"sockopt"`
	}
	_ = json.Unmarshal(orEmptyRaw(r.outbounds[tag].StreamSettings), &st)
	x := st.Sockopt
	var o model.ExitSockopt
	if proto.Network() == model.TCP {
		// Xray takes true, or a positive number (a queue length, which only a listener uses).
		switch v := x.TCPFastOpen.(type) {
		case bool:
			o.TCPFastOpen = v
		case float64:
			o.TCPFastOpen = v > 0
		}
		where := "outbound " + tag
		keep := func(name string, v int) int {
			if v < 0 || v > model.MaxTCPKeepAlive {
				r.b.note(where, "its %s %d is not carried over; the system's value is used", name, v)
				return 0
			}
			return v
		}
		o.KeepAliveIdle = keep("tcpKeepAliveIdle", x.TCPKeepAliveIdle)
		o.KeepAliveInterval = keep("tcpKeepAliveInterval", x.TCPKeepAliveInterval)
		if c := x.TCPCongestion; c != "" {
			if slices.Contains(model.TCPCongestions, c) {
				o.Congestion = c
			} else {
				r.b.note(where, "its tcpcongestion %q is not carried over; the system's is used", c)
			}
		}
	}
	r.sockopts[tag] = o
	return o
}

func dialerProxy(o xOutbound) string {
	if o.ProxySettings != nil && o.ProxySettings.Tag != "" {
		return o.ProxySettings.Tag
	}
	var st struct {
		Sockopt struct {
			DialerProxy string `json:"dialerProxy"`
		} `json:"sockopt"`
	}
	_ = json.Unmarshal(orEmptyRaw(o.StreamSettings), &st)
	return st.Sockopt.DialerProxy
}

// plainFreedom reports whether a freedom outbound only sends traffic straight out, as Mintyx's
// direct does.
func plainFreedom(o xOutbound) bool {
	asIs := func(k string, v json.RawMessage) bool {
		return k == "domainStrategy" && (string(v) == `"AsIs"` || string(v) == `""`)
	}
	var set map[string]json.RawMessage
	_ = json.Unmarshal(orEmptyRaw(o.Settings), &set)
	for k, v := range set {
		if !asIs(k, v) {
			return false
		}
	}
	// The domain strategy may sit in sockopt instead, where newer Xray wants it.
	var st struct {
		Sockopt map[string]json.RawMessage `json:"sockopt"`
	}
	var rest map[string]json.RawMessage
	_ = json.Unmarshal(orEmptyRaw(o.StreamSettings), &st)
	_ = json.Unmarshal(orEmptyRaw(o.StreamSettings), &rest)
	delete(rest, "sockopt")
	for k, v := range st.Sockopt {
		if !asIs(k, v) {
			return false
		}
	}
	return len(rest) == 0 && o.SendThrough == "" && dialerProxy(o) == ""
}

func orEmptyRaw(b json.RawMessage) []byte {
	if len(b) == 0 || string(b) == "null" {
		return []byte("{}")
	}
	return b
}

// rule turns a routing rule into a Mintyx rule, or notes why it cannot.
func (r *routes) rule(n int, xr xRule) {
	b := r.b
	where := "routing rule " + strconv.Itoa(n)
	if xr.RuleTag != "" {
		where += " (" + xr.RuleTag + ")"
	}
	if slices.Contains(xr.InboundTag, "api") || xr.OutboundTag == "api" {
		return // 3x-ui's own stats API; Mintyx has its own.
	}
	if xr.Type != "" && xr.Type != "field" {
		b.note(where, "not carried over: type %q", xr.Type)
		return
	}
	if xr.BalancerTag != "" {
		b.note(where, "not carried over: Mintyx has no balancers")
		return
	}
	for name, v := range map[string]json.RawMessage{"port": xr.Port, "sourcePort": xr.SourcePort, "localIP": xr.LocalIP,
		"localPort": xr.LocalPort, "attrs": xr.Attrs, "vlessRoute": xr.VlessRoute, "process": xr.Process} {
		if len(v) > 0 && string(v) != "null" {
			b.note(where, "not carried over: Mintyx rules have no %s condition", name)
			return
		}
	}
	// Mintyx blocks the server's own and private networks on every line already.
	if xr.OutboundTag != "" && len(xr.IP) == 1 && xr.IP[0] == "geoip:private" && len(xr.Domain)+len(xr.User)+len(xr.InboundTag)+len(xr.Protocol)+len(xr.Source) == 0 && xr.Network == "" {
		if t := r.target(xr.OutboundTag); t != nil && t.action == model.RuleBlock {
			return
		}
	}
	rule := model.Rule{Name: cleanName(xr.RuleTag), Enabled: true, IPs: trimAll(xr.IP), Network: strings.ReplaceAll(xr.Network, " ", ""),
		Protocols: trimAll(xr.Protocol), Sources: trimAll(xr.Source)}
	for _, d := range xr.Domain {
		v, ok := domainMatcher(strings.TrimSpace(d))
		if !ok {
			b.note(where, "not carried over: domain %q has a form Mintyx rules do not take", d)
			return
		}
		rule.Domains = append(rule.Domains, v)
	}
	if len(xr.User) > 0 {
		rule.ClientIDs = []int64{}
		for _, u := range xr.User {
			if id, ok := b.clientOf[strings.TrimSpace(u)]; ok && !slices.Contains(rule.ClientIDs, id) {
				rule.ClientIDs = append(rule.ClientIDs, id)
			}
		}
		if len(rule.ClientIDs) == 0 {
			b.note(where, "not carried over: none of its users became visitors")
			return
		}
	}
	if len(xr.InboundTag) > 0 {
		rule.LineIDs = []int64{}
		for _, t := range xr.InboundTag {
			if id, ok := b.lineOf[strings.TrimSpace(t)]; ok && !slices.Contains(rule.LineIDs, id) {
				rule.LineIDs = append(rule.LineIDs, id)
			}
		}
		if len(rule.LineIDs) == 0 {
			b.note(where, "not carried over: none of its inbounds became lines")
			return
		}
	}
	t := r.target(xr.OutboundTag)
	if t == nil {
		b.note(where, "not carried over: its outbound %s was not", orDash(xr.OutboundTag))
		return
	}
	rule.Action, rule.ExitID = t.action, t.exitID
	checked, err := panel.CheckRule(rule)
	if err != nil {
		b.note(where, "not carried over: %v", err)
		return
	}
	checked.ID = int64(len(b.p.Rules) + 1)
	b.p.Rules = append(b.p.Rules, checked)
}

func trimAll(l []string) []string {
	var out []string
	for _, v := range l {
		if v = strings.TrimSpace(v); v != "" {
			out = append(out, v)
		}
	}
	return out
}

// domainMatcher writes a routing rule's domain the way Mintyx rules take it. A bare string and
// keyword: match anywhere in the name in Xray, which regexp: with the text quoted does too.
func domainMatcher(d string) (string, bool) {
	kind, value, found := strings.Cut(d, ":")
	if !found {
		return "regexp:" + regexp.QuoteMeta(d), d != ""
	}
	switch strings.ToLower(kind) {
	case "keyword":
		return "regexp:" + regexp.QuoteMeta(value), value != ""
	case "geosite", "domain", "full", "regexp":
		return d, true
	}
	return "", false
}

// exitParams reads an outbound into an exit, through the share link the exit would have, so it
// is checked exactly as a pasted link is.
func exitParams(o xOutbound) (model.ExitParams, error) {
	var none model.ExitParams
	var set map[string]json.RawMessage
	if err := json.Unmarshal(orEmptyRaw(o.Settings), &set); err != nil {
		return none, fmt.Errorf("its settings are not readable JSON")
	}
	switch o.Protocol {
	case "freedom":
		return freedomExit(o, set)
	case "wireguard":
		return wireGuardExit(set)
	}
	link, err := shareLink(o, set)
	if err != nil {
		return none, err
	}
	p, _, err := exitlink.Parse(link)
	if err != nil {
		return none, err
	}
	return p, nil
}

func freedomExit(o xOutbound, set map[string]json.RawMessage) (model.ExitParams, error) {
	var none model.ExitParams
	f := &model.FreedomParams{SendThrough: o.SendThrough}
	for k, v := range set {
		if k != "domainStrategy" {
			return none, fmt.Errorf("freedom %s is not supported", k)
		}
		_ = json.Unmarshal(v, &f.DomainStrategy)
	}
	var st struct {
		Sockopt map[string]json.RawMessage `json:"sockopt"`
	}
	var rest map[string]json.RawMessage
	_ = json.Unmarshal(orEmptyRaw(o.StreamSettings), &st)
	_ = json.Unmarshal(orEmptyRaw(o.StreamSettings), &rest)
	for k := range rest {
		if k != "sockopt" {
			return none, fmt.Errorf("freedom with %s is not supported", k)
		}
	}
	for k, v := range st.Sockopt {
		switch k {
		case "interface":
			_ = json.Unmarshal(v, &f.Interface)
		case "domainStrategy":
			// Where Xray now wants it; it wins over the deprecated settings.domainStrategy.
			_ = json.Unmarshal(v, &f.DomainStrategy)
		case "dialerProxy", "tcpFastOpen", "tcpKeepAliveIdle", "tcpKeepAliveInterval", "tcpcongestion":
			// The TCP options are read by sockopt.
		default:
			return none, fmt.Errorf("freedom with sockopt %s is not supported", k)
		}
	}
	if field, problem := f.Check(); problem != "" {
		return none, fmt.Errorf("%s %s", field, problem)
	}
	return model.ExitParams{Protocol: model.ExitFreedom, Freedom: f}, nil
}

func wireGuardExit(set map[string]json.RawMessage) (model.ExitParams, error) {
	var none model.ExitParams
	var w struct {
		SecretKey string   `json:"secretKey"`
		Address   []string `json:"address"`
		MTU       int      `json:"mtu"`
		Reserved  []int    `json:"reserved"`
		Peers     []struct {
			PublicKey    string `json:"publicKey"`
			PreSharedKey string `json:"preSharedKey"`
			Endpoint     string `json:"endpoint"`
			KeepAlive    int    `json:"keepAlive"`
		} `json:"peers"`
	}
	raw, _ := json.Marshal(set)
	if err := json.Unmarshal(raw, &w); err != nil {
		return none, fmt.Errorf("its WireGuard settings are not readable (%v)", err)
	}
	if len(w.Peers) != 1 {
		return none, fmt.Errorf("WireGuard with %d peers is not supported; an exit dials one", len(w.Peers))
	}
	peer := w.Peers[0]
	return exitlink.BuildWireGuard(exitlink.WireGuardFields{
		PrivateKey: w.SecretKey, PreSharedKey: peer.PreSharedKey, Addresses: w.Address, PublicKey: peer.PublicKey,
		Endpoint: peer.Endpoint, Reserved: w.Reserved, MTU: w.MTU, KeepAlive: peer.KeepAlive,
	})
}

// newToken is a random subscription token, as the panel makes them.
func newToken() string {
	var b [32]byte
	_, _ = rand.Read(b[:])
	return base64.RawURLEncoding.EncodeToString(b[:])
}
