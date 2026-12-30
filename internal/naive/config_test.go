package naive

import (
	"encoding/base64"
	"encoding/json"
	"errors"
	"net/url"
	"slices"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func line(id int64, port, relay int) model.Line {
	return model.Line{ID: id, Name: "n", Protocol: model.Naive, Port: port, Enabled: true,
		Naive: &model.NaiveParams{Domain: "n.example.com", CertFile: "/c.pem", KeyFile: "/k.pem", RelayPort: relay}}
}

var (
	alice = model.Client{ID: 1, Name: "alice", Secret: "a-secret"}
	bob   = model.Client{ID: 2, Name: "bob", Secret: "p@ss:word/?"}
	gone  = model.Client{ID: 3, Name: "gone", Secret: "x", Disabled: model.DisabledQuota}
)

type config struct {
	Admin struct {
		Disabled bool   `json:"disabled"`
		Listen   string `json:"listen"`
		Config   struct {
			Persist bool `json:"persist"`
		} `json:"config"`
	} `json:"admin"`
	Storage struct {
		Module string `json:"module"`
		Root   string `json:"root"`
	} `json:"storage"`
	Apps struct {
		HTTP struct {
			Servers map[string]struct {
				Listen         []string `json:"listen"`
				Protocols      []string `json:"protocols"`
				AutomaticHTTPS struct {
					Disable bool `json:"disable"`
				} `json:"automatic_https"`
				TLSConnectionPolicies []struct {
					CertificateSelection struct {
						AnyTag []string `json:"any_tag"`
					} `json:"certificate_selection"`
				} `json:"tls_connection_policies"`
				Routes []struct {
					Match  []map[string][]string `json:"match"`
					Handle []map[string]any      `json:"handle"`
				} `json:"routes"`
			} `json:"servers"`
		} `json:"http"`
		TLS struct {
			Certificates struct {
				LoadFiles []struct {
					Certificate string   `json:"certificate"`
					Key         string   `json:"key"`
					Tags        []string `json:"tags"`
				} `json:"load_files"`
			} `json:"certificates"`
		} `json:"tls"`
	} `json:"apps"`
}

func build(t *testing.T, lines []model.Line, clients []model.Client) config {
	t.Helper()
	raw, err := BuildConfig(lines, clients, Options{StorageDir: "/var/lib/mintyx/caddy"})
	if err != nil {
		t.Fatalf("BuildConfig: %v", err)
	}
	var c config
	if err := json.Unmarshal(raw, &c); err != nil {
		t.Fatal(err)
	}
	return c
}

func TestBuildConfigChainsOneProxyPerVisitor(t *testing.T) {
	off := line(9, 9443, 20009)
	off.Enabled = false
	other := model.Line{ID: 4, Protocol: model.VLESSReality, Port: 443, Enabled: true}
	c := build(t, []model.Line{line(5, 8443, 20005), off, other}, []model.Client{bob, gone, alice})

	if !c.Admin.Disabled || c.Admin.Config.Persist {
		t.Errorf("admin = %+v, want disabled and not persisting", c.Admin)
	}
	if c.Storage.Module != "file_system" || c.Storage.Root != "/var/lib/mintyx/caddy" {
		t.Errorf("storage = %+v", c.Storage)
	}
	if len(c.Apps.HTTP.Servers) != 1 {
		t.Fatalf("servers = %v, want only the enabled Naive line", c.Apps.HTTP.Servers)
	}
	srv, ok := c.Apps.HTTP.Servers["line-5"]
	if !ok {
		t.Fatalf("no server line-5: %v", c.Apps.HTTP.Servers)
	}
	if strings.Join(srv.Listen, ",") != ":8443" || strings.Join(srv.Protocols, ",") != "h1,h2" || !srv.AutomaticHTTPS.Disable {
		t.Errorf("server = %+v", srv)
	}
	if len(srv.TLSConnectionPolicies) != 1 || strings.Join(srv.TLSConnectionPolicies[0].CertificateSelection.AnyTag, ",") != "line-5" {
		t.Errorf("TLS policies = %+v", srv.TLSConnectionPolicies)
	}
	certs := c.Apps.TLS.Certificates.LoadFiles
	if len(certs) != 1 || certs[0].Certificate != "/c.pem" || certs[0].Key != "/k.pem" || strings.Join(certs[0].Tags, ",") != "line-5" {
		t.Errorf("certificates = %+v", certs)
	}

	if len(srv.Routes) != 1 || len(srv.Routes[0].Handle) != 2 {
		t.Fatalf("routes = %+v, want one route with a handler for each enabled visitor", srv.Routes)
	}
	// Any other method would send the relay's credentials on to the destination.
	if m := srv.Routes[0].Match; len(m) != 1 || len(m[0]) != 1 || strings.Join(m[0]["method"], ",") != "CONNECT" {
		t.Errorf("proxy route matches %v, want CONNECT only", m)
	}
	for i, want := range []model.Client{alice, bob} {
		h := srv.Routes[0].Handle[i]
		if h["handler"] != "forward_proxy" || h["hide_ip"] != true || h["hide_via"] != true {
			t.Errorf("handler %d = %v", i, h)
		}
		if pr, ok := h["probe_resistance"].(map[string]any); !ok || len(pr) != 0 {
			t.Errorf("handler %d probe_resistance = %v, want on with no secret domain", i, h["probe_resistance"])
		}
		creds := h["auth_credentials"].([]any)
		outer, _ := base64.StdEncoding.DecodeString(creds[0].(string))
		inner, _ := base64.StdEncoding.DecodeString(string(outer))
		if len(creds) != 1 || string(inner) != want.StatsTag()+":"+want.Secret {
			t.Errorf("handler %d credentials = %q, want %s's", i, inner, want.Name)
		}
		up, err := url.Parse(h["upstream"].(string))
		pass, _ := up.User.Password()
		if err != nil || up.Scheme != "socks5" || up.Host != "127.0.0.1:20005" || up.User.Username() != want.StatsTag() || pass != want.Secret {
			t.Errorf("handler %d upstream = %v (%v)", i, h["upstream"], err)
		}
	}
}

func TestBuildConfigListenAddressAndVisitorsKeptToLines(t *testing.T) {
	v4, v6 := line(5, 8443, 20005), line(6, 9443, 20006)
	v4.Listen, v6.Listen = "192.0.2.10", "2001:db8::10"
	kept := bob
	kept.LineIDs = []int64{6}
	c := build(t, []model.Line{v4, v6}, []model.Client{alice, kept})
	for name, want := range map[string]string{"line-5": "192.0.2.10:8443", "line-6": "[2001:db8::10]:9443"} {
		if got := strings.Join(c.Apps.HTTP.Servers[name].Listen, ","); got != want {
			t.Errorf("%s listens on %q, want %q", name, got, want)
		}
	}
	if n := len(c.Apps.HTTP.Servers["line-5"].Routes[0].Handle); n != 1 {
		t.Errorf("line-5 has %d visitors, want alice only", n)
	}
	if n := len(c.Apps.HTTP.Servers["line-6"].Routes[0].Handle); n != 2 {
		t.Errorf("line-6 has %d visitors, want alice and bob", n)
	}
}

func TestBuildConfigCoverSite(t *testing.T) {
	l := line(5, 8443, 20005)
	l.Naive.Cover = "https://www.example.org"
	c := build(t, []model.Line{l}, []model.Client{alice})
	routes := c.Apps.HTTP.Servers["line-5"].Routes
	if len(routes) != 2 || len(routes[0].Handle) != 1 || len(routes[1].Match) != 0 || len(routes[1].Handle) != 2 {
		t.Fatalf("routes = %+v, want the visitor's CONNECT route, then the cover site for everything", routes)
	}
	got, _ := json.Marshal(routes[1].Handle[1])
	want := `{"handler":"reverse_proxy","headers":{"request":{"set":{"Host":["www.example.org"]}}},"transport":{"protocol":"http","tls":{"server_name":"www.example.org"}},"upstreams":[{"dial":"www.example.org:443"}]}`
	if string(got) != want {
		t.Errorf("cover handler = %s\nwant %s", got, want)
	}

	// In front of it, deferred so it sees the cover's headers and reverse_proxy's own Via.
	var headers struct {
		Handler  string `json:"handler"`
		Response struct {
			Deferred bool                `json:"deferred"`
			Set      map[string][]string `json:"set"`
			Delete   []string            `json:"delete"`
		} `json:"response"`
	}
	raw, _ := json.Marshal(routes[1].Handle[0])
	if err := json.Unmarshal(raw, &headers); err != nil {
		t.Fatal(err)
	}
	if headers.Handler != "headers" || !headers.Response.Deferred {
		t.Fatalf("handler in front of the cover = %s, want a deferred headers handler", raw)
	}
	if s := headers.Response.Set["Server"]; len(s) != 1 || s[0] != "Caddy" {
		t.Errorf("Server set to %q, want Caddy, what Caddy answers with when there is no cover", s)
	}
	for _, name := range []string{"Cf-*", "Alt-Svc", "Nel", "Report-To", "Via", "X-Cache*", "X-Served-By", "X-Amz-Cf-*"} {
		if !slices.Contains(headers.Response.Delete, name) {
			t.Errorf("headers deleted = %q, want %s among them", headers.Response.Delete, name)
		}
	}
}

// A website on this server gets the request as the visitor sent it and its answer goes back as it
// is: no Host rewrite, no CDN header taken off, no Server set; only reverse_proxy's own Via and
// X-Forwarded-* are taken off. Over https the SNI is the line's domain and the certificate is not checked.
func TestBuildConfigLocalCoverSite(t *testing.T) {
	for _, tc := range []struct {
		cover, want string
	}{
		{"https://127.0.0.1:9443", `{"handler":"reverse_proxy","headers":{"request":{"delete":["Via","X-Forwarded-For","X-Forwarded-Host","X-Forwarded-Proto"],"set":{"Host":["{http.request.hostport}"]}}},"transport":{"protocol":"http","tls":{"insecure_skip_verify":true,"server_name":"n.example.com"}},"upstreams":[{"dial":"127.0.0.1:9443"}]}`},
		{"http://[::1]:8080", `{"handler":"reverse_proxy","headers":{"request":{"delete":["Via","X-Forwarded-For","X-Forwarded-Host","X-Forwarded-Proto"],"set":{"Host":["{http.request.hostport}"]}}},"transport":{"protocol":"http"},"upstreams":[{"dial":"[::1]:8080"}]}`},
	} {
		l := line(5, 8443, 20005)
		l.Naive.Cover = tc.cover
		routes := build(t, []model.Line{l}, []model.Client{alice}).Apps.HTTP.Servers["line-5"].Routes
		if len(routes) != 2 || len(routes[1].Match) != 0 || len(routes[1].Handle) != 2 {
			t.Fatalf("%s: routes = %+v, want the visitor's CONNECT route, then the cover site for everything", tc.cover, routes)
		}
		if got, _ := json.Marshal(routes[1].Handle[1]); string(got) != tc.want {
			t.Errorf("%s: cover handler = %s\nwant %s", tc.cover, got, tc.want)
		}
		want := `{"handler":"headers","response":{"deferred":true,"delete":["Via"]}}`
		if got, _ := json.Marshal(routes[1].Handle[0]); string(got) != want {
			t.Errorf("%s: handler in front of the cover = %s\nwant %s", tc.cover, got, want)
		}
	}
}

func TestBuildConfigBuiltinCoverSite(t *testing.T) {
	l := line(5, 8443, 20005)
	l.Naive.Cover = BuiltinCover
	cfg, err := BuildConfig([]model.Line{l}, []model.Client{alice}, Options{StorageDir: "/s"})
	if err != nil {
		t.Fatal(err)
	}
	var c struct {
		Apps struct {
			HTTP struct {
				Servers map[string]struct {
					Routes []struct{ Handle []map[string]any }
				}
			}
		}
	}
	if err := json.Unmarshal(cfg, &c); err != nil {
		t.Fatal(err)
	}
	routes := c.Apps.HTTP.Servers["line-5"].Routes
	if len(routes) != 2 || len(routes[1].Handle) != 1 {
		t.Fatalf("routes = %+v, want the visitor's CONNECT route, then the website for everything", routes)
	}
	if h := routes[1].Handle[0]; h["handler"] != "file_server" || h["root"] != SiteDir("/s", 5) {
		t.Fatalf("handler = %v, want a file_server of %s", h, SiteDir("/s", 5))
	}
	if strings.Contains(string(cfg), "reverse_proxy") {
		t.Fatal("the built-in website sends requests on to another server")
	}
}

func TestBuildConfigWithoutVisitorsShowsOnlyTheCover(t *testing.T) {
	c := build(t, []model.Line{line(5, 8443, 20005)}, []model.Client{gone})
	if r := c.Apps.HTTP.Servers["line-5"].Routes; len(r) != 0 {
		t.Fatalf("routes = %+v, want none", r)
	}
}

func TestBuildConfigIsDeterministic(t *testing.T) {
	lines := []model.Line{line(6, 9443, 20006), line(5, 8443, 20005)}
	a, err := BuildConfig(lines, []model.Client{bob, alice}, Options{StorageDir: "/s"})
	if err != nil {
		t.Fatal(err)
	}
	b, _ := BuildConfig([]model.Line{lines[1], lines[0]}, []model.Client{alice, bob}, Options{StorageDir: "/s"})
	if string(a) != string(b) {
		t.Fatal("same lines and clients in another order gave another config")
	}
}

func TestBuildConfigRefusesBrokenLines(t *testing.T) {
	for name, mod := range map[string]func(*model.Line){
		"no params":     func(l *model.Line) { l.Naive = nil },
		"no relay port": func(l *model.Line) { l.Naive.RelayPort = 0 },
		"bad port":      func(l *model.Line) { l.Port = 70000 },
		"no cert":       func(l *model.Line) { l.Naive.CertFile = "" },
		"no key":        func(l *model.Line) { l.Naive.KeyFile = "" },
		"bad cover":     func(l *model.Line) { l.Naive.Cover = "http://x.example" },
	} {
		t.Run(name, func(t *testing.T) {
			l := line(5, 8443, 20005)
			mod(&l)
			_, err := BuildConfig([]model.Line{l}, []model.Client{alice}, Options{StorageDir: "/s"})
			var le *LineError
			if !errors.As(err, &le) || le.LineID != 5 {
				t.Fatalf("err = %v, want a LineError for line 5", err)
			}
		})
	}
	if _, err := BuildConfig(nil, nil, Options{}); err == nil {
		t.Error("no StorageDir was accepted")
	}
}

func TestNeeded(t *testing.T) {
	off := line(5, 8443, 20005)
	off.Enabled = false
	if Needed([]model.Line{off, {Protocol: model.Hysteria2, Enabled: true}}) {
		t.Error("Needed with no enabled Naive line")
	}
	if !Needed([]model.Line{off, line(6, 9443, 20006)}) {
		t.Error("not Needed with an enabled Naive line")
	}
}

func TestParseCover(t *testing.T) {
	for in, want := range map[string]string{
		"https://www.example.org":   "https://www.example.org",
		"https://WWW.Example.org/ ": "https://www.example.org",
		"www.example.org":           "https://www.example.org",
		"HTTPS://www.example.org":   "https://www.example.org",
		"https://xn--fsq.example.":  "https://xn--fsq.example",
		"https://127.0.0.1:9443":    "https://127.0.0.1:9443",
		"https://127.0.0.1:9443/":   "https://127.0.0.1:9443",
		"http://127.0.0.1:8080":     "http://127.0.0.1:8080",
		"https://127.8.9.10:9443":   "https://127.8.9.10:9443",
		"https://[::1]:9443":        "https://[::1]:9443",
		"https://[0::1]:9443":       "https://[::1]:9443",
		" Builtin ":                 "builtin",
	} {
		c, err := ParseCover(in)
		if err != nil || c.String() != want {
			t.Errorf("ParseCover(%q) = %v, %v; want %q", in, c, err, want)
		}
	}
	if c, _ := ParseCover("https://www.example.org"); c.Local || c.Host != "www.example.org" {
		t.Errorf("a public site = %+v", c)
	}
	if c, _ := ParseCover("http://127.0.0.1:8080"); !c.Local || c.TLS || c.Addr.String() != "127.0.0.1:8080" {
		t.Errorf("a local site over http = %+v", c)
	}
	for in, want := range map[string]error{
		"":                             errCoverShape,
		"https://":                     errCoverShape,
		"ftp://www.example.org":        errCoverShape,
		"https://user@www.example.org": errCoverShape,
		"https://example..com":         errCoverShape,
		"https://-example.com":         errCoverShape,
		"https://localhost":            errCoverShape,
		"https://builtin":              errCoverShape,
		"https://exa_mple.com":         errCoverShape,
		"https://[www.example.org]":    errCoverShape,
		"https://www.example.org/x":    errCoverPath,
		"https://www.example.org?x":    errCoverPath,
		"https://127.0.0.1:9443/path":  errCoverPath,
		"http://www.example.org":       errCoverHTTPS,
		"https://www.example.org:8443": errCoverPort,
		"https://www.example.org:443":  errCoverPort,
		"https://localhost:9443":       errCoverPort,
		"https://203.0.113.7":          errCoverNotLocal,
		"https://10.0.0.5:9443":        errCoverNotLocal,
		"https://0.0.0.0:9443":         errCoverNotLocal,
		"https://[::]:9443":            errCoverNotLocal,
		"https://[fe80::1%25lo]:9443":  errCoverNotLocal,
		"https://127.0.0.1":            errCoverLocalPort,
		"https://[::1]":                errCoverLocalPort,
		"127.0.0.1:9443":               errCoverLocalPort,
		"https://127.0.0.1:0":          errCoverLocalPort,
		"https://127.0.0.1:70000":      errCoverLocalPort,
		"https://127.0.0.1:":           errCoverLocalPort,
	} {
		if c, err := ParseCover(in); !errors.Is(err, want) {
			t.Errorf("ParseCover(%q) = %+v, %v; want %v", in, c, err, want)
		}
	}
}

func TestParseVersion(t *testing.T) {
	for out, want := range map[string]string{
		"v2.11.7 h1:abc\n":             "2.11.7",
		"v2.11.7 => ./caddy@(devel)\n": "2.11.7",
		// build/caddy-naive since its second release.
		"v2.11.7-mintyx2 v2.11.7 => ./caddy\n": "2.11.7-mintyx2",
	} {
		got, err := ParseVersion([]byte(out))
		if err != nil || got != want {
			t.Errorf("ParseVersion(%q) = %q, %v", out, got, err)
		}
		if tells := TellsRTT(got); tells != strings.Contains(out, "mintyx") {
			t.Errorf("TellsRTT(%q) = %v", got, tells)
		}
	}
	if _, err := ParseVersion([]byte("Xray 26.1.1\n")); err == nil {
		t.Error("Xray's version output was taken for Caddy's")
	}
}

func TestRefusalText(t *testing.T) {
	out := `{"level":"info","ts":1,"msg":"using config from file","file":"/tmp/caddy.json"}
{"level":"info","ts":1,"msg":"servers shutting down"}
{"level":"error","ts":1,"msg":"loading http app module: provision tls: loading certificates: open /c.pem: no such file or directory"}
`
	if got := refusalText([]byte(out)); got != "loading http app module: provision tls: loading certificates: open /c.pem: no such file or directory" {
		t.Errorf("refusalText = %q", got)
	}
	if got := refusalText([]byte("Error: unknown flag --nope\n")); got != "Error: unknown flag --nope" {
		t.Errorf("refusalText of plain output = %q", got)
	}
}
