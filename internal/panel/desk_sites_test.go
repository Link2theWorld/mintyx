package panel

import (
	"context"
	"errors"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

// siteFixture is a server with nginx whose configuration is what is in conf.d. refuse, when not
// "", is what nginx says is wrong with it, and stuck what a reload fails with.
type siteFixture struct {
	root          string
	refuse, stuck string
}

func (h *siteFixture) run(_ context.Context, _ io.Reader, name string, args ...string) ([]byte, []byte, error) {
	switch line := name + " " + strings.Join(args, " "); line {
	case "nginx -T":
		if h.refuse != "" {
			return nil, []byte(h.refuse), errors.New("exit status 1")
		}
		out := "# configuration file /etc/nginx/nginx.conf:\nhttp { include /etc/nginx/conf.d/*.conf; }\n"
		files, _ := filepath.Glob(filepath.Join(h.root, "etc/nginx/conf.d/*.conf"))
		for _, f := range files {
			text, _ := os.ReadFile(f)
			out += "# configuration file /etc/nginx/conf.d/" + filepath.Base(f) + ":\n" + string(text) + "\n"
		}
		return []byte(out), nil, nil
	case "systemctl reload nginx.service":
		if h.stuck != "" {
			return nil, []byte(h.stuck), errors.New("exit status 1")
		}
		return nil, nil, nil
	}
	return nil, nil, errors.New("unexpected command")
}

func newSiteFixture(t *testing.T, unsupported string) (*fixture, *siteFixture, *http.Cookie) {
	t.Helper()
	h := &siteFixture{root: t.TempDir()}
	for name, text := range map[string]string{
		"etc/nginx/conf.d/hand.conf": "server { listen 81; root /srv/hand; }\n",
		"var/log/nginx/access.log":   `1.2.3.4 - - [23/Dec/2026:07:42:30 -0800] "GET / HTTP/1.1" 200 615 "-" "curl"` + "\n",
	} {
		p := filepath.Join(h.root, name)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(text), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	m := hostapps.New(hostapps.Options{
		Exec: func(_ context.Context, name string, args ...string) ([]byte, error) {
			switch {
			case name == "dpkg-query" && args[len(args)-1] == "nginx":
				return []byte("installed\n1.26.3-3"), nil
			case name == "systemctl":
				return []byte("active\n"), nil
			}
			return nil, errors.New("exit status 1")
		},
		Run: h.run, Unsupported: func() string { return unsupported }, FSRoot: h.root,
	})
	f := newFixture(t, func(c *Config) { c.Apps = m })
	return f, h, f.setup()
}

func TestSitesWindow(t *testing.T) {
	f, h, c := newSiteFixture(t, "")
	hand := `{"id":"","domains":[],"ports":[81],"https":false,"kind":"static","target":"/srv/hand","managed":false,"file":"/etc/nginx/conf.d/hand.conf"}`
	blog := `{"id":"blog.example.com-80","domains":["blog.example.com"],"ports":[80],"https":false,"kind":"proxy","target":"http://127.0.0.1:3000","managed":true,"file":"/etc/nginx/conf.d/mintyx-blog.example.com-80.conf"}`
	list := func(want string) {
		t.Helper()
		if got := strings.TrimSpace(f.do("GET", "/api/sites/nginx", nil, withCookie(c)).Body.String()); got != want {
			t.Errorf("sites = %s\nwant %s", got, want)
		}
	}
	list(`{"configError":"","configOk":true,"installed":true,"reason":"","running":true,"sites":[` + hand + `],"supported":true}`)

	req := map[string]any{"domain": "blog.example.com", "port": 80, "kind": "proxy", "target": "http://127.0.0.1:3000", "https": false}
	w := f.do("POST", "/api/sites/nginx", req, withCookie(c))
	expectStatus(t, w, http.StatusCreated)
	if got := strings.TrimSpace(w.Body.String()); got != blog {
		t.Errorf("created = %s\nwant %s", got, blog)
	}
	list(`{"configError":"","configOk":true,"installed":true,"reason":"","running":true,"sites":[` + hand + `,` + blog + `],"supported":true}`)
	expectError(t, f.do("POST", "/api/sites/nginx", req, withCookie(c)), http.StatusConflict, codeConflict, "domain")

	// Lines keep their ports while they are switched off.
	line := realityLine("东京", 8443)
	line["enabled"] = false
	expectStatus(t, f.do("POST", "/api/lines", line, withCookie(c)), http.StatusCreated)
	req["port"] = 8443
	w = f.do("PUT", "/api/sites/nginx/blog.example.com-80", req, withCookie(c))
	expectError(t, w, http.StatusConflict, codeConflict, "port")
	if !strings.Contains(w.Body.String(), "8443") || !strings.Contains(w.Body.String(), "东京") {
		t.Errorf("the port or the line is not named: %s", w.Body)
	}

	req["port"], req["target"] = 8080, "http://127.0.0.1:4000"
	moved := decodeBody[siteDTO](t, f.do("PUT", "/api/sites/nginx/blog.example.com-80", req, withCookie(c)))
	if moved.ID != "blog.example.com-8080" || moved.Target != "http://127.0.0.1:4000" {
		t.Errorf("moved = %+v", moved)
	}
	expectError(t, f.do("PUT", "/api/sites/nginx/blog.example.com-80", req, withCookie(c)), http.StatusNotFound, codeNotFound, "")
	req["domain"] = "a;b"
	expectError(t, f.do("PUT", "/api/sites/nginx/"+moved.ID, req, withCookie(c)), http.StatusBadRequest, codeInvalid, "domain")

	h.refuse = "nginx: [emerg] unknown directive\n"
	expectError(t, f.do("DELETE", "/api/sites/nginx/"+moved.ID, nil, withCookie(c)), http.StatusBadRequest, codeInvalid, "config")
	expectError(t, f.do("POST", "/api/sites/nginx/reload", nil, withCookie(c)), http.StatusBadRequest, codeInvalid, "config")
	if body := f.do("GET", "/api/sites/nginx", nil, withCookie(c)).Body.String(); !strings.Contains(body, `"configError":"nginx: [emerg] unknown directive","configOk":false`) {
		t.Errorf("sites of a broken configuration = %s", body)
	}
	h.refuse, h.stuck = "", "Job for nginx.service failed.\n"
	expectError(t, f.do("POST", "/api/sites/nginx/reload", nil, withCookie(c)), http.StatusBadGateway, codeTool, "")
	h.stuck = ""
	expectStatus(t, f.do("POST", "/api/sites/nginx/reload", nil, withCookie(c)), http.StatusNoContent)
	expectStatus(t, f.do("DELETE", "/api/sites/nginx/"+moved.ID, nil, withCookie(c)), http.StatusNoContent)
	list(`{"configError":"","configOk":true,"installed":true,"reason":"","running":true,"sites":[` + hand + `],"supported":true}`)

	log := decodeBody[map[string][]string](t, f.do("GET", "/api/sites/nginx/log", nil, withCookie(c)))
	if len(log["lines"]) != 1 {
		t.Errorf("log = %v", log)
	}
	read := withHeader("Authorization", "Bearer "+writeToken(t, f, c, "read"))
	expectError(t, f.do("GET", "/api/sites/nginx/log", nil, read), http.StatusForbidden, codeForbidden, "scope")
	expectStatus(t, f.do("GET", "/api/sites/nginx", nil, read), http.StatusOK)
	expectError(t, f.do("GET", "/api/sites/apache", nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")

	entries, err := f.st.ListAudit(context.Background(), 50, 0)
	if err != nil {
		t.Fatal(err)
	}
	var audit []string
	for _, e := range entries {
		if strings.HasPrefix(e.Action, "site.") {
			audit = append(audit, e.Action+" "+e.Target+" "+e.Detail)
		}
	}
	slices.Reverse(audit)
	want := []string{
		"site.create nginx/blog.example.com-80 proxy http://127.0.0.1:3000",
		"site.update nginx/blog.example.com-80 blog.example.com-8080 proxy http://127.0.0.1:4000",
		"site.reload nginx ",
		"site.delete nginx/blog.example.com-8080 ",
	}
	if !slices.Equal(audit, want) {
		t.Errorf("audit = %q\nwant %q", audit, want)
	}
}

func TestSitesWithoutTheServer(t *testing.T) {
	f, _, c := newSiteFixture(t, "")
	want := `{"configError":"","configOk":true,"installed":false,"reason":"","running":false,"sites":[],"supported":true}`
	if got := strings.TrimSpace(f.do("GET", "/api/sites/caddy", nil, withCookie(c)).Body.String()); got != want {
		t.Errorf("sites = %s\nwant %s", got, want)
	}
	req := map[string]any{"domain": "a.example.com", "kind": "proxy", "target": "http://127.0.0.1:3000"}
	expectError(t, f.do("POST", "/api/sites/caddy", req, withCookie(c)), http.StatusConflict, codeConflict, "state")
	expectError(t, f.do("DELETE", "/api/sites/caddy/a.example.com-80", nil, withCookie(c)), http.StatusConflict, codeConflict, "state")
	expectError(t, f.do("GET", "/api/sites/caddy/log", nil, withCookie(c)), http.StatusConflict, codeConflict, "state")

	f, _, c = newSiteFixture(t, "root")
	if body := f.do("GET", "/api/sites/nginx", nil, withCookie(c)).Body.String(); !strings.Contains(body, `"reason":"root"`) || !strings.Contains(body, `"supported":false`) {
		t.Errorf("sites of an unsupported server = %s", body)
	}
	expectError(t, f.do("POST", "/api/sites/nginx", req, withCookie(c)), http.StatusConflict, codeConflict, "host")
}
