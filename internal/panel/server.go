// Package panel is the admin HTTP API, the public subscription endpoint and the static
// frontend, plus the orchestration that keeps the engine in step with the store.
package panel

import (
	"bytes"
	"context"
	"crypto/rand"
	"errors"
	"fmt"
	"io/fs"
	"log/slog"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"os"
	"path"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"golang.org/x/crypto/bcrypt"

	"github.com/Link2theWorld/mintyx/internal/attack"
	"github.com/Link2theWorld/mintyx/internal/certauto"
	"github.com/Link2theWorld/mintyx/internal/hostapps"
	"github.com/Link2theWorld/mintyx/internal/hostcheck"
	"github.com/Link2theWorld/mintyx/internal/hostfiles"
	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/hosthealth"
	"github.com/Link2theWorld/mintyx/internal/hostport"
	"github.com/Link2theWorld/mintyx/internal/hostproc"
	"github.com/Link2theWorld/mintyx/internal/hosttune"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/naive"
	"github.com/Link2theWorld/mintyx/internal/probe"
	"github.com/Link2theWorld/mintyx/internal/rdap"
	"github.com/Link2theWorld/mintyx/internal/reach"
	"github.com/Link2theWorld/mintyx/internal/store"
)

// Engine is what the panel needs from the Xray supervisor.
type Engine interface {
	// Sync rebuilds the Xray config from the store and applies it.
	Sync(ctx context.Context) error
	// Check asks Xray whether it would take the config the store describes, even when it is
	// the one already running (which Sync skips); nothing is applied.
	Check(ctx context.Context) error
	Restart(ctx context.Context) error
	// Traffic drains the engine's counters, with no new traffic when Xray is stopped. Counters an
	// earlier restart drained but could not store are stored first, as of when they were read;
	// while they cannot be, Traffic fails and drains nothing.
	Traffic(ctx context.Context) (map[string]model.Traffic, error)
	Status(ctx context.Context) EngineStatus
	// Logs returns the most recent engine output lines, oldest first.
	Logs() []string
}

// ErrConfigRejected marks a Sync that failed because Xray refused the built config (its
// `run -test` said no), as opposed to Xray being missing or failing to start. The running
// config is kept in that case, so a change that caused it can be rolled back safely.
var ErrConfigRejected = errors.New("xray rejected the configuration")

// EngineStatus is the snapshot behind GET /api/engine; a zero StartedAt means never started.
type EngineStatus struct {
	Running     bool
	PID         int
	StartedAt   time.Time
	LastExit    string
	Restarts    int
	Version     string
	BinaryFound bool
	// Naive is Caddy's part, nil when the panel runs without a Caddy for Naive lines.
	Naive *NaiveStatus
	// RTT is the part that has websites time visitors at their real distance.
	RTT RTTStatus
	// RecentRestarts is how many of Restarts happened in the last hour.
	RecentRestarts int
}

// NaiveStatus is the Caddy that serves Naive lines; it runs only while an enabled one exists.
type NaiveStatus struct {
	BinaryFound bool
	Running     bool
	PID         int
	StartedAt   time.Time
	LastExit    string
	Restarts    int
	Version     string
	// RecentRestarts is how many of Restarts happened in the last hour.
	RecentRestarts int
}

// RTTStatus is how it stands with what model.ShadowsocksParams.MatchRTT and
// model.ExitSockopt.SendRTT ask for. The switches change nothing on a server whose Xray or kernel
// cannot do it: its lines and exits work as they did.
type RTTStatus struct {
	// Xray is whether this server's is the build of Mintyx's that takes part in it. Caddy is the same
	// for the visitors of Naive lines; an old one leaves them out.
	Xray, Caddy bool
	// Wanted is whether an enabled line has MatchRTT on, and On lists the network interfaces the
	// kernel's part works on.
	Wanted bool
	On     []string
	// Problem is why the kernel's part does not work, or not for every website; "" when it does.
	// Detail is the same in the words of the system.
	Problem RTTProblem
	Detail  string
	// Conns is how many connections were matched since it was turned on.
	Conns uint64
}

// RTTProblem is a kind of trouble with the kernel's part of MatchRTT.
type RTTProblem string

const (
	// RTTUnsupported: this takes Linux 6.1 or later.
	RTTUnsupported RTTProblem = "unsupported"
	// RTTInterface: websites are reached through an interface that is no Ethernet, a tunnel say.
	RTTInterface RTTProblem = "interface"
	// RTTConflict: another program on the server has the interface to itself, a traffic shaper say, or
	// what websites answer comes in by another interface.
	RTTConflict RTTProblem = "conflict"
	// RTTRefused: the kernel would not have it, which a missing module or a container explains.
	RTTRefused RTTProblem = "refused"
)

// PortFreer stops the other programs listening on a TCP port a line needs. keep lists processes
// to leave alone (the panel's Xray); the panel itself is always left alone. It returns what it
// stopped, also when it fails part way.
type PortFreer interface {
	FreeTCP(ctx context.Context, port int, keep []int) ([]hostport.Stopped, error)
}

// KeyGen produces the random credentials new lines and clients need.
type KeyGen interface {
	NewUUID() string
	NewRealityKeyPair() (private, public string, err error)
	// RealityPublicKey works out the public key of a REALITY private key given in base64url.
	RealityPublicKey(private string) (string, error)
	NewShortID() string
	NewPassword() string
}

type Config struct {
	Store  *store.Store
	Engine Engine
	Keys   KeyGen
	// Static holds the built frontend with index.html at its root; nil serves no UI.
	Static fs.FS
	// TrustProxy honours X-Forwarded-For / X-Forwarded-Proto from a reverse proxy in front of the panel.
	TrustProxy bool
	// TrustedProxies are the peers TrustProxy honours the headers from. None means loopback, where
	// a proxy in front of a panel listening on 127.0.0.1 connects from.
	TrustedProxies []netip.Prefix
	// ReservedPorts cannot be used by lines, e.g. the panel's own port and the engine's API port.
	ReservedPorts []int
	// CoverSite suggests a REALITY cover site reachable from this server, given the region the admin
	// says it is in ("" when not said); nil or "" suggests none.
	CoverSite func(ctx context.Context, region string) string
	// Covers picks cover sites the way CoverSite does, and takes its place when set: candidates are
	// then also checked from mainland China, see CoverCheck.
	Covers CoverPicker
	// CoverCheck checks a candidate cover site from mainland China; nil uses the Globalping
	// client when Reach is nil too, and checks nothing otherwise.
	CoverCheck reach.CoverChecker
	// HostCheck answers GET /api/host/ssh; nil inspects the real sshd.
	HostCheck *hostcheck.Checker
	// DataDir is the panel's data directory as an absolute path. Host health lists the disk it
	// is on next to the root's; "" lists the root's only.
	DataDir string
	// HostHealth answers GET /api/host/health and feeds the host alerts; nil reads this host,
	// with DataDir.
	HostHealth *hosthealth.Reader
	// Apps installs extra software on this server; nil manages the real host.
	Apps *hostapps.Manager
	// Files is the desktop's file window; nil manages the real host's files.
	Files *hostfiles.Files
	// AppDial connects to a port of this host for the app tunnel; nil dials 127.0.0.1.
	AppDial func(ctx context.Context, port int) (net.Conn, error)
	// Ports makes room on 443/tcp for a REALITY line; nil stops programs on the real host.
	Ports PortFreer
	// Firewall lets lines' ports in through the host's ufw or firewalld; nil drives the real host.
	Firewall HostFirewall
	// Processes lists and ends this host's processes; nil reads the real /proc.
	Processes *hostproc.Reader
	// Tuner turns TCP BBR on and off; nil tunes the real host.
	Tuner *hosttune.Tuner
	// SSHPorts are the ports SSH is reached on, which the firewall window never closes; nil asks
	// the real host.
	SSHPorts func(ctx context.Context) []int
	// Reach runs the from-China reachability measurements; nil uses the public Globalping API.
	Reach reach.Pinger
	// ExitRTT measures the TCP handshake time to an exit; nil uses probe.ConnectTime.
	ExitRTT func(ctx context.Context, host string, port int) (time.Duration, error)
	// ResolveHost looks up a WireGuard exit's endpoint when it is saved; nil uses the system resolver.
	ResolveHost func(ctx context.Context, host string) ([]netip.Addr, error)
	// CoverHeaders fetches a Naive cover site's homepage headers when the cover is saved, to tell
	// whether it is behind a CDN; nil uses naive.FetchCoverHeaders.
	CoverHeaders func(ctx context.Context, host string) (http.Header, error)
	// Attacks is the collector Xray's output is fed to; nil records sshd's log only.
	Attacks *attack.Collector
	// Whois finds where an attack source is from; nil asks the address registries over RDAP.
	Whois Whois
	// SSHLog reads sshd's messages; nil reads the systemd journal.
	SSHLog SSHLogReader
	// TLS is the certificate the panel serves HTTPS with itself (-tls-cert); nil when it
	// serves plain HTTP, as it does behind a reverse proxy that terminates TLS.
	TLS PanelCert
	// AllowedHosts are further host names browsers may reach the panel under (-allowed-hosts),
	// such as the one a reverse proxy serves it at; "*.example.com" stands for any one name
	// under example.com. See servesHost for the names allowed without them.
	AllowedHosts []string
	// SetupKeyFile is where a panel without an admin keeps the key its setup asks for; "" keeps
	// the key in memory alone, which only tests can read.
	SetupKeyFile string
	// Certs gets the certificates of lines that ask the panel for one; nil keeps them under
	// DataDir/certs, from Let's Encrypt, and with no DataDir lines must bring their own.
	Certs  Certs
	Logger *slog.Logger
}

// PanelCert is the certificate the panel terminates TLS with.
type PanelCert interface {
	// Fingerprint is the SHA-256 of the leaf certificate's DER in lowercase hex.
	Fingerprint() string
	// DNSNames are the host names the certificate is for.
	DNSNames() []string
}

const (
	maxBodyBytes     = 64 << 10
	loginMaxFailures = 5
	loginLockout     = 15 * time.Minute
	sessionTTL       = 7 * 24 * time.Hour
	sessionCookie    = "mintyx_session"
)

const contentSecurityPolicy = "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; " +
	"img-src 'self' data: blob:; font-src 'self' data:; connect-src 'self'; object-src 'none'; " +
	"base-uri 'none'; frame-ancestors 'none'; form-action 'self'"

type Server struct {
	st         *store.Store
	eng        Engine
	keys       KeyGen
	static     fs.FS
	proxyAddrs []netip.Prefix // the peers X-Forwarded-* headers count from; see fromProxy
	reserved   map[int]bool
	coverSite  func(context.Context, string) string
	hostCheck  *hostcheck.Checker
	apps       *hostapps.Manager
	files      *hostfiles.Files
	appDial    func(context.Context, int) (net.Conn, error)
	ports      PortFreer
	fw         HostFirewall
	procs      *hostproc.Reader
	tuner      *hosttune.Tuner
	sshPorts   func(context.Context) []int
	// fwSeen is the firewall as the line list last saw it, at fwSeenAt; fwMu guards both.
	fwMu       sync.Mutex
	fwSeen     *hostfw.Snapshot
	fwSeenAt   time.Time
	log        *slog.Logger
	mux        *http.ServeMux
	startedAt  time.Time
	now        func() time.Time
	bcryptCost int

	// mu serialises every store mutation with quota ticks and Sync, so a tick never
	// reconciles from a client row an admin request is halfway through changing.
	mu              sync.Mutex
	syncPending     bool
	unstoredTraffic map[int64]model.Traffic
	unstoredAt      time.Time // when unstoredTraffic was read from Xray
	// configRefused is whether the last Sync failed because Xray refused the store's config.
	configRefused bool

	authMu   sync.Mutex
	sessions map[[32]byte]session
	// sessionsOpened counts the sessions opened so far, numbering them (session.opened).
	sessionsOpened uint64
	// challenges are sign-ins waiting for their two-step code; totpPending is a key shown
	// for setup and not yet confirmed.
	challenges  map[[32]byte]loginChallenge
	totpPending totpSetup
	// keyChallengeKey authenticates the challenges login keys sign, so they are not stored;
	// usedKeyChallenges are those that signed someone in, by tokenKey, each for
	// keySignInWindow after it did.
	keyChallengeKey   [32]byte
	usedKeyChallenges map[[32]byte]usedKeyChallenge
	// totpMu serialises checking a code with storing its step, so a code is accepted once.
	totpMu sync.Mutex

	// limiter throttles password checks; keyLimiter throttles failed key sign-ins, apart, so
	// wrong passwords never keep the admin's keys out.
	limiter    *loginLimiter
	keyLimiter *loginLimiter
	// deviceKey signs the cookies that tell a browser that signed in before from others at its
	// address; see vouch.
	deviceKey [32]byte
	// refusedLog limits how many refused calls of each API token are logged.
	refusedLog logBudget
	// proxyIgnored is set once a request from a peer that is no trusted proxy brought
	// X-Forwarded-* headers, so that is logged once.
	proxyIgnored atomic.Bool

	dummyOnce sync.Once
	dummyHash []byte

	pinger reach.Pinger
	// coverCheck asks mainland probes about cover sites, and is nil when nothing can. coverTurn, of
	// size one, is held while its cache is in use.
	coverCheck reach.CoverChecker
	coverTurn  chan struct{}
	// covers is Config.Covers; nil leaves the lines' cover sites unchecked after they are set.
	covers CoverPicker
	// reachRunning admits one round at a time, whether the loop or the admin started it.
	reachRunning atomic.Bool

	cert PanelCert
	// allowedHosts is Config.AllowedHosts, normalised.
	allowedHosts []string
	// setupKeyFile is Config.SetupKeyFile. setupKey is what setup asks for, "" once the admin
	// exists; s.mu guards it.
	setupKeyFile string
	setupKey     string

	attacks     *attack.Collector
	whois       Whois
	sshLog      SSHLogReader
	lookupGap   time.Duration
	attackState attackState
	// life is cancelled by Close. Work that outlives the request that started it runs under it,
	// so it still stops at shutdown.
	life     context.Context
	stopLife context.CancelFunc

	exitRTT     func(ctx context.Context, host string, port int) (time.Duration, error)
	resolveHost func(ctx context.Context, host string) ([]netip.Addr, error)
	latency     latencyState
	// coverHeaders is Config.CoverHeaders.
	coverHeaders func(ctx context.Context, host string) (http.Header, error)

	// loopbackFree says whether a port is free on 127.0.0.1, for a new Naive line's relay.
	loopbackFree func(port int) bool
	// portFree says whether a line's listen address and port can be bound.
	portFree func(listen string, port int, network model.Network) bool
	// portFreeOffLoopback checks a Naive line leaving loopback; see checkUnfronting.
	portFreeOffLoopback func(port int) bool
	// localAddr says whether this server has an address, for a line that listens on one.
	localAddr func(netip.Addr) bool

	hostHealth *hosthealth.Reader
	health     healthState
	iperf3     iperf3State

	certs     Certs
	certState certState
}

func New(cfg Config) (*Server, error) {
	if cfg.Store == nil || cfg.Engine == nil || cfg.Keys == nil {
		return nil, errors.New("panel: Store, Engine and Keys are required")
	}
	s := &Server{
		st:         cfg.Store,
		eng:        cfg.Engine,
		keys:       cfg.Keys,
		static:     cfg.Static,
		reserved:   map[int]bool{},
		coverSite:  cfg.CoverSite,
		hostCheck:  cfg.HostCheck,
		apps:       cfg.Apps,
		files:      cfg.Files,
		appDial:    cfg.AppDial,
		ports:      cfg.Ports,
		fw:         cfg.Firewall,
		procs:      cfg.Processes,
		tuner:      cfg.Tuner,
		sshPorts:   cfg.SSHPorts,
		cert:       cfg.TLS,
		log:        cfg.Logger,
		now:        func() time.Time { return time.Now().UTC() },
		bcryptCost: bcrypt.DefaultCost,
		sessions:   map[[32]byte]session{},
		challenges: map[[32]byte]loginChallenge{},
		limiter:    newLoginLimiter(),
		keyLimiter: newLoginLimiter(),
	}
	if cfg.TrustProxy {
		s.proxyAddrs = trustedProxies(cfg.TrustedProxies)
	}
	s.setupKeyFile = cfg.SetupKeyFile
	s.usedKeyChallenges = map[[32]byte]usedKeyChallenge{}
	_, _ = rand.Read(s.keyChallengeKey[:])
	if s.attacks = cfg.Attacks; s.attacks == nil {
		s.attacks = attack.NewCollector()
	}
	if s.whois = cfg.Whois; s.whois == nil {
		s.whois = rdap.New()
	}
	if s.sshLog = cfg.SSHLog; s.sshLog == nil {
		s.sshLog = attack.ReadSSHJournal
	}
	s.lookupGap = attackLookupGap
	if s.pinger = cfg.Reach; s.pinger == nil {
		s.pinger = reach.NewClient()
	}
	s.coverTurn = make(chan struct{}, 1)
	if s.coverCheck = cfg.CoverCheck; s.coverCheck == nil {
		if c, ok := s.pinger.(*reach.Client); ok {
			s.coverCheck = c
		}
	}
	if s.covers = cfg.Covers; s.covers != nil {
		s.coverSite = func(ctx context.Context, region string) string {
			return s.covers.Pick(ctx, region, s.coverAccept())
		}
	}
	if s.log == nil {
		s.log = slog.New(slog.DiscardHandler)
	}
	if s.hostCheck == nil {
		s.hostCheck = hostcheck.New(nil)
	}
	if s.hostHealth = cfg.HostHealth; s.hostHealth == nil {
		s.hostHealth = hosthealth.New(hosthealth.Options{DataDir: cfg.DataDir})
	}
	if s.appDial == nil {
		s.appDial = dialLoopback
	}
	if s.apps == nil {
		s.apps = hostapps.New(hostapps.Options{})
	}
	if s.files == nil {
		exe, _ := os.Executable()
		s.files = hostfiles.New(hostfiles.Options{Keep: []string{exe, cfg.DataDir}})
	}
	if s.ports == nil {
		s.ports = hostport.New(hostport.Options{})
	}
	if s.fw == nil {
		s.fw = hostfw.New(hostfw.Options{})
	}
	if s.procs == nil {
		s.procs = hostproc.New(hostproc.Options{})
	}
	if s.tuner == nil {
		s.tuner = hosttune.New(hosttune.Options{})
	}
	if s.sshPorts == nil {
		s.sshPorts = func(ctx context.Context) []int { return hostcheck.SSHPorts(ctx, hostcheck.SSHPortOptions{}) }
	}
	if s.certs = cfg.Certs; s.certs == nil && cfg.DataDir != "" {
		s.certs = certauto.New(certauto.Options{Dir: filepath.Join(cfg.DataDir, "certs")})
	}
	if s.exitRTT = cfg.ExitRTT; s.exitRTT == nil {
		s.exitRTT = func(ctx context.Context, host string, port int) (time.Duration, error) {
			return probe.ConnectTime(ctx, host, port, 0)
		}
	}
	if s.resolveHost = cfg.ResolveHost; s.resolveHost == nil {
		s.resolveHost = func(ctx context.Context, host string) ([]netip.Addr, error) {
			return net.DefaultResolver.LookupNetIP(ctx, "ip", host)
		}
	}
	if s.coverHeaders = cfg.CoverHeaders; s.coverHeaders == nil {
		s.coverHeaders = naive.FetchCoverHeaders
	}
	s.latency.cache = map[int64]latencyEntry{}
	s.loopbackFree = loopbackPortFree
	s.portFree = hostPortFree
	s.portFreeOffLoopback = hostPortFreeOffLoopback
	s.localAddr = hostHasAddr
	for _, p := range cfg.ReservedPorts {
		s.reserved[p] = true
	}
	if err := s.loadDeviceKey(context.Background()); err != nil {
		return nil, err
	}
	for _, h := range cfg.AllowedHosts {
		if !validHostPattern(h) {
			return nil, fmt.Errorf("panel: allowed host %q is not a host name; give names such as panel.example.com, without scheme or port", h)
		}
		s.allowedHosts = append(s.allowedHosts, normalHost(h))
	}
	if err := s.prepareSetupKey(context.Background()); err != nil {
		return nil, err
	}
	s.startedAt = s.now()
	s.life, s.stopLife = context.WithCancel(context.Background())
	s.routes()
	s.settleIperf3()
	return s, nil
}

// loopbackProxies are the proxies trusted when none are named.
var loopbackProxies = []netip.Prefix{netip.MustParsePrefix("127.0.0.0/8"), netip.MustParsePrefix("::1/128")}

// trustedProxies are the named proxies in the form fromProxy compares peers with, or loopback.
func trustedProxies(named []netip.Prefix) []netip.Prefix {
	if len(named) == 0 {
		return loopbackProxies
	}
	out := make([]netip.Prefix, 0, len(named))
	for _, p := range named {
		if a := p.Addr(); a.Is4In6() && p.Bits() >= 96 {
			p = netip.PrefixFrom(a.Unmap(), p.Bits()-96)
		}
		out = append(out, p.Masked())
	}
	return out
}

// Close stops work that requests started but do not wait for, such as a manual reachability
// round whose browser tab was closed. Call it before shutting the HTTP server down.
func (s *Server) Close() {
	s.stopLife()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	s.stopIperf3(ctx)
}

func (s *Server) routes() {
	m := http.NewServeMux()
	m.HandleFunc("GET /api/session", s.getSession)
	m.HandleFunc("POST /api/setup", s.postSetup)
	m.HandleFunc("POST /api/login", s.postLogin)
	m.HandleFunc("POST /api/login/totp", s.postLoginTOTP)
	m.HandleFunc("POST /api/login/key/challenge", s.postLoginKeyChallenge)
	m.HandleFunc("POST /api/login/key", s.postLoginWithKey)
	m.HandleFunc("POST /api/logout", s.postLogout)
	m.HandleFunc("PUT /api/password", s.sessionOnly(s.putPassword))
	m.HandleFunc("GET /api/totp", s.sessionOnly(s.getTOTP))
	m.HandleFunc("POST /api/totp/setup", s.sessionOnly(s.postTOTPSetup))
	m.HandleFunc("POST /api/totp/enable", s.sessionOnly(s.postTOTPEnable))
	m.HandleFunc("POST /api/totp/disable", s.sessionOnly(s.postTOTPDisable))
	m.HandleFunc("GET /api/tokens", s.sessionOnly(s.listTokens))
	m.HandleFunc("POST /api/tokens", s.sessionOnly(s.createToken))
	m.HandleFunc("DELETE /api/tokens/{id}", s.sessionOnly(s.deleteToken))
	m.HandleFunc("GET /api/login-keys", s.sessionOnly(s.listLoginKeys))
	m.HandleFunc("POST /api/login-keys", s.sessionOnly(s.createLoginKey))
	m.HandleFunc("POST /api/login-keys/exchange", s.authed(s.exchangeLoginKeys))
	m.HandleFunc("PUT /api/login-keys/{id}", s.sessionOnly(s.putLoginKey))
	m.HandleFunc("DELETE /api/login-keys/{id}", s.sessionOnly(s.deleteLoginKey))

	m.HandleFunc("GET /api/lines", s.authed(s.listLines))
	m.HandleFunc("POST /api/lines/draft", s.authed(s.draftLine))
	m.HandleFunc("POST /api/lines", s.authed(s.createLine))
	m.HandleFunc("PUT /api/lines/{id}", s.authed(s.updateLine))
	m.HandleFunc("DELETE /api/lines/{id}", s.authed(s.deleteLine))
	m.HandleFunc("POST /api/lines/{id}/enable", s.authed(s.setLineEnabled(true)))
	m.HandleFunc("POST /api/lines/{id}/disable", s.authed(s.setLineEnabled(false)))

	m.HandleFunc("GET /api/exits", s.authed(s.listExits))
	m.HandleFunc("POST /api/exits/parse", s.authed(s.parseExit))
	m.HandleFunc("GET /api/exits/latency", s.authed(s.exitLatency))
	m.HandleFunc("POST /api/exits/latency", s.authed(s.exitLatency))
	m.HandleFunc("POST /api/exits", s.authed(s.createExit))
	m.HandleFunc("PUT /api/exits/{id}", s.authed(s.updateExit))
	m.HandleFunc("DELETE /api/exits/{id}", s.authed(s.deleteExit))
	m.HandleFunc("POST /api/exits/{id}/copy", s.authed(s.copyExit))
	m.HandleFunc("GET /api/routing", s.authed(s.getRouting))
	m.HandleFunc("PUT /api/routing", s.authed(s.putRouting))
	m.HandleFunc("GET /api/rules", s.authed(s.listRules))
	m.HandleFunc("POST /api/rules", s.authed(s.createRule))
	m.HandleFunc("PUT /api/rules/order", s.authed(s.putRuleOrder))
	m.HandleFunc("PUT /api/rules/fallback", s.authed(s.putFallback))
	m.HandleFunc("PUT /api/rules/{id}", s.authed(s.updateRule))
	m.HandleFunc("DELETE /api/rules/{id}", s.authed(s.deleteRule))
	m.HandleFunc("GET /api/graph/layout", s.authed(s.getGraphLayout))
	m.HandleFunc("PUT /api/graph/layout", s.authed(s.putGraphLayout))

	m.HandleFunc("GET /api/clients", s.authed(s.listClients))
	m.HandleFunc("POST /api/clients", s.authed(s.createClient))
	m.HandleFunc("PUT /api/clients/{id}", s.authed(s.updateClient))
	m.HandleFunc("DELETE /api/clients/{id}", s.authed(s.deleteClient))
	m.HandleFunc("POST /api/clients/{id}/disable", s.authed(s.disableClient))
	m.HandleFunc("POST /api/clients/{id}/enable", s.authed(s.enableClient))
	m.HandleFunc("POST /api/clients/{id}/reset-traffic", s.authed(s.resetClientTraffic))
	m.HandleFunc("POST /api/clients/{id}/rotate", s.authed(s.rotateClient))
	m.HandleFunc("GET /api/clients/{id}/share", s.authed(s.shareClient))
	m.HandleFunc("GET /api/clients/{id}/remote-lines", s.authed(s.listRemoteLines))
	m.HandleFunc("POST /api/clients/{id}/remote-lines", s.authed(s.createRemoteLine))
	m.HandleFunc("PUT /api/clients/{id}/remote-lines/{rid}", s.authed(s.updateRemoteLine))
	m.HandleFunc("DELETE /api/clients/{id}/remote-lines/{rid}", s.authed(s.deleteRemoteLine))

	m.HandleFunc("GET /api/reach/config", s.authed(s.getReachConfig))
	m.HandleFunc("PUT /api/reach/config", s.authed(s.putReachConfig))
	m.HandleFunc("GET /api/reach/status", s.authed(s.getReachStatus))
	m.HandleFunc("POST /api/reach/check", s.authed(s.postReachCheck))
	m.HandleFunc("POST /api/reach/test-email", s.authed(s.postReachTestEmail))

	m.HandleFunc("GET /api/attacks", s.authed(s.listAttacks))
	m.HandleFunc("DELETE /api/attacks", s.authed(s.clearAttacks))
	m.HandleFunc("GET /api/attacks/summary", s.authed(s.getAttackSummary))
	m.HandleFunc("GET /api/attacks/config", s.authed(s.getAttackConfig))
	m.HandleFunc("PUT /api/attacks/config", s.authed(s.putAttackConfig))
	m.HandleFunc("GET /api/attacks/{ip}/report", s.authed(s.getAttackReport))

	m.HandleFunc("GET /api/engine", s.authed(s.getEngine))
	m.HandleFunc("POST /api/engine/restart", s.authed(s.restartEngine))
	m.HandleFunc("GET /api/engine/logs", s.authed(s.getEngineLogs))
	m.HandleFunc("GET /api/status", s.authed(s.getStatus))
	m.HandleFunc("GET /api/audit", s.authed(s.listAudit))
	m.HandleFunc("GET /api/settings", s.authed(s.getSettings))
	m.HandleFunc("PUT /api/settings", s.authed(s.putSettings))
	m.HandleFunc("GET /api/settings/traffic", s.authed(s.getTraffic))
	m.HandleFunc("PUT /api/settings/traffic", s.authed(s.putTraffic))
	m.HandleFunc("GET /api/settings/connection", s.authed(s.getConnection))
	m.HandleFunc("PUT /api/settings/connection", s.authed(s.putConnection))
	m.HandleFunc("GET /api/host/ssh", s.authed(s.getHostSSH))
	m.HandleFunc("GET /api/host/health", s.authed(s.getHostHealth))
	m.HandleFunc("GET /api/tls", s.authed(s.getTLS))
	m.HandleFunc("GET /api/terminal", s.authed(s.terminal))
	m.HandleFunc("GET /api/apps", s.authed(s.listApps))
	m.HandleFunc("GET /api/apps/{id}/tunnel", s.authed(s.appTunnel))
	m.HandleFunc("POST /api/apps/{id}/{action}", s.authed(s.postAppAction))
	s.dockerRoutes(m)
	s.siteRoutes(m)
	s.fileRoutes(m)
	s.fail2banRoutes(m)
	s.vnstatRoutes(m)
	s.iperf3Routes(m)
	s.processRoutes(m)
	s.networkRoutes(m)
	s.agentRoutes(m)
	m.HandleFunc("GET /api/hermes", s.authed(s.listHermes))
	m.HandleFunc("POST /api/hermes/{account}/pause", s.authed(s.pauseHermes))
	m.HandleFunc("POST /api/hermes/{account}/resume", s.authed(s.resumeHermes))
	m.HandleFunc("PUT /api/hermes/{account}/model", s.authed(s.putHermesModel))
	m.HandleFunc("GET /api/hermes/{account}/soul", s.authed(s.getHermesSoul))
	m.HandleFunc("PUT /api/hermes/{account}/soul", s.authed(s.putHermesSoul))
	m.HandleFunc("GET /api/hermes/{account}/gateways/{unit}/log", s.authed(s.getGatewayLog))
	m.HandleFunc("POST /api/hermes/{account}/gateways/{unit}/{action}", s.authed(s.postGatewayAction))

	m.HandleFunc("/api/", func(w http.ResponseWriter, r *http.Request) {
		writeErr(w, http.StatusNotFound, codeNotFound, "no such endpoint", "")
	})
	m.HandleFunc("GET /sub/{token}", s.getSubscription)
	m.HandleFunc("/sub/", func(w http.ResponseWriter, r *http.Request) { w.WriteHeader(http.StatusNotFound) })
	s.mux = m
}

func (s *Server) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	h := w.Header()
	h.Set("X-Content-Type-Options", "nosniff")
	h.Set("Referrer-Policy", "no-referrer")
	h.Set("X-Frame-Options", "DENY")
	h.Set("Content-Security-Policy", contentSecurityPolicy)

	p := r.URL.Path
	switch {
	case strings.HasPrefix(p, "/api/"):
		h.Set("Cache-Control", "no-store")
		r.Body = http.MaxBytesReader(w, r.Body, bodyLimit(r))
		if !safeMethod(r.Method) {
			// The header proves a page of the panel's own sent the request. A Bearer token
			// proves more, and like the header no other site's page can attach one.
			if _, token := bearerToken(r); !token && r.Header.Get("X-Mintyx") != "1" {
				writeErr(w, http.StatusForbidden, codeForbidden, "missing X-Mintyx header", "")
				return
			}
			if !s.sameOrigin(r) {
				writeErr(w, http.StatusForbidden, codeForbidden, "cross-origin request", "")
				return
			}
			// A page of another site can be same-origin too, under a name of its own that
			// leads here; see servesHost.
			if !s.originServed(w, r) {
				return
			}
		}
		s.mux.ServeHTTP(w, r)
	case strings.HasPrefix(p, "/sub/"):
		h.Set("Cache-Control", "no-store")
		s.mux.ServeHTTP(w, r)
	default:
		s.serveStatic(w, r)
	}
}

// bodyLimit is how large a request may be. Only saving a text and uploading a file bring more
// than a form does.
func bodyLimit(r *http.Request) int64 {
	if r.Method == http.MethodPut {
		switch r.URL.Path {
		case "/api/files/text":
			return maxTextBody
		case "/api/files/content":
			return hostfiles.MaxUpload
		}
	}
	return maxBodyBytes
}

func safeMethod(m string) bool {
	return m == http.MethodGet || m == http.MethodHead || m == http.MethodOptions
}

// sameOrigin allows a missing Origin (non-browser clients) but otherwise requires the same scheme and host.
func (s *Server) sameOrigin(r *http.Request) bool {
	o := r.Header.Get("Origin")
	if o == "" {
		return true
	}
	u, err := url.Parse(o)
	if err != nil || u.Host == "" || (u.Scheme != "http" && u.Scheme != "https") {
		return false
	}
	scheme := "http"
	if s.isHTTPS(r) {
		scheme = "https"
	}
	return u.Scheme == scheme && strings.EqualFold(stripDefaultPort(u.Host, scheme), stripDefaultPort(r.Host, scheme))
}

func stripDefaultPort(hostport, scheme string) string {
	if scheme == "https" {
		return strings.TrimSuffix(hostport, ":443")
	}
	return strings.TrimSuffix(hostport, ":80")
}

// fromProxy is whether r came straight from a proxy whose X-Forwarded-* headers are honoured.
func (s *Server) fromProxy(r *http.Request) bool {
	if len(s.proxyAddrs) == 0 {
		return false
	}
	if ap, err := netip.ParseAddrPort(r.RemoteAddr); err == nil {
		peer := ap.Addr().Unmap().WithZone("")
		for _, p := range s.proxyAddrs {
			if p.Contains(peer) {
				return true
			}
		}
	}
	if viaProxy(r) && s.proxyIgnored.CompareAndSwap(false, true) {
		s.log.Warn("ignoring X-Forwarded-* headers from a peer that is no trusted proxy; name the proxy with -trusted-proxies",
			"peer", r.RemoteAddr)
	}
	return false
}

// remoteIP is the address r came from. Through a trusted proxy it is the rightmost
// X-Forwarded-For entry, the one the proxy appended: entries left of it are the client's word.
func (s *Server) remoteIP(r *http.Request) string {
	if s.fromProxy(r) {
		if xff := r.Header.Values("X-Forwarded-For"); len(xff) > 0 {
			parts := strings.Split(strings.Join(xff, ","), ",")
			if ip := net.ParseIP(strings.TrimSpace(parts[len(parts)-1])); ip != nil {
				return ip.String()
			}
		}
	}
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return host
}

func (s *Server) isHTTPS(r *http.Request) bool {
	if r.TLS != nil {
		return true
	}
	return s.fromProxy(r) && strings.EqualFold(r.Header.Get("X-Forwarded-Proto"), "https")
}

func (s *Server) serveStatic(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet && r.Method != http.MethodHead {
		w.Header().Set("Allow", "GET, HEAD")
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}
	if s.static == nil {
		http.NotFound(w, r)
		return
	}
	name := strings.TrimPrefix(path.Clean("/"+r.URL.Path), "/")
	if name != "" && name != "index.html" && fs.ValidPath(name) {
		if fi, err := fs.Stat(s.static, name); err == nil && !fi.IsDir() {
			http.ServeFileFS(w, r, s.static, name)
			return
		}
		// A missing asset must not come back as HTML, or the browser reports a confusing MIME error.
		if strings.Contains(path.Base(name), ".") {
			http.NotFound(w, r)
			return
		}
	}
	index, err := fs.ReadFile(s.static, "index.html")
	if err != nil {
		http.NotFound(w, r)
		return
	}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-cache")
	http.ServeContent(w, r, "index.html", time.Time{}, bytes.NewReader(index))
}
