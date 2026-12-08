package panel

import (
	"bufio"
	"bytes"
	"context"
	"net/http"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/certfile"
)

// Browsers may change things through the panel only under the names that lead to it.
func TestBrowsersOnlyUnderNamesThatLeadHere(t *testing.T) {
	dir := t.TempDir()
	writeCertPair(t, dir, "cert.example")
	cert, err := certfile.New(dir+"/cert.pem", dir+"/key.pem")
	if err != nil {
		t.Fatal(err)
	}
	f := newFixture(t, func(c *Config) {
		c.AllowedHosts = append(c.AllowedHosts, "Panel.Proxy.Example", "*.wild.example")
		c.TLS = cert
	})
	ctx := context.Background()
	if err := f.st.SetSetting(ctx, settingPublicHost, "VPS.example"); err != nil {
		t.Fatal(err)
	}
	if err := f.st.SetSetting(ctx, settingSubBaseURL, "https://sub.example/s"); err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct {
		host string
		want bool
	}{
		{"127.0.0.1:8088", true},
		{"127.0.0.1:41234", true},
		{"[::1]:8088", true},
		{"localhost:9000", true},
		{"LocalHost:9000", true},
		{"203.0.113.5:8088", true},
		{"[2001:db8::7]:8088", true},
		{"panel.proxy.example", true},
		{"a.wild.example", true},
		{"cert.example", true},
		{"vps.example:8088", true},
		{"vps.example.:8088", true},
		{"sub.example", true},

		{"rebind.attacker.example:8088", false},
		{"127.0.0.1.nip.io:8088", false},
		{"localhost.attacker.example:8088", false},
		{"vps.example.attacker.example", false},
		{"sub.example.attacker.example", false},
		{"wild.example", false},
		{"b.a.wild.example", false},
		{"proxy.example", false},
	} {
		t.Run(tc.host, func(t *testing.T) {
			w := f.do("POST", "/api/logout", nil, func(r *http.Request) {
				r.Host = tc.host
				r.Header.Set("Origin", "http://"+tc.host)
			})
			if tc.want {
				expectStatus(t, w, http.StatusNoContent)
				return
			}
			expectError(t, w, http.StatusForbidden, codeForbidden, "host")
		})
	}
	// Reads are not asked: a page reading under its own name sees no more than anyone may.
	w := f.do("GET", "/api/session", nil, rebound)
	expectStatus(t, w, http.StatusOK)
}

// Programs other than browsers send no Origin, and no page can make a browser leave it out of
// a change. Myntra and the deployer reach the panel through SSH under the server's own name,
// which need not be one the panel knows.
func TestProgramsReachThePanelUnderAnyName(t *testing.T) {
	f := newFixture(t, nil)
	c := f.setup()
	viaSSH := func(r *http.Request) {
		r.Host = "server.elsewhere.example:8088"
		r.RemoteAddr = "127.0.0.1:50126"
	}
	w := f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}, viaSSH)
	expectStatus(t, w, http.StatusNoContent)

	w = f.do("POST", "/api/tokens", map[string]string{"name": "script", "scope": "write", "password": testPassword}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	tok := decodeBody[tokenDTO](t, w).Token
	w = f.do("POST", "/api/clients", map[string]any{"name": "phone"}, viaSSH, noMintyx(),
		withHeader("Authorization", "Bearer "+tok))
	expectStatus(t, w, http.StatusCreated)
}

func TestAllowedHostsAreHostNames(t *testing.T) {
	f := newFixture(t, nil)
	for _, bad := range []string{"https://panel.example", "panel.example:8443", "panel.example/admin", "*", "*.", "a..example", "-a.example",
		strings.Repeat("ü", 64) + ".example"} {
		if _, err := New(Config{Store: f.st, Engine: f.eng, Keys: &fakeKeys{}, AllowedHosts: []string{bad}}); err == nil {
			t.Errorf("AllowedHosts %q was taken", bad)
		}
	}
	for _, good := range []string{"panel.example", "Panel.Example.", "*.example.com", "203.0.113.5", "[2001:db8::1]", "Bücher.example", "*.例え.テスト"} {
		if _, err := New(Config{Store: f.st, Engine: f.eng, Keys: &fakeKeys{}, AllowedHosts: []string{good}}); err != nil {
			t.Errorf("AllowedHosts %q: %v", good, err)
		}
	}
}

// The settings may hold an internationalised name as it was typed, in Unicode, while browsers
// send its ASCII form in Host and Origin.
func TestBrowsersUnderAnInternationalisedName(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.AllowedHosts = append(c.AllowedHosts, "*.例え.テスト") })
	f.setup()
	ctx := context.Background()
	if err := f.st.SetSetting(ctx, settingSubBaseURL, "https://bücher.example/sub"); err != nil {
		t.Fatal(err)
	}
	if err := f.st.SetSetting(ctx, settingPublicHost, "ÜBER.example"); err != nil {
		t.Fatal(err)
	}
	under := func(host string) func(*http.Request) {
		return func(r *http.Request) {
			r.Host = host
			r.Header.Set("Origin", "http://"+host)
		}
	}
	w := f.do("POST", "/api/login", map[string]string{"username": testUser, "password": testPassword}, under("xn--bcher-kva.example"))
	expectStatus(t, w, http.StatusNoContent)

	for host, want := range map[string]bool{
		wireHost(t, "über.example"):           true,
		"a." + wireHost(t, "例え.テスト"):          true,
		"xn--bcher-kva.example.attacker.test": false,
		wireHost(t, "bucher.example"):         false,
		wireHost(t, "bücher.test"):            false,
	} {
		w := f.do("POST", "/api/logout", nil, under(host))
		if want {
			expectStatus(t, w, http.StatusNoContent)
		} else {
			expectError(t, w, http.StatusForbidden, codeForbidden, "host")
		}
	}
}

func TestHostNamesCompareAsBrowsersSendThem(t *testing.T) {
	for in, want := range map[string]string{
		"Example.COM.":          "example.com",
		"[2001:DB8::1]":         "2001:db8::1",
		"bücher.example":        "xn--bcher-kva.example",
		" Bücher.Example. ":     "xn--bcher-kva.example",
		"www.BÜCHER.example":    "www.xn--bcher-kva.example",
		"*.bücher.example":      "*.xn--bcher-kva.example",
		"例え。テスト":                "xn--r8jz45g.xn--zckzah",
		"xn--bcher-kva.example": "xn--bcher-kva.example",
		// RFC 3492, section 7.1, sample B.
		"他们为什么不说中文.example": "xn--ihqwcrb4cv8a8dqg056pqjye.example",
	} {
		if got := normalHost(in); got != want {
			t.Errorf("normalHost(%q) = %q, want %q", in, got, want)
		}
	}
	// net/http converts a name to ASCII as browsers do when it writes the Host header.
	for _, name := range []string{
		"münchen.de", "faß.de", "☃.net", "пример.рф", "ελληνικά.gr", "3年b組金八先生.example",
		"ü.example", "aü.example", "üa.example", "a-ü-b.example", "ąęćśżź.pl", "😀.example",
	} {
		if got, want := normalHost(name), wireHost(t, name); got != want {
			t.Errorf("normalHost(%q) = %q, net/http sends %q", name, got, want)
		}
	}
	if got := normalHost(strings.Repeat("ü", 64) + ".example"); isASCII(got) {
		t.Errorf("a label too long for DNS became %q", got)
	}
}

// wireHost is host as net/http writes it into a request.
func wireHost(t *testing.T, host string) string {
	t.Helper()
	req, err := http.NewRequest(http.MethodGet, "http://placeholder.example/", nil)
	if err != nil {
		t.Fatal(err)
	}
	req.Host = host
	var buf bytes.Buffer
	if err := req.Write(&buf); err != nil {
		t.Fatal(err)
	}
	sent, err := http.ReadRequest(bufio.NewReader(&buf))
	if err != nil {
		t.Fatal(err)
	}
	return sent.Host
}
