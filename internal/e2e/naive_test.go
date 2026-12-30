package e2e

import (
	"bufio"
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/naive"
	"github.com/Link2theWorld/mintyx/internal/share"
)

func caddyBin(t *testing.T) string {
	t.Helper()
	bin := os.Getenv("CADDY_NAIVE_BIN")
	if bin == "" {
		t.Skip("CADDY_NAIVE_BIN not set")
	}
	return bin
}

// caddyRun is a Caddy startCaddy started: its admin socket and the config it runs.
type caddyRun struct {
	socket string
	config []byte
}

// startCaddy runs the product's Caddy config for lines and clients under the product's supervisor.
func startCaddy(t *testing.T, lines []model.Line, cl []model.Client) caddyRun {
	t.Helper()
	bin := caddyBin(t)
	dir := t.TempDir()
	socket := filepath.Join(dir, "admin.sock")
	storage := filepath.Join(dir, "storage")
	for _, l := range lines {
		if l.Naive != nil && l.Naive.Cover == naive.BuiltinCover {
			if err := naive.EnsureSite(naive.SiteDir(storage, l.ID), time.Now()); err != nil {
				t.Fatal(err)
			}
		}
	}
	cfg, err := naive.BuildConfig(lines, cl, naive.Options{StorageDir: storage, AdminSocket: socket})
	if err != nil {
		t.Fatalf("naive.BuildConfig: %v", err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	if err := naive.Validate(ctx, bin, dir, cfg); err != nil {
		t.Fatalf("naive.Validate: %v\nconfig:\n%s", err, cfg)
	}
	path := filepath.Join(dir, "caddy.json")
	if err := os.WriteFile(path, cfg, 0o600); err != nil {
		t.Fatal(err)
	}
	sup := engine.NewSupervisor(bin, path, engine.SupervisorOptions{
		Args: naive.RunArgs, Env: naive.Env(dir), StopTimeout: 3 * time.Second})
	if err := sup.Start(); err != nil {
		t.Fatalf("caddy start: %v", err)
	}
	t.Cleanup(func() {
		sup.Stop()
		if t.Failed() {
			t.Logf("caddy config:\n%s", cfg)
			t.Logf("caddy log:\n%s", strings.Join(sup.Logs(), "\n"))
		}
	})
	for _, l := range lines {
		if l.Protocol == model.Naive {
			waitTCP(t, net.JoinHostPort(dialHost, strconv.Itoa(l.Port)), "caddy", func() string { return strings.Join(sup.Logs(), "\n") })
		}
	}
	return caddyRun{socket: socket, config: cfg}
}

func naiveLine(t *testing.T, cert certFiles, cover string) model.Line {
	return model.Line{ID: 7, Name: "naive", Protocol: model.Naive, Port: freeTCPPort(t), Enabled: true,
		Naive: &model.NaiveParams{Domain: certDomain, CertFile: cert.certFile, KeyFile: cert.keyFile,
			Cover: cover, RelayPort: freeTCPPort(t)}}
}

// trustPool trusts the system roots, for the sites fetched through the tunnel, and the line's
// self-signed certificate.
func trustPool(t *testing.T, certPEM []byte) *x509.CertPool {
	pool, err := x509.SystemCertPool()
	if err != nil {
		pool = x509.NewCertPool()
	}
	if !pool.AppendCertsFromPEM(certPEM) {
		t.Fatal("bad certificate PEM")
	}
	return pool
}

// credentials reads the user name and password back out of the product's share link, so the
// test signs in exactly as the link tells a client to.
func credentials(t *testing.T, line model.Line, c model.Client) (user, pass string, port int) {
	t.Helper()
	link, err := share.Link(line, c, "203.0.113.9")
	if err != nil {
		t.Fatalf("share.Link: %v", err)
	}
	u, err := url.Parse(link)
	if err != nil || u.Scheme != "naive+https" || u.Hostname() != certDomain {
		t.Fatalf("link %q: %v", link, err)
	}
	pass, _ = u.User.Password()
	port, _ = strconv.Atoi(u.Port())
	return u.User.Username(), pass, port
}

// h2Tunnel opens a CONNECT tunnel to target the way NaiveProxy does: one HTTP/2 stream on a
// TLS connection to the line, with Proxy-Authorization sent up front.
func h2Tunnel(ctx context.Context, port int, pool *x509.CertPool, user, pass, target string) (net.Conn, error) {
	pr, pw := io.Pipe()
	tr := &http.Transport{
		ForceAttemptHTTP2: true,
		TLSClientConfig:   &tls.Config{ServerName: certDomain, RootCAs: pool, NextProtos: []string{"h2"}},
		DialContext: func(ctx context.Context, network, _ string) (net.Conn, error) {
			return (&net.Dialer{}).DialContext(ctx, network, net.JoinHostPort(dialHost, strconv.Itoa(port)))
		},
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodConnect, "https://"+target, pr)
	if err != nil {
		return nil, err
	}
	req.Host = target
	req.Header.Set("Proxy-Authorization", "Basic "+base64.StdEncoding.EncodeToString([]byte(user+":"+pass)))
	resp, err := tr.RoundTrip(req)
	if err != nil {
		pw.Close()
		return nil, err
	}
	if resp.ProtoMajor != 2 {
		resp.Body.Close()
		pw.Close()
		return nil, fmt.Errorf("the line answered over %s, not HTTP/2", resp.Proto)
	}
	if resp.StatusCode != http.StatusOK {
		resp.Body.Close()
		pw.Close()
		return nil, fmt.Errorf("CONNECT status %d", resp.StatusCode)
	}
	return &streamConn{r: resp.Body, w: pw}, nil
}

// streamConn is an HTTP/2 stream as a net.Conn, enough for TLS and HTTP on top.
type streamConn struct {
	r io.ReadCloser
	w *io.PipeWriter
}

func (c *streamConn) Read(p []byte) (int, error)       { return c.r.Read(p) }
func (c *streamConn) Write(p []byte) (int, error)      { return c.w.Write(p) }
func (c *streamConn) Close() error                     { c.w.Close(); return c.r.Close() }
func (c *streamConn) LocalAddr() net.Addr              { return &net.TCPAddr{} }
func (c *streamConn) RemoteAddr() net.Addr             { return &net.TCPAddr{} }
func (c *streamConn) SetDeadline(time.Time) error      { return nil }
func (c *streamConn) SetReadDeadline(time.Time) error  { return nil }
func (c *streamConn) SetWriteDeadline(time.Time) error { return nil }

// fetchOver GETs publicURL over conn, a tunnel to its host.
func fetchOver(conn net.Conn) (int, error) {
	tr := &http.Transport{
		DisableKeepAlives: true,
		DialContext:       func(context.Context, string, string) (net.Conn, error) { return conn, nil },
	}
	defer tr.CloseIdleConnections()
	resp, err := (&http.Client{Transport: tr, Timeout: 15 * time.Second}).Get(publicURL)
	if err != nil {
		return 0, err
	}
	defer resp.Body.Close()
	_, _ = io.Copy(io.Discard, resp.Body)
	return resp.StatusCode, nil
}

// fetchH1 GETs publicURL through the line as an ordinary HTTPS proxy, over HTTP/1.1.
func fetchH1(port int, pool *x509.CertPool, user, pass string) (int, error) {
	tr := &http.Transport{
		Proxy:             http.ProxyURL(&url.URL{Scheme: "https", User: url.UserPassword(user, pass), Host: net.JoinHostPort(certDomain, strconv.Itoa(port))}),
		TLSClientConfig:   &tls.Config{RootCAs: pool},
		DisableKeepAlives: true,
		DialContext: func(ctx context.Context, network, _ string) (net.Conn, error) {
			return (&net.Dialer{}).DialContext(ctx, network, net.JoinHostPort(dialHost, strconv.Itoa(port)))
		},
	}
	defer tr.CloseIdleConnections()
	resp, err := (&http.Client{Transport: tr, Timeout: 15 * time.Second}).Get(publicURL)
	if err != nil {
		return 0, err
	}
	defer resp.Body.Close()
	_, _ = io.Copy(io.Discard, resp.Body)
	return resp.StatusCode, nil
}

func TestNaive(t *testing.T) {
	caddyBin(t)
	xrayBin(t)
	requireInternet(t)
	cert := selfSignedCert(t)
	pool := trustPool(t, cert.certPEM)
	line := naiveLine(t, cert, "")
	alice := model.Client{ID: 1, Name: "alice", Secret: engine.NewUUID(), SubToken: "a"}
	bob := model.Client{ID: 2, Name: "bob", Secret: engine.NewPassword(), SubToken: "b"}
	stranger := model.Client{ID: 3, Name: "stranger", Secret: engine.NewUUID(), SubToken: "s"}
	known := []model.Client{alice, bob}

	srv := startServerWith(t, []model.Line{line}, known, nil)
	startCaddy(t, []model.Line{line}, known)
	ctx, cancel := context.WithTimeout(context.Background(), time.Minute)
	defer cancel()
	pu, err := url.Parse(publicURL)
	if err != nil {
		t.Fatal(err)
	}
	target := net.JoinHostPort(pu.Hostname(), "443")

	t.Run("HTTP/2 like NaiveProxy", func(t *testing.T) {
		for _, c := range known {
			user, pass, port := credentials(t, line, c)
			conn, err := h2Tunnel(ctx, port, pool, user, pass, target)
			if err != nil {
				t.Fatalf("%s: tunnel: %v", c.Name, err)
			}
			status, err := fetchOver(conn)
			if err != nil || status != publicStatus {
				t.Fatalf("%s: GET %s = %d, %v", c.Name, publicURL, status, err)
			}
		}
	})

	t.Run("HTTP/1.1 proxy", func(t *testing.T) {
		user, pass, port := credentials(t, line, alice)
		if status, err := fetchH1(port, pool, user, pass); err != nil || status != publicStatus {
			t.Fatalf("GET %s = %d, %v", publicURL, status, err)
		}
	})

	t.Run("traffic is counted per visitor", func(t *testing.T) {
		got := queryTraffic(t, srv)
		for _, c := range known {
			if tr := got[c.StatsTag()]; tr.Down == 0 || tr.Up == 0 {
				t.Errorf("%s: traffic %+v, want both ways counted; all: %+v", c.Name, tr, got)
			}
		}
	})

	t.Run("a stranger gets no tunnel and no sign of a proxy", func(t *testing.T) {
		user, pass, port := credentials(t, line, stranger)
		if conn, err := h2Tunnel(ctx, port, pool, user, pass, target); err == nil {
			if status, err := fetchOver(conn); err == nil {
				t.Fatalf("stranger fetched %s: %d", publicURL, status)
			}
		}
		if status, err := fetchH1(port, pool, user, pass); err == nil && status == publicStatus {
			t.Fatalf("stranger fetched %s over HTTP/1.1", publicURL)
		}
		// A wrong password for a real user is a stranger too.
		user, _, _ = credentials(t, line, alice)
		if conn, err := h2Tunnel(ctx, port, pool, user, pass, target); err == nil {
			if _, err := fetchOver(conn); err == nil {
				t.Fatal("alice's name with the stranger's password opened a tunnel")
			}
		}
		if tr := queryTraffic(t, srv)[stranger.StatsTag()]; tr != (model.Traffic{}) {
			t.Errorf("stranger traffic %+v", tr)
		}
	})

	// forwardproxy sends any other method on with the relay's credentials in
	// Proxy-Authorization, which would give the visitor's password to the website.
	t.Run("only CONNECT is proxied, so no website gets the relay's password", func(t *testing.T) {
		var reached atomic.Int32
		site := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			reached.Add(1)
			t.Errorf("the website got a request, Proxy-Authorization %q", r.Header.Get("Proxy-Authorization"))
		}))
		defer site.Close()
		user, pass, port := credentials(t, line, alice)
		auth := base64.StdEncoding.EncodeToString([]byte(user + ":" + pass))
		req := "GET " + site.URL + "/ HTTP/1.1\r\nHost: " + strings.TrimPrefix(site.URL, "http://") + "\r\n" +
			"Proxy-Authorization: Basic " + auth + "\r\nConnection: close\r\n\r\n"
		resp := rawRequest(t, port, cert.certPEM, req)
		if resp.StatusCode != http.StatusOK || reached.Load() != 0 {
			t.Fatalf("plain GET through the proxy: %s, website reached %d times; want Caddy's own empty page", resp.Status, reached.Load())
		}
	})

	t.Run("a probe sees a plain web server", func(t *testing.T) {
		_, _, port := credentials(t, line, alice)
		for _, req := range []string{
			"GET / HTTP/1.1\r\nHost: " + certDomain + "\r\nConnection: close\r\n\r\n",
			"CONNECT " + target + " HTTP/1.1\r\nHost: " + target + "\r\nConnection: close\r\n\r\n",
			"CONNECT " + target + " HTTP/1.1\r\nHost: " + target + "\r\nProxy-Authorization: Basic Zm9vOmJhcg==\r\nConnection: close\r\n\r\n",
		} {
			resp := rawRequest(t, port, cert.certPEM, req)
			t.Logf("%q: %s", strings.SplitN(req, "\r\n", 2)[0], resp.Status)
			if resp.StatusCode == http.StatusProxyAuthRequired || resp.Header.Get("Proxy-Authenticate") != "" {
				t.Errorf("%q answered %d with Proxy-Authenticate %q", strings.SplitN(req, "\r\n", 2)[0], resp.StatusCode, resp.Header.Get("Proxy-Authenticate"))
			}
		}
	})
}

// TestNaiveCover checks that a line with a cover site shows that site to anyone not signed in.
func TestNaiveCover(t *testing.T) {
	caddyBin(t)
	requireInternet(t)
	cert := selfSignedCert(t)
	line := naiveLine(t, cert, "https://www.example.com")
	startCaddy(t, []model.Line{line}, []model.Client{{ID: 1, Name: "alice", Secret: engine.NewUUID(), SubToken: "a"}})
	pool := x509.NewCertPool()
	pool.AppendCertsFromPEM(cert.certPEM)
	tr := &http.Transport{
		ForceAttemptHTTP2: true,
		TLSClientConfig:   &tls.Config{ServerName: certDomain, RootCAs: pool},
		DialContext: func(ctx context.Context, network, _ string) (net.Conn, error) {
			return (&net.Dialer{}).DialContext(ctx, network, net.JoinHostPort(dialHost, strconv.Itoa(line.Port)))
		},
	}
	defer tr.CloseIdleConnections()
	resp, err := (&http.Client{Transport: tr, Timeout: 20 * time.Second}).Get("https://" + certDomain + "/")
	if err != nil {
		t.Fatalf("GET /: %v", err)
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(resp.Body)
	if resp.StatusCode != http.StatusOK || !strings.Contains(string(body), "Example Domain") {
		t.Fatalf("GET / = %s over %s, body %.200q; want the cover site", resp.Status, resp.Proto, body)
	}
}

// TestNaiveBuiltin checks that a line with the built-in website shows it, whole, to anyone not
// signed in, and answers a stranger's request for a tunnel the way a Caddy that only serves files does.
func TestNaiveBuiltin(t *testing.T) {
	caddyBin(t)
	cert := selfSignedCert(t)
	line, plain := naiveLine(t, cert, naive.BuiltinCover), naiveLine(t, cert, naive.BuiltinCover)
	plain.ID = 8 // nobody may use it, so it has no proxy: just a file server
	startCaddy(t, []model.Line{line, plain}, []model.Client{{ID: 1, Name: "alice", Secret: engine.NewUUID(), SubToken: "a", LineIDs: []int64{line.ID}}})
	pool := x509.NewCertPool()
	pool.AppendCertsFromPEM(cert.certPEM)
	tr := &http.Transport{
		ForceAttemptHTTP2: true,
		TLSClientConfig:   &tls.Config{ServerName: certDomain, RootCAs: pool},
		DialContext: func(ctx context.Context, network, _ string) (net.Conn, error) {
			return (&net.Dialer{}).DialContext(ctx, network, net.JoinHostPort(dialHost, strconv.Itoa(line.Port)))
		},
	}
	defer tr.CloseIdleConnections()
	client := &http.Client{Transport: tr, Timeout: 20 * time.Second}
	get := func(path string) (*http.Response, string) {
		t.Helper()
		resp, err := client.Get("https://" + certDomain + path)
		if err != nil {
			t.Fatalf("GET %s: %v", path, err)
		}
		defer resp.Body.Close()
		body, _ := io.ReadAll(resp.Body)
		return resp, string(body)
	}

	resp, home := get("/")
	if resp.StatusCode != http.StatusOK || resp.ProtoMajor != 2 || !strings.HasPrefix(resp.Header.Get("Content-Type"), "text/html") || !strings.Contains(home, "<h1>") {
		t.Fatalf("GET / = %s over %s, %v, body %.200q; want the website", resp.Status, resp.Proto, resp.Header, home)
	}
	links := regexp.MustCompile(`href="(/[^"]+)"`).FindAllStringSubmatch(home, -1)
	if len(links) < 5 {
		t.Fatalf("the front page has %d links, want its pages, stylesheet and icon", len(links))
	}
	for _, l := range links {
		if resp, body := get(l[1]); resp.StatusCode != http.StatusOK || body == "" {
			t.Errorf("GET %s = %s with %d bytes, want 200", l[1], resp.Status, len(body))
		}
	}
	if resp, _ := get("/wp-login.php"); resp.StatusCode != http.StatusNotFound {
		t.Errorf("GET /wp-login.php = %s, want 404", resp.Status)
	}
	for _, req := range []string{
		"CONNECT www.example.com:443 HTTP/1.1\r\nHost: www.example.com:443\r\n\r\n",
		"CONNECT www.example.com:443 HTTP/1.1\r\nHost: www.example.com:443\r\nProxy-Authorization: Basic Zm9vOmJhcg==\r\n\r\n",
		"GET http://www.example.com/ HTTP/1.1\r\nHost: www.example.com\r\n\r\n",
		"POST / HTTP/1.1\r\nHost: " + certDomain + "\r\nContent-Length: 0\r\n\r\n",
	} {
		answer := func(port int) string {
			resp := rawRequest(t, port, cert.certPEM, req)
			for _, h := range []string{"Date", "Etag", "Last-Modified", "Content-Length"} {
				resp.Header.Del(h) // the two websites differ
			}
			return fmt.Sprint(resp.StatusCode, resp.Header)
		}
		if got, want := answer(line.Port), answer(plain.Port); got != want {
			t.Errorf("%q: the line answers %s, a plain file server %s", req, got, want)
		}
	}
}

// rawRequest sends req as written over TLS to the line and reads the response head.
func rawRequest(t *testing.T, port int, certPEM []byte, req string) *http.Response {
	t.Helper()
	pool := x509.NewCertPool()
	pool.AppendCertsFromPEM(certPEM)
	conn, err := tls.Dial("tcp", net.JoinHostPort(dialHost, strconv.Itoa(port)),
		&tls.Config{ServerName: certDomain, RootCAs: pool, NextProtos: []string{"http/1.1"}})
	if err != nil {
		t.Fatalf("tls dial: %v", err)
	}
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(10 * time.Second))
	if _, err := io.WriteString(conn, req); err != nil {
		t.Fatal(err)
	}
	resp, err := http.ReadResponse(bufio.NewReader(conn), nil)
	if err != nil {
		t.Fatalf("read response to %q: %v", req, err)
	}
	resp.Body.Close()
	return resp
}

// TestNaiveWithoutVisitors checks that Xray and Caddy take a Naive line nobody may use yet.
func TestNaiveWithoutVisitors(t *testing.T) {
	cbin, xbin := caddyBin(t), xrayBin(t)
	cert := selfSignedCert(t)
	line := naiveLine(t, cert, "")
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	xcfg, err := engine.BuildConfig([]model.Line{line}, nil, nil, engine.Options{APIPort: freeTCPPort(t)})
	if err != nil {
		t.Fatal(err)
	}
	if err := engine.Validate(ctx, xbin, nil, xcfg); err != nil {
		t.Fatalf("xray: %v", err)
	}
	dir := t.TempDir()
	ccfg, err := naive.BuildConfig([]model.Line{line}, nil, naive.Options{StorageDir: dir})
	if err != nil {
		t.Fatal(err)
	}
	if err := naive.Validate(ctx, cbin, dir, ccfg); err != nil {
		t.Fatalf("caddy: %v", err)
	}
	// A certificate that is not there is Caddy's refusal, which the panel turns into an undo.
	line.Naive.CertFile = filepath.Join(dir, "missing.pem")
	ccfg, err = naive.BuildConfig([]model.Line{line}, nil, naive.Options{StorageDir: dir})
	if err != nil {
		t.Fatal(err)
	}
	var cte *naive.ConfigTestError
	if err := naive.Validate(ctx, cbin, dir, ccfg); !errors.As(err, &cte) {
		t.Fatalf("caddy with a missing certificate: %v, want a ConfigTestError", err)
	} else {
		t.Logf("refusal: %v", err)
	}
}
