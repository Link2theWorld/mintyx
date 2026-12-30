package probe

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"errors"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"testing"
	"time"
)

func startSite(t *testing.T, h2 bool, maxVersion uint16) (*Prober, string) {
	t.Helper()
	srv := httptest.NewUnstartedServer(http.NotFoundHandler())
	srv.EnableHTTP2 = h2
	srv.TLS = &tls.Config{MaxVersion: maxVersion}
	srv.StartTLS()
	t.Cleanup(srv.Close)

	pool := x509.NewCertPool()
	pool.AddCert(srv.Certificate())
	addr := srv.Listener.Addr().String()
	// httptest's certificate is issued for example.com, so that is the name being probed.
	return &Prober{RootCAs: pool, Address: func(string) string { return addr }, Timeout: 5 * time.Second}, "example.com"
}

func TestCheck(t *testing.T) {
	tests := []struct {
		name        string
		h2          bool
		maxVersion  uint16
		wantOK      bool
		wantProblem string
	}{
		{"TLS 1.3 with HTTP/2 is usable", true, tls.VersionTLS13, true, ""},
		{"TLS 1.2 only is rejected", true, tls.VersionTLS12, false, "TLS 1.3"},
		{"no HTTP/2 is rejected", false, tls.VersionTLS13, false, "HTTP/2"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			p, host := startSite(t, tt.h2, tt.maxVersion)
			got := p.Check(context.Background(), host)
			if got.OK != tt.wantOK || !strings.Contains(got.Problem, tt.wantProblem) {
				t.Fatalf("Check = %+v, want OK=%v with problem mentioning %q", got, tt.wantOK, tt.wantProblem)
			}
			if tt.wantOK && got.Latency <= 0 {
				t.Fatalf("Latency = %v, want a measured handshake time", got.Latency)
			}
		})
	}
}

func TestCheckRejectsACertificateForAnotherName(t *testing.T) {
	p, _ := startSite(t, true, tls.VersionTLS13)
	got := p.Check(context.Background(), "not-the-cert-name.test")
	if got.OK || got.Problem == "" {
		t.Fatalf("Check = %+v, want a failure: a site that does not own the name cannot be imitated", got)
	}
}

func TestFastest(t *testing.T) {
	results := map[string]Result{
		"slow.test":   {OK: true, Latency: 90 * time.Millisecond},
		"fast.test":   {OK: true, Latency: 12 * time.Millisecond},
		"broken.test": {OK: false, Latency: time.Millisecond, Problem: "no TLS 1.3"},
	}
	check := func(_ context.Context, host string) Result { return results[host] }

	got, ok := Fastest(context.Background(), []string{"slow.test", "broken.test", "fast.test"}, check, nil)
	if !ok || got != "fast.test" {
		t.Fatalf("Fastest = %q, %v; want fast.test: the quickest usable site, not the quickest reply", got, ok)
	}
	if got, ok := Fastest(context.Background(), []string{"broken.test"}, check, nil); ok {
		t.Fatalf("Fastest = %q, true with no usable site; want false", got)
	}
}

func TestFastestPicksAtRandomAmongSitesNearTheQuickest(t *testing.T) {
	results := map[string]Result{
		"fast.test":   {OK: true, Latency: 20 * time.Millisecond},
		"near.test":   {OK: true, Latency: 25 * time.Millisecond},
		"edge.test":   {OK: true, Latency: 30 * time.Millisecond}, // exactly 1.5x: still near
		"slow.test":   {OK: true, Latency: 31 * time.Millisecond},
		"broken.test": {Latency: time.Millisecond, Problem: "no TLS 1.3"},
	}
	check := func(_ context.Context, host string) Result { return results[host] }
	hosts := []string{"slow.test", "broken.test", "edge.test", "near.test", "fast.test"}

	// The near sites are offered quickest first, so the random index names one of them.
	for i, want := range []string{"fast.test", "near.test", "edge.test"} {
		var asked []int
		intn := func(n int) int {
			asked = append(asked, n)
			if len(asked) == 1 {
				return i
			}
			return 0
		}
		got, ok := Fastest(context.Background(), hosts, check, intn)
		if !ok || got != want {
			t.Fatalf("Fastest with random index %d = %q, %v; want %s", i, got, ok, want)
		}
		if asked[0] != 3 {
			t.Fatalf("first random draw was out of %d sites, want 3: fast, near and edge", asked[0])
		}
	}

	// With the real source, only the near sites ever come up, and each of them does.
	seen := map[string]bool{}
	for range 200 {
		got, _ := Fastest(context.Background(), hosts, check, nil)
		seen[got] = true
	}
	if len(seen) != 3 || !seen["fast.test"] || !seen["near.test"] || !seen["edge.test"] {
		t.Fatalf("picked %v over 200 runs, want exactly fast, near and edge", seen)
	}
}

func TestShortlistPutsTheNearSitesFirstThenTheRestByLatency(t *testing.T) {
	ranked := []Result{
		{Host: "a", Latency: 10 * time.Millisecond},
		{Host: "b", Latency: 12 * time.Millisecond},
		{Host: "c", Latency: 40 * time.Millisecond},
		{Host: "d", Latency: 90 * time.Millisecond},
	}
	last := func(n int) int { return n - 1 }
	got := Shortlist(ranked, last)
	if want := []string{"b", "a", "c", "d"}; !slices.Equal(got, want) {
		t.Fatalf("Shortlist = %v, want %v", got, want)
	}
	if got := Shortlist(nil, last); len(got) != 0 {
		t.Fatalf("Shortlist(nil) = %v, want nothing", got)
	}
}

// answering stands in for Check: the hosts in it are usable, at the latency given in milliseconds.
func answering(hosts map[string]int) func(context.Context, string) Result {
	return func(_ context.Context, host string) Result {
		ms, ok := hosts[host]
		return Result{Host: host, OK: ok, Latency: time.Duration(ms) * time.Millisecond}
	}
}

func TestCandidatesStartWithTheRegionsOwnSites(t *testing.T) {
	regional, global, neighbour := regionSites["jp"][1], GlobalSites[1], regionSites["kr"][0]
	tests := []struct {
		name   string
		region string
		hosts  map[string]int
		want   string
	}{
		{"a regional site wins over a quicker global one", "jp", map[string]int{regional: 80, global: 5}, regional},
		{"no usable regional site falls back to the global list", "jp", map[string]int{global: 5}, global},
		{"the fallback also draws on other regions' sites", "jp", map[string]int{global: 50, neighbour: 5}, neighbour},
		{"other probes every known site", "other", map[string]int{global: 50, regionSites["eu"][3]: 5}, regionSites["eu"][3]},
		{"other with nothing usable suggests nothing", "other", nil, ""},
		{"nothing usable suggests nothing", "jp", nil, ""},
		{"no region and nothing usable suggests nothing", "", nil, ""},
		{"no region falls back to the global list", "", map[string]int{global: 5}, global},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			list, err := candidates(context.Background(), tt.region, answering(tt.hosts), func(int) int { return 0 })
			got := ""
			if len(list) > 0 {
				got = list[0]
			}
			if err != nil || got != tt.want {
				t.Fatalf("candidates(%q) start with %q, %v; want %q", tt.region, got, err, tt.want)
			}
		})
	}
}

func TestCandidatesWithoutARegionTakeTheNearestOne(t *testing.T) {
	jp, us, eu := regionSites["jp"], regionSites["us"], regionSites["eu"]
	tests := []struct {
		name  string
		hosts map[string]int
		want  string
	}{
		{"the region with the quickest sites", map[string]int{jp[0]: 8, jp[1]: 12, us[0]: 110, us[1]: 120, eu[0]: 230, eu[1]: 240}, jp[0]},
		{"one site answering from nearby does not place the server",
			map[string]int{eu[0]: 9, eu[1]: 230, eu[2]: 240, us[0]: 20, us[1]: 25, us[2]: 60}, us[0]},
		{"nor does the only site of its region that answers", map[string]int{eu[0]: 2, us[0]: 20, us[1]: 25}, us[0]},
		{"unless no region has more", map[string]int{eu[0]: 30, us[0]: 20}, us[0]},
		{"a global site being quick says nothing", map[string]int{GlobalSites[0]: 1, GlobalSites[1]: 1, jp[0]: 50, jp[1]: 60}, jp[0]},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			list, err := candidates(context.Background(), "", answering(tt.hosts), func(int) int { return 0 })
			if err != nil || len(list) != len(tt.hosts) || list[0] != tt.want {
				t.Fatalf("candidates = %v, %v; want all %d usable sites, %s first", list, err, len(tt.hosts), tt.want)
			}
		})
	}
}

func TestCandidatesListTheRegionBeforeTheFallback(t *testing.T) {
	a, b, global := regionSites["jp"][0], regionSites["jp"][1], GlobalSites[0]
	got, err := candidates(context.Background(), "jp", answering(map[string]int{a: 50, b: 300, global: 5}), func(int) int { return 0 })
	if want := []string{a, b, global}; err != nil || !slices.Equal(got, want) {
		t.Fatalf("candidates(jp) = %v, %v; want %v", got, err, want)
	}
}

func TestPickTakesTheFirstCandidateAcceptKeeps(t *testing.T) {
	list := []string{"a.test", "b.test", "c.test"}
	var asked []string
	accept := func(_ context.Context, h string) bool { asked = append(asked, h); return h == "b.test" }
	if got := pick(context.Background(), list, accept); got != "b.test" || !slices.Equal(asked, []string{"a.test", "b.test"}) {
		t.Fatalf("pick = %q after asking about %v; want b.test after a and b only", got, asked)
	}
	if got := pick(context.Background(), list, func(context.Context, string) bool { return false }); got != "" {
		t.Fatalf("pick with every candidate turned down = %q, want none", got)
	}
}

func TestCoverSiteRejectsAnUnknownRegionWithoutProbing(t *testing.T) {
	check := func(_ context.Context, host string) Result {
		t.Errorf("probed %s for a region that does not exist", host)
		return Result{Host: host}
	}
	got, err := candidates(context.Background(), "mars", check, nil)
	if got != nil || !errors.Is(err, ErrUnknownRegion) {
		t.Fatalf("coverSite(mars) = %q, %v; want ErrUnknownRegion so the API can name the bad field", got, err)
	}
	if got := (&Prober{}).Pick(context.Background(), "mars", nil); got != "" {
		t.Fatalf("Pick(mars) = %q, want none", got)
	}
}

func TestPickSkipsASiteWhoseServerAnswersForOthers(t *testing.T) {
	// Every known site is one test server, which also answers for a foreign name when shared.
	for _, shared := range []bool{false, true} {
		names := knownSites()
		if shared {
			names = append(names, foreignNames[0])
		}
		cert, leaf := newCert(t, certOpts{names: names})
		p := startCertSite(t, cert, leaf, nil, nil)
		var asked []string
		got := p.Pick(context.Background(), "jp", func(_ context.Context, h string) bool { asked = append(asked, h); return true })
		if shared && (got != "" || len(asked) != 0) {
			t.Fatalf("Pick = %q after asking accept about %v; want every site refused before accept has a say", got, asked)
		}
		if !shared && (!slices.Contains(regionSites["jp"], got) || !slices.Equal(asked, []string{got})) {
			t.Fatalf("Pick = %q after asking accept about %v; want one Japanese site", got, asked)
		}
	}
}

func TestKnownSitesListEachSiteOnce(t *testing.T) {
	got := knownSites()
	seen := map[string]bool{}
	for _, h := range got {
		if seen[h] {
			t.Errorf("%s is listed twice", h)
		}
		seen[h] = true
	}
	for region, sites := range regionSites {
		for _, h := range sites {
			if !seen[h] {
				t.Errorf("knownSites misses %s of %s", h, region)
			}
		}
		if region != "other" && !slices.Contains(regionOrder, region) {
			t.Errorf("regionOrder misses %s", region)
		}
	}
}

// droppedSites were taken off the lists in November 2026 (Link2theWorld/mintyx#1) and later. They
// must not come back without being checked again.
var droppedSites = []string{
	"www.adobe.com", "www.dell.com", "www.samsung.com", "www.intel.com", "aws.amazon.com",
	"www.nvidia.com", "www.tesla.com", "www.amd.com", "www.cisco.com", "www.amazon.com",
	"www.lawson.co.jp", "www.nifty.com", "www.biglobe.ne.jp", "www.itmedia.co.jp",
	"www.nexon.com", "www.gmarket.co.kr", "www.auction.co.kr", "www.hyundai.com", "www.kia.com",
	"www.tsmc.com", "www.asus.com", "www.advantech.com", "www.synology.com", "www.pchome.com.tw",
	"www.hsbc.com.hk", "www.hangseng.com",
	// Behind a public CDN when checked in December 2026, by their response headers or DNS records.
	"www.oracle.com", "www.python.org", "www.stanford.edu", "www.berkeley.edu", "www.ucla.edu", "www.caltech.edu",
	"www.usc.edu", "www.ucdavis.edu", "www.ucsb.edu", "www.ucsc.edu", "www.uoregon.edu", "www.sfsu.edu",
	"www.calpoly.edu", "www.pdx.edu", "www.asu.edu", "www.arizona.edu", "www.unlv.edu", "www.jma.go.jp",
	"www.snu.ac.kr", "www.kbs.co.kr", "www.lguplus.com", "www.kyobobook.co.kr", "www.gov.hk", "www.hku.hk",
	"www.cityu.edu.hk", "www.clp.com.hk", "www.discoverhongkong.com", "www.yzu.edu.tw", "www.books.com.tw",
	"www.ntu.edu.sg", "www.smu.edu.sg", "www.suss.edu.sg", "www.sp.edu.sg", "www.rp.edu.sg", "www.ite.edu.sg",
	"www.a-star.edu.sg", "www.gov.sg", "www.nlb.gov.sg", "www.changiairport.com", "www.sgix.sg", "www.onemap.gov.sg",
	"www.cam.ac.uk", "www.ed.ac.uk", "www.tudelft.nl", "www.sorbonne-universite.fr",
}

func TestSiteListsLeaveOutDroppedAndPopularSites(t *testing.T) {
	dropped := map[string]bool{}
	for _, h := range droppedSites {
		dropped[h] = true
	}
	for _, h := range knownSites() {
		if dropped[h] {
			t.Errorf("%s is listed again", h)
		}
		if brand := PopularDest(h); brand != "" {
			t.Errorf("%s is listed but is a popular cover site (%s)", h, brand)
		}
	}
}
