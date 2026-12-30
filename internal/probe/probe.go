// Package probe checks whether a website can serve as a REALITY cover site, and how close it is.
package probe

import (
	"cmp"
	"context"
	"crypto/tls"
	"crypto/x509"
	"errors"
	"fmt"
	"math/rand/v2"
	"net"
	"net/http"
	"slices"
	"strconv"
	"sync"
	"time"
)

type Result struct {
	Host    string
	OK      bool
	Latency time.Duration
	// Problem says why the site is unusable; empty when OK.
	Problem string
}

type Prober struct {
	// RootCAs of nil uses the system roots. Address of nil dials host:443.
	RootCAs *x509.CertPool
	Address func(host string) string
	// Timeout bounds one Check, handshake and homepage request together; 0 means 6s.
	Timeout time.Duration
	// Rand returns a number in [0, n); nil uses math/rand. Tests pin the random choice with it.
	Rand func(n int) int
}

// browserUA is sent with the homepage request: some sites answer a client that does not look
// like a browser differently, and a browser is what a cover site must satisfy.
const browserUA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/142.0.0.0 Safari/537.36"

// Check does one TLS handshake with host and asks it for its homepage over that connection.
// REALITY relays a prober's handshake to the cover site, so the site must look like what REALITY
// clients present: TLS 1.3 with an X25519 key exchange, HTTP/2, and a valid certificate for the
// name. Its homepage must answer in place rather than redirect, since a redirect to another
// name gives away that this name is not where the content lives. A site that is one of the
// covers so many REALITY servers already imitate is refused too (see PopularDest), and so is one
// whose server answers for other people's sites as well (see sharedEdge and sharedFront).
func (p *Prober) Check(ctx context.Context, host string) Result {
	res, front := p.checkSite(ctx, host)
	if !res.OK {
		return res
	}
	if problem := p.frontProblem(ctx, front); problem != "" {
		res.OK, res.Problem = false, problem
	}
	return res
}

func (p *Prober) frontProblem(ctx context.Context, front string) string {
	other := p.sharedFront(ctx, front)
	if other == "" {
		return ""
	}
	return "its server also answers for other sites (" + other + "), which strangers could reach through this one"
}

// checkSite is Check without the sharedFront test. It returns the address the site was reached
// at, for that test to ask the same server.
func (p *Prober) checkSite(ctx context.Context, host string) (Result, string) {
	res := Result{Host: host}
	if brand := PopularDest(host); brand != "" {
		res.Problem = "is a popular REALITY cover site (" + brand + ")"
		return res, ""
	}
	timeout := p.Timeout
	if timeout == 0 {
		timeout = 6 * time.Second
	}
	ctx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()

	addr := net.JoinHostPort(host, "443")
	if p.Address != nil {
		addr = p.Address(host)
	}
	dialer := &tls.Dialer{Config: &tls.Config{
		ServerName: host,
		NextProtos: []string{"h2", "http/1.1"},
		// Only X25519 gets a key share up front, as with a REALITY client; a server that would
		// rather have P-256 asks for it again and so fails the X25519 check below.
		CurvePreferences: []tls.CurveID{tls.X25519, tls.CurveP256},
		// The certificate is verified below, to say precisely what is wrong with it.
		InsecureSkipVerify: true,
	}}
	start := time.Now()
	conn, err := dialer.DialContext(ctx, "tcp", addr)
	if err != nil {
		res.Problem = err.Error()
		return res, ""
	}
	defer conn.Close()
	res.Latency = time.Since(start)
	tc := conn.(*tls.Conn)

	state := tc.ConnectionState()
	brand := ""
	if len(state.PeerCertificates) > 0 {
		brand = popularCert(state.PeerCertificates[0])
	}
	switch {
	case brand != "":
		res.Problem = "is served like a popular REALITY cover site (" + brand + ")"
		return res, ""
	case state.Version != tls.VersionTLS13:
		res.Problem = "does not support TLS 1.3"
		return res, ""
	case state.CurveID != tls.X25519:
		res.Problem = "does not negotiate X25519 (got " + state.CurveID.String() + ")"
		return res, ""
	case state.NegotiatedProtocol != "h2":
		res.Problem = "does not support HTTP/2"
		return res, ""
	}
	if problem := verifyCert(state.PeerCertificates, host, p.RootCAs); problem != "" {
		res.Problem = problem
		return res, ""
	}
	if problem := checkHomepage(ctx, tc, host); problem != "" {
		res.Problem = problem
		return res, ""
	}
	res.OK = true
	return res, conn.RemoteAddr().String()
}

// foreignNames are other people's sites, one or two on each big shared front: CloudFront and Vercel,
// Cloudflare, Akamai, Fastly, Pantheon, Netlify, Imperva, Azure and Google. Which of these fronts
// answered for which name was measured in December 2026.
var foreignNames = []string{
	"vercel.com", "aws.amazon.com", "discord.com", "www.akamai.com", "www.adobe.com", "www.fastly.com", "pypi.org",
	"www.pantheonsite.io", "www.netlify.com", "www.imperva.com", "azure.microsoft.com", "www.google.com",
}

// frontTimeout bounds one handshake for a foreign name. The server has just answered for its own,
// so one that stays silent this long does not serve the other.
const frontTimeout = 3 * time.Second

// sharedFront says whose site besides its own the server at addr presents a valid certificate for,
// or "" when it answers for none of foreignNames. REALITY hands a connection it does not recognise
// to the cover site whatever name it asks for, so a cover behind a public CDN lets anyone open that
// CDN's other sites through this server, from this server's address.
func (p *Prober) sharedFront(ctx context.Context, addr string) string {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	found := make(chan string, len(foreignNames))
	for _, name := range foreignNames {
		go func() {
			if !p.answersFor(ctx, addr, name) {
				name = ""
			}
			found <- name
		}()
	}
	for range foreignNames {
		if name := <-found; name != "" {
			return name
		}
	}
	return ""
}

// answersFor says whether the server at addr completes a handshake for name with a certificate
// that is valid for it. A server without that name shows a certificate of its own or refuses with
// an alert; a connection that merely broke or timed out says neither, and is tried once more.
func (p *Prober) answersFor(ctx context.Context, addr, name string) bool {
	dialer := &tls.Dialer{Config: &tls.Config{
		ServerName: name, NextProtos: []string{"h2", "http/1.1"},
		InsecureSkipVerify: true, // verified below
	}}
	for range 2 {
		tryCtx, cancel := context.WithTimeout(ctx, frontTimeout)
		conn, err := dialer.DialContext(tryCtx, "tcp", addr)
		cancel()
		if err == nil {
			certs := conn.(*tls.Conn).ConnectionState().PeerCertificates
			conn.Close()
			return verifyCert(certs, name, p.RootCAs) == ""
		}
		var opErr *net.OpError
		if errors.As(err, &opErr) && opErr.Op == "remote error" || ctx.Err() != nil {
			return false
		}
	}
	return false
}

// verifyCert says what is wrong with the chain a site presented for host, or "" when nothing is.
func verifyCert(certs []*x509.Certificate, host string, roots *x509.CertPool) string {
	if len(certs) == 0 {
		return "presented no certificate"
	}
	intermediates := x509.NewCertPool()
	for _, c := range certs[1:] {
		intermediates.AddCert(c)
	}
	_, err := certs[0].Verify(x509.VerifyOptions{DNSName: host, Roots: roots, Intermediates: intermediates})
	var (
		nameErr      x509.HostnameError
		invalidErr   x509.CertificateInvalidError
		authorityErr x509.UnknownAuthorityError
	)
	switch {
	case err == nil:
		return ""
	case errors.As(err, &nameErr):
		return "certificate does not cover " + host
	case errors.As(err, &invalidErr) && invalidErr.Reason == x509.Expired:
		return "certificate has expired or is not yet valid"
	case errors.As(err, &authorityErr):
		return "certificate is not from a trusted authority"
	}
	return "certificate is not valid: " + err.Error()
}

// checkHomepage asks for / over the connection just probed, so the answer comes from the very
// server the handshake reached. It says what is wrong, or "" when nothing is.
func checkHomepage(ctx context.Context, conn *tls.Conn, host string) string {
	var once sync.Once
	tr := &http.Transport{
		DialTLSContext: func(context.Context, string, string) (net.Conn, error) {
			var c net.Conn
			once.Do(func() { c = conn })
			if c == nil {
				return nil, errors.New("probe: the probed connection is already in use")
			}
			return c, nil
		},
		ForceAttemptHTTP2: true,
	}
	defer tr.CloseIdleConnections()
	client := &http.Client{
		Transport:     tr,
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, "https://"+host+"/", nil)
	if err != nil {
		return err.Error()
	}
	req.Header.Set("User-Agent", browserUA)
	req.Header.Set("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
	resp, err := client.Do(req)
	if err != nil {
		return "homepage request failed: " + err.Error()
	}
	resp.Body.Close()
	cdn := sharedEdge(resp.Header)
	switch {
	case cdn == "Cloudflare":
		return "is served like a popular REALITY cover site (Cloudflare)"
	case cdn != "":
		return "is served by a public CDN (" + cdn + "), whose other sites strangers could reach through this one"
	case resp.StatusCode >= 300 && resp.StatusCode < 400:
		problem := "homepage redirects (" + strconv.Itoa(resp.StatusCode)
		if loc := resp.Header.Get("Location"); loc != "" {
			problem += " to " + loc
		}
		return problem + ")"
	}
	return ""
}

// nearFastest is how much slower than the quickest site a site may be and still be picked.
// Picking at random among the sites this close spreads servers in one region over several
// covers instead of all of them imitating the same one.
const nearFastest = 1.5

// Rank checks every host at once and returns the usable ones, quickest first.
func Rank(ctx context.Context, hosts []string, check func(context.Context, string) Result) []Result {
	results := make([]Result, len(hosts))
	var wg sync.WaitGroup
	for i, host := range hosts {
		wg.Go(func() { results[i] = check(ctx, host) })
	}
	wg.Wait()
	var usable []Result
	for i, r := range results {
		if r.OK {
			r.Host = hosts[i]
			usable = append(usable, r)
		}
	}
	slices.SortStableFunc(usable, func(a, b Result) int { return cmp.Compare(a.Latency, b.Latency) })
	return usable
}

// Shortlist orders ranked (quickest first, as Rank returns it) for picking: the sites whose
// handshake took at most nearFastest times the quickest one, in random order, then the rest,
// quickest first. intn returns a number in [0, n).
func Shortlist(ranked []Result, intn func(n int) int) []string {
	if len(ranked) == 0 {
		return nil
	}
	limit := time.Duration(float64(ranked[0].Latency) * nearFastest)
	var near, rest []string
	for _, r := range ranked {
		if r.Latency <= limit {
			near = append(near, r.Host)
		} else {
			rest = append(rest, r.Host)
		}
	}
	out := make([]string, 0, len(ranked))
	for len(near) > 0 {
		i := intn(len(near))
		out = append(out, near[i])
		near = slices.Delete(near, i, i+1)
	}
	return append(out, rest...)
}

// Fastest checks every host at once and picks one of the usable sites whose handshake took at
// most nearFastest times the quickest one, at random. intn of nil uses math/rand.
func Fastest(ctx context.Context, hosts []string, check func(context.Context, string) Result, intn func(int) int) (string, bool) {
	if intn == nil {
		intn = rand.IntN
	}
	list := Shortlist(Rank(ctx, hosts, check), intn)
	if len(list) == 0 {
		return "", false
	}
	return list[0], true
}

// regionSites lists, per server region, long-lived local sites: universities, public bodies and
// the like. Each one passed Check in December 2026 and, by its DNS records and response headers,
// sits on servers of its own: most big sites are behind a public CDN by now and do not qualify.
var regionSites = map[string][]string{
	"jp": {"www.chiba-u.ac.jp", "www.chuo-u.ac.jp", "www.hosei.ac.jp", "www.nii.ac.jp", "www.ritsumei.ac.jp"},
	"kr": {"www.uos.ac.kr", "www.ruliweb.com", "www.iwinv.kr"},
	"hk": {"hkust.edu.hk", "www.hkapa.edu", "www.hko.gov.hk"},
	"tw": {"www.ncu.edu.tw", "www.ntou.edu.tw", "www.ntust.edu.tw", "www.twnic.tw"},
	"sg": {"www.sccci.org.sg", "www.sma.org.sg", "www.simplygo.com.sg"},
	"us": {"www.washington.edu", "www.wwu.edu", "www.reed.edu", "www.scu.edu", "www.lmu.edu", "www.hmc.edu", "www.cpp.edu", "www.csueastbay.edu"},
	"eu": {"www.kit.edu", "www.polimi.it", "www.ugent.be", "www.uio.no", "www.univie.ac.at", "www.uu.nl", "www.uva.nl"},
	// other has no list of its own: it draws on every list.
	"other": nil,
}

// GlobalSites are worldwide sites, for where nothing regional answers. They say nothing about
// where this server is, so nearestRegion leaves them out.
var GlobalSites = []string{"www.debian.org", "www.eclipse.org"}

// regionOrder fixes the order knownSites walks regionSites in, and which region wins a tie.
var regionOrder = []string{"jp", "kr", "hk", "tw", "sg", "us", "eu"}

// knownSites is GlobalSites and every region's sites.
func knownSites() []string {
	out := slices.Clone(GlobalSites)
	for _, r := range regionOrder {
		out = append(out, regionSites[r]...)
	}
	return out
}

var ErrUnknownRegion = errors.New("unknown region")

func KnownRegion(region string) bool {
	_, ok := regionSites[region]
	return ok
}

// nearestRegion guesses the region this server is in from ranked, every known site it can use:
// the one whose sites' median handshake was quickest, or "" when no regional site answered. The
// median keeps one site that answers from a nearby cache from placing the server in its region,
// and for the same reason a region needs two sites to count while any other has them.
func nearestRegion(ranked []Result) string {
	latency := map[string][]time.Duration{}
	for _, r := range ranked { // quickest first, so each region's are in order too
		for region, sites := range regionSites {
			if slices.Contains(sites, r.Host) {
				latency[region] = append(latency[region], r.Latency)
			}
		}
	}
	for _, need := range []int{2, 1} {
		best := ""
		var quickest time.Duration
		for _, region := range regionOrder {
			got := latency[region]
			if len(got) < need {
				continue
			}
			if median := got[len(got)/2]; best == "" || median < quickest {
				best, quickest = region, median
			}
		}
		if best != "" {
			return best
		}
	}
	return ""
}

// CoverSite picks a usable site for the region this server is in, or "" if none answers: one of
// the region's sites within nearFastest of its quickest, at random, else one of all the other
// known sites the same way. An empty region stands for the nearest one, see nearestRegion.
func (p *Prober) CoverSite(ctx context.Context, region string) (string, error) {
	if region != "" && !KnownRegion(region) {
		return "", fmt.Errorf("%w %q", ErrUnknownRegion, region)
	}
	return p.Pick(ctx, region, nil), nil
}

// Pick is CoverSite with a further say: it returns the first site, in CoverSite's order of
// preference, that accept keeps, or "" when accept turns every usable site down or region is
// unknown. accept of nil keeps every site.
func (p *Prober) Pick(ctx context.Context, region string, accept func(context.Context, string) bool) string {
	var mu sync.Mutex
	fronts := map[string]string{}
	list, _ := candidates(ctx, region, func(ctx context.Context, host string) Result {
		res, front := p.checkSite(ctx, host)
		mu.Lock()
		defer mu.Unlock()
		fronts[host] = front
		return res
	}, p.Rand)
	return pick(ctx, list, func(ctx context.Context, host string) bool {
		// Asked only of a site about to be picked: it takes a connection for each foreign name.
		return p.frontProblem(ctx, fronts[host]) == "" && (accept == nil || accept(ctx, host))
	})
}

func pick(ctx context.Context, list []string, accept func(context.Context, string) bool) string {
	for _, site := range list {
		if accept(ctx, site) {
			return site
		}
		if ctx.Err() != nil {
			break
		}
	}
	return ""
}

// candidates lists every usable site for region in the order CoverSite prefers them: the
// region's own Shortlist, then everyone else's. All known sites are probed at once, so that a
// region whose sites are all down costs one timeout, not two.
func candidates(ctx context.Context, region string, check func(context.Context, string) Result, intn func(int) int) ([]string, error) {
	if intn == nil {
		intn = rand.IntN
	}
	if region != "" && !KnownRegion(region) {
		return nil, fmt.Errorf("%w %q", ErrUnknownRegion, region)
	}
	ranked := Rank(ctx, knownSites(), check)
	if region == "" {
		region = nearestRegion(ranked)
	}
	var local, others []Result
	for _, r := range ranked {
		if slices.Contains(regionSites[region], r.Host) {
			local = append(local, r)
		} else {
			others = append(others, r)
		}
	}
	return append(Shortlist(local, intn), Shortlist(others, intn)...), nil
}
