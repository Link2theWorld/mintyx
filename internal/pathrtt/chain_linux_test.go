package pathrtt

import (
	"bytes"
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"encoding/pem"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"testing"
	"time"

	"github.com/vishvananda/netns"

	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/exitlink"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/naive"
	"github.com/Link2theWorld/mintyx/internal/share"
)

// bin is one of the programs lab/run.sh puts beside the test: Mintyx's builds of Xray and Caddy,
// and, for a server that is not up to date, those from before them.
func bin(t *testing.T, name string, old bool) string {
	t.Helper()
	if old {
		name += "-old"
	}
	path := filepath.Join(filepath.Dir(os.Args[0]), name)
	if _, err := os.Stat(path); err != nil {
		t.Skipf("needs %s", path)
	}
	return path
}

// run runs a program on one of the lab's machines until the test ends.
func (l *lab) run(ns netns.NsHandle, name string, args ...string) {
	l.t.Helper()
	cmd := exec.Command(name, args...)
	out := &lockedBuffer{}
	cmd.Stdout, cmd.Stderr = out, out
	cmd.Env = append(os.Environ(), "HOME="+l.t.TempDir(), "XDG_DATA_HOME="+l.t.TempDir())
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	var err error
	l.in(ns, func() { err = cmd.Start() })
	if err != nil {
		l.t.Fatal(err)
	}
	l.t.Cleanup(func() {
		_ = syscall.Kill(-cmd.Process.Pid, syscall.SIGKILL)
		_ = cmd.Wait()
		if l.t.Failed() {
			lines := strings.Split(out.String(), "\n")
			l.t.Logf("%s 的日志：\n%s", filepath.Base(name), strings.Join(lines[max(0, len(lines)-40):], "\n"))
		}
	})
}

type lockedBuffer struct {
	mu sync.Mutex
	b  bytes.Buffer
}

func (b *lockedBuffer) Write(p []byte) (int, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.b.Write(p)
}

func (b *lockedBuffer) String() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.b.String()
}

func (l *lab) await(ns netns.NsHandle, addr string) {
	l.t.Helper()
	for deadline := time.Now().Add(15 * time.Second); time.Now().Before(deadline); time.Sleep(50 * time.Millisecond) {
		if c, err := l.dial(ns, addr, 0); err == nil {
			c.Close()
			return
		}
	}
	l.t.Fatalf("nothing listens on %s", addr)
}

func (l *lab) config(name string, v any) string {
	l.t.Helper()
	b, ok := v.([]byte)
	if !ok {
		var err error
		if b, err = json.MarshalIndent(v, "", " "); err != nil {
			l.t.Fatal(err)
		}
	}
	path := filepath.Join(l.t.TempDir(), name)
	if err := os.WriteFile(path, b, 0o600); err != nil {
		l.t.Fatal(err)
	}
	return path
}

// serveChain runs the servers for real: Xray, and Caddy for a Naive line, with the configs the panel
// makes for them. line is what the visitor connects to: "reality", "naive", or "naive behind reality";
// "naive behind reality and a proxy" has a program of somebody else's between the two, and
// "reality, two relays" another server between the first and the last.
// old says which of them is from before this: "exit", "relay" or "caddy", "" for none.
func (l *lab) serveChain(line, old string) {
	t := l.t
	t.Helper()
	const domain = "line.test"

	// The last server: one Shadowsocks line, whose visitor is the first server.
	landing := model.Line{ID: 3, Name: "landing", Protocol: model.Shadowsocks, Port: 28107, Enabled: true,
		Shadowsocks: &model.ShadowsocksParams{Method: model.SS2022AES128, Key: base64.StdEncoding.EncodeToString(make([]byte, 16)), MatchRTT: l.aligned}}
	relay := model.Client{ID: 2, Name: "relay", Secret: engine.NewUUID(), SubToken: "r"}
	cfg, err := engine.BuildConfig([]model.Line{landing}, []model.Client{relay}, nil, engine.Options{APIPort: 10085})
	if err != nil {
		t.Fatal(err)
	}
	l.run(l.exit, bin(t, "xray", old == "exit"), "run", "-c", l.config("exit.json", cfg))

	// The first: the line, leaving through the other server.
	link, err := share.Link(landing, relay, "11.77.2.2")
	if err != nil {
		t.Fatal(err)
	}
	params, _, err := exitlink.Parse(link)
	if err != nil {
		t.Fatal(err)
	}
	exits := []model.Exit{{ID: 1, Name: "landing", Params: params, Sockopt: model.ExitSockopt{TCPFastOpen: true, SendRTT: l.aligned}}}
	if line == "reality, two relays" { // the second on the machine of the first
		line = "reality"
		middle := landing
		middle.ID, middle.Port, middle.ExitID = 4, 28108, 1
		if cfg, err = engine.BuildConfig([]model.Line{middle}, []model.Client{relay}, exits, engine.Options{APIPort: 10086}); err != nil {
			t.Fatal(err)
		}
		l.run(l.relay, bin(t, "xray", false), "run", "-c", l.config("middle.json", cfg))
		l.await(l.relay, "127.0.0.1:10086")
		if link, err = share.Link(middle, relay, "11.77.2.1"); err != nil {
			t.Fatal(err)
		}
		if params, _, err = exitlink.Parse(link); err != nil {
			t.Fatal(err)
		}
		exits = []model.Exit{{ID: 1, Name: "middle", Params: params, Sockopt: model.ExitSockopt{SendRTT: l.aligned}}}
	}
	cert, key, pool := l.lineCert(domain)
	covered := l.listen(l.relay, "127.0.0.1:9443")
	go func() {
		srv := &http.Server{Handler: http.NotFoundHandler()}
		_ = srv.Serve(tls.NewListener(covered, &tls.Config{Certificates: []tls.Certificate{labCert()}, NextProtos: []string{"h2", "http/1.1"}}))
	}()
	priv, pub, err := engine.NewRealityKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	front := model.Line{ID: 1, Name: "front", Protocol: model.VLESSReality, Port: 443, Enabled: true, ExitID: 1,
		Reality: &model.RealityParams{PrivateKey: priv, PublicKey: pub, ShortIDs: []string{engine.NewShortID()},
			ServerNames: []string{domain}, Target: "127.0.0.1:9443"}}
	caddy := model.Line{ID: 7, Name: "naive", Protocol: model.Naive, Port: 443, Enabled: true, ExitID: 1,
		Naive: &model.NaiveParams{Domain: domain, CertFile: cert, KeyFile: key, RelayPort: 28199}}
	var lines []model.Line
	switch line {
	case "reality":
		lines = []model.Line{front}
	case "naive":
		lines = []model.Line{caddy}
	case "naive behind reality":
		caddy.Port = 8443
		front.Reality.Target, front.Reality.TargetLineID = "", caddy.ID
		lines = []model.Line{front, caddy}
	case "naive behind reality and a proxy":
		caddy.Listen, caddy.Port = "127.0.0.1", 8443
		front.Reality.Target = "127.0.0.1:8444"
		l.passOn(l.relay, front.Reality.Target, "127.0.0.1:8443")
		lines = []model.Line{front, caddy}
	default:
		t.Fatalf("no line %q", line)
	}
	alice := model.Client{ID: 1, Name: "alice", Secret: engine.NewUUID(), SubToken: "a"}
	visitors := []model.Client{alice}
	if cfg, err = engine.BuildConfig(lines, visitors, exits, engine.Options{APIPort: 10085}); err != nil {
		t.Fatal(err)
	}
	l.run(l.relay, bin(t, "xray", old == "relay"), "run", "-c", l.config("relay.json", cfg))
	l.await(l.relay, "127.0.0.1:10085")
	l.await(l.exit, "127.0.0.1:10085")
	if line != "reality" {
		if cfg, err = naive.BuildConfig(lines, visitors, naive.Options{StorageDir: t.TempDir()}); err != nil {
			t.Fatal(err)
		}
		l.run(l.relay, bin(t, "caddy", old == "caddy"), "run", "--config", l.config("caddy.json", cfg))
		l.await(l.relay, net.JoinHostPort("127.0.0.1", strconv.Itoa(caddy.Port)))
		l.through = l.naiveClient(domain, pool, alice)
		return
	}

	if link, err = share.Link(front, alice, "11.77.3.1"); err != nil {
		t.Fatal(err)
	}
	if params, _, err = exitlink.Parse(link); err != nil {
		t.Fatal(err)
	}
	out, err := engine.ExitOutbound(1, "out", params, "", false)
	if err != nil {
		t.Fatal(err)
	}
	l.run(l.visitor, bin(t, "xray", false), "run", "-c", l.config("visitor.json", map[string]any{
		"log":       map[string]any{"loglevel": "warning"},
		"inbounds":  []any{map[string]any{"listen": "127.0.0.1", "port": 1080, "protocol": "socks", "settings": map[string]any{"udp": false}}},
		"outbounds": []any{out}}))
	l.await(l.visitor, "127.0.0.1:1080")
	l.through = func(addr string) (net.Conn, error) {
		c, err := l.dial(l.visitor, "127.0.0.1:1080", 0)
		if err != nil {
			return nil, err
		}
		to := netip.MustParseAddrPort(addr)
		ip := to.Addr().As4()
		ask := append([]byte{5, 1, 0, 5, 1, 0, 1}, ip[:]...)
		if _, err := c.Write(binary.BigEndian.AppendUint16(ask, to.Port())); err != nil {
			return nil, err
		}
		answer := make([]byte, 2+10)
		if _, err := io.ReadFull(c, answer); err != nil || answer[1] != 0 || answer[3] != 0 {
			return nil, fmt.Errorf("the visitor's client answered %x, %v", answer, err)
		}
		return c, nil
	}
}

// passOn is a proxy on one of the machines that sorts TLS connections by the name in their hello, as
// HAProxy can: it waits for that before it connects, and changes nothing.
func (l *lab) passOn(ns netns.NsHandle, from, to string) {
	l.t.Helper()
	ln := l.listen(ns, from)
	pass := func(in net.Conn) {
		defer in.Close()
		hello := make([]byte, 16<<10)
		n, err := in.Read(hello)
		if err != nil {
			return
		}
		out, err := l.dial(ns, to, 0)
		if err != nil {
			return
		}
		defer out.Close()
		if _, err := out.Write(hello[:n]); err != nil {
			return
		}
		go func() {
			_, _ = io.Copy(out, in)
			_ = out.(*net.TCPConn).CloseWrite()
		}()
		_, _ = io.Copy(in, out)
	}
	go func() {
		for {
			in, err := ln.Accept()
			if err != nil {
				return
			}
			go pass(in)
		}
	}()
}

// lineCert is a certificate for the Naive line, as files for Caddy and a pool for the visitor.
func (l *lab) lineCert(domain string) (cert, key string, pool *x509.CertPool) {
	l.t.Helper()
	c := certFor(domain)
	k, err := x509.MarshalPKCS8PrivateKey(c.PrivateKey)
	if err != nil {
		l.t.Fatal(err)
	}
	certPEM := pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: c.Certificate[0]})
	pool = x509.NewCertPool()
	pool.AppendCertsFromPEM(certPEM)
	return l.config("cert.pem", certPEM), l.config("key.pem", pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: k})), pool
}

// naiveClient goes the way NaiveProxy does: each connection is a stream of one HTTP/2 connection.
func (l *lab) naiveClient(domain string, pool *x509.CertPool, c model.Client) func(string) (net.Conn, error) {
	tr := &http.Transport{
		ForceAttemptHTTP2: true,
		TLSClientConfig:   &tls.Config{ServerName: domain, RootCAs: pool, NextProtos: []string{"h2"}},
		DialContext: func(context.Context, string, string) (net.Conn, error) {
			return l.dial(l.visitor, "11.77.3.1:443", 0)
		},
	}
	auth := "Basic " + base64.StdEncoding.EncodeToString([]byte(c.StatsTag()+":"+c.Secret))
	return func(addr string) (net.Conn, error) {
		pr, pw := io.Pipe()
		resp, err := tr.RoundTrip(&http.Request{Method: http.MethodConnect, URL: &url.URL{Scheme: "https", Host: domain},
			Host: addr, Header: http.Header{"Proxy-Authorization": {auth}}, Body: pr, ContentLength: -1})
		if err != nil {
			return nil, err
		}
		if resp.StatusCode != http.StatusOK || resp.ProtoMajor != 2 {
			return nil, fmt.Errorf("%s %s", resp.Proto, resp.Status)
		}
		return &stream{Reader: resp.Body, PipeWriter: pw, body: resp.Body}, nil
	}
}

// stream is an HTTP/2 stream as a connection.
type stream struct {
	io.Reader
	*io.PipeWriter
	body io.Closer
}

func (s *stream) Close() error                     { _ = s.PipeWriter.Close(); return s.body.Close() }
func (s *stream) LocalAddr() net.Addr              { return &net.TCPAddr{} }
func (s *stream) RemoteAddr() net.Addr             { return &net.TCPAddr{} }
func (s *stream) SetDeadline(time.Time) error      { return nil }
func (s *stream) SetReadDeadline(time.Time) error  { return nil }
func (s *stream) SetWriteDeadline(time.Time) error { return nil }
