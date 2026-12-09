package e2e

import (
	"bytes"
	"context"
	"crypto/tls"
	"crypto/x509"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"reflect"
	"strconv"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/naive"
	"github.com/Link2theWorld/mintyx/internal/share"
)

// probeHandshake does a plain TLS handshake on port, as a prober would, and returns the
// certificate it was shown.
func probeHandshake(port int, sni string) (*x509.Certificate, error) {
	conn, err := tls.DialWithDialer(&net.Dialer{Timeout: 5 * time.Second}, "tcp", net.JoinHostPort(dialHost, strconv.Itoa(port)),
		&tls.Config{ServerName: sni, InsecureSkipVerify: true, NextProtos: []string{"h2", "http/1.1"}})
	if err != nil {
		return nil, err
	}
	defer conn.Close()
	return conn.ConnectionState().PeerCertificates[0], nil
}

// replaceCert puts a fresh certificate where line's files are, the way a renewal does, and
// returns it.
func replaceCert(t *testing.T, line model.Line) []byte {
	t.Helper()
	next := selfSignedCert(t)
	for _, f := range [][2]string{{next.certFile, line.Naive.CertFile}, {next.keyFile, line.Naive.KeyFile}} {
		b, err := os.ReadFile(f[0])
		if err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(f[1]+".new", b, 0o600); err != nil {
			t.Fatal(err)
		}
		if err := os.Rename(f[1]+".new", f[1]); err != nil {
			t.Fatal(err)
		}
	}
	return next.tls.Certificate[0]
}

// A REALITY line whose target is a Naive line shares its port with it: REALITY clients are
// served by Xray, everything else goes on to Caddy, Naive visitors included.
func TestNaiveBehindReality(t *testing.T) {
	caddyBin(t)
	xrayBin(t)
	requireInternet(t)
	cert := selfSignedCert(t)
	pool := trustPool(t, cert.certPEM)
	n := naiveLine(t, cert, "")
	priv, pub, err := engine.NewRealityKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	front := model.Line{ID: 1, Name: "front", Protocol: model.VLESSReality, Port: freeTCPPort(t), Enabled: true,
		Reality: &model.RealityParams{PrivateKey: priv, PublicKey: pub, ShortIDs: []string{engine.NewShortID()},
			ServerNames: []string{certDomain}, TargetLineID: n.ID}}
	lines := []model.Line{front, n}
	alice := model.Client{ID: 1, Name: "alice", Secret: engine.NewUUID(), SubToken: "a"}
	known := []model.Client{alice}

	startServerWith(t, lines, known, nil)
	caddy := startCaddy(t, lines, known)
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()
	pu, err := url.Parse(publicURL)
	if err != nil {
		t.Fatal(err)
	}
	target := net.JoinHostPort(pu.Hostname(), "443")
	link, err := share.Link(front, alice, dialHost)
	if err != nil {
		t.Fatal(err)
	}
	proxy := startXrayClient(t, xrayOutboundFromLink(t, link, nil))

	t.Run("a Naive client dials the REALITY line's port", func(t *testing.T) {
		dialled, err := share.Fronted(lines, n)
		if err != nil {
			t.Fatal(err)
		}
		user, pass, port := credentials(t, dialled, alice)
		if port != front.Port {
			t.Fatalf("the Naive link has port %d, want the REALITY line's %d", port, front.Port)
		}
		// The fetch crosses the internet, which may drop one; a tunnel REALITY refuses fails every try.
		var status int
		for range 3 {
			var conn net.Conn
			if conn, err = h2Tunnel(ctx, port, pool, user, pass, target); err != nil {
				continue
			}
			if status, err = fetchOver(conn); err == nil && status == publicStatus {
				break
			}
		}
		if err != nil || status != publicStatus {
			t.Fatalf("GET %s through REALITY = %d, %v", publicURL, status, err)
		}
	})

	t.Run("a REALITY client works next to it", func(t *testing.T) {
		if err := fetchEventually(proxy); err != nil {
			t.Fatal(err)
		}
	})

	t.Run("a prober is shown the Naive line's certificate", func(t *testing.T) {
		for _, sni := range []string{certDomain, "www.example.com"} {
			got, err := probeHandshake(front.Port, sni)
			if err != nil {
				t.Fatalf("SNI %s: %v", sni, err)
			}
			if !bytes.Equal(got.Raw, cert.tls.Certificate[0]) {
				t.Fatalf("SNI %s: shown %q, want the Naive line's certificate", sni, got.Subject)
			}
		}
	})

	// Every REALITY connection, a client's too, has Xray dial the target: while Caddy is down,
	// every handshake fails. A renewed certificate reaches Caddy by a reload instead, which keeps
	// the port answering throughout.
	t.Run("a certificate renewal reloads Caddy and the port keeps answering", func(t *testing.T) {
		var probes, probeFails, fetches, fetchFails, worstRun atomic.Int64
		var lastErr atomic.Value
		stop := make(chan struct{})
		var wg sync.WaitGroup
		loop := func(try func() error, ok, failed *atomic.Int64) {
			defer wg.Done()
			run := int64(0)
			for {
				select {
				case <-stop:
					return
				default:
				}
				if err := try(); err != nil {
					failed.Add(1)
					lastErr.Store(err.Error())
					run++
					for w := worstRun.Load(); run > w && !worstRun.CompareAndSwap(w, run); w = worstRun.Load() {
					}
				} else {
					ok.Add(1)
					run = 0
				}
			}
		}
		for range 4 {
			wg.Add(1)
			go loop(func() error { _, err := probeHandshake(front.Port, certDomain); return err }, &probes, &probeFails)
		}
		// Each fetch is a new REALITY connection: the client has no mux. A fetch also crosses the
		// internet, which may drop one now and then, so a failure counts only when a retry fails
		// too. Whether Caddy kept answering is what the probes above count, with no retry.
		get := func() error {
			status, err := fetch(proxy, publicURL, 10*time.Second)
			if err == nil && status != publicStatus {
				err = fmt.Errorf("GET %s: status %d", publicURL, status)
			}
			return err
		}
		for range 4 {
			wg.Add(1)
			go loop(func() error {
				if err := get(); err != nil {
					time.Sleep(200 * time.Millisecond)
					return get()
				}
				return nil
			}, &fetches, &fetchFails)
		}

		time.Sleep(500 * time.Millisecond)
		var want []byte
		for range 3 {
			want = replaceCert(t, n)
			if err := naive.Reload(ctx, caddy.socket, caddy.config); err != nil {
				t.Fatalf("reload: %v", err)
			}
			time.Sleep(700 * time.Millisecond)
		}
		close(stop)
		wg.Wait()
		t.Logf("%d prober handshakes (%d reset), %d REALITY fetches", probes.Load(), probeFails.Load(), fetches.Load())
		// Caddy opens the new config's listener before it closes the old one, so the port never
		// goes unanswered. A connection still queued on the old listener as it closes is reset:
		// here none to a few a reload, never two in a row. A restart fails every handshake made
		// while Caddy starts, hundreds a restart at this rate.
		total := probes.Load() + probeFails.Load()
		if probeFails.Load()*1000 > total || worstRun.Load() > 2 || fetchFails.Load() > 0 {
			t.Fatalf("%d of %d handshakes and %d of %d fetches failed, at most %d in a row; last: %v",
				probeFails.Load(), total, fetchFails.Load(), fetches.Load()+fetchFails.Load(), worstRun.Load(), lastErr.Load())
		}
		if probes.Load() == 0 || fetches.Load() == 0 {
			t.Fatal("nothing was tried during the reloads")
		}
		got, err := probeHandshake(front.Port, certDomain)
		if err != nil {
			t.Fatal(err)
		}
		if !bytes.Equal(got.Raw, want) {
			t.Fatal("Caddy still serves the old certificate after the reload")
		}
	})
}

// siteVisit is what the website on this server saw of one request.
type siteVisit struct {
	sni, host, uri string
	forwarded      []string
}

// A REALITY line that handed probes to a website on this server can hand them to a Naive line
// instead, with that website as the Naive line's cover: visitors get the same answers as before,
// and the website sees the same requests.
func TestLocalCoverBehindReality(t *testing.T) {
	caddyBin(t)
	xrayBin(t)

	// The website: its own certificate, for another name, and a redirect, a file and a CDN's header.
	var mu sync.Mutex
	var visits []siteVisit
	site := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var fwd []string
		for _, h := range []string{"Via", "X-Forwarded-For", "X-Forwarded-Host", "X-Forwarded-Proto"} {
			if v := r.Header.Get(h); v != "" {
				fwd = append(fwd, h+": "+v)
			}
		}
		mu.Lock()
		visits = append(visits, siteVisit{r.TLS.ServerName, r.Host, r.RequestURI, fwd})
		mu.Unlock()
		w.Header().Set("Server", "nginx")
		w.Header().Set("Cf-Ray", "8abc-NRT")
		switch r.URL.Path {
		case "/":
			http.Redirect(w, r, "/home/?from="+r.URL.Query().Get("q"), http.StatusFound)
		case "/a/b.txt":
			_, _ = io.WriteString(w, "the file people download from this domain\n")
		default:
			http.NotFound(w, r)
		}
	}))
	site.EnableHTTP2 = true
	site.StartTLS()
	defer site.Close()
	siteAddr := site.Listener.Addr().String()

	cert := selfSignedCert(t)
	n := naiveLine(t, cert, "https://"+siteAddr)
	mk := func(id int64) model.Line {
		priv, pub, err := engine.NewRealityKeyPair()
		if err != nil {
			t.Fatal(err)
		}
		return model.Line{ID: id, Name: "reality", Protocol: model.VLESSReality, Port: freeTCPPort(t), Enabled: true,
			Reality: &model.RealityParams{PrivateKey: priv, PublicKey: pub, ShortIDs: []string{engine.NewShortID()},
				ServerNames: []string{certDomain, "alt.mintyx.test"}}}
	}
	// before is the REALITY line as it was, handing probes to the website; after hands them to the Naive line.
	before, after := mk(1), mk(2)
	before.Reality.Target = siteAddr
	after.Reality.TargetLineID = n.ID
	lines := []model.Line{before, after, n}
	known := []model.Client{{ID: 1, Name: "alice", Secret: engine.NewUUID(), SubToken: "a"}}
	startServerWith(t, lines, known, nil)
	startCaddy(t, lines, known)

	get := func(port int, path string) (*http.Response, string) {
		t.Helper()
		tr := &http.Transport{ForceAttemptHTTP2: true, Proxy: nil,
			TLSClientConfig: &tls.Config{ServerName: certDomain, InsecureSkipVerify: true},
			DialContext: func(ctx context.Context, _, _ string) (net.Conn, error) {
				return (&net.Dialer{}).DialContext(ctx, "tcp", net.JoinHostPort(dialHost, strconv.Itoa(port)))
			}}
		defer tr.CloseIdleConnections()
		c := &http.Client{Transport: tr, Timeout: 10 * time.Second,
			CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
		resp, err := c.Get("https://" + certDomain + path)
		if err != nil {
			t.Fatalf("GET %s on port %d: %v", path, port, err)
		}
		defer resp.Body.Close()
		body, err := io.ReadAll(resp.Body)
		if err != nil {
			t.Fatal(err)
		}
		return resp, string(body)
	}
	seen := func() siteVisit {
		mu.Lock()
		defer mu.Unlock()
		if len(visits) == 0 {
			t.Fatal("the website saw no request")
		}
		v := visits[len(visits)-1]
		visits = nil
		return v
	}

	for _, path := range []string{"/?q=1", "/a/b.txt", "/missing"} {
		was, wasBody := get(before.Port, path)
		wasSeen := seen()
		now, nowBody := get(after.Port, path)
		nowSeen := seen()
		was.Header.Del("Date")
		now.Header.Del("Date")
		if now.StatusCode != was.StatusCode || nowBody != wasBody || !reflect.DeepEqual(now.Header, was.Header) {
			t.Errorf("GET %s through the Naive line = %d %v %q\nbefore it = %d %v %q",
				path, now.StatusCode, now.Header, nowBody, was.StatusCode, was.Header, wasBody)
		}
		if nowSeen.host != wasSeen.host || nowSeen.uri != wasSeen.uri || nowSeen.sni != certDomain || len(nowSeen.forwarded) > 0 {
			t.Errorf("GET %s: the website saw %+v through the Naive line, %+v before it", path, nowSeen, wasSeen)
		}
	}
}
