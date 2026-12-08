package panel

import (
	"context"
	"net/http"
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

	w = f.do("POST", "/api/tokens", map[string]string{"name": "script", "scope": "write"}, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	tok := decodeBody[tokenDTO](t, w).Token
	w = f.do("POST", "/api/clients", map[string]any{"name": "phone"}, viaSSH, noMintyx(),
		withHeader("Authorization", "Bearer "+tok))
	expectStatus(t, w, http.StatusCreated)
}

func TestAllowedHostsAreHostNames(t *testing.T) {
	f := newFixture(t, nil)
	for _, bad := range []string{"https://panel.example", "panel.example:8443", "panel.example/admin", "*", "*.", "a..example", "-a.example"} {
		if _, err := New(Config{Store: f.st, Engine: f.eng, Keys: &fakeKeys{}, AllowedHosts: []string{bad}}); err == nil {
			t.Errorf("AllowedHosts %q was taken", bad)
		}
	}
	for _, good := range []string{"panel.example", "Panel.Example.", "*.example.com", "203.0.113.5", "[2001:db8::1]"} {
		if _, err := New(Config{Store: f.st, Engine: f.eng, Keys: &fakeKeys{}, AllowedHosts: []string{good}}); err != nil {
			t.Errorf("AllowedHosts %q: %v", good, err)
		}
	}
}
