// Package model holds the data types every other package agrees on.
package model

import (
	"crypto/sha256"
	"encoding/base64"
	"fmt"
	"slices"
	"time"
)

type Protocol string

const (
	VLESSReality Protocol = "vless-reality"
	VLESSXHTTP   Protocol = "vless-xhttp"
	Hysteria2    Protocol = "hysteria2"
	// Naive is NaiveProxy's HTTP/2 CONNECT tunnel. Xray cannot serve it, so Caddy with the
	// forwardproxy plugin answers on the line's port and hands each visitor's traffic to Xray.
	Naive Protocol = "naive"
	// Forward passes whatever reaches the line's port on to one fixed host:port, as is. It has
	// no visitors: anyone may use it, unless it lets in only some source addresses.
	Forward Protocol = "forward"
	// Shadowsocks is Shadowsocks 2022 (SIP022) with a key of each visitor's own: a line another
	// server dials as an exit, such as a relay in front of this landing server.
	Shadowsocks Protocol = "shadowsocks"
	// SOCKS is SOCKS5 with a user name and password for each visitor. Nothing on it is encrypted,
	// so it is for another server on a network the admin trusts, as Shadowsocks lines are for
	// any other.
	SOCKS Protocol = "socks"
)

func (p Protocol) Valid() bool {
	switch p {
	case VLESSReality, VLESSXHTTP, Hysteria2, Naive, Forward, Shadowsocks, SOCKS:
		return true
	}
	return false
}

// ForVisitors says whether lines of protocol p carry visitors: every protocol but Forward.
// Only those take routing rules and exits and count visitors' traffic.
func (p Protocol) ForVisitors() bool { return p != Forward }

// ForServers says whether lines of protocol p are for other servers to dial as an exit rather than
// for people's devices: Shadowsocks and SOCKS5. Their visitors are those servers. They stay out of
// subscriptions and reachability checks, and their share links are for pasting into an exit.
func (p Protocol) ForServers() bool { return p == Shadowsocks || p == SOCKS }

// Network is the transport a line of this protocol listens on. Two lines may share a port
// number when one is TCP and the other UDP.
type Network string

const (
	TCP Network = "tcp"
	UDP Network = "udp"
)

// Network says whether a line of protocol p listens on TCP or UDP: Hysteria2 runs over QUIC.
// A forward line chooses its own; see Line.Network.
func (p Protocol) Network() Network {
	if p == Hysteria2 {
		return UDP
	}
	return TCP
}

// Network is the transport the line listens on; for a line on two, the first of Networks.
func (l Line) Network() Network {
	if l.Protocol == Forward && l.Forward != nil {
		return l.Forward.Network
	}
	return l.Protocol.Network()
}

// Networks are every transport the line listens on. A Shadowsocks line takes UDP as well as TCP,
// on the same port number. A SOCKS5 line holds TCP alone: Xray answers each UDP ASSOCIATE with a
// UDP port the system picks for that association, never the line's port.
func (l Line) Networks() []Network {
	if l.Protocol == Shadowsocks {
		return []Network{TCP, UDP}
	}
	return []Network{l.Network()}
}

// Line is one listening port on the server. Every enabled client may use every enabled line.
type Line struct {
	ID       int64
	Name     string
	Protocol Protocol
	Port     int
	Enabled  bool
	// Host is the address clients dial; empty means the panel-wide public host.
	Host string
	// Listen is the one local address the inbound binds; empty means all of them.
	Listen string

	// Exactly one of these is set, matching Protocol.
	Reality     *RealityParams
	XHTTP       *XHTTPParams
	Hysteria2   *Hysteria2Params
	Naive       *NaiveParams
	Forward     *ForwardParams
	Shadowsocks *ShadowsocksParams
	SOCKS       *SOCKSParams

	// ExitID is the first exit this line's traffic leaves through; 0 means straight out of this server.
	// A forward line has none.
	ExitID int64

	CreatedAt time.Time
}

type RealityParams struct {
	PrivateKey string
	PublicKey  string
	// ShortIDs are the short IDs a client may present and ServerNames the SNIs; there is at
	// least one of each, and share links use the first. Target is the host:port Xray forwards
	// probes to.
	ShortIDs    []string
	ServerNames []string
	Target      string
	// TargetLineID, when not 0, is a Naive line of this server that Target stands for: the
	// config points the target at wherever that line listens now (see NaiveTarget), so the
	// Naive line shares this line's port. Its visitors dial this line's port, and REALITY hands
	// them to Caddy as it would any connection it does not recognise.
	TargetLineID int64
}

// ShortID is the short ID share links carry: the first one.
func (p RealityParams) ShortID() string { return first(p.ShortIDs) }

// ServerName is the SNI share links carry: the first one.
func (p RealityParams) ServerName() string { return first(p.ServerNames) }

func first(list []string) string {
	if len(list) == 0 {
		return ""
	}
	return list[0]
}

type XHTTPSecurity string

const (
	// XHTTPTLS terminates TLS in Xray with CertFile/KeyFile.
	XHTTPTLS XHTTPSecurity = "tls"
	// XHTTPPlain listens without TLS behind a CDN or reverse proxy that terminates it.
	XHTTPPlain XHTTPSecurity = "none"
)

type XHTTPParams struct {
	Path     string
	Domain   string
	Security XHTTPSecurity
	CertFile string
	KeyFile  string
}

type Hysteria2Params struct {
	Domain   string
	CertFile string
	KeyFile  string
	// AutoCert has the panel get and renew a certificate for Domain from Let's Encrypt; CertFile
	// and KeyFile then name where it keeps it.
	AutoCert bool
	// ObfsPassword enables Salamander obfuscation when non-empty.
	ObfsPassword string
}

// NaiveParams describe a NaiveProxy line. Caddy terminates TLS with CertFile/KeyFile for Domain,
// which clients dial by name, and passes each visitor's tunnels to Xray over loopback.
type NaiveParams struct {
	Domain   string
	CertFile string
	KeyFile  string
	// AutoCert is as for Hysteria2Params.
	AutoCert bool
	// Cover is the site Caddy shows to anyone who is not a visitor: "builtin" for the website the
	// panel makes itself, "https://host" for a public site, or a website on this server such as
	// "https://127.0.0.1:9443" (see naive.ParseCover).
	// Empty shows the empty page a bare Caddy server answers with.
	Cover string
	// RelayPort is the 127.0.0.1 port of the Xray inbound Caddy hands visitors' traffic to. The
	// panel picks it when the line is created; it is never shown or edited.
	RelayPort int
}

// ForwardParams describe a forward line: what reaches its port over Network goes to Host:Port
// straight out of this server, past every rule, exit and block, the private-address one too, so
// it can reach a machine on the server's own network.
type ForwardParams struct {
	// Host is an IP address or a domain name; Port the port there.
	Host string
	Port int
	// Network is TCP or UDP. One port can carry both as two forward lines.
	Network Network
	// Sources are the addresses and CIDR ranges let in; empty lets in everyone.
	Sources []string
}

// The Shadowsocks 2022 ciphers a Shadowsocks line may use: the two with which Xray gives each
// visitor a key of its own. 2022-blake3-chacha20-poly1305 takes a single key for everyone.
const (
	SS2022AES128 = "2022-blake3-aes-128-gcm"
	SS2022AES256 = "2022-blake3-aes-256-gcm"
)

// SSKeySize is how many bytes each key of a Shadowsocks line's method has, 0 for a method a line
// cannot use.
func SSKeySize(method string) int {
	switch method {
	case SS2022AES128:
		return 16
	case SS2022AES256:
		return 32
	}
	return 0
}

// ShadowsocksParams describe a Shadowsocks 2022 line.
type ShadowsocksParams struct {
	// Method is SS2022AES128 or SS2022AES256.
	Method string
	// Key is the server's own key (the identity PSK), standard base64 of SSKeySize(Method) bytes.
	// Every visitor's link carries it in front of the visitor's key; it lets no one in by itself.
	Key string
	// MatchRTT makes websites time this server's connections at how far away the visitor really is,
	// not at how far this server is: its kernel would answer them in milliseconds. It takes a line at
	// the end of a chain, whose visitors come through a server with ExitSockopt.SendRTT on; a visitor
	// nobody told the distance of goes as before. See internal/pathrtt.
	MatchRTT bool
}

// SOCKSParams describe a SOCKS5 line. There is nothing to set yet: every visitor signs in with
// its stats tag and SOCKSPassword, and UDP is always on.
type SOCKSParams struct{}

type DisabledReason string

const (
	NotDisabled     DisabledReason = ""
	DisabledManual  DisabledReason = "manual"
	DisabledQuota   DisabledReason = "quota"
	DisabledExpired DisabledReason = "expired"
)

// Client is one device or person. Secret is its UUID on VLESS lines and its password on Naive
// lines, and on Hysteria2 lines unless HY2Secret is set.
type Client struct {
	ID     int64
	Name   string
	Secret string
	// HY2Secret, when set, is the password on Hysteria2 lines instead of Secret: a visitor
	// brought over from another panel may have had a separate one.
	HY2Secret string
	SubToken  string

	Disabled DisabledReason
	// QuotaBytes of 0 means unlimited; a nil ExpiresAt means never.
	QuotaBytes int64
	ExpiresAt  *time.Time
	// QuotaResetDay makes the quota monthly: usage returns to zero at midnight on this day of
	// each month (1–31, the month's last day when it has fewer). 0 means usage never resets.
	QuotaResetDay int
	// CycleStart is when the current monthly cycle began; nil when QuotaResetDay is 0.
	CycleStart *time.Time
	UsedUp     int64
	UsedDown   int64
	// LastActiveAt is when a traffic collection last found that the visitor carried traffic; nil
	// until one does. It only moves forward: the store's AddTraffic sets it, and so do MarkActive
	// and ResetTraffic for traffic that is not billed. Resetting usage does not clear it.
	LastActiveAt *time.Time

	// ExitID is the first exit this visitor's traffic leaves through, on every line, ahead of
	// the line's own exit; 0 leaves it to the line.
	ExitID int64

	// LineIDs are the lines this visitor may use: nil means every line, otherwise only these,
	// none at all once every one of them was deleted.
	LineIDs []int64

	CreatedAt time.Time
}

func (c Client) Enabled() bool { return c.Disabled == NotDisabled }

// OnLine reports whether the visitor may use line id.
func (c Client) OnLine(id int64) bool {
	return c.LineIDs == nil || slices.Contains(c.LineIDs, id)
}

// HysteriaPassword is what the client signs in with on Hysteria2 lines.
func (c Client) HysteriaPassword() string {
	if c.HY2Secret != "" {
		return c.HY2Secret
	}
	return c.Secret
}

// StatsTag is the per-user label Xray counts this client's traffic under, on every line. It is
// also the client's user name on Naive and SOCKS5 lines.
func (c Client) StatsTag() string { return fmt.Sprintf("c%d", c.ID) }

// SSKey is the visitor's own key (the user PSK) on Shadowsocks lines of method, worked out from
// Secret: it changes when the secret does, and the secret cannot be worked back out of it.
func (c Client) SSKey(method string) string {
	sum := sha256.Sum256([]byte("mintyx shadowsocks 2022 user key\x00" + c.Secret))
	return base64.StdEncoding.EncodeToString(sum[:SSKeySize(method)])
}

// SOCKSPassword is the visitor's password on SOCKS5 lines, worked out from Secret as SSKey is.
// SOCKS5 sends it in the clear, so it must not be the secret itself, which is also the visitor's
// VLESS ID and Naive password.
func (c Client) SOCKSPassword() string {
	sum := sha256.Sum256([]byte("mintyx socks5 password\x00" + c.Secret))
	return base64.RawURLEncoding.EncodeToString(sum[:18])
}

type Traffic struct {
	Up   int64
	Down int64
}

type AuditEntry struct {
	ID     int64
	At     time.Time
	Action string
	Target string
	Detail string
	// RemoteIP is the address the admin's request came from.
	RemoteIP string
	// Actor is who made the change: "" for the admin signed in to the panel with the password,
	// "key:NAME" for a session the login key NAME opened, "token:NAME" for a script using the
	// API token NAME.
	Actor string
	// Count is how many times in a row the entry happened, from At to LastAt.
	Count  int
	LastAt time.Time
}

// ConnPolicy is how long Xray keeps connections, in seconds; zero leaves the panel's default.
type ConnPolicy struct {
	// ConnIdle closes a connection idle this long.
	ConnIdle int
	// Handshake is how long a new connection has to finish its handshake.
	Handshake int
}

// TokenScope is what an API token may do: read only, or read and write.
type TokenScope string

const (
	TokenRead  TokenScope = "read"
	TokenWrite TokenScope = "write"
)

// APIToken lets a script call the API without signing in. Only the SHA-256 of the token is kept.
// A pairing token pairs a device, and may be exchanged for its login keys.
type APIToken struct {
	ID         int64
	Name       string
	Hash       string // hex SHA-256 of the token
	Scope      TokenScope
	Pairing    bool
	CreatedAt  time.Time
	LastUsedAt *time.Time
}

// LoginKeyAlgorithm is how a login key signs: Ed25519, or ECDSA on P-256 with SHA-256.
type LoginKeyAlgorithm string

const (
	LoginKeyEd25519 LoginKeyAlgorithm = "ed25519"
	LoginKeyP256    LoginKeyAlgorithm = "p256"
)

// LoginKey signs the admin in from one device without the password. PublicKey is base64:
// 32 raw bytes for Ed25519, the 65-byte uncompressed point for P-256. Hardware is what the
// device said when the key was added: a key it cannot export and that asks for its owner.
type LoginKey struct {
	ID         int64
	Name       string
	Algorithm  LoginKeyAlgorithm
	Hardware   bool
	Scope      TokenScope
	PublicKey  string
	CreatedAt  time.Time
	LastUsedAt *time.Time
}

// AttackSample is one log line kept as evidence of what a source did.
type AttackSample struct {
	At   time.Time `json:"at"`
	Line string    `json:"line"`
}

// AttackHit is what one source did, of one kind, on one UTC day, since the collector was last drained.
type AttackHit struct {
	IP      string
	Kind    string
	Day     string
	Count   int64
	First   time.Time
	Last    time.Time
	Samples []AttackSample
}

// Whois is what the address registries say about the network a source is in.
type Whois struct {
	// Country is where the network is registered, which is not always where the machine is:
	// an ISO 3166 code when the registry gave one, otherwise the registry's own wording, or "".
	Country    string
	Network    string
	NetRange   string
	AbuseEmail string
	Registry   string
}

type AttackerKind struct {
	Kind    string
	Hits    int64
	FirstAt time.Time
	LastAt  time.Time
	Samples []AttackSample
}

// Attacker is one source address and everything recorded about it.
type Attacker struct {
	IP      string
	FirstAt time.Time
	LastAt  time.Time
	Hits    int64
	Kinds   []AttackerKind
	// LookedUpAt is nil until the registries were asked; LookupError says why the last try failed.
	LookedUpAt  *time.Time
	LookupError string
	Whois
}

type AttackKindTotal struct {
	Kind    string
	Hits    int64
	Sources int64
}

type AttackOrigin struct {
	Country string
	Sources int64
	Hits    int64
}

type AttackNetwork struct {
	Network    string
	Country    string
	AbuseEmail string
	Sources    int64
	Hits       int64
}

type AttackDay struct {
	Day  string
	Kind string
	Hits int64
}

// AttackSummary aggregates every recorded source that is not the owner's own.
type AttackSummary struct {
	Sources   int64
	Hits      int64
	Kinds     []AttackKindTotal
	Countries []AttackOrigin
	Networks  []AttackNetwork
	Daily     []AttackDay
	// LookedUp and Pending count the sources whose network is known and still to be asked about.
	LookedUp int64
	Pending  int64
}
