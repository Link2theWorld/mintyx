package engine

import (
	"encoding/base64"
	"errors"
	"fmt"
	"net"
	"net/netip"
	"slices"
	"strconv"
	"strings"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// visionUDP443Flow is Vision that also carries UDP/443, which a hop behind it needs when that hop
// sends UDP packets to its server (see sendsUDP) and the server listens on 443: plain Vision
// refuses UDP/443 traffic.
const visionUDP443Flow = "xtls-rprx-vision-udp443"

// sendsUDP reports whether an exit of protocol p, dialled through another exit, sends UDP packets
// to its server through it: Hysteria2 and WireGuard run over UDP, and Shadowsocks and SOCKS5
// relay their UDP as UDP. VLESS and Trojan carry UDP inside their TCP connection.
func sendsUDP(p model.ExitProtocol) bool {
	switch p {
	case model.ExitHysteria2, model.ExitWireGuard, model.ExitShadowsocks, model.ExitSOCKS:
		return true
	}
	return false
}

// ExitError reports an exit that cannot be expressed as an Xray outbound, or a broken chain.
type ExitError struct {
	ExitID  int64
	Field   string
	Problem string
}

func (e *ExitError) Error() string {
	return fmt.Sprintf("exit %d: %s: %s", e.ExitID, e.Field, e.Problem)
}

// ExitTag is the outbound tag for a path of exits, first exit first: "via-3", "via-3-7".
// IDs rather than names, so renaming an exit never changes the config.
func ExitTag(path []int64) string {
	var b strings.Builder
	b.WriteString("via")
	for _, id := range path {
		b.WriteByte('-')
		b.WriteString(strconv.FormatInt(id, 10))
	}
	return b.String()
}

var ssMethods = map[string]bool{
	"aes-128-gcm": true, "aes-256-gcm": true, "chacha20-poly1305": true, "chacha20-ietf-poly1305": true,
	"xchacha20-poly1305": true, "xchacha20-ietf-poly1305": true,
	"2022-blake3-aes-128-gcm": true, "2022-blake3-aes-256-gcm": true, "2022-blake3-chacha20-poly1305": true,
}

// ExitOutbound is the Xray outbound that dials exit p. dialer is the tag of the outbound it
// connects through ("" to dial directly); udpNext means the next hop, dialled through this one,
// sends UDP packets to its server (see sendsUDP), so Vision must let UDP/443 pass. This exit
// then carries nothing but that hop's traffic, so no visitor's QUIC gets past Vision either way.
func ExitOutbound(id int64, tag string, p model.ExitParams, dialer string, udpNext bool) (map[string]any, error) {
	bad := func(field, problem string) error { return &ExitError{ExitID: id, Field: field, Problem: problem} }
	if p.Protocol != model.ExitFreedom {
		if p.Host == "" {
			return nil, bad("Host", "empty")
		}
		if p.Port < 1 || p.Port > 65535 {
			return nil, bad("Port", fmt.Sprintf("%d is not a port number", p.Port))
		}
	}
	out := obj{"tag": tag}
	var stream obj
	var err error
	switch p.Protocol {
	case model.ExitVLESS:
		if p.Secret == "" {
			return nil, bad("Secret", "empty")
		}
		enc := p.Encryption
		if enc == "" {
			enc = "none"
		}
		settings := obj{"address": p.Host, "port": p.Port, "id": p.Secret, "encryption": enc}
		if flow := p.Flow; flow != "" {
			if udpNext && flow == vlessVisionFlow {
				flow = visionUDP443Flow
			}
			settings["flow"] = flow
		}
		out["protocol"], out["settings"] = "vless", settings
		if stream, err = exitStream(p, bad); err != nil {
			return nil, err
		}
	case model.ExitTrojan:
		if p.Secret == "" {
			return nil, bad("Secret", "empty")
		}
		out["protocol"] = "trojan"
		out["settings"] = obj{"address": p.Host, "port": p.Port, "password": p.Secret}
		if stream, err = exitStream(p, bad); err != nil {
			return nil, err
		}
	case model.ExitShadowsocks:
		if !ssMethods[p.Method] {
			return nil, bad("Method", fmt.Sprintf("%q is not a cipher Xray supports", p.Method))
		}
		if p.Secret == "" {
			return nil, bad("Secret", "empty")
		}
		out["protocol"] = "shadowsocks"
		out["settings"] = obj{"address": p.Host, "port": p.Port, "method": p.Method, "password": p.Secret}
	case model.ExitSOCKS:
		settings := obj{"address": p.Host, "port": p.Port}
		if p.Username != "" {
			settings["user"], settings["pass"] = p.Username, p.Secret
		}
		out["protocol"], out["settings"] = "socks", settings
	case model.ExitHysteria2:
		if p.Secret == "" {
			return nil, bad("Secret", "empty")
		}
		tls := obj{"alpn": []string{"h3"}}
		if p.TLS != nil {
			if p.TLS.ServerName != "" {
				tls["serverName"] = p.TLS.ServerName
			}
			if p.TLS.PinSHA256 != "" {
				tls["pinnedPeerCertSha256"] = p.TLS.PinSHA256
			}
		}
		out["protocol"] = "hysteria"
		out["settings"] = obj{"version": 2, "address": p.Host, "port": p.Port}
		stream = obj{
			"network":          "hysteria",
			"hysteriaSettings": obj{"version": 2, "auth": p.Secret},
			"security":         "tls",
			"tlsSettings":      tls,
		}
		if p.ObfsPassword != "" {
			stream["finalmask"] = obj{"udp": []any{obj{"type": "salamander", "settings": obj{"password": p.ObfsPassword}}}}
		}
	case model.ExitWireGuard:
		settings, err := wireGuardSettings(p, bad)
		if err != nil {
			return nil, err
		}
		out["protocol"], out["settings"] = "wireguard", settings
	case model.ExitFreedom:
		f := p.Freedom
		if f == nil {
			return nil, bad("Freedom", "missing")
		}
		if field, problem := f.Check(); field != "" {
			return nil, bad("Freedom."+field, problem)
		}
		out["protocol"], out["settings"] = "freedom", obj{}
		if f.SendThrough != "" {
			out["sendThrough"] = f.SendThrough
		}
		// Xray takes freedom's domain strategy in sockopt; settings.domainStrategy is deprecated.
		sockopt := obj{}
		if f.Interface != "" {
			sockopt["interface"] = f.Interface
		}
		if f.DomainStrategy != "" {
			sockopt["domainStrategy"] = f.DomainStrategy
		}
		if len(sockopt) > 0 {
			stream = obj{"sockopt": sockopt}
		}
	default:
		return nil, bad("Protocol", fmt.Sprintf("unknown value %q", p.Protocol))
	}
	if dialer != "" {
		if stream == nil {
			stream = obj{}
		}
		sockopt, _ := stream["sockopt"].(obj)
		if sockopt == nil {
			sockopt = obj{}
			stream["sockopt"] = sockopt
		}
		sockopt["dialerProxy"] = dialer
	}
	if stream != nil {
		out["streamSettings"] = stream
	}
	return out, nil
}

// tuneSockopt adds an exit's TCP options to out, its outbound when this server dials it
// directly. Hysteria2 and WireGuard dial over UDP, which the options do not touch; a hop
// dialled through another exit rides that exit's connection, so Xray would ignore them there.
func tuneSockopt(out obj, p model.ExitParams, o model.ExitSockopt) {
	o.SendRTT = o.SendRTT && p.TakesRTT()
	if o.IsZero() || p.Protocol.Network() != model.TCP {
		return
	}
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
	if o.TCPFastOpen {
		sockopt["tcpFastOpen"] = true
	}
	if o.KeepAliveIdle > 0 {
		sockopt["tcpKeepAliveIdle"] = o.KeepAliveIdle
	}
	if o.KeepAliveInterval > 0 {
		sockopt["tcpKeepAliveInterval"] = o.KeepAliveInterval
	}
	if o.Congestion != "" {
		sockopt["tcpcongestion"] = o.Congestion
	}
	if o.SendRTT {
		sockopt["customSockopt"] = tripSwitch()
	}
}

// WireGuardKey reports whether k is a WireGuard key: 32 bytes in standard base64.
func WireGuardKey(k string) bool {
	b, err := base64.StdEncoding.DecodeString(k)
	return err == nil && len(b) == 32
}

// wireGuardSettings is the settings of a WireGuard outbound with one peer at p's Host and Port,
// which carries everything (allowedIPs 0.0.0.0/0 and ::/0).
func wireGuardSettings(p model.ExitParams, bad func(field, problem string) error) (obj, error) {
	w := p.WireGuard
	if w == nil {
		return nil, bad("WireGuard", "missing")
	}
	if !WireGuardKey(w.PrivateKey) {
		return nil, bad("WireGuard.PrivateKey", "not a base64 WireGuard key")
	}
	if !WireGuardKey(w.PeerPublicKey) {
		return nil, bad("WireGuard.PeerPublicKey", "not a base64 WireGuard key")
	}
	if w.PreSharedKey != "" && !WireGuardKey(w.PreSharedKey) {
		return nil, bad("WireGuard.PreSharedKey", "not a base64 WireGuard key")
	}
	if len(w.Addresses) == 0 {
		return nil, bad("WireGuard.Addresses", "empty")
	}
	v4Only := true
	for _, a := range w.Addresses {
		prefix, err := netip.ParsePrefix(a)
		if err != nil {
			return nil, bad("WireGuard.Addresses", fmt.Sprintf("%q is not an address with a prefix length", a))
		}
		v4Only = v4Only && prefix.Addr().Is4()
	}
	if len(w.Reserved) != 0 && len(w.Reserved) != 3 {
		return nil, bad("WireGuard.Reserved", "must be three bytes")
	}
	for _, b := range w.Reserved {
		if b < 0 || b > 255 {
			return nil, bad("WireGuard.Reserved", fmt.Sprintf("%d is not a byte", b))
		}
	}
	if w.MTU != 0 && (w.MTU < 576 || w.MTU > 9000) {
		return nil, bad("WireGuard.MTU", fmt.Sprintf("%d is outside 576-9000", w.MTU))
	}
	if w.KeepAlive < 0 || w.KeepAlive > 65535 {
		return nil, bad("WireGuard.KeepAlive", fmt.Sprintf("%d is outside 0-65535", w.KeepAlive))
	}
	peer := obj{
		"endpoint":   net.JoinHostPort(p.Host, strconv.Itoa(p.Port)),
		"publicKey":  w.PeerPublicKey,
		"allowedIPs": []string{"0.0.0.0/0", "::/0"},
	}
	if w.PreSharedKey != "" {
		peer["preSharedKey"] = w.PreSharedKey
	}
	if w.KeepAlive > 0 {
		peer["keepAlive"] = w.KeepAlive
	}
	settings := obj{
		"secretKey": w.PrivateKey,
		"address":   slices.Clone(w.Addresses),
		"peers":     []any{peer},
		// Xray's own userspace stack: a kernel interface would change this server's routing.
		"noKernelTun": true,
	}
	if w.MTU != 0 {
		settings["mtu"] = w.MTU
	}
	if len(w.Reserved) == 3 {
		settings["reserved"] = slices.Clone(w.Reserved)
	}
	if v4Only {
		// Without an IPv6 address an AAAA answer would only fail; resolve to IPv4 alone.
		settings["domainStrategy"] = "ForceIPv4"
	}
	return settings, nil
}

// exitStream is the streamSettings of a VLESS or Trojan exit.
func exitStream(p model.ExitParams, bad func(field, problem string) error) (obj, error) {
	network := p.Transport.Network
	if network == "" {
		network = model.ExitRaw
	}
	stream := obj{"network": string(network)}
	t := p.Transport
	switch network {
	case model.ExitRaw:
	case model.ExitXHTTP:
		s := obj{"path": nonEmpty(t.Path, "/")}
		if t.Host != "" {
			s["host"] = t.Host
		}
		s["mode"] = nonEmpty(t.Mode, "auto")
		stream["xhttpSettings"] = s
	case model.ExitWS:
		s := obj{"path": nonEmpty(t.Path, "/")}
		if t.Host != "" {
			s["host"] = t.Host
		}
		stream["wsSettings"] = s
	case model.ExitGRPC:
		if t.ServiceName == "" {
			return nil, bad("Transport.ServiceName", "empty")
		}
		s := obj{"serviceName": t.ServiceName}
		if t.Authority != "" {
			s["authority"] = t.Authority
		}
		if t.MultiMode {
			s["multiMode"] = true
		}
		stream["grpcSettings"] = s
	default:
		return nil, bad("Transport.Network", fmt.Sprintf("unknown value %q", network))
	}
	if p.Flow != "" && network != model.ExitRaw {
		return nil, bad("Flow", "Vision only works on raw TCP")
	}
	switch {
	case p.TLS != nil && p.Reality != nil:
		return nil, bad("TLS", "both TLS and REALITY are set")
	case p.Reality != nil:
		r := p.Reality
		if network == model.ExitWS {
			return nil, bad("Reality", "REALITY only works with raw, xhttp or grpc")
		}
		if r.ServerName == "" {
			return nil, bad("Reality.ServerName", "empty")
		}
		if raw, err := decodeKey(r.PublicKey); err != nil || len(raw) != realityKeyBytes {
			return nil, bad("Reality.PublicKey", "not a base64url X25519 key")
		}
		if !shortIDPattern.MatchString(r.ShortID) {
			return nil, bad("Reality.ShortID", "not 0-16 lowercase hex digits of even length")
		}
		rs := obj{"serverName": r.ServerName, "fingerprint": nonEmpty(r.Fingerprint, "chrome"), "password": r.PublicKey}
		if r.ShortID != "" {
			rs["shortId"] = r.ShortID
		}
		if r.SpiderX != "" {
			rs["spiderX"] = r.SpiderX
		}
		if r.MLDSA65Verify != "" {
			rs["mldsa65Verify"] = r.MLDSA65Verify
		}
		stream["security"], stream["realitySettings"] = "reality", rs
	case p.TLS != nil:
		ts := obj{"fingerprint": nonEmpty(p.TLS.Fingerprint, "chrome")}
		if p.TLS.ServerName != "" {
			ts["serverName"] = p.TLS.ServerName
		}
		if len(p.TLS.ALPN) > 0 {
			ts["alpn"] = slices.Clone(p.TLS.ALPN)
		}
		if p.TLS.PinSHA256 != "" {
			ts["pinnedPeerCertSha256"] = p.TLS.PinSHA256
		}
		if p.TLS.VerifyName != "" {
			ts["verifyPeerCertByName"] = p.TLS.VerifyName
		}
		stream["security"], stream["tlsSettings"] = "tls", ts
	default:
		if p.Flow != "" && (p.Encryption == "" || p.Encryption == "none") {
			return nil, bad("Flow", "Vision needs TLS, REALITY or VLESS Encryption")
		}
		stream["security"] = "none"
	}
	return stream, nil
}

func nonEmpty(v, fallback string) string {
	if v == "" {
		return fallback
	}
	return v
}

// routed is what BuildConfig adds for everything that sends traffic somewhere other than out
// of this server: the outbounds of the exit chains in use, and the routing rules, in the order
// they apply after the panel-wide blocks.
type routed struct {
	outbounds []any
	// table is the rules table, clients the visitors' own exits, lines the lines' exits and
	// fallback the rule that catches what nothing else claimed.
	table, clients, lines, fallback []any
}

func (r routed) rules() []any { return slices.Concat(r.table, r.clients, r.lines, r.fallback) }

// router emits each exit chain's outbounds once, however many lines, visitors and rules use it.
type router struct {
	byID map[int64]model.Exit
	hops []hop
	seen map[string]bool
}

type hop struct {
	path []int64
	out  obj
}

// chain returns the tag of the chain starting at exit first, adding its outbounds; the error is
// a *model.ChainError or an *ExitError.
func (rt *router) chain(first int64) (string, error) {
	chain, err := model.ExitChain(rt.byID, first)
	if err != nil {
		return "", err
	}
	ids := make([]int64, len(chain))
	for i, e := range chain {
		ids[i] = e.ID
	}
	for i, e := range chain {
		tag := ExitTag(ids[:i+1])
		if rt.seen[tag] {
			continue
		}
		rt.seen[tag] = true
		dialer := ""
		if i > 0 {
			dialer = ExitTag(ids[:i])
		}
		udpNext := i+1 < len(chain) && sendsUDP(chain[i+1].Params.Protocol)
		out, err := ExitOutbound(e.ID, tag, e.Params, dialer, udpNext)
		if err != nil {
			return "", err
		}
		// A freedom exit that visitors leave this server through is a way out like direct, so it
		// refuses private destinations as direct does. One that carries only the next exit's
		// connection goes where the admin pointed that exit, and Xray ignores the check on one
		// dialled through another exit.
		if e.Params.Protocol == model.ExitFreedom && dialer == "" && i == len(chain)-1 {
			out["settings"] = refuseAtDial(privateDestinations)
		}
		if field, problem := e.Sockopt.Check(); field != "" {
			return "", &ExitError{ExitID: e.ID, Field: "Sockopt." + field, Problem: problem}
		}
		if dialer == "" {
			o := e.Sockopt
			// Told how far away visitors are, it would hold back its connection to the next exit.
			o.SendRTT = o.SendRTT && i == len(chain)-1
			tuneSockopt(out, e.Params, o)
		}
		rt.hops = append(rt.hops, hop{path: slices.Clone(ids[:i+1]), out: out})
	}
	return ExitTag(ids), nil
}

// route builds the routing for the enabled lines and clients (both ordered by ID), the rules in
// order, and the fallback exit (0 for none). Only exits something enabled sends traffic to
// appear, so a panel that uses none gets exactly the config it had before exits existed, and
// editing an unused exit never restarts Xray.
func route(lines []model.Line, clients []model.Client, exits []model.Exit, rules []model.Rule, fallback int64) (routed, error) {
	rt := &router{byID: make(map[int64]model.Exit, len(exits)), seen: map[string]bool{}}
	for _, e := range exits {
		rt.byID[e.ID] = e
	}
	var out routed
	for _, r := range rules {
		if !r.Enabled {
			continue
		}
		rule, ok, err := ruleMatch(r)
		if err != nil {
			return routed{}, err
		}
		if !ok {
			continue
		}
		switch r.Action {
		case model.RuleDirect:
			rule["outboundTag"] = directTag
		case model.RuleBlock:
			rule["outboundTag"] = blockTag
		case model.RuleExit:
			tag, err := rt.chain(r.ExitID)
			if err != nil {
				return routed{}, chainError(r.ExitID, err, &RuleError{RuleID: r.ID, Field: "ExitID", Problem: fmt.Sprintf("exit %d does not exist", r.ExitID)})
			}
			rule["outboundTag"] = tag
		default:
			return routed{}, &RuleError{RuleID: r.ID, Field: "Action", Problem: fmt.Sprintf("unknown value %q", r.Action)}
		}
		out.table = append(out.table, rule)
	}
	for _, c := range clients {
		if c.ExitID == 0 {
			continue
		}
		tag, err := rt.chain(c.ExitID)
		if err != nil {
			return routed{}, chainError(c.ExitID, err, &ClientError{ClientID: c.ID, Field: "ExitID", Problem: fmt.Sprintf("exit %d does not exist", c.ExitID)})
		}
		out.clients = append(out.clients, obj{"user": []string{c.StatsTag()}, "outboundTag": tag})
	}
	for _, l := range lines {
		// A forward line goes straight out whatever it is wired to; see forwardRules.
		if l.ExitID == 0 || !l.Protocol.ForVisitors() {
			continue
		}
		tag, err := rt.chain(l.ExitID)
		if err != nil {
			return routed{}, chainError(l.ExitID, err, &LineError{LineID: l.ID, Field: "ExitID", Problem: fmt.Sprintf("exit %d does not exist", l.ExitID)})
		}
		out.lines = append(out.lines, obj{"inboundTag": []string{InboundTag(l.ID)}, "outboundTag": tag})
	}
	if fallback != 0 {
		tag, err := rt.chain(fallback)
		if err != nil {
			return routed{}, chainError(fallback, err, &OptionsError{Field: "FallbackExitID", Problem: fmt.Sprintf("exit %d does not exist", fallback)})
		}
		out.fallback = []any{obj{"network": "tcp,udp", "outboundTag": tag}}
	}
	slices.SortFunc(rt.hops, func(a, b hop) int { return slices.Compare(a.path, b.path) })
	for _, h := range rt.hops {
		out.outbounds = append(out.outbounds, h.out)
	}
	return out, nil
}

// chainError reports a chain starting at exit first that cannot be built: missing says first
// itself is gone, in the words of whoever pointed at it; anything further along is that exit's.
func chainError(first int64, err error, missing error) error {
	var ce *model.ChainError
	if !errors.As(err, &ce) {
		return err
	}
	if ce.Problem == model.ChainMissing && ce.ExitID == first {
		return missing
	}
	at := ce.ExitID
	if ce.Problem == model.ChainMissing && len(ce.Path) > 1 {
		at = ce.Path[len(ce.Path)-2]
	}
	return &ExitError{ExitID: at, Field: "NextID", Problem: ce.Error()}
}
