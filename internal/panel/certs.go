package panel

import (
	"context"
	"net/http"
	"net/netip"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/model"
)

// Certs gets and renews the certificates of lines with AutoCert; certauto.Manager is the real one.
type Certs interface {
	// Paths are where the certificate and key for domain are kept.
	Paths(domain string) (cert, key string)
	// Ensure gets a certificate for domain unless the one kept is far from expiring. public are
	// the addresses the server is reached at besides its own interfaces'.
	Ensure(ctx context.Context, domain string, public []netip.Addr) (bool, error)
	// Due says whether the certificate for domain is missing or close to expiring.
	Due(domain string) bool
	// NotAfter is when the certificate kept for domain expires.
	NotAfter(domain string) (time.Time, error)
}

// codeCertificate is the API error of a certificate that could not be got; its field names why
// (see certauto.Problem).
const codeCertificate = "certificate"

// certPortName stands for the HTTP-01 challenge in the audit log and the firewall records.
const certPortName = "Let's Encrypt"

// certPort is the port Let's Encrypt checks a domain on.
var certPort = hostfw.Rule{Port: 80, Proto: string(model.TCP)}

// certRetryAfter is how long a renewal that failed waits before it is tried again: the
// certificate still has weeks left, and Let's Encrypt limits failed attempts.
const certRetryAfter = 6 * time.Hour

// certState is what renewals left to say, by domain; its own lock, as the line list reads it.
type certState struct {
	mu       sync.Mutex
	problems map[string]string
	retryAt  map[string]time.Time
}

func (c *certState) fail(domain, problem string, retry time.Time) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.problems == nil {
		c.problems, c.retryAt = map[string]string{}, map[string]time.Time{}
	}
	c.problems[domain], c.retryAt[domain] = problem, retry
}

func (c *certState) clear(domain string) {
	c.mu.Lock()
	defer c.mu.Unlock()
	delete(c.problems, domain)
	delete(c.retryAt, domain)
}

func (c *certState) problem(domain string) string {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.problems[domain]
}

func (c *certState) waiting(domain string, now time.Time) bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	return now.Before(c.retryAt[domain])
}

// autoCertDomain is the domain a line saved as d over prev (nil on create) asks the panel to get a
// certificate for, "" when it brings its own files.
func autoCertDomain(d lineDTO, prev *model.Line) string {
	switch {
	case d.Protocol == model.Naive && d.Naive != nil && autoCertOn(d.Naive.AutoCert, prev):
		return strings.ToLower(strings.TrimSpace(d.Naive.Domain))
	case d.Protocol == model.Hysteria2 && d.Hysteria2 != nil && autoCertOn(d.Hysteria2.AutoCert, prev):
		return strings.ToLower(strings.TrimSpace(d.Hysteria2.Domain))
	}
	return ""
}

// autoCertOn is a save's autoCert, or when the save leaves it out, whether prev (nil on create) had
// the panel keep its certificate.
func autoCertOn(v *bool, prev *model.Line) bool {
	if v != nil {
		return *v
	}
	return prev != nil && lineCertDomain(*prev) != ""
}

// lineCertDomain is the domain a stored line has the panel keep a certificate for, or "".
func lineCertDomain(l model.Line) string {
	switch {
	case l.Naive != nil && l.Naive.AutoCert:
		return strings.ToLower(l.Naive.Domain)
	case l.Hysteria2 != nil && l.Hysteria2.AutoCert:
		return strings.ToLower(l.Hysteria2.Domain)
	}
	return ""
}

// autoCertPaths points a line asking for an automatic certificate at where the panel keeps it.
func (s *Server) autoCertPaths(block, domain string, cert, key *string) error {
	if s.certs == nil {
		return invalid(block+".autoCert", "this panel cannot get certificates itself; give the certificate and key files")
	}
	if !validHostname(domain) {
		return invalid(block+".domain", "an automatic certificate needs the domain that points at this server")
	}
	*cert, *key = s.certs.Paths(strings.ToLower(domain))
	return nil
}

// prepareCert gets the certificate a line saved as d asks for, unless the one kept is good. It
// runs before the save takes the lock, since it waits on Let's Encrypt, and checks the line first,
// so a mistake in it costs nothing.
func (s *Server) prepareCert(r *http.Request, d lineDTO, prev *model.Line) error {
	domain := autoCertDomain(d, prev)
	if domain == "" {
		return nil
	}
	if _, err := s.buildLine(d, prev); err != nil {
		return err
	}
	if d.Protocol == model.Naive && !s.naiveAvailable(r.Context()) {
		return conflict("protocol", noCaddyText)
	}
	if !s.certs.Due(domain) {
		return nil
	}
	ctx := context.WithoutCancel(r.Context())
	s.openCertPort(ctx, func(action, detail string) { s.audit(r, action, certPortName, detail) })
	if _, err := s.certs.Ensure(ctx, domain, s.publicAddrs(ctx)); err != nil {
		s.audit(r, "cert.issue.fail", domain, err.Error())
		return err
	}
	s.certState.clear(domain)
	s.audit(r, "cert.issue", domain, "")
	return nil
}

// openCertPort lets port 80 in through ufw or firewalld for Let's Encrypt's check, as a line's
// port is let in. A cloud provider's security group is out of the panel's reach; a failed check
// says so.
func (s *Server) openCertPort(ctx context.Context, note func(action, detail string)) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.openRules(ctx, note, []hostfw.Rule{certPort})
}

// closeCertPort takes back the rule openCertPort added once no line has the panel keep a
// certificate and none listens on 80/tcp itself. Callers hold s.mu.
func (s *Server) closeCertPort(r *http.Request) {
	lines, err := s.st.ListLines(context.WithoutCancel(r.Context()))
	if err != nil {
		s.log.Error("panel: list lines", "err", err)
		return
	}
	if slices.ContainsFunc(lines, func(l model.Line) bool {
		return lineCertDomain(l) != "" || slices.Contains(lineRules(l), certPort)
	}) {
		return
	}
	s.closeFirewall(r, certPortName, certPort.Port, model.TCP)
}

// publicAddrs are the addresses the admin says this server is reached at: the public host when it
// is an address, or what it resolves to. Behind NAT they are not on any interface.
func (s *Server) publicAddrs(ctx context.Context) []netip.Addr {
	host, _, err := s.st.GetSetting(ctx, settingPublicHost)
	if err != nil || host == "" {
		return nil
	}
	if a, err := netip.ParseAddr(strings.Trim(host, "[]")); err == nil {
		return []netip.Addr{a}
	}
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	addrs, _ := s.resolveHost(ctx, host)
	return addrs
}

// renewCerts renews the certificates the panel keeps for lines that are close to expiring and
// gives a renewed one to Caddy, which reads its files only when it loads its config; Xray rereads
// its own. A renewal that fails is tried again after certRetryAfter, and the line list shows why.
func (s *Server) renewCerts(ctx context.Context) error {
	if s.certs == nil {
		return nil
	}
	lines, err := s.st.ListLines(ctx)
	if err != nil {
		return err
	}
	var domains []string
	for _, l := range lines {
		if d := lineCertDomain(l); d != "" && !slices.Contains(domains, d) {
			domains = append(domains, d)
		}
	}
	slices.Sort(domains)
	renewed := false
	for _, domain := range domains {
		if !s.certs.Due(domain) {
			s.certState.clear(domain)
			continue
		}
		if s.certState.waiting(domain, s.now()) {
			continue
		}
		s.openCertPort(ctx, func(action, detail string) { s.auditSystem(ctx, action, certPortName, detail) })
		if _, err := s.certs.Ensure(ctx, domain, s.publicAddrs(ctx)); err != nil {
			if ctx.Err() != nil {
				return ctx.Err()
			}
			s.log.Warn("panel: renew a certificate", "domain", domain, "err", err)
			s.certState.fail(domain, err.Error(), s.now().Add(certRetryAfter))
			s.auditSystem(ctx, "cert.renew.fail", domain, err.Error())
			continue
		}
		s.certState.clear(domain)
		s.auditSystem(ctx, "cert.renew", domain, "")
		renewed = true
	}
	if renewed {
		return s.Sync(ctx)
	}
	return nil
}

// fillCert adds to an automatic-certificate line in the line list when its certificate expires
// and why the last renewal failed.
func (s *Server) fillCert(d *lineDTO, l model.Line) {
	domain := lineCertDomain(l)
	if domain == "" || s.certs == nil {
		return
	}
	var expires *time.Time
	if t, err := s.certs.NotAfter(domain); err == nil {
		expires = &t
	}
	problem := s.certState.problem(domain)
	switch {
	case d.Naive != nil:
		d.Naive.CertExpiresAt, d.Naive.CertProblem = expires, problem
	case d.Hysteria2 != nil:
		d.Hysteria2.CertExpiresAt, d.Hysteria2.CertProblem = expires, problem
	}
}

// CertRunner renews the panel's certificates in the background.
type CertRunner struct {
	s      *Server
	wake   time.Duration
	mu     sync.Mutex
	cancel context.CancelFunc
	done   chan struct{}
}

// NewCertRunner looks at the certificates once at start and then every wake.
func (s *Server) NewCertRunner(wake time.Duration) *CertRunner {
	return &CertRunner{s: s, wake: wake}
}

// Start runs the renewals until Stop or ctx is done. Starting twice is a no-op.
func (r *CertRunner) Start(ctx context.Context) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.cancel != nil {
		return
	}
	ctx, r.cancel = context.WithCancel(ctx)
	r.done = make(chan struct{})
	go func(done chan struct{}) {
		defer close(done)
		t := time.NewTicker(r.wake)
		defer t.Stop()
		for {
			if err := r.s.renewCerts(ctx); err != nil && ctx.Err() == nil {
				r.s.log.Warn("panel: certificate renewal", "err", err)
			}
			select {
			case <-ctx.Done():
				return
			case <-t.C:
			}
		}
	}(r.done)
}

// Stop cancels the loop and waits for a renewal in flight to finish.
func (r *CertRunner) Stop() {
	r.mu.Lock()
	cancel, done := r.cancel, r.done
	r.cancel, r.done = nil, nil
	r.mu.Unlock()
	if cancel != nil {
		cancel()
		<-done
	}
}
