package certauto

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"io"
	"math/big"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"golang.org/x/crypto/acme"
)

// fakeCA is just enough of an ACME server for one order of one name: it checks the HTTP-01
// answer at challengeAddr against the account key in dir, as Let's Encrypt would on port 80.
type fakeCA struct {
	t             *testing.T
	srv           *httptest.Server
	dir           string
	challengeAddr string
	caKey         *ecdsa.PrivateKey
	caCert        *x509.Certificate

	mu sync.Mutex
	// rateLimited answers new orders with 429; failWith fails the challenge with that problem type.
	rateLimited bool
	failWith    string
	orders      int
	accounts    int
	domain      string
	token       string
	authz       string
	orderStatus string
	leaf        []byte
}

func newFakeCA(t *testing.T, dir, challengeAddr string) *fakeCA {
	t.Helper()
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	tmpl := &x509.Certificate{SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: "fake CA"},
		NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().Add(24 * time.Hour),
		IsCA: true, BasicConstraintsValid: true, KeyUsage: x509.KeyUsageCertSign}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, tmpl, &key.PublicKey, key)
	if err != nil {
		t.Fatal(err)
	}
	caCert, _ := x509.ParseCertificate(der)
	f := &fakeCA{t: t, dir: dir, challengeAddr: challengeAddr, caKey: key, caCert: caCert}
	f.srv = httptest.NewServer(f)
	t.Cleanup(f.srv.Close)
	return f
}

func (f *fakeCA) url(path string) string { return f.srv.URL + path }

func (f *fakeCA) problem(w http.ResponseWriter, status int, kind, detail string) {
	w.Header().Set("Content-Type", "application/problem+json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(map[string]string{"type": "urn:ietf:params:acme:error:" + kind, "detail": detail})
}

func (f *fakeCA) payload(r *http.Request) []byte {
	var msg struct{ Payload string }
	if err := json.NewDecoder(r.Body).Decode(&msg); err != nil {
		f.t.Errorf("fake CA: %s: %v", r.URL.Path, err)
	}
	b, _ := base64.RawURLEncoding.DecodeString(msg.Payload)
	return b
}

func (f *fakeCA) order() map[string]any {
	o := map[string]any{
		"status":         f.orderStatus,
		"identifiers":    []map[string]string{{"type": "dns", "value": f.domain}},
		"authorizations": []string{f.url("/authz/1")},
		"finalize":       f.url("/finalize/1"),
	}
	if f.orderStatus == "valid" {
		o["certificate"] = f.url("/cert/1")
	}
	return o
}

func (f *fakeCA) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	f.mu.Lock()
	defer f.mu.Unlock()
	w.Header().Set("Replay-Nonce", rand.Text())
	w.Header().Set("Content-Type", "application/json")
	reply := func(status int, v any) {
		w.WriteHeader(status)
		_ = json.NewEncoder(w).Encode(v)
	}
	switch r.URL.Path {
	case "/dir":
		reply(http.StatusOK, map[string]any{"newNonce": f.url("/nonce"), "newAccount": f.url("/account"),
			"newOrder": f.url("/order"), "revokeCert": f.url("/revoke"), "keyChange": f.url("/key"),
			"meta": map[string]string{"termsOfService": f.url("/tos")}})
	case "/nonce":
		w.WriteHeader(http.StatusOK)
	case "/account":
		f.payload(r)
		w.Header().Set("Location", f.url("/acct/1"))
		f.accounts++
		status := http.StatusCreated
		if f.accounts > 1 {
			status = http.StatusOK
		}
		reply(status, map[string]string{"status": "valid"})
	case "/order":
		var req struct {
			Identifiers []struct{ Value string }
		}
		_ = json.Unmarshal(f.payload(r), &req)
		if f.rateLimited {
			f.problem(w, http.StatusTooManyRequests, "rateLimited", "too many certificates already issued")
			return
		}
		f.orders++
		f.domain, f.token, f.authz, f.orderStatus = req.Identifiers[0].Value, rand.Text(), "pending", "pending"
		w.Header().Set("Location", f.url("/orders/1"))
		reply(http.StatusCreated, f.order())
	case "/authz/1":
		f.payload(r)
		chal := map[string]any{"type": "http-01", "url": f.url("/chal/1"), "token": f.token, "status": f.authz}
		if f.authz == "invalid" {
			chal["error"] = map[string]string{"type": "urn:ietf:params:acme:error:" + f.failWith, "detail": "fake CA says no"}
		}
		reply(http.StatusOK, map[string]any{"status": f.authz, "identifier": map[string]string{"type": "dns", "value": f.domain},
			"challenges": []any{chal}})
	case "/chal/1":
		f.payload(r)
		f.authz = "invalid"
		if f.failWith == "" && f.answerOK() {
			f.authz, f.orderStatus = "valid", "ready"
		} else if f.failWith == "" {
			f.failWith = "unauthorized"
		}
		reply(http.StatusOK, map[string]any{"type": "http-01", "url": f.url("/chal/1"), "token": f.token, "status": "processing"})
	case "/orders/1":
		f.payload(r)
		w.Header().Set("Location", f.url("/orders/1"))
		reply(http.StatusOK, f.order())
	case "/finalize/1":
		var req struct{ CSR string }
		_ = json.Unmarshal(f.payload(r), &req)
		der, _ := base64.RawURLEncoding.DecodeString(req.CSR)
		csr, err := x509.ParseCertificateRequest(der)
		if err != nil {
			f.problem(w, http.StatusBadRequest, "badCSR", err.Error())
			return
		}
		tmpl := &x509.Certificate{SerialNumber: big.NewInt(2), DNSNames: csr.DNSNames,
			NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().Add(90 * 24 * time.Hour)}
		f.leaf, err = x509.CreateCertificate(rand.Reader, tmpl, f.caCert, csr.PublicKey, f.caKey)
		if err != nil {
			f.t.Fatal(err)
		}
		f.orderStatus = "valid"
		w.Header().Set("Location", f.url("/orders/1"))
		reply(http.StatusOK, f.order())
	case "/cert/1":
		f.payload(r)
		w.Header().Set("Content-Type", "application/pem-certificate-chain")
		_ = pem.Encode(w, &pem.Block{Type: "CERTIFICATE", Bytes: f.leaf})
		_ = pem.Encode(w, &pem.Block{Type: "CERTIFICATE", Bytes: f.caCert.Raw})
	default:
		http.NotFound(w, r)
	}
}

// answerOK fetches the HTTP-01 answer from the challenge listener and checks it.
func (f *fakeCA) answerOK() bool {
	data, err := os.ReadFile(filepath.Join(f.dir, "account.key"))
	if err != nil {
		return false
	}
	block, _ := pem.Decode(data)
	key, err := x509.ParseECPrivateKey(block.Bytes)
	if err != nil {
		return false
	}
	thumb, _ := acme.JWKThumbprint(key.Public())
	res, err := http.Get("http://" + f.challengeAddr + "/.well-known/acme-challenge/" + f.token)
	if err != nil {
		return false
	}
	defer res.Body.Close()
	body, _ := io.ReadAll(res.Body)
	return string(body) == f.token+"."+thumb
}

// freeAddr is a loopback address with a port nobody listens on, for the challenge listener.
func freeAddr(t *testing.T) string {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	addr := ln.Addr().String()
	_ = ln.Close()
	return addr
}

var (
	thisServer = netip.MustParseAddr("192.0.2.10")
	elsewhere  = netip.MustParseAddr("203.0.113.9")
)

// newTestManager is a Manager whose domain resolves to to, on a server with the one address
// thisServer, talking to a fake CA.
func newTestManager(t *testing.T, to ...netip.Addr) (*Manager, *fakeCA) {
	t.Helper()
	dir := t.TempDir()
	addr := freeAddr(t)
	ca := newFakeCA(t, dir, addr)
	m := New(Options{
		Dir:          dir,
		DirectoryURL: ca.url("/dir"),
		HTTPAddr:     addr,
		Resolve: func(context.Context, string) ([]netip.Addr, error) {
			return to, nil
		},
		LocalAddrs: func() []netip.Addr { return []netip.Addr{thisServer} },
		Fetch:      func(context.Context, string) ([]byte, error) { return nil, errors.New("unreachable") },
	})
	return m, ca
}

func problemOf(t *testing.T, err error) Problem {
	t.Helper()
	var e *Error
	if !errors.As(err, &e) {
		t.Fatalf("err = %v, want a *certauto.Error", err)
	}
	return e.Problem
}

func TestEnsureGetsACertificateAndKeepsItUntilDue(t *testing.T) {
	m, ca := newTestManager(t, thisServer)
	got, err := m.Ensure(context.Background(), "Naive.Example.COM.", nil)
	if err != nil || !got {
		t.Fatalf("Ensure = %v, %v; want a new certificate", got, err)
	}
	certPath, keyPath := m.Paths("naive.example.com")
	if certPath != filepath.Join(m.opt.Dir, "naive.example.com", "fullchain.pem") {
		t.Errorf("certificate at %s", certPath)
	}
	if fi, err := os.Stat(keyPath); err != nil || fi.Mode().Perm() != 0o600 {
		t.Errorf("key file: %v, %v; want mode 0600", fi, err)
	}
	if _, err := m.NotAfter("naive.example.com"); err != nil {
		t.Errorf("NotAfter: %v", err)
	}
	if m.Due("naive.example.com") {
		t.Error("a certificate good for 90 days is due")
	}

	got, err = m.Ensure(context.Background(), "naive.example.com", nil)
	if err != nil || got {
		t.Fatalf("second Ensure = %v, %v; want the certificate on disk kept", got, err)
	}
	if ca.orders != 1 {
		t.Errorf("CA saw %d orders, want 1", ca.orders)
	}
	if ca.accounts != 1 {
		t.Errorf("CA saw %d registrations, want 1", ca.accounts)
	}
}

func TestEnsureRenewsWhenDue(t *testing.T) {
	m, ca := newTestManager(t, thisServer)
	if _, err := m.Ensure(context.Background(), "naive.example.com", nil); err != nil {
		t.Fatal(err)
	}
	m.opt.Now = func() time.Time { return time.Now().Add(61 * 24 * time.Hour) }
	if !m.Due("naive.example.com") {
		t.Fatal("a certificate 29 days from expiry is not due")
	}
	got, err := m.Ensure(context.Background(), "naive.example.com", nil)
	if err != nil || !got {
		t.Fatalf("Ensure = %v, %v; want a renewal", got, err)
	}
	if ca.orders != 2 {
		t.Errorf("CA saw %d orders, want 2", ca.orders)
	}
}

func TestEnsureAcceptsThePublicAddress(t *testing.T) {
	m, ca := newTestManager(t, elsewhere)
	if _, err := m.Ensure(context.Background(), "naive.example.com", []netip.Addr{elsewhere}); err != nil {
		t.Fatalf("Ensure: %v", err)
	}
	if ca.orders != 1 {
		t.Errorf("CA saw %d orders, want 1", ca.orders)
	}
}

func TestEnsureAcceptsADomainThatReachesThisServerThroughNAT(t *testing.T) {
	m, _ := newTestManager(t, elsewhere)
	var asked string
	m.opt.Fetch = func(ctx context.Context, url string) ([]byte, error) {
		asked = url
		local := strings.Replace(url, "naive.example.com", m.opt.HTTPAddr, 1)
		req, _ := http.NewRequestWithContext(ctx, http.MethodGet, local, nil)
		res, err := http.DefaultClient.Do(req)
		if err != nil {
			return nil, err
		}
		defer res.Body.Close()
		return io.ReadAll(res.Body)
	}
	if _, err := m.Ensure(context.Background(), "naive.example.com", nil); err != nil {
		t.Fatalf("Ensure: %v", err)
	}
	if !strings.HasPrefix(asked, "http://naive.example.com/.well-known/acme-challenge/") {
		t.Errorf("reachability check asked %q", asked)
	}
}

func TestEnsureRefusesADomainThatPointsElsewhere(t *testing.T) {
	m, ca := newTestManager(t, elsewhere)
	_, err := m.Ensure(context.Background(), "naive.example.com", nil)
	if p := problemOf(t, err); p != Elsewhere {
		t.Fatalf("problem = %s, want %s (%v)", p, Elsewhere, err)
	}
	if !strings.Contains(err.Error(), "203.0.113.9") {
		t.Errorf("error %q does not say where the domain points", err)
	}
	if ca.orders != 0 {
		t.Errorf("CA was asked for %d orders; a domain pointing elsewhere must not cost the rate limit", ca.orders)
	}
}

func TestEnsureRefusesADomainWithoutAddress(t *testing.T) {
	m, _ := newTestManager(t)
	m.opt.Resolve = func(context.Context, string) ([]netip.Addr, error) {
		return nil, &net.DNSError{Err: "no such host", Name: "naive.example.com", IsNotFound: true}
	}
	_, err := m.Ensure(context.Background(), "naive.example.com", nil)
	if p := problemOf(t, err); p != NoAddress {
		t.Fatalf("problem = %s, want %s", p, NoAddress)
	}
}

func TestEnsureSaysPort80IsBusy(t *testing.T) {
	m, _ := newTestManager(t, thisServer)
	ln, err := net.Listen("tcp", m.opt.HTTPAddr)
	if err != nil {
		t.Fatal(err)
	}
	defer ln.Close()
	_, err = m.Ensure(context.Background(), "naive.example.com", nil)
	if p := problemOf(t, err); p != Port80Busy {
		t.Fatalf("problem = %s, want %s", p, Port80Busy)
	}
}

func TestEnsureSortsWhatTheCASays(t *testing.T) {
	for _, tc := range []struct {
		failWith string
		want     Problem
	}{
		{"connection", Unreachable},
		{"unauthorized", WrongAnswer},
		{"dns", NoAddress},
		{"caa", CARefused},
	} {
		t.Run(tc.failWith, func(t *testing.T) {
			m, ca := newTestManager(t, thisServer)
			ca.failWith = tc.failWith
			_, err := m.Ensure(context.Background(), "naive.example.com", nil)
			if p := problemOf(t, err); p != tc.want {
				t.Fatalf("problem = %s, want %s (%v)", p, tc.want, err)
			}
			if !strings.Contains(err.Error(), "fake CA says no") {
				t.Errorf("error %q drops the CA's detail", err)
			}
			if !m.Due("naive.example.com") {
				t.Error("a failed attempt left a certificate behind")
			}
		})
	}
}

func TestEnsureGivesUpAtOnceWhenRateLimited(t *testing.T) {
	m, ca := newTestManager(t, thisServer)
	ca.rateLimited = true
	start := time.Now()
	_, err := m.Ensure(context.Background(), "naive.example.com", nil)
	if p := problemOf(t, err); p != RateLimited {
		t.Fatalf("problem = %s, want %s (%v)", p, RateLimited, err)
	}
	if d := time.Since(start); d > 5*time.Second {
		t.Errorf("took %s; a rate limit must not be retried", d)
	}
}

func TestEnsureSaysWhenTheCAIsUnreachable(t *testing.T) {
	m, ca := newTestManager(t, thisServer)
	ca.srv.Close()
	_, err := m.Ensure(context.Background(), "naive.example.com", nil)
	if p := problemOf(t, err); p != CAUnreachable {
		t.Fatalf("problem = %s, want %s (%v)", p, CAUnreachable, err)
	}
}

func TestChallengeListenerAnswersOnlyWhatIsSet(t *testing.T) {
	addr := freeAddr(t)
	ch, err := listenChallenges(addr)
	if err != nil {
		t.Fatal(err)
	}
	defer ch.close()
	ch.set("/.well-known/acme-challenge/abc", "abc.thumb")
	get := func(path string) (int, string) {
		res, err := http.Get("http://" + addr + path)
		if err != nil {
			t.Fatal(err)
		}
		defer res.Body.Close()
		body, _ := io.ReadAll(res.Body)
		return res.StatusCode, string(body)
	}
	if code, body := get("/.well-known/acme-challenge/abc"); code != 200 || body != "abc.thumb" {
		t.Errorf("challenge = %d %q", code, body)
	}
	if code, _ := get("/"); code != http.StatusNotFound {
		t.Errorf("/ = %d, want 404", code)
	}
	ch.set("/.well-known/acme-challenge/abc", "")
	if code, _ := get("/.well-known/acme-challenge/abc"); code != http.StatusNotFound {
		t.Errorf("cleared challenge = %d, want 404", code)
	}
}
