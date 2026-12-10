// Package certauto gets certificates from Let's Encrypt for the domains of Naive and Hysteria2
// lines that ask for one, and renews them. It proves control of a domain with the HTTP-01
// challenge, answered on port 80 by a listener that is open only while a certificate is being
// got: 443 is usually REALITY's, which leaves TLS-ALPN-01 no way in.
package certauto

import (
	"context"
	"crypto"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"golang.org/x/crypto/acme"
)

// LetsEncrypt is the ACME directory certificates come from.
const LetsEncrypt = "https://acme-v02.api.letsencrypt.org/directory"

// RenewBefore is how long before it expires a certificate is renewed. Let's Encrypt's last 90
// days, so this leaves a month of retries.
const RenewBefore = 30 * 24 * time.Hour

// issueTimeout bounds one attempt from the address check to the certificate on disk.
const issueTimeout = 3 * time.Minute

// Problem names why a certificate could not be got, so a client can say it in its own words.
type Problem string

const (
	// NoAddress: the domain has no A or AAAA record.
	NoAddress Problem = "no_address"
	// Elsewhere: the domain points at another machine, or at a CDN in front of this one.
	Elsewhere Problem = "elsewhere"
	// Port80Busy: another program on this server holds port 80, so the challenge cannot be answered.
	Port80Busy Problem = "port80_busy"
	// Unreachable: Let's Encrypt could not connect to port 80, which a firewall or the cloud
	// provider's security group keeps shut.
	Unreachable Problem = "unreachable"
	// WrongAnswer: something other than this panel answered on port 80 for the domain.
	WrongAnswer Problem = "wrong_answer"
	// RateLimited: Let's Encrypt refuses more requests for now.
	RateLimited Problem = "rate_limited"
	// CAUnreachable: this server could not reach Let's Encrypt.
	CAUnreachable Problem = "ca_unreachable"
	// CARefused: Let's Encrypt refused for another reason, such as a CAA record or a name it does not issue for.
	CARefused Problem = "ca_refused"
)

// Error is a certificate that could not be got, with the reason and what was seen.
type Error struct {
	Problem Problem
	Domain  string
	// Detail is what the resolver, the listener or Let's Encrypt said; it may be empty.
	Detail string
}

func (e *Error) Error() string {
	var s string
	switch e.Problem {
	case NoAddress:
		s = e.Domain + " has no A or AAAA record yet; point it at this server and try again in a few minutes"
	case Elsewhere:
		s = e.Domain + " does not point at this server (a CDN proxy in front of it counts as elsewhere: turn the proxy off for this name)"
	case Port80Busy:
		s = "another program on this server holds port 80, which the certificate check needs"
	case Unreachable:
		s = "Let's Encrypt could not reach port 80 of this server; let 80/tcp in, also in the cloud provider's security group"
	case WrongAnswer:
		s = "something other than this panel answered on port 80 for " + e.Domain
	case RateLimited:
		s = "Let's Encrypt refuses more certificates for " + e.Domain + " for now; try again later"
	case CAUnreachable:
		s = "this server could not reach Let's Encrypt"
	default:
		s = "Let's Encrypt did not issue a certificate for " + e.Domain
	}
	if e.Detail != "" {
		s += ": " + e.Detail
	}
	return s
}

// Options configures a Manager. Zero values use the real host and Let's Encrypt.
type Options struct {
	// Dir holds the ACME account key and one directory of certificate and key per domain.
	Dir string
	// DirectoryURL is the ACME directory; "" is LetsEncrypt.
	DirectoryURL string
	// HTTPAddr is where the challenge listener binds; "" is ":80".
	HTTPAddr string
	// HTTPClient talks to the ACME server; nil uses http.DefaultClient.
	HTTPClient *http.Client
	// Resolve looks a domain's addresses up; nil uses the system resolver.
	Resolve func(ctx context.Context, host string) ([]netip.Addr, error)
	// LocalAddrs lists the addresses on this server's interfaces; nil reads them.
	LocalAddrs func() []netip.Addr
	// Fetch gets a URL's body for the reachability check of a domain that resolves to an address
	// this server does not have, as behind a cloud provider's NAT; nil uses a plain HTTP client.
	Fetch func(ctx context.Context, url string) ([]byte, error)
	Now   func() time.Time
}

// Manager gets and renews certificates. One certificate is got at a time, since each attempt
// binds port 80.
type Manager struct {
	opt Options
	mu  sync.Mutex
}

func New(opt Options) *Manager {
	if opt.DirectoryURL == "" {
		opt.DirectoryURL = LetsEncrypt
	}
	if opt.HTTPAddr == "" {
		opt.HTTPAddr = ":80"
	}
	if opt.Resolve == nil {
		opt.Resolve = func(ctx context.Context, host string) ([]netip.Addr, error) {
			return net.DefaultResolver.LookupNetIP(ctx, "ip", host)
		}
	}
	if opt.LocalAddrs == nil {
		opt.LocalAddrs = interfaceAddrs
	}
	if opt.Fetch == nil {
		opt.Fetch = fetch
	}
	if opt.Now == nil {
		opt.Now = time.Now
	}
	return &Manager{opt: opt}
}

// Paths are where the certificate chain and key for domain live. Lines with the same domain share them.
func (m *Manager) Paths(domain string) (cert, key string) {
	dir := filepath.Join(m.opt.Dir, strings.ToLower(domain))
	return filepath.Join(dir, "fullchain.pem"), filepath.Join(dir, "privkey.pem")
}

// NotAfter is when the certificate on disk for domain expires; an error when there is none
// that can be read or it is not for domain.
func (m *Manager) NotAfter(domain string) (time.Time, error) {
	certPath, keyPath := m.Paths(domain)
	leaf, err := readLeaf(certPath)
	if err != nil {
		return time.Time{}, err
	}
	if err := leaf.VerifyHostname(domain); err != nil {
		return time.Time{}, err
	}
	if _, err := os.Stat(keyPath); err != nil {
		return time.Time{}, err
	}
	return leaf.NotAfter, nil
}

// Due says whether the certificate for domain is missing or within RenewBefore of expiring.
func (m *Manager) Due(domain string) bool {
	notAfter, err := m.NotAfter(domain)
	return err != nil || m.opt.Now().Add(RenewBefore).After(notAfter)
}

// Ensure gets a certificate for domain unless one on disk is good for more than RenewBefore,
// and says whether it got one. public are the addresses this server is reached at besides its
// own interfaces', such as the public address of a server behind NAT. Failures are *Error, or the
// context's error.
func (m *Manager) Ensure(ctx context.Context, domain string, public []netip.Addr) (bool, error) {
	domain = strings.ToLower(strings.TrimSuffix(domain, "."))
	m.mu.Lock()
	defer m.mu.Unlock()
	if !m.Due(domain) {
		return false, nil
	}
	ctx, cancel := context.WithTimeout(ctx, issueTimeout)
	defer cancel()

	ch, err := listenChallenges(m.opt.HTTPAddr)
	if err != nil {
		return false, &Error{Problem: Port80Busy, Domain: domain, Detail: err.Error()}
	}
	defer ch.close()
	if err := m.checkAddress(ctx, ch, domain, public); err != nil {
		return false, err
	}
	certPEM, keyPEM, err := m.issue(ctx, ch, domain)
	if err != nil {
		return false, err
	}
	certPath, keyPath := m.Paths(domain)
	if err := os.MkdirAll(filepath.Dir(certPath), 0o700); err != nil {
		return false, err
	}
	// The key goes first: a chain read next to the old key would not load, a key next to the old
	// chain is caught by the same check on the next try.
	if err := writeFileAtomic(keyPath, keyPEM, 0o600); err != nil {
		return false, err
	}
	if err := writeFileAtomic(certPath, certPEM, 0o644); err != nil {
		return false, err
	}
	return true, nil
}

// checkAddress refuses a domain that does not lead to this server before Let's Encrypt is asked,
// so a mistake costs none of its rate limit. A domain that resolves to no address of this server
// still passes when a request to it reaches the challenge listener, as behind a NAT.
func (m *Manager) checkAddress(ctx context.Context, ch *challenges, domain string, public []netip.Addr) error {
	addrs, err := m.opt.Resolve(ctx, domain)
	var dnsErr *net.DNSError
	switch {
	case errors.As(err, &dnsErr) && dnsErr.IsNotFound, err == nil && len(addrs) == 0:
		return &Error{Problem: NoAddress, Domain: domain}
	case err != nil:
		return &Error{Problem: NoAddress, Domain: domain, Detail: err.Error()}
	}
	mine := map[netip.Addr]bool{}
	for _, a := range append(m.opt.LocalAddrs(), public...) {
		mine[a.Unmap()] = true
	}
	for _, a := range addrs {
		if mine[a.Unmap()] {
			return nil
		}
	}
	token := rand.Text()
	path := "/.well-known/acme-challenge/" + token
	ch.set(path, token)
	defer ch.set(path, "")
	probeCtx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	if body, err := m.opt.Fetch(probeCtx, "http://"+domain+path); err == nil && strings.TrimSpace(string(body)) == token {
		return nil
	}
	shown := make([]string, len(addrs))
	for i, a := range addrs {
		shown[i] = a.String()
	}
	return &Error{Problem: Elsewhere, Domain: domain, Detail: "it resolves to " + strings.Join(shown, ", ")}
}

// issue runs one ACME order for domain and returns the PEM chain and key.
func (m *Manager) issue(ctx context.Context, ch *challenges, domain string) (certPEM, keyPEM []byte, err error) {
	accountKey, err := m.accountKey()
	if err != nil {
		return nil, nil, err
	}
	client := &acme.Client{Key: accountKey, DirectoryURL: m.opt.DirectoryURL, HTTPClient: m.opt.HTTPClient, UserAgent: "mintyx",
		RetryBackoff: retryBackoff}
	if _, err := client.Register(ctx, &acme.Account{}, acme.AcceptTOS); err != nil && !errors.Is(err, acme.ErrAccountAlreadyExists) {
		return nil, nil, caError(domain, err)
	}
	order, err := client.AuthorizeOrder(ctx, acme.DomainIDs(domain))
	if err != nil {
		return nil, nil, caError(domain, err)
	}
	for _, u := range order.AuthzURLs {
		z, err := client.GetAuthorization(ctx, u)
		if err != nil {
			return nil, nil, caError(domain, err)
		}
		if z.Status == acme.StatusValid {
			continue
		}
		var chal *acme.Challenge
		for _, c := range z.Challenges {
			if c.Type == "http-01" {
				chal = c
			}
		}
		if chal == nil {
			return nil, nil, &Error{Problem: CARefused, Domain: domain, Detail: "no http-01 challenge offered"}
		}
		answer, err := client.HTTP01ChallengeResponse(chal.Token)
		if err != nil {
			return nil, nil, err
		}
		path := client.HTTP01ChallengePath(chal.Token)
		ch.set(path, answer)
		if _, err := client.Accept(ctx, chal); err != nil {
			ch.set(path, "")
			return nil, nil, caError(domain, err)
		}
		_, err = client.WaitAuthorization(ctx, z.URI)
		ch.set(path, "")
		if err != nil {
			return nil, nil, caError(domain, err)
		}
	}
	if order, err = client.WaitOrder(ctx, order.URI); err != nil {
		return nil, nil, caError(domain, err)
	}
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		return nil, nil, err
	}
	csr, err := x509.CreateCertificateRequest(rand.Reader, &x509.CertificateRequest{DNSNames: []string{domain}}, key)
	if err != nil {
		return nil, nil, err
	}
	chain, _, err := client.CreateCertFromOrder(ctx, order, csr, true)
	if err != nil {
		return nil, nil, caError(domain, err)
	}
	for _, der := range chain {
		certPEM = append(certPEM, pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der})...)
	}
	keyDER, err := x509.MarshalECPrivateKey(key)
	if err != nil {
		return nil, nil, err
	}
	return certPEM, pem.EncodeToMemory(&pem.Block{Type: "EC PRIVATE KEY", Bytes: keyDER}), nil
}

// retryBackoff retries what the CA failed to answer a few times, and a rate limit never: its
// Retry-After can be hours, and the admin is waiting for an answer.
func retryBackoff(n int, _ *http.Request, res *http.Response) time.Duration {
	if res.StatusCode == http.StatusTooManyRequests || n > 4 {
		return 0
	}
	return time.Duration(n) * time.Second
}

// accountKey reads the ACME account key, making one the first time.
func (m *Manager) accountKey() (crypto.Signer, error) {
	path := filepath.Join(m.opt.Dir, "account.key")
	data, err := os.ReadFile(path)
	if err == nil {
		block, _ := pem.Decode(data)
		if block == nil {
			return nil, fmt.Errorf("%s holds no PEM key", path)
		}
		return x509.ParseECPrivateKey(block.Bytes)
	}
	if !errors.Is(err, fs.ErrNotExist) {
		return nil, err
	}
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		return nil, err
	}
	der, err := x509.MarshalECPrivateKey(key)
	if err != nil {
		return nil, err
	}
	if err := os.MkdirAll(m.opt.Dir, 0o700); err != nil {
		return nil, err
	}
	if err := writeFileAtomic(path, pem.EncodeToMemory(&pem.Block{Type: "EC PRIVATE KEY", Bytes: der}), 0o600); err != nil {
		return nil, err
	}
	return key, nil
}

// caError sorts what the ACME server or the way to it said into a Problem.
func caError(domain string, err error) error {
	if errors.Is(err, context.Canceled) {
		return err
	}
	var problems []*acme.Error
	var authz *acme.AuthorizationError
	var order *acme.OrderError
	var single *acme.Error
	switch {
	case errors.As(err, &authz):
		for _, e := range authz.Errors {
			if errors.As(e, &single) {
				problems = append(problems, single)
			}
		}
	case errors.As(err, &order) && order.Problem != nil:
		problems = append(problems, order.Problem)
	case errors.As(err, &single):
		problems = append(problems, single)
	}
	if len(problems) == 0 {
		if errors.Is(err, context.DeadlineExceeded) {
			return &Error{Problem: CAUnreachable, Domain: domain, Detail: "no answer in time"}
		}
		var netErr net.Error
		var urlErr *url.Error
		if errors.As(err, &netErr) || errors.As(err, &urlErr) {
			return &Error{Problem: CAUnreachable, Domain: domain, Detail: err.Error()}
		}
		return &Error{Problem: CARefused, Domain: domain, Detail: err.Error()}
	}
	p := problems[0]
	detail := p.Detail
	switch kind := p.ProblemType[strings.LastIndex(p.ProblemType, ":")+1:]; strings.ToLower(kind) {
	case "ratelimited":
		return &Error{Problem: RateLimited, Domain: domain, Detail: detail}
	case "connection":
		return &Error{Problem: Unreachable, Domain: domain, Detail: detail}
	case "unauthorized", "incorrectresponse":
		return &Error{Problem: WrongAnswer, Domain: domain, Detail: detail}
	case "dns":
		return &Error{Problem: NoAddress, Domain: domain, Detail: detail}
	}
	return &Error{Problem: CARefused, Domain: domain, Detail: detail}
}

// challenges is the port 80 listener that answers HTTP-01 challenges, and nothing else.
type challenges struct {
	srv     *http.Server
	mu      sync.Mutex
	answers map[string]string
}

func listenChallenges(addr string) (*challenges, error) {
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		return nil, err
	}
	c := &challenges{answers: map[string]string{}}
	c.srv = &http.Server{Handler: c, ReadHeaderTimeout: 10 * time.Second}
	go func() { _ = c.srv.Serve(ln) }()
	return c, nil
}

func (c *challenges) set(path, answer string) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if answer == "" {
		delete(c.answers, path)
		return
	}
	c.answers[path] = answer
}

func (c *challenges) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	c.mu.Lock()
	answer, ok := c.answers[r.URL.Path]
	c.mu.Unlock()
	if !ok || r.Method != http.MethodGet {
		http.NotFound(w, r)
		return
	}
	w.Header().Set("Content-Type", "text/plain")
	_, _ = w.Write([]byte(answer))
}

func (c *challenges) close() {
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	_ = c.srv.Shutdown(ctx)
}

func interfaceAddrs() []netip.Addr {
	addrs, err := net.InterfaceAddrs()
	if err != nil {
		return nil
	}
	var out []netip.Addr
	for _, a := range addrs {
		if ipn, ok := a.(*net.IPNet); ok {
			if ip, ok := netip.AddrFromSlice(ipn.IP); ok {
				out = append(out, ip.Unmap())
			}
		}
	}
	return out
}

func fetch(ctx context.Context, target string) ([]byte, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, target, nil)
	if err != nil {
		return nil, err
	}
	client := &http.Client{CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	res, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("status %d", res.StatusCode)
	}
	return io.ReadAll(io.LimitReader(res.Body, 256))
}

func readLeaf(path string) (*x509.Certificate, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	block, _ := pem.Decode(data)
	if block == nil || block.Type != "CERTIFICATE" {
		return nil, fmt.Errorf("%s holds no certificate", path)
	}
	return x509.ParseCertificate(block.Bytes)
}

// writeFileAtomic replaces path in one rename, so Xray and Caddy never read half a file.
func writeFileAtomic(path string, data []byte, perm fs.FileMode) error {
	tmp, err := os.CreateTemp(filepath.Dir(path), ".tmp-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if _, err := tmp.Write(data); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Chmod(perm); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), path)
}
