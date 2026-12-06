package exitlink

import (
	"encoding/base64"
	"net/netip"
	"strconv"
	"strings"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// A WireGuard exit is read three ways: a wg-quick configuration file ([Interface] and
// [Peer] sections), a wireguard:// share link as v2rayN writes it, or fields an admin filled in
// by hand (BuildWireGuard). Xray's WireGuard outbound sends whatever is routed to it, so the
// peer's AllowedIPs and the interface's DNS do not apply and are ignored.

// Parts a WireGuard Error names.
const (
	PartPrivateKey   = "privateKey"
	PartPreSharedKey = "preSharedKey"
	PartAddresses    = "addresses"
	PartPublicKey    = "publicKey"
	PartEndpoint     = "endpoint"
	PartReserved     = "reserved"
	PartMTU          = "mtu"
	PartKeepAlive    = "keepAlive"
)

// WireGuardFields is a WireGuard peer as written, before it is checked.
type WireGuardFields struct {
	PrivateKey, PreSharedKey string
	Addresses                []string // CIDRs, or bare addresses taken as /32 and /128
	PublicKey                string   // the peer's
	Endpoint                 string   // host:port or [IPv6]:port
	Reserved                 []int
	MTU, KeepAlive           int
}

// BuildWireGuard checks hand-filled WireGuard fields. Every error it returns is an *Error whose
// Part is one of the Part constants above; a Problem never repeats a key.
func BuildWireGuard(f WireGuardFields) (model.ExitParams, error) {
	var none model.ExitParams
	if !wireGuardKey(f.PrivateKey) {
		return none, fail(PartPrivateKey, "must be a WireGuard key: 32 bytes in base64, 44 characters ending in \"=\"")
	}
	if f.PreSharedKey != "" && !wireGuardKey(f.PreSharedKey) {
		return none, fail(PartPreSharedKey, "must be a WireGuard key: 32 bytes in base64, 44 characters ending in \"=\"")
	}
	if !wireGuardKey(f.PublicKey) {
		return none, fail(PartPublicKey, "must be a WireGuard key: 32 bytes in base64, 44 characters ending in \"=\"")
	}
	addrs, err := wireGuardAddresses(f.Addresses)
	if err != nil {
		return none, err
	}
	var s server
	if f.Endpoint == "" {
		return none, fail(PartEndpoint, "is required: host:port")
	}
	if err := s.setAuthority(f.Endpoint); err != nil {
		return none, retag(err, PartEndpoint)
	}
	port, err := s.portOr(0)
	if err != nil {
		return none, retag(err, PartEndpoint)
	}
	if len(f.Reserved) != 0 && len(f.Reserved) != 3 {
		return none, fail(PartReserved, "must be three numbers from 0 to 255")
	}
	for _, b := range f.Reserved {
		if b < 0 || b > 255 {
			return none, fail(PartReserved, "must be three numbers from 0 to 255")
		}
	}
	if f.MTU != 0 && (f.MTU < 576 || f.MTU > 9000) {
		return none, fail(PartMTU, "must be from 576 to 9000, or empty for 1420")
	}
	if f.KeepAlive < 0 || f.KeepAlive > 65535 {
		return none, fail(PartKeepAlive, "must be from 0 to 65535 seconds")
	}
	wg := &model.WireGuardParams{
		PrivateKey: f.PrivateKey, PreSharedKey: f.PreSharedKey, Addresses: addrs, PeerPublicKey: f.PublicKey,
		MTU: f.MTU, KeepAlive: f.KeepAlive,
	}
	if len(f.Reserved) == 3 {
		wg.Reserved = append([]int(nil), f.Reserved...)
	}
	return model.ExitParams{Protocol: model.ExitWireGuard, Host: s.host, Port: port, WireGuard: wg}, nil
}

// retag moves an endpoint error from the generic host or port part to the given one.
func retag(err error, part string) error {
	if e, ok := err.(*Error); ok {
		return &Error{Part: part, Problem: e.Problem}
	}
	return err
}

func wireGuardKey(k string) bool {
	b, err := base64.StdEncoding.DecodeString(k)
	return err == nil && len(b) == 32
}

// wireGuardAddresses checks the interface addresses and writes each as a canonical CIDR.
func wireGuardAddresses(in []string) ([]string, error) {
	var out []string
	for _, a := range in {
		if a = strings.TrimSpace(a); a == "" {
			continue
		}
		var p netip.Prefix
		if strings.Contains(a, "/") {
			pp, err := netip.ParsePrefix(a)
			if err != nil {
				return nil, fail(PartAddresses, "%s is not an address like 172.16.0.2/32", quote(a))
			}
			p = pp
		} else {
			ip, err := netip.ParseAddr(a)
			if err != nil {
				return nil, fail(PartAddresses, "%s is not an address like 172.16.0.2/32", quote(a))
			}
			p = netip.PrefixFrom(ip, ip.BitLen())
		}
		if p.Addr().Zone() != "" {
			return nil, fail(PartAddresses, "%s has a zone, which an interface address cannot", quote(a))
		}
		out = append(out, p.String())
	}
	if len(out) == 0 {
		return nil, fail(PartAddresses, "needs at least one address, such as 172.16.0.2/32")
	}
	if len(out) > 8 {
		return nil, fail(PartAddresses, "has more than 8 addresses")
	}
	return out, nil
}

// ParseReserved reads the three reserved bytes WARP needs, written as "1,2,3", "[1, 2, 3]" or as
// the four-character base64 client_id the WARP API returns. Empty means none.
func ParseReserved(s string) ([]int, error) {
	s = strings.TrimSpace(s)
	if s == "" {
		return nil, nil
	}
	if len(s) == 4 && !strings.ContainsAny(s, ", ") {
		if b, err := base64.StdEncoding.DecodeString(s); err == nil && len(b) == 3 {
			return []int{int(b[0]), int(b[1]), int(b[2])}, nil
		}
	}
	s = strings.TrimSuffix(strings.TrimPrefix(s, "["), "]")
	parts := strings.FieldsFunc(s, func(r rune) bool { return r == ',' || r == ' ' || r == '\t' })
	if len(parts) != 3 {
		return nil, fail(PartReserved, "must be three numbers from 0 to 255, such as 12,34,56")
	}
	out := make([]int, 3)
	for i, p := range parts {
		n, err := strconv.Atoi(p)
		if err != nil || n < 0 || n > 255 {
			return nil, fail(PartReserved, "must be three numbers from 0 to 255, such as 12,34,56")
		}
		out[i] = n
	}
	return out, nil
}

// isWireGuardConfig reports whether text looks like a wg-quick file rather than a link.
func isWireGuardConfig(text string) bool {
	for line := range strings.SplitSeq(text, "\n") {
		line = wireGuardConfigLine(line)
		if line == "" || line[0] == ';' {
			continue
		}
		return strings.EqualFold(line, "[Interface]") || strings.EqualFold(line, "[Peer]")
	}
	return false
}

func wireGuardConfigLine(line string) string {
	line, _, _ = strings.Cut(line, "#")
	return strings.TrimSpace(strings.ReplaceAll(line, "\t", " "))
}

// parseWireGuardConfig reads a wg-quick file. Keys are case-insensitive, as wg-quick reads them;
// "Reserved", which some WARP tools add, is read from either section.
func parseWireGuardConfig(text string) (model.ExitParams, string, error) {
	var none model.ExitParams
	var f WireGuardFields
	var reserved string
	section, peers := "", 0
	seen := map[string]bool{}
	for n, line := range strings.Split(text, "\n") {
		line = wireGuardConfigLine(line)
		if line == "" || line[0] == ';' {
			continue
		}
		if err := checkText(partText, line); err != nil {
			return none, "", err
		}
		if strings.HasPrefix(line, "[") {
			switch strings.ToLower(line) {
			case "[interface]":
				section = "interface"
			case "[peer]":
				section = "peer"
				if peers++; peers > 1 {
					return none, "", fail(partText, "has more than one [Peer]; an exit dials one server")
				}
			default:
				return none, "", fail(partText, "line %d: %s is not [Interface] or [Peer]", n+1, quote(line))
			}
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		if !ok || section == "" {
			return none, "", fail(partText, "line %d is not \"Key = value\" inside [Interface] or [Peer]", n+1)
		}
		key, v := strings.ToLower(strings.TrimSpace(k)), strings.TrimSpace(v)
		// Address and AllowedIPs may repeat; nothing else may.
		if id := section + "." + key; key != "address" && key != "allowedips" {
			if seen[id] {
				return none, "", fail(partText, "line %d repeats %s", n+1, strings.TrimSpace(k))
			}
			seen[id] = true
		}
		var err error
		switch section + "." + key {
		case "interface.privatekey":
			f.PrivateKey = v
		case "interface.address":
			f.Addresses = append(f.Addresses, strings.Split(v, ",")...)
		case "interface.mtu":
			if f.MTU, err = strconv.Atoi(v); err != nil {
				return none, "", fail(PartMTU, "must be a number")
			}
		case "interface.reserved", "peer.reserved":
			reserved = v
		case "peer.publickey":
			f.PublicKey = v
		case "peer.presharedkey":
			f.PreSharedKey = v
		case "peer.endpoint":
			f.Endpoint = v
		case "peer.persistentkeepalive":
			if strings.EqualFold(v, "off") {
				break
			}
			if f.KeepAlive, err = strconv.Atoi(v); err != nil {
				return none, "", fail(PartKeepAlive, "must be a number of seconds or off")
			}
		}
	}
	if peers == 0 {
		return none, "", fail(partText, "has no [Peer] section")
	}
	r, err := ParseReserved(reserved)
	if err != nil {
		return none, "", err
	}
	f.Reserved = r
	p, err := BuildWireGuard(f)
	return p, "", err
}

// parseWireGuardLink reads wireguard://PRIVATEKEY@host:port?publickey=…&address=…&reserved=…
// &mtu=…&presharedkey=…&keepalive=…, the form v2rayN shares. "ip" is read when "address" is
// absent, as some generators write it.
func parseWireGuardLink(_, rest string, q query) (model.ExitParams, error) {
	var none model.ExitParams
	at := strings.LastIndexByte(rest, '@')
	if at < 0 {
		return none, fail(partUserinfo, "is missing; a wireguard link carries the private key before \"@\"")
	}
	key, err := decode(partUserinfo, rest[:at])
	if err != nil {
		return none, err
	}
	authority := strings.TrimSuffix(rest[at+1:], "/")
	if strings.Contains(authority, "/") {
		return none, fail(partText, "has a path after the port; only \"/\" may come before \"?\"")
	}
	addresses := q["address"]
	if addresses == "" {
		addresses = q["ip"]
	}
	reserved, err := ParseReserved(q["reserved"])
	if err != nil {
		return none, err
	}
	f := WireGuardFields{
		PrivateKey: key, PreSharedKey: q["presharedkey"], PublicKey: q["publickey"],
		Addresses: strings.Split(addresses, ","), Endpoint: authority, Reserved: reserved,
	}
	for k, dst := range map[string]*int{"mtu": &f.MTU, "keepalive": &f.KeepAlive} {
		if v := q[k]; v != "" {
			if *dst, err = strconv.Atoi(v); err != nil {
				return none, fail(k, "must be a number")
			}
		}
	}
	p, err := BuildWireGuard(f)
	if e, ok := err.(*Error); ok {
		// Name the part of the link the admin wrote, not the form field.
		if e.Part == PartPrivateKey {
			return none, &Error{Part: partUserinfo, Problem: "the private key " + e.Problem}
		}
		if k, ok := linkKeys[e.Part]; ok {
			return none, &Error{Part: k, Problem: e.Problem}
		}
	}
	return p, err
}

var linkKeys = map[string]string{
	PartPreSharedKey: "presharedkey", PartPublicKey: "publickey", PartAddresses: "address",
	PartEndpoint: partHost, PartReserved: "reserved", PartMTU: "mtu", PartKeepAlive: "keepalive",
}
