package share

import (
	"encoding/base64"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/exitlink"
	"github.com/Link2theWorld/mintyx/internal/model"
)

// ssKey is 16 bytes whose base64 has "+", "/" and "=", which the link must percent-encode.
var ssKey = base64.StdEncoding.EncodeToString([]byte{0xfb, 0xff, 0xbf, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12})

func ssLine() model.Line {
	return model.Line{ID: 5, Name: "to relays", Protocol: model.Shadowsocks, Port: 23456, Enabled: true,
		Shadowsocks: &model.ShadowsocksParams{Method: model.SS2022AES128, Key: ssKey}}
}

func socksLine() model.Line {
	return model.Line{ID: 6, Name: "socks", Protocol: model.SOCKS, Port: 23457, Enabled: true, SOCKS: &model.SOCKSParams{}}
}

// The links are what an admin pastes into another server's exit: the exit parser must read back
// exactly the keys and password the line's inbound takes.
func TestServerLineLinksReadBackAsExits(t *testing.T) {
	c := testClient()
	link, err := Link(ssLine(), c, "203.0.113.7")
	if err != nil {
		t.Fatal(err)
	}
	password := ssKey + ":" + c.SSKey(model.SS2022AES128)
	want := "ss://2022-blake3-aes-128-gcm:" + escape(password) + "@203.0.113.7:23456#to%20relays"
	if link != want {
		t.Fatalf("link =\n  %s\nwant\n  %s", link, want)
	}
	if strings.ContainsAny(strings.TrimPrefix(link, "ss://"), "+/=") {
		t.Fatalf("link %s carries base64 punctuation unescaped", link)
	}
	p, name, err := exitlink.Parse(link)
	if err != nil {
		t.Fatalf("exitlink.Parse: %v", err)
	}
	if p.Protocol != model.ExitShadowsocks || p.Method != model.SS2022AES128 || p.Secret != password ||
		p.Host != "203.0.113.7" || p.Port != 23456 || name != "to relays" {
		t.Fatalf("parsed %+v, name %q", p, name)
	}

	link, err = Link(socksLine(), c, "2001:db8::7")
	if err != nil {
		t.Fatal(err)
	}
	if want := "socks5://c7:" + c.SOCKSPassword() + "@[2001:db8::7]:23457#socks"; link != want {
		t.Fatalf("link = %s, want %s", link, want)
	}
	p, _, err = exitlink.Parse(link)
	if err != nil {
		t.Fatalf("exitlink.Parse: %v", err)
	}
	if p.Protocol != model.ExitSOCKS || p.Username != "c7" || p.Secret != c.SOCKSPassword() || p.Host != "2001:db8::7" {
		t.Fatalf("parsed %+v", p)
	}

	bad := ssLine()
	bad.Shadowsocks.Method = "aes-256-gcm"
	if _, err := Link(bad, c, "203.0.113.7"); err == nil {
		t.Fatal("a line with a method it cannot use got a link")
	}
}

// Lines for other servers stay out of every subscription format, and each format says why.
func TestServerLinesStayOutOfSubscriptions(t *testing.T) {
	lines := []model.Line{realityLine(), ssLine(), socksLine()}
	for _, format := range []Format{FormatLinks, FormatMihomo, FormatMyntra} {
		body, _, err := Render(format, lines, nil, testClient(), "203.0.113.7")
		if err != nil {
			t.Fatalf("%s: %v", format, err)
		}
		text := string(body)
		if raw, err := base64.StdEncoding.DecodeString(text); err == nil {
			text = string(raw)
		}
		if !strings.Contains(text, "Tokyo") || strings.Contains(text, "23456") || strings.Contains(text, "23457") {
			t.Fatalf("%s subscription =\n%s\nwant the REALITY line only", format, text)
		}
		om := Omitted(format, lines, "203.0.113.7")
		if len(om) != 2 || om[0].LineID != 5 || om[1].LineID != 6 || !strings.Contains(om[0].Reason, "exit") {
			t.Fatalf("%s omitted = %+v", format, om)
		}
	}
}
