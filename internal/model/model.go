// Package model holds the data types every other package agrees on.
package model

import (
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
)

func (p Protocol) Valid() bool {
	switch p {
	case VLESSReality, VLESSXHTTP, Hysteria2, Naive, Forward:
		return true
	}
	return false
}

// ForVisitors says whether lines of protocol p carry visitors: every protocol but Forward.
// Only those go in subscriptions, take routing rules and exits, and count visitors' traffic.
func (p Protocol) ForVisitors() bool { return p != Forward }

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

// Network is the transport the line listens on.
func (l Line) Network() Network {
	if l.Protocol == Forward && l.Forward != nil {
		return l.Forward.Network
	}
	return l.Protocol.Network()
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
	Reality   *RealityParams
	XHTTP     *XHTTPParams
	Hysteria2 *Hysteria2Params
	Naive     *NaiveParams
	Forward   *ForwardParams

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
	// ObfsPassword enables Salamander obfuscation when non-empty.
	ObfsPassword string
}

// NaiveParams describe a NaiveProxy line. Caddy terminates TLS with CertFile/KeyFile for Domain,
// which clients dial by name, and passes each visitor's tunnels to Xray over loopback.
type NaiveParams struct {
	Domain   string
	CertFile string
	KeyFile  string
	// Cover is the https:// site Caddy shows to anyone who is not a visitor; empty shows the
	// empty page a bare Caddy server answers with.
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
// also the client's user name on Naive lines.
func (c Client) StatsTag() string { return fmt.Sprintf("c%d", c.ID) }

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
	// Actor is who made the change: "" for the admin signed in to the panel, "token:NAME" for a
	// script using the API token NAME.
	Actor string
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
type APIToken struct {
	ID         int64
	Name       string
	Hash       string // hex SHA-256 of the token
	Scope      TokenScope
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
