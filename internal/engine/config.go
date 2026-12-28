// Package engine turns lines and clients into an Xray config and supervises the Xray process.
package engine

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/netip"
	"regexp"
	"slices"
	"sort"
	"strconv"

	"github.com/Link2theWorld/mintyx/internal/model"
)

const (
	apiTag     = "api"
	directTag  = "direct"
	forwardTag = "forward"
	blockTag   = "block"

	vlessVisionFlow = "xtls-rprx-vision"
	defaultLogLevel = "warning"
	// DefaultConnIdle is policy.levels.0.connIdle in seconds. Xray's own default keeps an idle
	// connection open for 300s; closing it sooner frees the server's sockets and keeps clients from
	// holding long-lived quiet tunnels that stand out.
	DefaultConnIdle = 180
	// DefaultHandshake is Xray's own policy handshake: seconds a new connection has to finish
	// its handshake. It is only written into the config when set to something else.
	DefaultHandshake = 4
)

// Options carries the panel-wide settings that are not part of any line.
type Options struct {
	// APIPort is the 127.0.0.1 port the gRPC API listens on. It takes no credential, so it
	// serves StatsService alone: any local program can reach it.
	APIPort int
	// LogLevel is Xray's log.loglevel: debug, info, warning, error or none. Empty means warning.
	LogLevel string
	// ConnIdle is how many seconds a connection may stay idle before Xray closes it
	// (policy connIdle). Zero means DefaultConnIdle.
	ConnIdle int
	// Handshake is how many seconds a new connection has to finish its handshake (policy
	// handshake). Zero leaves Xray's DefaultHandshake.
	Handshake int
	// Policy is what every line blocks and how the server reaches out. The zero value blocks
	// nothing beyond private addresses and leaves Xray's own DNS and address family choice.
	Policy model.TrafficPolicy
	// Rules apply in order after the policy's blocks and before visitors' and lines' exits.
	Rules []model.Rule
	// FallbackExitID is the first exit of the chain that traffic nothing else claimed leaves
	// through; 0 sends it straight out.
	FallbackExitID int64
}

// APIAddr is the host:port the stats query and other API clients dial.
func (o Options) APIAddr() string { return "127.0.0.1:" + strconv.Itoa(o.APIPort) }

// LineError reports a line whose fields cannot form a valid inbound.
type LineError struct {
	LineID  int64
	Field   string
	Problem string
}

func (e *LineError) Error() string {
	return fmt.Sprintf("line %d: %s: %s", e.LineID, e.Field, e.Problem)
}

// ClientError reports a client that cannot be expressed as an Xray user.
type ClientError struct {
	ClientID int64
	Field    string
	Problem  string
}

func (e *ClientError) Error() string {
	return fmt.Sprintf("client %d: %s: %s", e.ClientID, e.Field, e.Problem)
}

// OptionsError reports an invalid Options value.
type OptionsError struct {
	Field   string
	Problem string
}

func (e *OptionsError) Error() string {
	return fmt.Sprintf("engine options: %s: %s", e.Field, e.Problem)
}

// InboundTag is the Xray inbound tag of a line; it is stable across rebuilds.
func InboundTag(lineID int64) string { return "line-" + strconv.FormatInt(lineID, 10) }

// privateDestinations are blocked so clients cannot reach the server's LAN or loopback.
// Listed as CIDRs rather than geoip:private so the config does not depend on geoip.dat.
var privateDestinations = []string{
	"0.0.0.0/8",
	"10.0.0.0/8",
	"100.64.0.0/10",
	"127.0.0.0/8",
	"169.254.0.0/16",
	"172.16.0.0/12",
	"192.0.0.0/24",
	"192.168.0.0/16",
	"198.18.0.0/15",
	"224.0.0.0/3",
	"::/128",
	"::1/128",
	"fc00::/7",
	"fe80::/10",
	"ff00::/8",
}

// loopbackDestinations are this server itself. A forward line may lead anywhere else: whatever
// listens on loopback alone, Xray's API among it, would be open to anyone who reaches the line.
var loopbackDestinations = []string{"0.0.0.0/8", "127.0.0.0/8", "::/128", "::1/128"}

// refuseAtDial is the settings of a freedom outbound that will not connect to ips. The routing
// rule that blocks private destinations judges the name a visitor asked for, or the one sniffing
// found in their request, and resolves it apart from the connection, so a name can pass the rule
// and still lead to the server's own network. This check is on the address actually dialled.
// Xray makes it by itself behind VLESS, Trojan, Hysteria2 and Shadowsocks, but not behind SOCKS,
// which SOCKS5 and Naive lines are, nor behind forward lines.
func refuseAtDial(ips []string) obj {
	return obj{"finalRules": []any{obj{"action": "block", "ip": slices.Clone(ips)}}}
}

// sniffing is on every line's inbound. Without it a client that connects by IP never matches a
// rule by domain, and BitTorrent cannot be told apart. routeOnly keeps the destination the client
// asked for: the sniffed name only feeds routing.
func sniffing() obj {
	return obj{"enabled": true, "destOverride": []string{"http", "tls", "quic"}, "routeOnly": true}
}

// forceIPv4 is the domain strategy that resolves names to IPv4 only and never dials IPv6.
const forceIPv4 = "ForceIPv4"

var (
	shortIDPattern  = regexp.MustCompile(`^([0-9a-f]{2}){0,8}$`)
	validLogLevels  = map[string]bool{"debug": true, "info": true, "warning": true, "error": true, "none": true}
	realityKeyBytes = 32
)

type obj = map[string]any

// BuildConfig returns the complete Xray JSON config for the enabled lines and clients, with
// lines that have an exit leaving through it. Output is deterministic: inputs are ordered by
// ID and all objects are maps, which encoding/json sorts.
func BuildConfig(lines []model.Line, clients []model.Client, exits []model.Exit, opt Options) ([]byte, error) {
	if opt.APIPort < 1 || opt.APIPort > 65535 {
		return nil, &OptionsError{Field: "APIPort", Problem: fmt.Sprintf("%d is not a port number", opt.APIPort)}
	}
	logLevel := opt.LogLevel
	if logLevel == "" {
		logLevel = defaultLogLevel
	}
	if !validLogLevels[logLevel] {
		return nil, &OptionsError{Field: "LogLevel", Problem: fmt.Sprintf("unknown level %q", logLevel)}
	}
	connIdle := opt.ConnIdle
	if connIdle == 0 {
		connIdle = DefaultConnIdle
	}
	if connIdle < 0 {
		return nil, &OptionsError{Field: "ConnIdle", Problem: fmt.Sprintf("%d is not a number of seconds", opt.ConnIdle)}
	}
	if opt.Handshake < 0 {
		return nil, &OptionsError{Field: "Handshake", Problem: fmt.Sprintf("%d is not a number of seconds", opt.Handshake)}
	}
	level := obj{
		"connIdle":          connIdle,
		"statsUserUplink":   true,
		"statsUserDownlink": true,
	}
	if opt.Handshake > 0 {
		level["handshake"] = opt.Handshake
	}

	active := enabledClients(clients)
	// Hysteria2 tells visitors apart by password alone, so two may not share one.
	hy2 := map[string]int64{}
	for _, c := range active {
		if c.Secret == "" {
			return nil, &ClientError{ClientID: c.ID, Field: "Secret", Problem: "empty"}
		}
		if other, ok := hy2[c.HysteriaPassword()]; ok {
			return nil, &ClientError{ClientID: c.ID, Field: "HY2Secret", Problem: fmt.Sprintf("the same Hysteria2 password as client %d", other)}
		}
		hy2[c.HysteriaPassword()] = c.ID
	}

	enabled, err := resolveTargets(lines, enabledLines(lines))
	if err != nil {
		return nil, err
	}
	if err := checkPorts(enabled, opt.APIPort); err != nil {
		return nil, err
	}

	inbounds := []any{obj{
		"tag":      apiTag,
		"listen":   "127.0.0.1",
		"port":     opt.APIPort,
		"protocol": "tunnel",
		"settings": obj{"rewriteAddress": "127.0.0.1"},
	}}
	for _, l := range enabled {
		on := OnLine(active, l.ID)
		in, err := buildInbound(l, on)
		if err != nil {
			return nil, err
		}
		inbounds = append(inbounds, in)
	}
	rt, err := route(enabled, active, exits, opt.Rules, opt.FallbackExitID)
	if err != nil {
		return nil, err
	}
	exitOutbounds, routeRules := rt.outbounds, rt.rules()
	// IPIfNonMatch resolves a domain only when no rule matched it by name. With only the block
	// rules nothing else does, so a name pointing at a LAN address meets the private block
	// resolved. A rule that matches by visitor, line, domain or anything but the destination
	// address would match such a name first, though, so with any of them the block rule must
	// resolve on its own (IPOnDemand) or the name would slip past it.
	domainStrategy := "IPIfNonMatch"
	if len(routeRules) > 0 {
		domainStrategy = "IPOnDemand"
	}

	direct := obj{"tag": directTag, "protocol": "freedom", "settings": refuseAtDial(privateDestinations)}
	// direct stays first: Xray sends anything no rule matches to the first outbound.
	outbounds := []any{direct, obj{"tag": blockTag, "protocol": "blackhole"}}
	// Forward lines leave through their own outbound: their targets may be on the server's network.
	var forward obj
	if slices.ContainsFunc(enabled, func(l model.Line) bool { return l.Protocol == model.Forward }) {
		forward = obj{"tag": forwardTag, "protocol": "freedom", "settings": refuseAtDial(loopbackDestinations)}
		outbounds = append(outbounds, forward)
	}
	if opt.Policy.IPv4Only {
		// Every outbound, direct included, takes its domain strategy in sockopt: Xray deprecated
		// freedom's settings.domainStrategy in favour of it.
		setSockopt(direct, "domainStrategy", forceIPv4)
		if forward != nil {
			setSockopt(forward, "domainStrategy", forceIPv4)
		}
		for _, out := range exitOutbounds {
			o := out.(obj)
			// A freedom exit whose admin chose a strategy keeps it.
			if o["protocol"] == "freedom" && sockoptHas(o, "domainStrategy") {
				continue
			}
			setSockopt(o, "domainStrategy", forceIPv4)
			// A WireGuard exit resolves what it carries itself, by its own setting.
			if settings, ok := o["settings"].(obj); ok && o["protocol"] == "wireguard" {
				settings["domainStrategy"] = forceIPv4
			}
		}
	}
	rules := []any{obj{"inboundTag": []string{apiTag}, "outboundTag": apiTag}}
	rules = append(rules, forwardRules(enabled)...)
	rules = append(rules, obj{"ip": privateDestinations, "outboundTag": blockTag})
	rules = append(rules, policyRules(opt.Policy)...)

	cfg := obj{
		"log": obj{"loglevel": logLevel},
		"api": obj{
			"tag": apiTag,
			// HandlerService would let any local program list the visitors' UUIDs and add or
			// remove users and inbounds; the panel restarts Xray to change its config instead.
			"services": []string{"StatsService"},
		},
		"stats": obj{},
		"policy": obj{
			"levels": obj{"0": level},
		},
		"inbounds":  inbounds,
		"outbounds": append(outbounds, exitOutbounds...),
		"routing": obj{
			// Lines with exits come after the block rules; see domainStrategy above.
			"domainStrategy": domainStrategy,
			"rules":          append(rules, routeRules...),
		},
	}
	if opt.Policy.IPv4Only {
		servers := opt.Policy.DNSServers
		if len(servers) == 0 {
			servers = model.DefaultDNSServers()
		}
		cfg["dns"] = obj{"servers": servers, "queryStrategy": "UseIPv4"}
	}
	return json.MarshalIndent(cfg, "", "  ")
}

// policyRules are the policy's block rules, which go after the private address block and before
// any line's exit. A domain and an IP in one Xray rule must both match, so mainland China takes
// two rules.
func policyRules(p model.TrafficPolicy) []any {
	var rules []any
	if p.BlockChina {
		rules = append(rules,
			obj{"domain": []string{"geosite:cn"}, "outboundTag": blockTag},
			obj{"ip": []string{"geoip:cn"}, "outboundTag": blockTag})
	}
	if p.BlockBitTorrent {
		rules = append(rules, obj{"protocol": []string{"bittorrent"}, "outboundTag": blockTag})
	}
	if p.BlockIPv6 {
		rules = append(rules, obj{"ip": []string{"::/0"}, "outboundTag": blockTag})
	}
	return rules
}

// setSockopt sets one streamSettings.sockopt field of outbound out, keeping the others.
// sockoptHas says whether out's sockopt sets key.
func sockoptHas(out obj, key string) bool {
	stream, _ := out["streamSettings"].(obj)
	sockopt, _ := stream["sockopt"].(obj)
	_, ok := sockopt[key]
	return ok
}

func setSockopt(out obj, key string, value any) {
	stream, _ := out["streamSettings"].(obj)
	if stream == nil {
		stream = obj{}
		out["streamSettings"] = stream
	}
	sockopt, _ := stream["sockopt"].(obj)
	if sockopt == nil {
		sockopt = obj{}
		stream["sockopt"] = sockopt
	}
	sockopt[key] = value
}

// tripSwitch is the sockopt that turns on what Mintyx's own build of Xray-core adds (build/xray): on
// a Shadowsocks 2022 outbound, telling the exit how far away visitors are; on a Shadowsocks 2022
// inbound, marking connections to websites with it. Any other Xray takes it for an option of some
// other operating system and passes over it.
func tripSwitch() []any { return []any{obj{"system": "mintyx", "type": "trip"}} }

func enabledLines(lines []model.Line) []model.Line {
	var out []model.Line
	for _, l := range lines {
		if l.Enabled {
			out = append(out, l)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].ID < out[j].ID })
	return out
}

func enabledClients(clients []model.Client) []model.Client {
	var out []model.Client
	for _, c := range clients {
		if c.Enabled() {
			out = append(out, c)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].ID < out[j].ID })
	return out
}

// OnLine is the visitors among clients that may use line id, in the same order.
func OnLine(clients []model.Client, id int64) []model.Client {
	var out []model.Client
	for _, c := range clients {
		if c.OnLine(id) {
			out = append(out, c)
		}
	}
	return out
}

// checkPorts rejects two listeners on the same port and transport; Xray's -test does not bind, so it would not catch this.
func checkPorts(lines []model.Line, apiPort int) error {
	type key struct {
		port    int
		network model.Network
	}
	owner := map[key]string{{apiPort, model.TCP}: "the API inbound"}
	for _, l := range lines {
		if l.Port < 1 || l.Port > 65535 {
			return &LineError{LineID: l.ID, Field: "Port", Problem: fmt.Sprintf("%d is not a port number", l.Port)}
		}
		networks := l.Networks()
		for _, network := range networks {
			k := key{l.Port, network}
			if other, taken := owner[k]; taken {
				port := strconv.Itoa(l.Port)
				if len(networks) > 1 {
					port += "/" + string(network)
				}
				return &LineError{LineID: l.ID, Field: "Port", Problem: fmt.Sprintf("%s is already used by %s", port, other)}
			}
			owner[k] = fmt.Sprintf("line %d", l.ID)
		}
		// Caddy listens on a Naive line's port; Xray takes its traffic on the relay port.
		if l.Protocol == model.Naive && l.Naive != nil {
			p := l.Naive.RelayPort
			if p < 1 || p > 65535 {
				return &LineError{LineID: l.ID, Field: "Naive.RelayPort", Problem: fmt.Sprintf("%d is not a port number", p)}
			}
			k := key{p, model.TCP}
			if other, taken := owner[k]; taken {
				return &LineError{LineID: l.ID, Field: "Naive.RelayPort", Problem: fmt.Sprintf("%d is already used by %s", p, other)}
			}
			owner[k] = fmt.Sprintf("line %d's relay", l.ID)
		}
	}
	return nil
}

func buildInbound(l model.Line, clients []model.Client) (obj, error) {
	if err := checkParamsMatch(l); err != nil {
		return nil, err
	}
	in := obj{"tag": InboundTag(l.ID), "port": l.Port, "sniffing": sniffing()}
	if l.Listen != "" {
		in["listen"] = l.Listen
	}
	switch l.Protocol {
	case model.VLESSReality:
		stream, err := realityStream(l)
		if err != nil {
			return nil, err
		}
		in["protocol"] = "vless"
		in["settings"] = vlessSettings(clients, vlessVisionFlow)
		in["streamSettings"] = stream
	case model.VLESSXHTTP:
		stream, err := xhttpStream(l)
		if err != nil {
			return nil, err
		}
		in["protocol"] = "vless"
		in["settings"] = vlessSettings(clients, "")
		in["streamSettings"] = stream
	case model.Hysteria2:
		stream, err := hysteria2Stream(l)
		if err != nil {
			return nil, err
		}
		users := make([]any, 0, len(clients))
		for _, c := range clients {
			users = append(users, obj{"auth": c.HysteriaPassword(), "email": c.StatsTag()})
		}
		in["protocol"] = "hysteria"
		in["settings"] = obj{"version": 2, "users": users}
		in["streamSettings"] = stream
	case model.Forward:
		// Nobody signs in, and the destination is fixed: there is nothing to sniff for.
		f := l.Forward
		delete(in, "sniffing")
		in["protocol"] = "tunnel"
		in["settings"] = obj{"rewriteAddress": f.Host, "rewritePort": f.Port, "allowedNetwork": string(f.Network)}
	case model.Naive:
		// Caddy owns the public port and passes each visitor's tunnels on as SOCKS, signed in
		// with the visitor's stats tag, which Xray counts the traffic under.
		accounts := make([]any, 0, len(clients))
		for _, c := range clients {
			accounts = append(accounts, obj{"user": c.StatsTag(), "pass": c.Secret})
		}
		in["listen"] = "127.0.0.1"
		in["port"] = l.Naive.RelayPort
		in["protocol"] = "socks"
		in["settings"] = obj{"auth": "password", "accounts": accounts, "udp": false}
	case model.Shadowsocks:
		// Multi-user Shadowsocks 2022: the method and the server's key at the top, then each
		// visitor's own key, which Xray counts the visitor's traffic under by its email.
		p := l.Shadowsocks
		users := make([]any, 0, len(clients))
		for _, c := range clients {
			users = append(users, obj{"password": c.SSKey(p.Method), "email": c.StatsTag()})
		}
		// With no users Xray would run the inbound single-user, on the server key alone, which every
		// visitor's link carries: a line whose visitors are all gone would let in anyone who ever had
		// one. It gets one user nobody holds instead, so it keeps its port and lets no one in.
		if len(users) == 0 {
			users = append(users, obj{"password": placeholderKey(l.ID, p.Method)})
		}
		in["protocol"] = "shadowsocks"
		in["settings"] = obj{"method": p.Method, "password": p.Key, "clients": users, "network": "tcp,udp"}
		if p.MatchRTT {
			setSockopt(in, "customSockopt", tripSwitch())
		}
	case model.SOCKS:
		// Xray counts a SOCKS5 user's traffic under the user name, so that is the stats tag. With no
		// accounts it turns every client away.
		accounts := make([]any, 0, len(clients))
		for _, c := range clients {
			accounts = append(accounts, obj{"user": c.StatsTag(), "pass": c.SOCKSPassword()})
		}
		in["protocol"] = "socks"
		in["settings"] = obj{"auth": "password", "accounts": accounts, "udp": true}
	}
	return in, nil
}

// placeholderSeed is made afresh each time the panel starts. Keys worked out from it stay the same
// while it runs, so a config built twice is built the same and Xray is not restarted for nothing,
// and no one outside the process can work them out.
var placeholderSeed = func() []byte {
	b := make([]byte, 32)
	_, _ = rand.Read(b)
	return b
}()

// placeholderKey is the key of the one user a Shadowsocks 2022 line with no visitors gets.
func placeholderKey(lineID int64, method string) string {
	m := hmac.New(sha256.New, placeholderSeed)
	m.Write([]byte("mintyx shadowsocks placeholder\x00" + strconv.FormatInt(lineID, 10)))
	return base64.StdEncoding.EncodeToString(m.Sum(nil)[:model.SSKeySize(method)])
}

func checkParamsMatch(l model.Line) error {
	if !l.Protocol.Valid() {
		return &LineError{LineID: l.ID, Field: "Protocol", Problem: fmt.Sprintf("unknown protocol %q", l.Protocol)}
	}
	set := map[model.Protocol]bool{
		model.VLESSReality: l.Reality != nil,
		model.VLESSXHTTP:   l.XHTTP != nil,
		model.Hysteria2:    l.Hysteria2 != nil,
		model.Naive:        l.Naive != nil,
		model.Forward:      l.Forward != nil,
		model.Shadowsocks:  l.Shadowsocks != nil,
		model.SOCKS:        l.SOCKS != nil,
	}
	fields := map[model.Protocol]string{
		model.VLESSReality: "Reality",
		model.VLESSXHTTP:   "XHTTP",
		model.Hysteria2:    "Hysteria2",
		model.Naive:        "Naive",
		model.Forward:      "Forward",
		model.Shadowsocks:  "Shadowsocks",
		model.SOCKS:        "SOCKS",
	}
	if !set[l.Protocol] {
		return &LineError{LineID: l.ID, Field: fields[l.Protocol], Problem: "missing for protocol " + string(l.Protocol)}
	}
	for _, p := range []model.Protocol{model.VLESSReality, model.VLESSXHTTP, model.Hysteria2, model.Naive, model.Forward,
		model.Shadowsocks, model.SOCKS} {
		if p != l.Protocol && set[p] {
			return &LineError{LineID: l.ID, Field: fields[p], Problem: "set on a " + string(l.Protocol) + " line"}
		}
	}
	if l.Listen != "" {
		if a, err := netip.ParseAddr(l.Listen); err != nil || a.Zone() != "" || a.String() != l.Listen {
			return &LineError{LineID: l.ID, Field: "Listen", Problem: fmt.Sprintf("%q is not an IP address", l.Listen)}
		}
	}
	if s := l.Shadowsocks; s != nil {
		size := model.SSKeySize(s.Method)
		if size == 0 {
			return &LineError{LineID: l.ID, Field: "Shadowsocks.Method", Problem: fmt.Sprintf("%q is not %s or %s", s.Method, model.SS2022AES128, model.SS2022AES256)}
		}
		if b, err := base64.StdEncoding.DecodeString(s.Key); err != nil || len(b) != size {
			return &LineError{LineID: l.ID, Field: "Shadowsocks.Key", Problem: fmt.Sprintf("not standard base64 of %d bytes", size)}
		}
	}
	if f := l.Forward; f != nil {
		switch {
		case f.Host == "":
			return &LineError{LineID: l.ID, Field: "Forward.Host", Problem: "empty"}
		case f.Port < 1 || f.Port > 65535:
			return &LineError{LineID: l.ID, Field: "Forward.Port", Problem: fmt.Sprintf("%d is not a port number", f.Port)}
		case f.Network != model.TCP && f.Network != model.UDP:
			return &LineError{LineID: l.ID, Field: "Forward.Network", Problem: fmt.Sprintf("unknown value %q", f.Network)}
		}
		for _, src := range f.Sources {
			if _, err := netip.ParsePrefix(src); err != nil {
				if _, err := netip.ParseAddr(src); err != nil {
					return &LineError{LineID: l.ID, Field: "Forward.Sources", Problem: fmt.Sprintf("%q is not an address or range", src)}
				}
			}
		}
	}
	return nil
}

// forwardRules send each forward line's traffic straight out through the forward outbound, ahead
// of the private-address block and everything after it: the line's target is the admin's choice,
// a machine on the server's own network included. A line that lets in only some sources blocks
// everyone else.
func forwardRules(lines []model.Line) []any {
	var rules []any
	for _, l := range lines {
		if l.Protocol != model.Forward || l.Forward == nil {
			continue
		}
		tag := []string{InboundTag(l.ID)}
		if len(l.Forward.Sources) == 0 {
			rules = append(rules, obj{"inboundTag": tag, "outboundTag": forwardTag})
			continue
		}
		rules = append(rules,
			obj{"inboundTag": tag, "source": slices.Clone(l.Forward.Sources), "outboundTag": forwardTag},
			obj{"inboundTag": tag, "outboundTag": blockTag})
	}
	return rules
}

func vlessSettings(clients []model.Client, flow string) obj {
	list := make([]any, 0, len(clients))
	for _, c := range clients {
		u := obj{"id": c.Secret, "email": c.StatsTag()}
		if flow != "" {
			u["flow"] = flow
		}
		list = append(list, u)
	}
	return obj{"clients": list, "decryption": "none"}
}

// resolveTargets points each REALITY line that fronts a Naive line at where that line listens
// now. The lines are copies: the caller's are not changed.
func resolveTargets(lines, enabled []model.Line) ([]model.Line, error) {
	out := slices.Clone(enabled)
	for i, l := range out {
		if l.Protocol != model.VLESSReality || l.Reality == nil || l.Reality.TargetLineID == 0 {
			continue
		}
		id := l.Reality.TargetLineID
		k := slices.IndexFunc(enabled, func(t model.Line) bool { return t.ID == id })
		if k < 0 || enabled[k].Protocol != model.Naive {
			return nil, &LineError{LineID: l.ID, Field: "Reality.TargetLineID", Problem: fmt.Sprintf("line %d is not an enabled Naive line", id)}
		}
		p := *l.Reality
		p.Target = model.NaiveTarget(lines, enabled[k])
		out[i].Reality = &p
	}
	return out, nil
}

func realityStream(l model.Line) (obj, error) {
	p := l.Reality
	bad := func(field, problem string) error {
		return &LineError{LineID: l.ID, Field: "Reality." + field, Problem: problem}
	}
	if len(p.ServerNames) == 0 {
		return nil, bad("ServerNames", "empty")
	}
	for _, n := range p.ServerNames {
		if n == "" {
			return nil, bad("ServerNames", "has an empty name")
		}
	}
	if p.Target == "" {
		return nil, bad("Target", "empty")
	}
	if !hasHostPort(p.Target) {
		return nil, bad("Target", fmt.Sprintf("%q is not host:port", p.Target))
	}
	if raw, err := decodeKey(p.PrivateKey); err != nil || len(raw) != realityKeyBytes {
		return nil, bad("PrivateKey", "not a base64url X25519 key")
	}
	if len(p.ShortIDs) == 0 {
		return nil, bad("ShortIDs", "empty")
	}
	for _, id := range p.ShortIDs {
		if !shortIDPattern.MatchString(id) {
			return nil, bad("ShortIDs", fmt.Sprintf("%q is not 0-16 lowercase hex digits of even length", id))
		}
	}
	return obj{
		"network":  "raw",
		"security": "reality",
		"realitySettings": obj{
			"target":      p.Target,
			"serverNames": p.ServerNames,
			"privateKey":  p.PrivateKey,
			"shortIds":    p.ShortIDs,
		},
	}, nil
}

func hasHostPort(s string) bool {
	host, port, ok := cutLast(s, ':')
	if !ok || host == "" {
		return false
	}
	n, err := strconv.Atoi(port)
	return err == nil && n > 0 && n <= 65535
}

func cutLast(s string, sep byte) (before, after string, found bool) {
	for i := len(s) - 1; i >= 0; i-- {
		if s[i] == sep {
			return s[:i], s[i+1:], true
		}
	}
	return s, "", false
}

func xhttpStream(l model.Line) (obj, error) {
	p := l.XHTTP
	bad := func(field, problem string) error {
		return &LineError{LineID: l.ID, Field: "XHTTP." + field, Problem: problem}
	}
	if p.Path == "" || p.Path[0] != '/' {
		return nil, bad("Path", fmt.Sprintf("%q must start with /", p.Path))
	}
	stream := obj{
		"network":       "xhttp",
		"xhttpSettings": obj{"path": p.Path, "mode": "auto"},
	}
	switch p.Security {
	case model.XHTTPPlain:
		stream["security"] = "none"
	case model.XHTTPTLS:
		if p.CertFile == "" {
			return nil, bad("CertFile", "empty with tls security")
		}
		if p.KeyFile == "" {
			return nil, bad("KeyFile", "empty with tls security")
		}
		tls := obj{"certificates": []any{obj{"certificateFile": p.CertFile, "keyFile": p.KeyFile}}}
		if p.Domain != "" {
			tls["serverName"] = p.Domain
		}
		stream["security"] = "tls"
		stream["tlsSettings"] = tls
	default:
		return nil, bad("Security", fmt.Sprintf("unknown value %q", p.Security))
	}
	return stream, nil
}

func hysteria2Stream(l model.Line) (obj, error) {
	p := l.Hysteria2
	bad := func(field, problem string) error {
		return &LineError{LineID: l.ID, Field: "Hysteria2." + field, Problem: problem}
	}
	if p.CertFile == "" {
		return nil, bad("CertFile", "empty; Hysteria2 runs over QUIC and needs a certificate")
	}
	if p.KeyFile == "" {
		return nil, bad("KeyFile", "empty")
	}
	tls := obj{
		"alpn":         []string{"h3"},
		"certificates": []any{obj{"certificateFile": p.CertFile, "keyFile": p.KeyFile}},
	}
	if p.Domain != "" {
		tls["serverName"] = p.Domain
	}
	stream := obj{
		"network":          "hysteria",
		"security":         "tls",
		"tlsSettings":      tls,
		"hysteriaSettings": obj{"version": 2},
	}
	if p.ObfsPassword != "" {
		stream["finalmask"] = obj{"udp": []any{obj{
			"type":     "salamander",
			"settings": obj{"password": p.ObfsPassword},
		}}}
	}
	return stream, nil
}
