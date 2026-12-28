package model

import (
	"fmt"
	"net/netip"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"time"
)

// ExitProtocol is the protocol of another proxy server that lines can leave through.
type ExitProtocol string

const (
	ExitVLESS       ExitProtocol = "vless"
	ExitTrojan      ExitProtocol = "trojan"
	ExitShadowsocks ExitProtocol = "shadowsocks"
	ExitSOCKS       ExitProtocol = "socks"
	ExitHysteria2   ExitProtocol = "hysteria2"
	// ExitWireGuard is a WireGuard peer, such as Cloudflare WARP, that Xray connects to itself.
	ExitWireGuard ExitProtocol = "wireguard"
	// ExitFreedom leaves from this server, through another network interface or source
	// address; it dials no other server.
	ExitFreedom ExitProtocol = "freedom"
)

func (p ExitProtocol) Valid() bool {
	switch p {
	case ExitVLESS, ExitTrojan, ExitShadowsocks, ExitSOCKS, ExitHysteria2, ExitWireGuard, ExitFreedom:
		return true
	}
	return false
}

// Network is the transport the panel dials an exit of protocol p over.
func (p ExitProtocol) Network() Network {
	if p == ExitHysteria2 || p == ExitWireGuard {
		return UDP
	}
	return TCP
}

// Exit is another proxy server, given to the panel as a share link or a WireGuard config, or
// another way out of this server, that a line's traffic can leave through instead of going
// straight out. Exits chain: NextID is the exit this one's
// traffic continues through, so line → A → B means the line's ExitID is A and A's NextID is B.
type Exit struct {
	ID   int64
	Name string
	// Region is "" or one of the region codes the panel knows (jp, kr, ...); for display only.
	Region string
	// NextID is 0 when traffic leaves this exit for the internet.
	NextID int64
	Params ExitParams
	// Sockopt is kept apart from Params, which a new link replaces whole.
	Sockopt   ExitSockopt
	CreatedAt time.Time
}

// ExitSockopt tunes the TCP connections this server opens to an exit; the zero value leaves
// everything to Xray and the kernel. It applies only where this server dials the exit itself
// over TCP: not to Hysteria2 or WireGuard exits, which run over UDP, and not to a hop dialled
// through another exit, whose connection belongs to that exit.
type ExitSockopt struct {
	TCPFastOpen bool
	// KeepAliveIdle and KeepAliveInterval are seconds; 0 leaves the system's value.
	KeepAliveIdle     int
	KeepAliveInterval int
	// Congestion is the TCP congestion control, one of TCPCongestions; "" for the system's.
	Congestion string
	// SendRTT tells the exit how far away each visitor is, inside the encrypted request, for its
	// line's ShadowsocksParams.MatchRTT. Only a Shadowsocks 2022 exit has a place for it, and only one
	// of the admin's own servers should be told.
	SendRTT bool
}

// TCPCongestions are the congestion controls an exit may ask for: ones a stock Linux kernel
// ships. Asking for one the kernel lacks makes every connection to the exit fail.
var TCPCongestions = []string{"bbr", "cubic", "reno"}

// MaxTCPKeepAlive is the largest keepalive time Linux takes, in seconds.
const MaxTCPKeepAlive = 32767

func (o ExitSockopt) IsZero() bool { return o == ExitSockopt{} }

// Check reports the first field Xray or the kernel would not take, or "" when all are fine.
func (o ExitSockopt) Check() (field, problem string) {
	if o.KeepAliveIdle < 0 || o.KeepAliveIdle > MaxTCPKeepAlive {
		return "KeepAliveIdle", fmt.Sprintf("must be 0 for the system's value, or 1 to %d seconds", MaxTCPKeepAlive)
	}
	if o.KeepAliveInterval < 0 || o.KeepAliveInterval > MaxTCPKeepAlive {
		return "KeepAliveInterval", fmt.Sprintf("must be 0 for the system's value, or 1 to %d seconds", MaxTCPKeepAlive)
	}
	if o.Congestion != "" && !slices.Contains(TCPCongestions, o.Congestion) {
		return "Congestion", fmt.Sprintf("unknown value %q", o.Congestion)
	}
	return "", ""
}

// TakesRTT reports whether an exit has a place in its requests for ExitSockopt.SendRTT.
func (p ExitParams) TakesRTT() bool {
	return p.Protocol == ExitShadowsocks && strings.HasPrefix(p.Method, "2022-")
}

// ExitParams is everything needed to dial an exit, parsed from its share link.
// Security is none exactly when both TLS and Reality are nil.
type ExitParams struct {
	Protocol ExitProtocol
	// Host and Port are the server dialled; for WireGuard the peer's endpoint, for freedom unset.
	Host string
	Port int
	// Secret is the VLESS id, the Trojan, Shadowsocks or SOCKS password, or the Hysteria2 auth.
	// It never leaves the server.
	Secret string
	// Username is the SOCKS user name; empty means no authentication.
	Username string
	// Method is the Shadowsocks cipher.
	Method string
	// Flow is the VLESS flow ("" or xtls-rprx-vision).
	Flow string
	// Encryption is the VLESS encryption: "none" or a VLESS Encryption string.
	Encryption string

	Transport ExitTransport
	TLS       *ExitTLS
	Reality   *ExitReality

	// ObfsPassword turns on Hysteria2 salamander obfuscation.
	ObfsPassword string

	// WireGuard is set exactly for WireGuard exits, Freedom exactly for freedom exits.
	WireGuard *WireGuardParams
	Freedom   *FreedomParams
}

// WireGuardParams is a WireGuard interface with one peer, the exit's Host and Port.
type WireGuardParams struct {
	// PrivateKey and PreSharedKey (optional) are base64 keys that never leave the server.
	PrivateKey   string
	PreSharedKey string
	// Addresses are the interface's own addresses, as CIDRs; IPv4 alone is enough.
	Addresses     []string
	PeerPublicKey string
	// Reserved is empty or the three bytes Cloudflare WARP expects in each packet.
	Reserved []int
	// MTU 0 leaves Xray's default; KeepAlive 0 sends no keepalives.
	MTU       int
	KeepAlive int
	// EndpointName is the name the endpoint was given as, kept for display: the panel stores
	// the address it resolved to in Host, so Xray never has to resolve it while starting.
	EndpointName string
}

// FreedomParams leaves this server another way than the default route.
type FreedomParams struct {
	// SendThrough is the local address to send from; "" for the default.
	SendThrough string
	// Interface is the network interface to send through, such as a WARP interface; "" for any.
	Interface string
	// DomainStrategy is how freedom resolves names ("" for Xray's default, AsIs).
	DomainStrategy string
}

// FreedomDomainStrategies are the values Xray's freedom outbound takes.
var FreedomDomainStrategies = []string{"AsIs", "UseIP", "UseIPv4", "UseIPv6", "UseIPv4v6", "UseIPv6v4",
	"ForceIP", "ForceIPv4", "ForceIPv6", "ForceIPv4v6", "ForceIPv6v4"}

// interfaceName is a Linux network interface name: at most 15 bytes, no slash or space.
var interfaceName = regexp.MustCompile(`^[A-Za-z0-9_.:@-]{1,15}$`)

// Check names the first field Xray would refuse ("DomainStrategy", "SendThrough" or
// "Interface") and why, or returns "" when all are fine.
func (f FreedomParams) Check() (field, problem string) {
	if f.DomainStrategy != "" && !slices.Contains(FreedomDomainStrategies, f.DomainStrategy) {
		return "DomainStrategy", fmt.Sprintf("unknown value %q", f.DomainStrategy)
	}
	if f.SendThrough != "" {
		ip, err := netip.ParseAddr(f.SendThrough)
		if err != nil || ip.Zone() != "" {
			return "SendThrough", "not an IP address"
		}
		if ip.IsUnspecified() || ip.IsMulticast() {
			return "SendThrough", "not an address of this server"
		}
	}
	if f.Interface != "" && !interfaceName.MatchString(f.Interface) {
		return "Interface", "not a network interface name"
	}
	return "", ""
}

type ExitNetwork string

const (
	ExitRaw   ExitNetwork = "raw"
	ExitXHTTP ExitNetwork = "xhttp"
	ExitWS    ExitNetwork = "ws"
	ExitGRPC  ExitNetwork = "grpc"
)

// ExitTransport applies to VLESS and Trojan; other protocols leave it zero.
type ExitTransport struct {
	// Network "" means raw.
	Network ExitNetwork
	// Path and Host are for xhttp and ws; Mode is the xhttp mode.
	Path string
	Host string
	Mode string
	// ServiceName, Authority and MultiMode are for grpc.
	ServiceName string
	Authority   string
	MultiMode   bool
}

type ExitTLS struct {
	ServerName  string
	Fingerprint string
	ALPN        []string
	// PinSHA256 is a comma-separated list of certificate SHA-256 fingerprints in hex.
	PinSHA256 string
	// VerifyName is a comma-separated list of names to verify the certificate against.
	VerifyName string
}

type ExitReality struct {
	ServerName    string
	Fingerprint   string
	PublicKey     string
	ShortID       string
	SpiderX       string
	MLDSA65Verify string
}

// MaxExitHops is the longest chain a line may leave through.
const MaxExitHops = 4

type ChainProblem string

const (
	ChainMissing ChainProblem = "missing"
	ChainLoop    ChainProblem = "loop"
	ChainTooLong ChainProblem = "too-long"
)

// ChainError explains why a line's exits do not form a usable chain.
type ChainError struct {
	// ExitID is the exit where the walk stopped: the missing one, the one seen twice, or the first.
	ExitID  int64
	Problem ChainProblem
	// Path is the walk up to the problem, first exit first.
	Path []int64
}

func (e *ChainError) Error() string {
	ids := make([]string, len(e.Path))
	for i, id := range e.Path {
		ids[i] = strconv.FormatInt(id, 10)
	}
	path := strings.Join(ids, " -> ")
	switch e.Problem {
	case ChainMissing:
		return fmt.Sprintf("exit %d does not exist (chain %s)", e.ExitID, path)
	case ChainLoop:
		return fmt.Sprintf("exits loop: %s -> %d", path, e.ExitID)
	default:
		return fmt.Sprintf("chain %s has more than %d exits", path, MaxExitHops)
	}
}

// ExitChain follows NextID from first and returns the exits in the order traffic passes them.
func ExitChain(byID map[int64]Exit, first int64) ([]Exit, error) {
	var chain []Exit
	var path []int64
	seen := map[int64]bool{}
	for id := first; id != 0; {
		if seen[id] {
			return nil, &ChainError{ExitID: id, Problem: ChainLoop, Path: path}
		}
		e, ok := byID[id]
		if !ok {
			return nil, &ChainError{ExitID: id, Problem: ChainMissing, Path: append(path, id)}
		}
		seen[id] = true
		path = append(path, id)
		chain = append(chain, e)
		if len(chain) > MaxExitHops {
			return nil, &ChainError{ExitID: first, Problem: ChainTooLong, Path: path}
		}
		id = e.NextID
	}
	return chain, nil
}
