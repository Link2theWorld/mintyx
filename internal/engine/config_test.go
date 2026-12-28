package engine

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"encoding/json"
	"encoding/pem"
	"errors"
	"math/big"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// testPrivateKey is RFC 7748 §6.1 Alice's private key in base64url.
const testPrivateKey = "dwdtCnMYpX08FsFyUbJmRd9ML4frwJkqsXf7pR25LCo"

func realityLine(id int64, port int) model.Line {
	return model.Line{ID: id, Protocol: model.VLESSReality, Port: port, Enabled: true, Reality: &model.RealityParams{
		PrivateKey: testPrivateKey, PublicKey: "unused", ShortIDs: []string{"0123abcd"},
		ServerNames: []string{"www.example.com"}, Target: "www.example.com:443",
	}}
}

func xhttpLine(id int64, port int, sec model.XHTTPSecurity) model.Line {
	p := &model.XHTTPParams{Path: "/x", Domain: "cdn.example.com", Security: sec}
	if sec == model.XHTTPTLS {
		p.CertFile, p.KeyFile = "/etc/ssl/a.crt", "/etc/ssl/a.key"
	}
	return model.Line{ID: id, Protocol: model.VLESSXHTTP, Port: port, Enabled: true, XHTTP: p}
}

func hy2Line(id int64, port int, obfs string) model.Line {
	return model.Line{ID: id, Protocol: model.Hysteria2, Port: port, Enabled: true, Hysteria2: &model.Hysteria2Params{
		Domain: "hy.example.com", CertFile: "/etc/ssl/h.crt", KeyFile: "/etc/ssl/h.key", ObfsPassword: obfs,
	}}
}

func naiveLine(id int64, port, relay int) model.Line {
	return model.Line{ID: id, Protocol: model.Naive, Port: port, Enabled: true, Naive: &model.NaiveParams{
		Domain: "n.example.com", CertFile: "/etc/ssl/n.crt", KeyFile: "/etc/ssl/n.key", RelayPort: relay,
	}}
}

var testClients = []model.Client{
	{ID: 7, Secret: "b831381d-6324-4d53-ad4f-8cda48b30811"},
	{ID: 2, Secret: "2c0d4a2f-7c16-4e41-9a49-8a1b6a0f0b9e"},
	{ID: 3, Secret: "e2b7b8f0-0a37-4f8a-9e5b-1d1d4b3a9f00", Disabled: model.DisabledQuota},
}

type jsonObj = map[string]any

func buildJSON(t *testing.T, lines []model.Line, clients []model.Client) jsonObj {
	t.Helper()
	out, err := BuildConfig(lines, clients, nil, Options{APIPort: 10085})
	if err != nil {
		t.Fatalf("BuildConfig: %v", err)
	}
	var cfg jsonObj
	if err := json.Unmarshal(out, &cfg); err != nil {
		t.Fatalf("output is not JSON: %v", err)
	}
	return cfg
}

// at walks a decoded JSON value by object keys and array indexes.
func at(t *testing.T, v any, path ...any) any {
	t.Helper()
	for _, p := range path {
		switch k := p.(type) {
		case string:
			m, ok := v.(jsonObj)
			if !ok {
				t.Fatalf("at %v: %v is not an object", path, v)
			}
			v, ok = m[k]
			if !ok {
				t.Fatalf("at %v: key %q missing", path, k)
			}
		case int:
			a, ok := v.([]any)
			if !ok || k >= len(a) {
				t.Fatalf("at %v: index %d not in %v", path, k, v)
			}
			v = a[k]
		}
	}
	return v
}

func inboundByTag(t *testing.T, cfg jsonObj, tag string) jsonObj {
	t.Helper()
	for _, in := range at(t, cfg, "inbounds").([]any) {
		if in.(jsonObj)["tag"] == tag {
			return in.(jsonObj)
		}
	}
	t.Fatalf("no inbound tagged %q", tag)
	return nil
}

func assertEqual(t *testing.T, what string, got, want any) {
	t.Helper()
	if !reflect.DeepEqual(got, want) {
		gj, _ := json.Marshal(got)
		wj, _ := json.Marshal(want)
		t.Errorf("%s =\n  %s\nwant\n  %s", what, gj, wj)
	}
}

func TestBuildConfigReality(t *testing.T) {
	cfg := buildJSON(t, []model.Line{realityLine(1, 443)}, testClients)
	in := inboundByTag(t, cfg, "line-1")
	assertEqual(t, "protocol", in["protocol"], "vless")
	assertEqual(t, "port", in["port"], float64(443))
	assertEqual(t, "settings", in["settings"], jsonObj{
		"decryption": "none",
		"clients": []any{
			jsonObj{"id": "2c0d4a2f-7c16-4e41-9a49-8a1b6a0f0b9e", "email": "c2", "flow": "xtls-rprx-vision"},
			jsonObj{"id": "b831381d-6324-4d53-ad4f-8cda48b30811", "email": "c7", "flow": "xtls-rprx-vision"},
		},
	})
	assertEqual(t, "streamSettings", in["streamSettings"], jsonObj{
		"network":  "raw",
		"security": "reality",
		"realitySettings": jsonObj{
			"target":      "www.example.com:443",
			"serverNames": []any{"www.example.com"},
			"privateKey":  testPrivateKey,
			"shortIds":    []any{"0123abcd"},
		},
	})
}

func TestBuildConfigXHTTP(t *testing.T) {
	cfg := buildJSON(t, []model.Line{xhttpLine(4, 8443, model.XHTTPTLS), xhttpLine(5, 8080, model.XHTTPPlain)}, testClients)

	tlsIn := inboundByTag(t, cfg, "line-4")
	assertEqual(t, "tls clients[0]", at(t, tlsIn, "settings", "clients", 0),
		jsonObj{"id": "2c0d4a2f-7c16-4e41-9a49-8a1b6a0f0b9e", "email": "c2"})
	assertEqual(t, "tls streamSettings", tlsIn["streamSettings"], jsonObj{
		"network":       "xhttp",
		"xhttpSettings": jsonObj{"path": "/x", "mode": "auto"},
		"security":      "tls",
		"tlsSettings": jsonObj{
			"serverName":   "cdn.example.com",
			"certificates": []any{jsonObj{"certificateFile": "/etc/ssl/a.crt", "keyFile": "/etc/ssl/a.key"}},
		},
	})

	plainIn := inboundByTag(t, cfg, "line-5")
	assertEqual(t, "plain streamSettings", plainIn["streamSettings"], jsonObj{
		"network":       "xhttp",
		"xhttpSettings": jsonObj{"path": "/x", "mode": "auto"},
		"security":      "none",
	})
}

func TestBuildConfigHysteria2(t *testing.T) {
	cfg := buildJSON(t, []model.Line{hy2Line(9, 443, "obfs-pass"), hy2Line(10, 8443, "")}, testClients)

	in := inboundByTag(t, cfg, "line-9")
	assertEqual(t, "protocol", in["protocol"], "hysteria")
	assertEqual(t, "settings", in["settings"], jsonObj{
		"version": float64(2),
		"users": []any{
			jsonObj{"auth": "2c0d4a2f-7c16-4e41-9a49-8a1b6a0f0b9e", "email": "c2"},
			jsonObj{"auth": "b831381d-6324-4d53-ad4f-8cda48b30811", "email": "c7"},
		},
	})
	assertEqual(t, "streamSettings", in["streamSettings"], jsonObj{
		"network":  "hysteria",
		"security": "tls",
		"tlsSettings": jsonObj{
			"serverName":   "hy.example.com",
			"alpn":         []any{"h3"},
			"certificates": []any{jsonObj{"certificateFile": "/etc/ssl/h.crt", "keyFile": "/etc/ssl/h.key"}},
		},
		"hysteriaSettings": jsonObj{"version": float64(2)},
		"finalmask": jsonObj{"udp": []any{jsonObj{
			"type": "salamander", "settings": jsonObj{"password": "obfs-pass"},
		}}},
	})

	noObfs := at(t, inboundByTag(t, cfg, "line-10"), "streamSettings").(jsonObj)
	if _, ok := noObfs["finalmask"]; ok {
		t.Errorf("finalmask present without an obfs password: %v", noObfs["finalmask"])
	}
}

// Caddy owns a Naive line's port; Xray only takes the tunnels Caddy hands on, over loopback.
func TestBuildConfigNaive(t *testing.T) {
	cfg := buildJSON(t, []model.Line{naiveLine(5, 8443, 20005)}, testClients)
	assertEqual(t, "inbound", inboundByTag(t, cfg, "line-5"), jsonObj{
		"tag":      "line-5",
		"listen":   "127.0.0.1",
		"port":     float64(20005),
		"protocol": "socks",
		"sniffing": jsonObj{"enabled": true, "destOverride": []any{"http", "tls", "quic"}, "routeOnly": true},
		"settings": jsonObj{
			"auth": "password",
			"udp":  false,
			"accounts": []any{
				jsonObj{"user": "c2", "pass": "2c0d4a2f-7c16-4e41-9a49-8a1b6a0f0b9e"},
				jsonObj{"user": "c7", "pass": "b831381d-6324-4d53-ad4f-8cda48b30811"},
			},
		},
	})
}

func TestBuildConfigStatsAPIAndRouting(t *testing.T) {
	cfg := buildJSON(t, []model.Line{realityLine(1, 443)}, testClients)
	assertEqual(t, "api", cfg["api"], jsonObj{"tag": "api", "services": []any{"StatsService"}})
	assertEqual(t, "stats", cfg["stats"], jsonObj{})
	assertEqual(t, "policy", cfg["policy"], jsonObj{"levels": jsonObj{"0": jsonObj{
		"connIdle": float64(180), "statsUserUplink": true, "statsUserDownlink": true,
	}}})
	assertEqual(t, "api inbound", inboundByTag(t, cfg, "api"), jsonObj{
		"tag": "api", "listen": "127.0.0.1", "port": float64(10085),
		"protocol": "tunnel", "settings": jsonObj{"rewriteAddress": "127.0.0.1"},
	})
	assertEqual(t, "rule 0", at(t, cfg, "routing", "rules", 0), jsonObj{"inboundTag": []any{"api"}, "outboundTag": "api"})
	blockRule := at(t, cfg, "routing", "rules", 1).(jsonObj)
	assertEqual(t, "rule 1 outbound", blockRule["outboundTag"], "block")
	// direct will not connect where the rule blocks, whatever name led there.
	assertEqual(t, "outbounds", cfg["outbounds"], []any{
		jsonObj{"tag": "direct", "protocol": "freedom", "settings": refusing(blockRule["ip"].([]any)...)},
		jsonObj{"tag": "block", "protocol": "blackhole"},
	})
	ips := map[any]bool{}
	for _, ip := range blockRule["ip"].([]any) {
		ips[ip] = true
	}
	for _, lan := range []string{"10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "127.0.0.0/8", "169.254.0.0/16", "::1/128", "fc00::/7", "fe80::/10"} {
		if !ips[lan] {
			t.Errorf("private range %s is not blocked", lan)
		}
	}
	assertEqual(t, "log", cfg["log"], jsonObj{"loglevel": "warning"})
}

func TestBuildConfigOmitsDisabledLinesAndClients(t *testing.T) {
	off := realityLine(2, 8443)
	off.Enabled = false
	off.Reality = nil // a disabled line with broken params must not block the build
	cfg := buildJSON(t, []model.Line{realityLine(1, 443), off, hy2Line(3, 443, "")}, testClients)

	var tags []any
	for _, in := range at(t, cfg, "inbounds").([]any) {
		tags = append(tags, in.(jsonObj)["tag"])
	}
	assertEqual(t, "inbound tags", tags, []any{"api", "line-1", "line-3"})
	for _, tag := range []string{"line-1", "line-3"} {
		users := at(t, inboundByTag(t, cfg, tag), "settings").(jsonObj)
		list, _ := users["clients"].([]any)
		if list == nil {
			list = users["users"].([]any)
		}
		var emails []any
		for _, u := range list {
			emails = append(emails, u.(jsonObj)["email"])
		}
		assertEqual(t, tag+" emails (disabled c3 absent, StatsTag on every line)", emails, []any{"c2", "c7"})
	}
}

func TestBuildConfigWithNoClientsEmitsEmptyUserLists(t *testing.T) {
	cfg := buildJSON(t, []model.Line{realityLine(1, 443), hy2Line(2, 443, "")}, nil)
	assertEqual(t, "vless clients", at(t, inboundByTag(t, cfg, "line-1"), "settings", "clients"), []any{})
	assertEqual(t, "hysteria users", at(t, inboundByTag(t, cfg, "line-2"), "settings", "users"), []any{})
}

func TestBuildConfigDeterministic(t *testing.T) {
	lines := []model.Line{hy2Line(3, 443, "x"), realityLine(1, 443), xhttpLine(2, 80, model.XHTTPPlain)}
	a, err := BuildConfig(lines, testClients, nil, Options{APIPort: 10085})
	if err != nil {
		t.Fatal(err)
	}
	reversed := []model.Line{lines[2], lines[1], lines[0]}
	clients := []model.Client{testClients[2], testClients[1], testClients[0]}
	for range 20 {
		b, err := BuildConfig(reversed, clients, nil, Options{APIPort: 10085})
		if err != nil {
			t.Fatal(err)
		}
		if !bytes.Equal(a, b) {
			t.Fatalf("output differs between runs / input orders:\n%s\n---\n%s", a, b)
		}
	}
}

func TestBuildConfigErrors(t *testing.T) {
	mismatch := realityLine(1, 443)
	mismatch.XHTTP = &model.XHTTPParams{Path: "/x", Security: model.XHTTPPlain}
	nilReality := realityLine(1, 443)
	nilReality.Reality = nil
	badShortID := realityLine(1, 443)
	badShortID.Reality.ShortIDs = []string{"XYZ"}
	badKey := realityLine(1, 443)
	badKey.Reality.PrivateKey = "short"
	badTarget := realityLine(1, 443)
	badTarget.Reality.Target = "example.com"
	tlsNoCert := xhttpLine(4, 443, model.XHTTPTLS)
	tlsNoCert.XHTTP.CertFile = ""
	badPath := xhttpLine(4, 443, model.XHTTPPlain)
	badPath.XHTTP.Path = "x"
	hyNoKey := hy2Line(6, 443, "")
	hyNoKey.Hysteria2.KeyFile = ""
	unknown := realityLine(8, 443)
	unknown.Protocol = "trojan"
	naiveNoParams := naiveLine(9, 8443, 20009)
	naiveNoParams.Naive = nil

	cases := []struct {
		name  string
		lines []model.Line
		want  LineError
	}{
		{"reality line with nil params", []model.Line{nilReality}, LineError{1, "Reality", "missing for protocol vless-reality"}},
		{"reality line with xhttp params too", []model.Line{mismatch}, LineError{1, "XHTTP", "set on a vless-reality line"}},
		{"bad short id", []model.Line{badShortID}, LineError{1, "Reality.ShortIDs", `"XYZ" is not 0-16 lowercase hex digits of even length`}},
		{"bad private key", []model.Line{badKey}, LineError{1, "Reality.PrivateKey", "not a base64url X25519 key"}},
		{"target without port", []model.Line{badTarget}, LineError{1, "Reality.Target", `"example.com" is not host:port`}},
		{"xhttp tls without cert", []model.Line{tlsNoCert}, LineError{4, "XHTTP.CertFile", "empty with tls security"}},
		{"xhttp relative path", []model.Line{badPath}, LineError{4, "XHTTP.Path", `"x" must start with /`}},
		{"hysteria2 without key", []model.Line{hyNoKey}, LineError{6, "Hysteria2.KeyFile", "empty"}},
		{"unknown protocol", []model.Line{unknown}, LineError{8, "Protocol", `unknown protocol "trojan"`}},
		{"two tcp lines on one port", []model.Line{realityLine(1, 443), xhttpLine(2, 443, model.XHTTPPlain)}, LineError{2, "Port", "443 is already used by line 1"}},
		{"line on the api port", []model.Line{realityLine(1, 10085)}, LineError{1, "Port", "10085 is already used by the API inbound"}},
		{"port out of range", []model.Line{realityLine(1, 70000)}, LineError{1, "Port", "70000 is not a port number"}},
		{"naive line with nil params", []model.Line{naiveNoParams}, LineError{9, "Naive", "missing for protocol naive"}},
		{"naive relay port missing", []model.Line{naiveLine(9, 8443, 0)}, LineError{9, "Naive.RelayPort", "0 is not a port number"}},
		{"naive relay on a line's port", []model.Line{xhttpLine(2, 20009, model.XHTTPPlain), naiveLine(9, 8443, 20009)}, LineError{9, "Naive.RelayPort", "20009 is already used by line 2"}},
		{"line on a naive relay", []model.Line{naiveLine(2, 8443, 20009), xhttpLine(9, 20009, model.XHTTPPlain)}, LineError{9, "Port", "20009 is already used by line 2's relay"}},
		{"naive relay on the api port", []model.Line{naiveLine(9, 8443, 10085)}, LineError{9, "Naive.RelayPort", "10085 is already used by the API inbound"}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := BuildConfig(tc.lines, testClients, nil, Options{APIPort: 10085})
			var le *LineError
			if !errors.As(err, &le) {
				t.Fatalf("err = %v, want *LineError", err)
			}
			if *le != tc.want {
				t.Errorf("err = %+v, want %+v", *le, tc.want)
			}
		})
	}
}

func TestBuildConfigClientAndOptionErrors(t *testing.T) {
	_, err := BuildConfig(nil, []model.Client{{ID: 5}}, nil, Options{APIPort: 10085})
	var ce *ClientError
	if !errors.As(err, &ce) || *ce != (ClientError{5, "Secret", "empty"}) {
		t.Errorf("empty secret: err = %v, want ClientError for client 5", err)
	}
	_, err = BuildConfig(nil, nil, nil, Options{})
	var oe *OptionsError
	if !errors.As(err, &oe) || oe.Field != "APIPort" {
		t.Errorf("zero api port: err = %v, want OptionsError on APIPort", err)
	}
	_, err = BuildConfig(nil, nil, nil, Options{APIPort: 1, LogLevel: "loud"})
	if !errors.As(err, &oe) || oe.Field != "LogLevel" {
		t.Errorf("bad log level: err = %v, want OptionsError on LogLevel", err)
	}
	_, err = BuildConfig(nil, nil, nil, Options{APIPort: 1, ConnIdle: -1})
	if !errors.As(err, &oe) || oe.Field != "ConnIdle" {
		t.Errorf("negative conn idle: err = %v, want OptionsError on ConnIdle", err)
	}
}

func TestBuildConfigConnIdle(t *testing.T) {
	out, err := BuildConfig(nil, nil, nil, Options{APIPort: 10085, ConnIdle: 600})
	if err != nil {
		t.Fatal(err)
	}
	var cfg jsonObj
	if err := json.Unmarshal(out, &cfg); err != nil {
		t.Fatal(err)
	}
	level := at(t, cfg, "policy", "levels", "0").(jsonObj)
	if level["connIdle"] != float64(600) {
		t.Errorf("connIdle = %v, want 600 from Options", level["connIdle"])
	}
}

// TestBuildConfigValidatesWithRealXray needs a real binary: XRAY_BIN=/path/to/xray go test ./internal/engine/
func TestBuildConfigValidatesWithRealXray(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	certFile, keyFile := writeSelfSignedCert(t)
	priv, _, err := NewRealityKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	reality := realityLine(1, 24431)
	reality.Reality.PrivateKey = priv
	reality.Reality.ShortIDs = []string{NewShortID()}
	xtls := xhttpLine(2, 24432, model.XHTTPTLS)
	xtls.XHTTP.CertFile, xtls.XHTTP.KeyFile = certFile, keyFile
	hy := hy2Line(3, 24433, NewPassword())
	hy.Hysteria2.CertFile, hy.Hysteria2.KeyFile = certFile, keyFile
	xtls.Listen, hy.Listen = "127.0.0.1", "::1"
	lines := []model.Line{reality, xtls, xhttpLine(4, 24434, model.XHTTPPlain), hy, naiveLine(5, 24435, 24436),
		forwardLine(6, 24437, model.TCP, "203.0.113.0/24", "2001:db8::1"), forwardLine(7, 24438, model.UDP)}
	clients := []model.Client{{ID: 1, Secret: NewUUID()}, {ID: 2, Secret: NewUUID(), LineIDs: []int64{1, 3}}}

	cfg, err := BuildConfig(lines, clients, nil, Options{APIPort: 24430, ConnIdle: 600, Handshake: 8})
	if err != nil {
		t.Fatal(err)
	}
	if err := Validate(context.Background(), bin, nil, cfg); err != nil {
		t.Fatalf("xray rejected the generated config: %v\n%s", err, cfg)
	}
	if err := Validate(context.Background(), bin, nil, []byte(`{"inbounds":[{"protocol":"nope"}]}`)); err == nil {
		t.Error("xray accepted an unknown protocol; Validate is not reporting failures")
	}
	if v, err := Version(context.Background(), bin); err != nil || v.Number == "" {
		t.Errorf("Version = %q, %v", v, err)
	}
}

func writeSelfSignedCert(t *testing.T) (certFile, keyFile string) {
	t.Helper()
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	tmpl := &x509.Certificate{
		SerialNumber: big.NewInt(1),
		DNSNames:     []string{"hy.example.com", "cdn.example.com"},
		NotBefore:    time.Now().Add(-time.Hour),
		NotAfter:     time.Now().Add(time.Hour),
	}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, tmpl, &key.PublicKey, key)
	if err != nil {
		t.Fatal(err)
	}
	keyDER, err := x509.MarshalPKCS8PrivateKey(key)
	if err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	certFile, keyFile = filepath.Join(dir, "cert.pem"), filepath.Join(dir, "key.pem")
	if err := os.WriteFile(certFile, pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der}), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(keyFile, pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: keyDER}), 0o600); err != nil {
		t.Fatal(err)
	}
	return certFile, keyFile
}

func TestRealityListsAndSeparateHysteriaPasswords(t *testing.T) {
	line := realityLine(1, 443)
	line.Reality.ShortIDs = []string{"", "0a1b", "6ba85179e30d4fc2"}
	line.Reality.ServerNames = []string{"www.example.com", "cdn.example.com"}
	clients := []model.Client{testClients[0], {ID: 2, Secret: testClients[1].Secret, HY2Secret: "own-hy2"}}
	cfg := buildJSON(t, []model.Line{line, hy2Line(2, 8443, "")}, clients)

	rs := at(t, inboundByTag(t, cfg, "line-1"), "streamSettings", "realitySettings").(jsonObj)
	assertEqual(t, "serverNames", rs["serverNames"], []any{"www.example.com", "cdn.example.com"})
	assertEqual(t, "shortIds", rs["shortIds"], []any{"", "0a1b", "6ba85179e30d4fc2"})
	// VLESS still takes the UUID; Hysteria2 takes the visitor's own password when it has one.
	assertEqual(t, "vless users", at(t, inboundByTag(t, cfg, "line-1"), "settings", "clients", 0, "id"), testClients[1].Secret)
	assertEqual(t, "hysteria users", at(t, inboundByTag(t, cfg, "line-2"), "settings", "users"), []any{
		jsonObj{"auth": "own-hy2", "email": "c2"},
		jsonObj{"auth": testClients[0].Secret, "email": "c7"},
	})

	// Hysteria2 tells visitors apart by password alone.
	clients[1].HY2Secret = testClients[0].Secret
	var ce *ClientError
	if _, err := BuildConfig([]model.Line{hy2Line(2, 8443, "")}, clients, nil, Options{APIPort: 10085}); !errors.As(err, &ce) || ce.Field != "HY2Secret" {
		t.Errorf("shared hysteria2 password: %v", err)
	}
	line.Reality.ServerNames = nil
	if _, err := BuildConfig([]model.Line{line}, clients[:1], nil, Options{APIPort: 10085}); err == nil {
		t.Error("a REALITY line without server names was accepted")
	}
}

func TestVisitorsKeptToSomeLinesAndListenAddress(t *testing.T) {
	public, customer := realityLine(1, 443), realityLine(2, 8443)
	customer.Listen = "192.0.2.10"
	hy := hy2Line(3, 443, "")
	hy.Listen = "2001:db8::10"
	nv := naiveLine(4, 9443, 20001)
	nv.Listen = "192.0.2.10"
	clients := []model.Client{
		{ID: 1, Secret: "b831381d-6324-4d53-ad4f-8cda48b30811"},
		{ID: 2, Secret: "2c0d4a2f-7c16-4e41-9a49-8a1b6a0f0b9e", LineIDs: []int64{2, 3}},
		// Its lines were all deleted: it is on none, not on every one.
		{ID: 3, Secret: "e2b7b8f0-0a37-4f8a-9e5b-1d1d4b3a9f00", LineIDs: []int64{}},
	}
	cfg := buildJSON(t, []model.Line{public, customer, hy, nv}, clients)
	emails := func(in jsonObj, list string) []string {
		var out []string
		for _, u := range at(t, in, "settings", list).([]any) {
			key := "email"
			if list == "accounts" {
				key = "user"
			}
			out = append(out, u.(jsonObj)[key].(string))
		}
		return out
	}
	assertEqual(t, "public REALITY clients", emails(inboundByTag(t, cfg, InboundTag(1)), "clients"), []string{"c1"})
	assertEqual(t, "customer REALITY clients", emails(inboundByTag(t, cfg, InboundTag(2)), "clients"), []string{"c1", "c2"})
	assertEqual(t, "Hysteria2 users", emails(inboundByTag(t, cfg, InboundTag(3)), "users"), []string{"c1", "c2"})
	assertEqual(t, "Naive relay accounts", emails(inboundByTag(t, cfg, InboundTag(4)), "accounts"), []string{"c1"})

	if _, ok := inboundByTag(t, cfg, InboundTag(1))["listen"]; ok {
		t.Error("a line without a listen address got one")
	}
	assertEqual(t, "customer listen", inboundByTag(t, cfg, InboundTag(2))["listen"], "192.0.2.10")
	assertEqual(t, "Hysteria2 listen", inboundByTag(t, cfg, InboundTag(3))["listen"], "2001:db8::10")
	// Caddy owns a Naive line's public port; Xray's relay behind it stays on loopback.
	assertEqual(t, "Naive relay listen", inboundByTag(t, cfg, InboundTag(4))["listen"], "127.0.0.1")

	for _, bad := range []string{"localhost", "192.0.2.10:443", "fe80::1%eth0", "2001:DB8::10"} {
		l := realityLine(5, 2053)
		l.Listen = bad
		var le *LineError
		if _, err := BuildConfig([]model.Line{l}, clients, nil, Options{APIPort: 10085}); !errors.As(err, &le) || le.Field != "Listen" {
			t.Errorf("listen %q: err = %v, want a Listen LineError", bad, err)
		}
	}
}

func TestBuildConfigHandshake(t *testing.T) {
	for _, tc := range []struct {
		handshake int
		want      any
	}{{0, nil}, {8, float64(8)}} {
		out, err := BuildConfig(nil, nil, nil, Options{APIPort: 10085, Handshake: tc.handshake})
		if err != nil {
			t.Fatal(err)
		}
		var cfg jsonObj
		if err := json.Unmarshal(out, &cfg); err != nil {
			t.Fatal(err)
		}
		// 0 leaves the key out, so Xray keeps its own default.
		if got := at(t, cfg, "policy", "levels", "0").(jsonObj)["handshake"]; got != tc.want {
			t.Errorf("handshake %d: config has %v, want %v", tc.handshake, got, tc.want)
		}
	}
	_, err := BuildConfig(nil, nil, nil, Options{APIPort: 1, Handshake: -1})
	var oe *OptionsError
	if !errors.As(err, &oe) || oe.Field != "Handshake" {
		t.Errorf("negative handshake: err = %v, want OptionsError on Handshake", err)
	}
}

// refusing is the settings of a freedom outbound that will not connect to ips, as decoded JSON.
func refusing[S any](ips ...S) jsonObj {
	list := make([]any, len(ips))
	for i, ip := range ips {
		list[i] = ip
	}
	return jsonObj{"finalRules": []any{jsonObj{"action": "block", "ip": list}}}
}

func forwardLine(id int64, port int, network model.Network, sources ...string) model.Line {
	return model.Line{ID: id, Protocol: model.Forward, Port: port, Enabled: true, Forward: &model.ForwardParams{
		Host: "198.51.100.7", Port: 3389, Network: network, Sources: sources,
	}}
}

func TestBuildConfigForward(t *testing.T) {
	open := forwardLine(2, 443, model.UDP)
	open.Listen = "192.0.2.10"
	kept := forwardLine(3, 13389, model.TCP, "203.0.113.0/24", "2001:db8::1")
	cfg := buildJSON(t, []model.Line{realityLine(1, 443), open, kept}, testClients)

	// REALITY holds 443/tcp; a UDP forward on 443 is no clash.
	assertEqual(t, "open inbound", inboundByTag(t, cfg, "line-2"), jsonObj{
		"tag": "line-2", "port": float64(443), "listen": "192.0.2.10", "protocol": "tunnel",
		"settings": jsonObj{"rewriteAddress": "198.51.100.7", "rewritePort": float64(3389), "allowedNetwork": "udp"},
	})
	assertEqual(t, "kept inbound", inboundByTag(t, cfg, "line-3")["settings"],
		jsonObj{"rewriteAddress": "198.51.100.7", "rewritePort": float64(3389), "allowedNetwork": "tcp"})

	// Forward lines go straight out, ahead of the private-address block: the target may be on
	// the server's own network. Only the sources a line lets in get through.
	rules := at(t, cfg, "routing", "rules").([]any)
	assertEqual(t, "forward rules", rules[1:4], []any{
		jsonObj{"inboundTag": []any{"line-2"}, "outboundTag": "forward"},
		jsonObj{"inboundTag": []any{"line-3"}, "source": []any{"203.0.113.0/24", "2001:db8::1"}, "outboundTag": "forward"},
		jsonObj{"inboundTag": []any{"line-3"}, "outboundTag": "block"},
	})
	assertEqual(t, "then private block", rules[4].(jsonObj)["outboundTag"], "block")
	if _, ok := rules[4].(jsonObj)["ip"]; !ok {
		t.Fatalf("rule 4 = %v, want the private-address block", rules[4])
	}
	// Their own outbound will not connect to this server itself, wherever the target's name
	// leads: what listens on loopback alone must stay there.
	assertEqual(t, "forward outbound", outboundByTag(t, cfg, "forward"), jsonObj{
		"tag": "forward", "protocol": "freedom", "settings": refusing("0.0.0.0/8", "127.0.0.0/8", "::/128", "::1/128"),
	})
	if first := at(t, cfg, "outbounds", 0, "tag"); first != "direct" {
		t.Errorf("first outbound = %v; unmatched traffic goes to the first, which must stay direct", first)
	}

	// A line never routed through an exit stays out of the exit rules too.
	open.ExitID = 9
	out, err := BuildConfig([]model.Line{open}, nil, []model.Exit{ssExit(9, 0)}, Options{APIPort: 10085})
	if err != nil {
		t.Fatal(err)
	}
	if n := strings.Count(string(out), `"line-2"`); n != 2 {
		t.Fatalf("line-2 appears %d times, want its inbound and its one rule:\n%s", n, out)
	}
	// A disabled forward line leaves no rule behind.
	open.Enabled = false
	if cfg := buildJSON(t, []model.Line{open}, nil); len(at(t, cfg, "routing", "rules").([]any)) != 2 {
		t.Fatalf("rules = %v", at(t, cfg, "routing", "rules"))
	}
}

func TestBuildConfigForwardErrors(t *testing.T) {
	noHost := forwardLine(2, 13389, model.TCP)
	noHost.Forward.Host = ""
	badPort := forwardLine(2, 13389, model.TCP)
	badPort.Forward.Port = 0
	badNet := forwardLine(2, 13389, "tcp,udp")
	badSource := forwardLine(2, 13389, model.TCP, "office")
	noParams := forwardLine(2, 13389, model.TCP)
	noParams.Forward = nil
	for _, tc := range []struct {
		name  string
		lines []model.Line
		want  LineError
	}{
		{"no params", []model.Line{noParams}, LineError{2, "Forward", "missing for protocol forward"}},
		{"no target host", []model.Line{noHost}, LineError{2, "Forward.Host", "empty"}},
		{"no target port", []model.Line{badPort}, LineError{2, "Forward.Port", "0 is not a port number"}},
		{"both networks", []model.Line{badNet}, LineError{2, "Forward.Network", `unknown value "tcp,udp"`}},
		{"bad source", []model.Line{badSource}, LineError{2, "Forward.Sources", `"office" is not an address or range`}},
		{"tcp forward on a reality port", []model.Line{realityLine(1, 443), forwardLine(2, 443, model.TCP)}, LineError{2, "Port", "443 is already used by line 1"}},
		{"udp forward on a hysteria2 port", []model.Line{hy2Line(1, 443, ""), forwardLine(2, 443, model.UDP)}, LineError{2, "Port", "443 is already used by line 1"}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			_, err := BuildConfig(tc.lines, testClients, nil, Options{APIPort: 10085})
			var le *LineError
			if !errors.As(err, &le) || *le != tc.want {
				t.Fatalf("err = %v, want %+v", err, tc.want)
			}
		})
	}
}

// A REALITY line may hand what it does not recognise to a Naive line of this server; the target
// follows wherever that line listens.
func TestRealityTargetLine(t *testing.T) {
	front := realityLine(1, 443)
	front.Reality.TargetLineID = 2
	front.Reality.Target = "stale.example.com:443"
	n := naiveLine(2, 18443, 20001)
	cfg := buildJSON(t, []model.Line{front, n}, testClients)
	if got := at(t, inboundByTag(t, cfg, InboundTag(1)), "streamSettings", "realitySettings", "target"); got != "127.0.0.1:18443" {
		t.Fatalf("target = %v, want the Naive line on loopback", got)
	}
	if front.Reality.Target != "stale.example.com:443" {
		t.Fatal("BuildConfig changed the caller's line")
	}
	n.Listen = "10.0.0.5"
	cfg = buildJSON(t, []model.Line{front, n}, testClients)
	if got := at(t, inboundByTag(t, cfg, InboundTag(1)), "streamSettings", "realitySettings", "target"); got != "10.0.0.5:18443" {
		t.Fatalf("target = %v, want the Naive line's own address", got)
	}

	off := naiveLine(2, 18443, 20001)
	off.Enabled = false
	for name, lines := range map[string][]model.Line{
		"missing":   {front},
		"off":       {front, off},
		"not naive": {front, xhttpLine(2, 8443, model.XHTTPPlain)},
	} {
		_, err := BuildConfig(lines, testClients, nil, Options{APIPort: 10085})
		var le *LineError
		if !errors.As(err, &le) || le.LineID != 1 || le.Field != "Reality.TargetLineID" {
			t.Errorf("%s: err = %v, want a LineError on the REALITY line's target", name, err)
		}
	}
}
