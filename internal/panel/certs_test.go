package panel

import (
	"context"
	"encoding/json"
	"io/fs"
	"net/http"
	"net/netip"
	"slices"
	"sync"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/certauto"
	"github.com/Link2theWorld/mintyx/internal/hostfw"
)

// fakeCerts keeps certificates in memory; fail is what the next Ensure fails with.
type fakeCerts struct {
	mu     sync.Mutex
	now    func() time.Time
	have   map[string]time.Time
	fail   error
	asked  []string
	public [][]netip.Addr
}

func (c *fakeCerts) Paths(domain string) (string, string) {
	return "/data/certs/" + domain + "/fullchain.pem", "/data/certs/" + domain + "/privkey.pem"
}

func (c *fakeCerts) Due(domain string) bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	notAfter, ok := c.have[domain]
	return !ok || c.now().Add(certauto.RenewBefore).After(notAfter)
}

func (c *fakeCerts) NotAfter(domain string) (time.Time, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if t, ok := c.have[domain]; ok {
		return t, nil
	}
	return time.Time{}, fs.ErrNotExist
}

func (c *fakeCerts) Ensure(_ context.Context, domain string, public []netip.Addr) (bool, error) {
	if !c.Due(domain) {
		return false, nil
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	c.asked = append(c.asked, domain)
	c.public = append(c.public, public)
	if c.fail != nil {
		return false, c.fail
	}
	c.have[domain] = c.now().Add(90 * 24 * time.Hour)
	return true, nil
}

func (c *fakeCerts) calls() []string {
	c.mu.Lock()
	defer c.mu.Unlock()
	return slices.Clone(c.asked)
}

func newCertFixture(t *testing.T) (*fixture, *fakeCerts) {
	t.Helper()
	certs := &fakeCerts{have: map[string]time.Time{}}
	f := withCaddy(newFixture(t, func(c *Config) { c.Certs = certs }))
	certs.now = func() time.Time { return *f.clock }
	return f, certs
}

func autoNaiveLine(name string, port int) map[string]any {
	return map[string]any{
		"name": name, "protocol": "naive", "port": port, "enabled": true,
		"naive": map[string]any{"domain": "N.example.com", "autoCert": true},
	}
}

func autoHysteria2Line(name string, port int) map[string]any {
	return map[string]any{
		"name": name, "protocol": "hysteria2", "port": port, "enabled": true, "host": "n.example.com",
		"hysteria2": map[string]any{"domain": "n.example.com", "autoCert": true},
	}
}

func TestAutoCertLinesShareOneCertificate(t *testing.T) {
	f, certs := newCertFixture(t)
	c := f.setup()
	f.fw.set(hostfw.UFW)
	if err := f.st.SetSetting(t.Context(), settingPublicHost, "198.51.100.7"); err != nil {
		t.Fatal(err)
	}

	w := f.do("POST", "/api/lines", autoNaiveLine("naive", 8443), withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	naive := decodeBody[lineDTO](t, w)
	if !*naive.Naive.AutoCert || naive.Naive.CertFile != "/data/certs/n.example.com/fullchain.pem" ||
		naive.Naive.KeyFile != "/data/certs/n.example.com/privkey.pem" {
		t.Fatalf("naive = %+v", naive.Naive)
	}
	if got := certs.calls(); !slices.Equal(got, []string{"n.example.com"}) {
		t.Fatalf("certificates got = %q", got)
	}
	if want := []netip.Addr{netip.MustParseAddr("198.51.100.7")}; !slices.Equal(certs.public[0], want) {
		t.Errorf("public addresses = %v, want %v", certs.public[0], want)
	}
	if got := f.fw.took(); !slices.Equal(got, []string{"open ufw 80/tcp", "open ufw 8443/tcp"}) {
		t.Errorf("firewall calls = %q", got)
	}
	stored, err := f.st.GetLine(t.Context(), naive.ID)
	if err != nil || !stored.Naive.AutoCert || stored.Naive.CertFile != naive.Naive.CertFile {
		t.Fatalf("stored = %+v, %v", stored.Naive, err)
	}

	// The Hysteria2 line for the same domain uses the certificate just got.
	expectStatus(t, f.do("POST", "/api/lines", autoHysteria2Line("hy2", 443), withCookie(c)), http.StatusCreated)
	if got := certs.calls(); len(got) != 1 {
		t.Fatalf("certificates got = %q, want the one", got)
	}

	list := decodeBody[linesResp](t, f.do("GET", "/api/lines", nil, withCookie(c)))
	for _, l := range list.Lines {
		var expires *time.Time
		switch {
		case l.Naive != nil:
			expires = l.Naive.CertExpiresAt
		case l.Hysteria2 != nil:
			expires = l.Hysteria2.CertExpiresAt
		}
		if expires == nil || !expires.Equal(f.clock.Add(90*24*time.Hour)) {
			t.Errorf("%s: certExpiresAt = %v", l.Name, expires)
		}
	}
}

func TestAutoCertFailureSavesNoLine(t *testing.T) {
	f, certs := newCertFixture(t)
	c := f.setup()
	certs.fail = &certauto.Error{Problem: certauto.Elsewhere, Domain: "n.example.com", Detail: "it resolves to 203.0.113.9"}
	w := f.do("POST", "/api/lines", autoNaiveLine("naive", 8443), withCookie(c))
	expectError(t, w, http.StatusConflict, codeCertificate, string(certauto.Elsewhere))
	if lines, _ := f.st.ListLines(t.Context()); len(lines) != 0 {
		t.Fatalf("stored %d lines", len(lines))
	}
	if a := f.lastAudit(); a.Action != "cert.issue.fail" || a.Target != "n.example.com" {
		t.Errorf("audit = %+v", a)
	}
}

func TestAutoCertChecksTheLineFirst(t *testing.T) {
	f, certs := newCertFixture(t)
	c := f.setup()
	noDomain := autoHysteria2Line("hy2", 443)
	noDomain["hysteria2"].(map[string]any)["domain"] = ""
	expectError(t, f.do("POST", "/api/lines", noDomain, withCookie(c)), http.StatusBadRequest, codeInvalid, "hysteria2.domain")
	badCover := autoNaiveLine("naive", 8443)
	badCover["naive"].(map[string]any)["cover"] = "http://www.example.org"
	expectError(t, f.do("POST", "/api/lines", badCover, withCookie(c)), http.StatusBadRequest, codeInvalid, "naive.cover")
	f.eng.withCaddy(nil)
	expectError(t, f.do("POST", "/api/lines", autoNaiveLine("naive", 8443), withCookie(c)), http.StatusConflict, codeConflict, "protocol")
	if got := certs.calls(); len(got) != 0 {
		t.Fatalf("asked for certificates %q for lines that cannot be saved", got)
	}
}

func TestAutoCertNeedsAPlaceToKeepCertificates(t *testing.T) {
	f := withCaddy(newFixture(t, nil))
	c := f.setup()
	expectError(t, f.do("POST", "/api/lines", autoNaiveLine("naive", 8443), withCookie(c)), http.StatusBadRequest, codeInvalid, "naive.autoCert")
}

func TestAutoCertRenewal(t *testing.T) {
	f, certs := newCertFixture(t)
	c := f.setup()
	expectStatus(t, f.do("POST", "/api/lines", autoNaiveLine("naive", 8443), withCookie(c)), http.StatusCreated)
	ctx := t.Context()

	// Far from expiring: nothing to do.
	if err := f.srv.renewCerts(ctx); err != nil {
		t.Fatal(err)
	}
	if got := certs.calls(); len(got) != 1 {
		t.Fatalf("certificates got = %q", got)
	}

	certs.mu.Lock()
	certs.have["n.example.com"] = f.clock.Add(10 * 24 * time.Hour)
	certs.mu.Unlock()
	syncs := f.eng.syncs
	certs.fail = &certauto.Error{Problem: certauto.Unreachable, Domain: "n.example.com"}
	if err := f.srv.renewCerts(ctx); err != nil {
		t.Fatal(err)
	}
	if a := f.lastAudit(); a.Action != "cert.renew.fail" {
		t.Errorf("audit = %+v", a)
	}
	list := decodeBody[linesResp](t, f.do("GET", "/api/lines", nil, withCookie(c)))
	if p := list.Lines[0].Naive.CertProblem; p == "" {
		t.Error("the line list does not say the renewal failed")
	}
	// A failed renewal waits before it is tried again.
	certs.fail = nil
	_ = f.srv.renewCerts(ctx)
	if got := certs.calls(); len(got) != 2 {
		t.Fatalf("certificates asked for = %q, want no retry yet", got)
	}
	*f.clock = f.clock.Add(certRetryAfter)
	if err := f.srv.renewCerts(ctx); err != nil {
		t.Fatal(err)
	}
	if got := certs.calls(); len(got) != 3 {
		t.Fatalf("certificates asked for = %q", got)
	}
	if a := f.lastAudit(); a.Action != "cert.renew" {
		t.Errorf("audit = %+v", a)
	}
	if f.eng.syncs != syncs+1 {
		t.Errorf("syncs = %d, want one more than %d so Caddy loads the new certificate", f.eng.syncs, syncs)
	}
	list = decodeBody[linesResp](t, f.do("GET", "/api/lines", nil, withCookie(c)))
	if p := list.Lines[0].Naive.CertProblem; p != "" {
		t.Errorf("certProblem = %q after a renewal", p)
	}
}

// Clients from before automatic certificates send a line back with the panel's certificate paths
// and no autoCert; the line keeps getting its certificate renewed.
func TestSaveWithoutAutoCertKeepsIt(t *testing.T) {
	f, certs := newCertFixture(t)
	c := f.setup()
	f.fw.set(hostfw.UFW)
	for _, line := range []map[string]any{autoNaiveLine("naive", 8443), autoHysteria2Line("hy2", 443)} {
		made := decodeBody[lineDTO](t, f.do("POST", "/api/lines", line, withCookie(c)))
		raw, err := json.Marshal(made)
		if err != nil {
			t.Fatal(err)
		}
		var old map[string]any
		if err := json.Unmarshal(raw, &old); err != nil {
			t.Fatal(err)
		}
		block := old[string(made.Protocol)].(map[string]any)
		delete(block, "autoCert")
		old["name"] = made.Name + " renamed"

		w := f.do("PUT", "/api/lines/"+itoa(made.ID), old, withCookie(c))
		expectStatus(t, w, http.StatusOK)
		saved := decodeBody[lineDTO](t, w)
		if saved.Naive != nil && !*saved.Naive.AutoCert || saved.Hysteria2 != nil && !*saved.Hysteria2.AutoCert {
			t.Errorf("%s answered %+v %+v", made.Protocol, saved.Naive, saved.Hysteria2)
		}
		stored, err := f.st.GetLine(t.Context(), made.ID)
		if err != nil || lineCertDomain(stored) != "n.example.com" {
			t.Errorf("%s stored %+v %+v, %v", made.Protocol, stored.Naive, stored.Hysteria2, err)
		}
	}
	if got := certs.calls(); len(got) != 1 {
		t.Errorf("certificates got = %q, want the first only", got)
	}
	if got := f.fw.took(); slices.Contains(got, "close ufw 80/tcp") {
		t.Errorf("port 80 closed: %q", got)
	}
}

func TestCertPortClosesWithTheLastAutoCertLine(t *testing.T) {
	f, _ := newCertFixture(t)
	c := f.setup()
	f.fw.set(hostfw.UFW)
	naive := decodeBody[lineDTO](t, f.do("POST", "/api/lines", autoNaiveLine("naive", 8443), withCookie(c)))
	hy2 := decodeBody[lineDTO](t, f.do("POST", "/api/lines", autoHysteria2Line("hy2", 443), withCookie(c)))

	expectStatus(t, f.do("DELETE", "/api/lines/"+itoa(naive.ID), nil, withCookie(c)), http.StatusNoContent)
	if got := f.fw.took(); slices.Contains(got, "close ufw 80/tcp") {
		t.Fatalf("closed port 80 while a line still needs it: %q", got)
	}
	// The Hysteria2 line now brings its own certificate.
	own := hysteria2Line("hy2", 443)
	own["hysteria2"].(map[string]any)["autoCert"] = false
	expectStatus(t, f.do("PUT", "/api/lines/"+itoa(hy2.ID), own, withCookie(c)), http.StatusOK)
	if got := f.fw.took(); !slices.Contains(got, "close ufw 80/tcp") {
		t.Fatalf("port 80 left open: %q", got)
	}
}

func TestDraftsAskForAnAutomaticCertificate(t *testing.T) {
	f, _ := newCertFixture(t)
	c := f.setup()
	for _, p := range []string{"naive", "hysteria2"} {
		d := decodeBody[lineDTO](t, f.do("POST", "/api/lines/draft", map[string]string{"protocol": p}, withCookie(c)))
		if (d.Naive != nil && !*d.Naive.AutoCert) || (d.Hysteria2 != nil && !*d.Hysteria2.AutoCert) {
			t.Errorf("%s draft does not ask for an automatic certificate: %+v %+v", p, d.Naive, d.Hysteria2)
		}
	}
	// A panel that cannot get one drafts lines that bring their own files.
	plain := withCaddy(newFixture(t, nil))
	pc := plain.setup()
	d := decodeBody[lineDTO](t, plain.do("POST", "/api/lines/draft", map[string]string{"protocol": "naive"}, withCookie(pc)))
	if d.Naive == nil || *d.Naive.AutoCert {
		t.Errorf("draft = %+v", d.Naive)
	}
}
