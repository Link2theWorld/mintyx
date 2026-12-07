package engine

import (
	"context"
	"encoding/base64"
	"os"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func ssLine(id int64, port int, method string) model.Line {
	key := make([]byte, model.SSKeySize(method))
	for i := range key {
		key[i] = byte(id) + byte(i)
	}
	return model.Line{ID: id, Protocol: model.Shadowsocks, Port: port, Enabled: true,
		Shadowsocks: &model.ShadowsocksParams{Method: method, Key: base64.StdEncoding.EncodeToString(key)}}
}

func socksLine(id int64, port int) model.Line {
	return model.Line{ID: id, Protocol: model.SOCKS, Port: port, Enabled: true, SOCKS: &model.SOCKSParams{}}
}

func TestBuildConfigShadowsocksAndSOCKS(t *testing.T) {
	ss := ssLine(1, 23456, model.SS2022AES128)
	socks := socksLine(2, 23457)
	cfg := buildJSON(t, []model.Line{ss, socks}, testClients)
	c2, c7 := testClients[1], testClients[0]

	in := inboundByTag(t, cfg, "line-1")
	assertEqual(t, "shadowsocks protocol", in["protocol"], "shadowsocks")
	assertEqual(t, "shadowsocks settings", in["settings"], jsonObj{
		"method": model.SS2022AES128, "password": ss.Shadowsocks.Key, "network": "tcp,udp",
		"clients": []any{
			jsonObj{"password": c2.SSKey(model.SS2022AES128), "email": "c2"},
			jsonObj{"password": c7.SSKey(model.SS2022AES128), "email": "c7"},
		},
	})
	if _, ok := in["sniffing"]; !ok {
		t.Error("the shadowsocks inbound does not sniff; rules by domain would miss its traffic")
	}

	in = inboundByTag(t, cfg, "line-2")
	assertEqual(t, "socks protocol", in["protocol"], "socks")
	assertEqual(t, "socks settings", in["settings"], jsonObj{
		"auth": "password", "udp": true,
		"accounts": []any{
			jsonObj{"user": "c2", "pass": c2.SOCKSPassword()},
			jsonObj{"user": "c7", "pass": c7.SOCKSPassword()},
		},
	})
}

func TestServerLineKeysComeFromTheSecret(t *testing.T) {
	a := model.Client{ID: 1, Secret: "b831381d-6324-4d53-ad4f-8cda48b30811"}
	b := model.Client{ID: 2, Secret: "2c0d4a2f-7c16-4e41-9a49-8a1b6a0f0b9e"}
	for method, size := range map[string]int{model.SS2022AES128: 16, model.SS2022AES256: 32} {
		raw, err := base64.StdEncoding.DecodeString(a.SSKey(method))
		if err != nil || len(raw) != size {
			t.Fatalf("SSKey(%s) = %q: %d bytes, err %v; want %d bytes of standard base64", method, a.SSKey(method), len(raw), err, size)
		}
		if a.SSKey(method) == b.SSKey(method) {
			t.Fatalf("two visitors share the key %q", a.SSKey(method))
		}
	}
	if a.SSKey(model.SS2022AES128) != a.SSKey(model.SS2022AES128) {
		t.Fatal("SSKey is not stable")
	}
	if pw := a.SOCKSPassword(); pw == a.Secret || pw == b.SOCKSPassword() || len(pw) != 24 {
		t.Fatalf("SOCKSPassword = %q; want 24 characters of its own, not the secret", pw)
	}
	rotated := a
	rotated.Secret = "e2b7b8f0-0a37-4f8a-9e5b-1d1d4b3a9f00"
	if rotated.SSKey(model.SS2022AES128) == a.SSKey(model.SS2022AES128) || rotated.SOCKSPassword() == a.SOCKSPassword() {
		t.Fatal("a new secret kept the old Shadowsocks key or SOCKS5 password")
	}
}

// A multi-user Shadowsocks 2022 inbound with no users would take the server key alone, which
// every visitor ever given a link has: such a line must not listen at all.
func TestServerLinesWithoutVisitorsDoNotListen(t *testing.T) {
	ss, socks := ssLine(1, 23456, model.SS2022AES128), socksLine(2, 23457)
	cfg := buildJSON(t, []model.Line{ss, socks, realityLine(3, 443)}, nil)
	for _, in := range at(t, cfg, "inbounds").([]any) {
		if tag := in.(jsonObj)["tag"]; tag == "line-1" || tag == "line-2" {
			t.Fatalf("inbound %s exists with no visitors: %v", tag, in)
		}
	}
	inboundByTag(t, cfg, "line-3")

	// A visitor kept to other lines does not count.
	kept := []model.Client{{ID: 5, Secret: "b831381d-6324-4d53-ad4f-8cda48b30811", LineIDs: []int64{3}}}
	cfg = buildJSON(t, []model.Line{ss, realityLine(3, 443)}, kept)
	if n := len(at(t, cfg, "inbounds").([]any)); n != 2 {
		t.Fatalf("%d inbounds, want the API and the REALITY line", n)
	}

	// The line still holds its ports, and broken params are still caught.
	bad := ssLine(1, 23456, "aes-256-gcm")
	if _, err := BuildConfig([]model.Line{bad}, nil, nil, Options{APIPort: 10085}); err == nil {
		t.Fatal("a line with no visitors and an unknown method was accepted")
	}
}

func TestServerLineErrors(t *testing.T) {
	short := ssLine(1, 23456, model.SS2022AES256)
	short.Shadowsocks.Key = base64.StdEncoding.EncodeToString(make([]byte, 16))
	missing := ssLine(1, 23456, model.SS2022AES128)
	missing.Shadowsocks = nil
	both := socksLine(1, 23456)
	both.Shadowsocks = ssLine(1, 23456, model.SS2022AES128).Shadowsocks
	tests := []struct {
		name  string
		lines []model.Line
		want  LineError
	}{
		{"chacha20 takes one key for everyone", []model.Line{ssLine(1, 23456, "2022-blake3-chacha20-poly1305")},
			LineError{1, "Shadowsocks.Method", `"2022-blake3-chacha20-poly1305" is not 2022-blake3-aes-128-gcm or 2022-blake3-aes-256-gcm`}},
		{"key of the wrong size", []model.Line{short}, LineError{1, "Shadowsocks.Key", "not standard base64 of 32 bytes"}},
		{"no params", []model.Line{missing}, LineError{1, "Shadowsocks", "missing for protocol shadowsocks"}},
		{"two params", []model.Line{both}, LineError{1, "Shadowsocks", "set on a socks line"}},
		{"UDP taken by Hysteria2", []model.Line{hy2Line(1, 443, ""), ssLine(2, 443, model.SS2022AES128)},
			LineError{2, "Port", "443/udp is already used by line 1"}},
		{"TCP taken by REALITY", []model.Line{realityLine(1, 443), socksLine(2, 443)},
			LineError{2, "Port", "443/tcp is already used by line 1"}},
		{"Hysteria2 on a SOCKS5 line's UDP", []model.Line{socksLine(1, 8443), hy2Line(2, 8443, "")},
			LineError{2, "Port", "8443 is already used by line 1"}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, err := BuildConfig(tt.lines, testClients, nil, Options{APIPort: 10085})
			le, ok := err.(*LineError)
			if !ok || *le != tt.want {
				t.Fatalf("err = %v, want %+v", err, tt.want)
			}
		})
	}
}

func TestServerLinesValidateWithRealXray(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	lines := []model.Line{ssLine(1, 24451, model.SS2022AES128), ssLine(2, 24452, model.SS2022AES256), socksLine(3, 24453)}
	lines[2].Listen = "127.0.0.1"
	clients := []model.Client{{ID: 1, Secret: NewUUID()}, {ID: 2, Secret: NewUUID()}}
	cfg, err := BuildConfig(lines, clients, nil, Options{APIPort: 24450})
	if err != nil {
		t.Fatal(err)
	}
	if err := Validate(context.Background(), bin, nil, cfg); err != nil {
		t.Fatalf("xray rejected the generated config: %v\n%s", err, cfg)
	}
}
