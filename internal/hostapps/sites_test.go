package hostapps

import (
	"context"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"
)

// siteHost is a server with nginx and Caddy from the distribution. Its files are in root.
type siteHost struct {
	t       *testing.T
	root    string
	stopped bool
	pid     int
	// adapted is what caddy adapt prints; closed are directories the servers may not open.
	adapted string
	closed  []string
	// failReload is how many reloads fail from now on.
	failReload int
	ran        []string
}

const nginxMain = `user www-data;
include /etc/nginx/modules-enabled/*.conf;
events {
	worker_connections 768;
	# multi_accept on;
}
http {
	include /etc/nginx/mime.types;
	server_tokens off; # Recommended practice is to turn this off
	include /etc/nginx/conf.d/*.conf;
	include sites-enabled/*;
}
`

// nginxDefault is Debian 13's sites-enabled/default without most of its comments.
const nginxDefault = `# Default server configuration
#
server {
	listen 80 default_server;
	listen [::]:80 default_server;

	# listen 443 ssl default_server;
	root /var/www/html;
	index index.html index.htm index.nginx-debian.html;

	server_name _;

	location / {
		try_files $uri $uri/ =404;
	}
	#location ~ \.php$ {
	#	fastcgi_pass 127.0.0.1:9000;
	#}
}
`

const caddyDefault = ":80 {\n\t# Set this path to your site's directory.\n\troot * /usr/share/caddy\n\n\tfile_server\n}"

func newSiteHost(t *testing.T) (*siteHost, *Manager) {
	t.Helper()
	h := &siteHost{t: t, root: t.TempDir(), pid: 100, adapted: `{"apps":{"http":{"servers":{"srv0":{"listen":[":80"],"routes":[{"handle":[{"handler":"vars","root":"/usr/share/caddy"},{"handler":"file_server"}]}]}}}}}`}
	h.put("/etc/nginx/nginx.conf", nginxMain)
	h.put("/etc/nginx/mime.types", "types {\n    text/html html htm shtml;\n}\n")
	h.put("/etc/nginx/sites-enabled/default", nginxDefault)
	h.put("/etc/caddy/Caddyfile", caddyDefault)
	h.put("/proc/net/if_inet6", "")
	for _, d := range []string{"/etc/nginx/conf.d", "/srv/blog", "/srv/我的 网站"} {
		if err := os.MkdirAll(filepath.Join(h.root, d), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	m := New(Options{
		Exec: func(_ context.Context, name string, args ...string) ([]byte, error) {
			if name == "dpkg-query" {
				return []byte("installed\n1.26.3-3"), nil
			}
			if h.stopped {
				return []byte("inactive\n"), errors.New("exit status 3")
			}
			return []byte("active\n"), nil
		},
		Run: h.run, Unsupported: func() string { return "" }, FSRoot: h.root,
	})
	return h, m
}

func (h *siteHost) put(name, text string) {
	h.t.Helper()
	p := filepath.Join(h.root, name)
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		h.t.Fatal(err)
	}
	if err := os.WriteFile(p, []byte(text), 0o644); err != nil {
		h.t.Fatal(err)
	}
}

func (h *siteHost) read(name string) string {
	h.t.Helper()
	data, err := os.ReadFile(filepath.Join(h.root, name))
	if err != nil {
		h.t.Fatal(err)
	}
	return string(data)
}

// listen puts a program of a systemd unit on a port, in /proc.
func (h *siteHost) listen(port int, network, name, unit string) {
	h.t.Helper()
	h.pid++
	state := map[string]string{"tcp": "0A", "udp": "07"}[network]
	table := filepath.Join(h.root, "/proc/net", network)
	old, _ := os.ReadFile(table)
	h.put("/proc/net/"+network, string(old)+fmt.Sprintf("   0: 00000000:%04X 00000000:0000 %s 00000000:00000000 00:00000000 00000000     0        0 %d 1 0\n", port, state, h.pid*10))
	dir := fmt.Sprintf("/proc/%d", h.pid)
	h.put(dir+"/comm", name+"\n")
	h.put(dir+"/cgroup", "0::/system.slice/"+unit+"\n")
	h.put(dir+"/fd/0", "")
	if err := os.Symlink(fmt.Sprintf("socket:[%d]", h.pid*10), filepath.Join(h.root, dir, "fd/3")); err != nil {
		h.t.Fatal(err)
	}
}

func (h *siteHost) run(_ context.Context, _ io.Reader, name string, args ...string) ([]byte, []byte, error) {
	line := strings.Join(append([]string{name}, args...), " ")
	failed := errors.New("exit status 1")
	reload := func(message string) ([]byte, []byte, error) {
		h.ran = append(h.ran, "reload")
		if h.failReload > 0 {
			h.failReload--
			return nil, []byte(message), failed
		}
		return nil, nil, nil
	}
	switch {
	case line == "nginx -T":
		return h.dump()
	case line == "systemctl reload nginx.service":
		return reload("Job for nginx.service failed.\n")
	case strings.HasPrefix(line, "runuser -u www-data -- test -r "), strings.HasPrefix(line, "runuser -u caddy -- test -r "):
		if slices.Contains(h.closed, args[5]) {
			return nil, nil, failed
		}
		return nil, nil, nil
	case strings.HasPrefix(line, "runuser -u caddy -- env -i HOME=/var/lib/caddy "):
		verb := args[slices.Index(args, "/usr/bin/caddy")+1]
		if want := []string{"--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"}; !slices.Equal(args[slices.Index(args, verb)+1:][:4], want) {
			h.t.Errorf("caddy ran as %s", line)
		}
		noise := `{"level":"info","ts":1798040148.194529,"msg":"using provided configuration"}` + "\n"
		if verb == "reload" {
			return reload(noise + `Error: sending configuration to instance: caddy responded with error: HTTP 400: {"error":"bind: address already in use"}` + "\n\n")
		}
		for _, p := range h.tree() {
			if strings.Contains(p, "nonsense") {
				return nil, []byte(noise + "Error: Caddyfile:1: unrecognized directive: nonsense\n"), failed
			}
		}
		if verb == "adapt" {
			return []byte(h.adapted), nil, nil
		}
		return []byte("Valid configuration\n"), []byte(noise), nil
	case strings.HasPrefix(line, "journalctl -u caddy.service "):
		return []byte("2026-12-23T07:36:09-08:00 desk-test systemd[1]: Started caddy.service - Caddy.\n"), nil, nil
	}
	h.t.Errorf("unexpected command: %s", line)
	return nil, nil, failed
}

// dump is nginx -T: every file read, once, in the order nginx comes across them.
func (h *siteHost) dump() ([]byte, []byte, error) {
	var out strings.Builder
	files := []string{"/etc/nginx/nginx.conf", "/etc/nginx/mime.types"}
	for _, dir := range []string{"/etc/nginx/conf.d", "/etc/nginx/snippets", "/etc/nginx/sites-enabled"} {
		entries, _ := os.ReadDir(filepath.Join(h.root, dir))
		for _, e := range entries {
			if dir != "/etc/nginx/conf.d" || strings.HasSuffix(e.Name(), ".conf") {
				files = append(files, path.Join(dir, e.Name()))
			}
		}
	}
	for _, f := range files {
		text := h.read(f)
		if strings.Contains(text, "nonsense") {
			return nil, []byte("nginx: [emerg] unknown directive \"nonsense\" in " + f + ":1\nnginx: configuration file /etc/nginx/nginx.conf test failed\n"), errors.New("exit status 1")
		}
		out.WriteString("# configuration file " + f + ":\n" + text + "\n")
	}
	return []byte(out.String()), []byte("nginx: configuration file /etc/nginx/nginx.conf test is successful\n"), nil
}

// tree is every file under /etc with its mode and content.
func (h *siteHost) tree() []string {
	h.t.Helper()
	var out []string
	err := filepath.WalkDir(filepath.Join(h.root, "etc"), func(p string, e fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		fi, err := e.Info()
		if err != nil {
			return err
		}
		text := ""
		if !e.IsDir() {
			data, _ := os.ReadFile(p)
			text = string(data)
		}
		out = append(out, fmt.Sprintf("%s %s %s", p, fi.Mode(), text))
		return nil
	})
	if err != nil {
		h.t.Fatal(err)
	}
	return out
}

func free(int, bool) string { return "" }

func wantInvalid(t *testing.T, err error, field string) {
	t.Helper()
	var inv *InvalidError
	if !errors.As(err, &inv) || inv.Field != field {
		t.Errorf("err = %v, want %s to be invalid", err, field)
	}
}

func wantSiteConflict(t *testing.T, err error, field, says string) {
	t.Helper()
	var ce *SiteConflictError
	if !errors.As(err, &ce) || ce.Field != field || !strings.Contains(ce.Msg, says) {
		t.Errorf("err = %v, want a conflict over %s that says %q", err, field, says)
	}
}

func proxyTo(domain string, port int) SiteRequest {
	return SiteRequest{Domain: domain, Port: port, Kind: SiteProxy, Target: "http://127.0.0.1:3000"}
}

func TestNginxSiteFromCreateToDelete(t *testing.T) {
	h, m := newSiteHost(t)
	h.listen(80, "tcp", "nginx", "nginx.service")
	before := h.tree()
	ctx := context.Background()

	got, err := m.CreateSite(ctx, "nginx", SiteRequest{Domain: " Blog.Example.com. ", Kind: SiteProxy, Target: "http://127.0.0.1:3000/"}, free)
	if err != nil {
		t.Fatal(err)
	}
	file := "/etc/nginx/conf.d/mintyx-blog.example.com-80.conf"
	want := Site{ID: "blog.example.com-80", Domains: []string{"blog.example.com"}, Ports: []int{80}, Kind: SiteProxy, Target: "http://127.0.0.1:3000", File: file}
	if fmt.Sprint(got) != fmt.Sprint(want) {
		t.Errorf("site = %+v\nwant %+v", got, want)
	}
	if text, want := h.read(file), siteComment+`map $http_upgrade $mintyx_connection {
    default upgrade;
    ''      close;
}
map $http_host $mintyx_port {
    default "";
    "~(:[0-9]+)$" $1;
}

server {
    listen 80;
    listen [::]:80;
    server_name blog.example.com;
    # The program behind decides how much it takes.
    client_max_body_size 0;

    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Host $host$mintyx_port;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Host $host$mintyx_port;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $mintyx_connection;
        # A WebSocket may be silent for longer than the minute nginx waits.
        proxy_read_timeout 1h;
        proxy_send_timeout 1h;
    }
}
`; text != want {
		t.Errorf("file = %s\nwant %s", text, want)
	}
	list, err := m.Sites(ctx, "nginx")
	if err != nil || !list.Installed || !list.Running || list.ConfigError != "" || len(list.Sites) != 2 || list.Sites[1].ID != "" {
		t.Errorf("sites = %+v, %v", list, err)
	}

	_, err = m.CreateSite(ctx, "nginx", proxyTo("blog.example.com", 80), free)
	wantSiteConflict(t, err, "domain", "blog.example.com")

	// Without IPv6 in the kernel nginx would not start with a [::] address.
	if err := os.Remove(filepath.Join(h.root, "/proc/net/if_inet6")); err != nil {
		t.Fatal(err)
	}
	got, err = m.UpdateSite(ctx, "nginx", "blog.example.com-80", SiteRequest{Domain: "blog.example.com", Port: 8080, Kind: SiteStatic, Target: "/srv/我的 网站/"}, free)
	if err != nil {
		t.Fatal(err)
	}
	if got.ID != "blog.example.com-8080" || got.Kind != SiteStatic || got.Target != "/srv/我的 网站" {
		t.Errorf("updated site = %+v", got)
	}
	if text, want := h.read(got.File), siteComment+`server {
    listen 8080;
    server_name blog.example.com;
    root "/srv/我的 网站";
    index index.html index.htm;

    location / {
        try_files $uri $uri/ =404;
    }

    # Hidden files, such as .git and .env, are not for visitors.
    location ~ "/\.(?!well-known(/|$))" {
        return 404;
    }
}
`; text != want {
		t.Errorf("file = %s\nwant %s", text, want)
	}
	if err := m.DeleteSite(ctx, "nginx", "blog.example.com-80"); !errors.Is(err, ErrUnknownSite) {
		t.Errorf("deleting the site under its old name: %v", err)
	}
	if err := m.DeleteSite(ctx, "nginx", got.ID); err != nil {
		t.Fatal(err)
	}
	if after := h.tree(); !slices.Equal(after, before) {
		t.Errorf("left behind: %q", after)
	}
	if len(h.ran) != 3 {
		t.Errorf("reloads = %v, want 3", h.ran)
	}
}

func TestCaddySiteFromCreateToDelete(t *testing.T) {
	h, m := newSiteHost(t)
	// The Caddyfile may be a link to a file kept elsewhere, not readable by all, and stays one.
	if err := os.Rename(filepath.Join(h.root, "/etc/caddy/Caddyfile"), filepath.Join(h.root, "/etc/my.caddyfile")); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink("../my.caddyfile", filepath.Join(h.root, "/etc/caddy/Caddyfile")); err != nil {
		t.Fatal(err)
	}
	if err := os.Chmod(filepath.Join(h.root, "/etc/my.caddyfile"), 0o640); err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()
	got, err := m.CreateSite(ctx, "caddy", SiteRequest{Domain: "blog.example.com", Kind: SiteProxy, Target: "https://localhost:9443", HTTPS: true}, free)
	if err != nil {
		t.Fatal(err)
	}
	file := "/etc/caddy/mintyx/blog.example.com-443.caddy"
	want := Site{ID: "blog.example.com-443", Domains: []string{"blog.example.com"}, Ports: []int{443}, HTTPS: true, Kind: SiteProxy, Target: "https://localhost:9443", File: file}
	if fmt.Sprint(got) != fmt.Sprint(want) {
		t.Errorf("site = %+v\nwant %+v", got, want)
	}
	if text, want := h.read(file), siteComment+`https://blog.example.com:443 {
	reverse_proxy https://localhost:9443 {
		header_up X-Real-IP {remote_host}
		# No authority vouches for a program on this server; nginx does not ask either.
		transport http {
			tls_insecure_skip_verify
		}
	}
}
`; text != want {
		t.Errorf("file = %s\nwant %s", text, want)
	}
	imported := caddyDefault + "\n\n# The sites made in the Mintyx panel.\nimport /etc/caddy/mintyx/*.caddy\n"
	if text := h.read("/etc/my.caddyfile"); text != imported {
		t.Errorf("Caddyfile = %q\nwant %q", text, imported)
	}
	if fi, err := os.Lstat(filepath.Join(h.root, "/etc/my.caddyfile")); err != nil || fi.Mode().Perm() != 0o640 {
		t.Errorf("Caddyfile: %v %v", fi, err)
	}

	got, err = m.UpdateSite(ctx, "caddy", got.ID, SiteRequest{Domain: "blog.example.com", Port: 8080, Kind: SiteStatic, Target: "/srv/blog"}, free)
	if err != nil {
		t.Fatal(err)
	}
	if got.HTTPS || got.Kind != SiteStatic || got.Target != "/srv/blog" {
		t.Errorf("updated site = %+v", got)
	}
	if text, want := h.read(got.File), siteComment+`http://blog.example.com:8080 {
	root * "/srv/blog"

	# Hidden files, such as .git and .env, are not for visitors.
	@hidden {
		path_regexp /\.
		not path /.well-known /.well-known/*
	}
	respond @hidden 404

	file_server
}
`; text != want {
		t.Errorf("file = %s\nwant %s", text, want)
	}
	if text := h.read("/etc/my.caddyfile"); text != imported {
		t.Errorf("Caddyfile after a second change = %q", text)
	}
	if err := m.DeleteSite(ctx, "caddy", got.ID); err != nil {
		t.Fatal(err)
	}
	if list, err := m.Sites(ctx, "caddy"); err != nil || len(list.Sites) != 1 || list.Sites[0].ID != "" || list.Sites[0].File != "/etc/caddy/Caddyfile" {
		t.Errorf("sites = %+v, %v", list, err)
	}
}

func TestRefusedConfigurationIsTakenBack(t *testing.T) {
	for server, broken := range map[string]string{"nginx": "/etc/nginx/conf.d/broken.conf", "caddy": "/etc/caddy/other.caddy"} {
		t.Run(server, func(t *testing.T) {
			h, m := newSiteHost(t)
			ctx := context.Background()
			if _, err := m.CreateSite(ctx, server, proxyTo("old.example.com", 80), free); err != nil {
				t.Fatal(err)
			}
			h.put(broken, "nonsense;\n")
			before, reloads := h.tree(), len(h.ran)

			_, err := m.CreateSite(ctx, server, proxyTo("new.example.com", 80), free)
			wantInvalid(t, err, "config")
			if err != nil && (!strings.Contains(err.Error(), "nonsense") || strings.Contains(err.Error(), `"level"`)) {
				t.Errorf("the message is not the reason alone: %v", err)
			}
			_, err = m.UpdateSite(ctx, server, "old.example.com-80", proxyTo("new.example.com", 8080), free)
			wantInvalid(t, err, "config")
			wantInvalid(t, m.DeleteSite(ctx, server, "old.example.com-80"), "config")
			wantInvalid(t, m.ReloadSites(ctx, server), "config")
			if after := h.tree(); !slices.Equal(after, before) {
				t.Errorf("files = %q\nwant %q", after, before)
			}
			if len(h.ran) != reloads {
				t.Errorf("reloaded a refused configuration")
			}
			list, err := m.Sites(ctx, server)
			if err != nil || !strings.Contains(list.ConfigError, "nonsense") || len(list.Sites) != 1 || list.Sites[0].ID != "old.example.com-80" || list.Sites[0].Target != "http://127.0.0.1:3000" {
				t.Errorf("sites = %+v, %v", list, err)
			}
		})
	}
}

// The first site also adds the import and the directory, which go again.
func TestFailedReloadIsTakenBack(t *testing.T) {
	for _, server := range []string{"nginx", "caddy"} {
		h, m := newSiteHost(t)
		before := h.tree()
		h.failReload = 1
		_, err := m.CreateSite(context.Background(), server, proxyTo("new.example.com", 8080), free)
		var te *ToolError
		if !errors.As(err, &te) || strings.Contains(te.Output, `"level"`) {
			t.Errorf("%s: err = %v", server, err)
		}
		if after := h.tree(); !slices.Equal(after, before) {
			t.Errorf("%s: files = %q\nwant %q", server, after, before)
		}
		if len(h.ran) != 2 {
			t.Errorf("%s: reloads = %d; want the old configuration loaded again", server, len(h.ran))
		}
	}
}

func TestSiteMissingFromTheConfigurationIsTakenBack(t *testing.T) {
	h, m := newSiteHost(t)
	h.put("/etc/nginx/nginx.conf", strings.Replace(nginxMain, "include /etc/nginx/conf.d/*.conf;", "", 1))
	before := h.tree()
	_, err := m.CreateSite(context.Background(), "nginx", proxyTo("new.example.com", 80), free)
	wantInvalid(t, err, "config")
	if after := h.tree(); !slices.Equal(after, before) {
		t.Errorf("files = %q", after)
	}
}

func TestSiteRequestsAreChecked(t *testing.T) {
	h, m := newSiteHost(t)
	before := h.tree()
	with := func(change func(*SiteRequest)) SiteRequest {
		r := proxyTo("blog.example.com", 0)
		change(&r)
		return r
	}
	domain := func(d string) SiteRequest { return with(func(r *SiteRequest) { r.Domain = d }) }
	target := func(v string) SiteRequest { return with(func(r *SiteRequest) { r.Target = v }) }
	dir := func(v string) SiteRequest {
		return with(func(r *SiteRequest) { r.Kind, r.Target = SiteStatic, v })
	}
	https := func(d string, port int) SiteRequest {
		return with(func(r *SiteRequest) { r.Domain, r.Port, r.HTTPS = d, port, true })
	}
	for _, c := range []struct {
		r     SiteRequest
		field string
	}{
		{domain(""), "domain"}, {domain("_"), "domain"}, {domain("*.example.com"), "domain"}, {domain("a b.example.com"), "domain"},
		{domain("a.example.com;return 200"), "domain"}, {domain("a.example.com\nlisten 81"), "domain"}, {domain("a.example.com{"), "domain"},
		{domain("{$HOME}.example.com"), "domain"}, {domain("例子.example.com"), "domain"}, {domain("-a.example.com"), "domain"}, {domain("a..example.com"), "domain"},
		{domain("../../x"), "domain"}, {domain("1.2.3"), "domain"}, {domain("256.1.1.1"), "domain"}, {domain("::1"), "domain"}, {domain("a.example.com:80"), "domain"},
		{domain(strings.Repeat("abcdefghi.", 20) + "com"), "domain"},
		{with(func(r *SiteRequest) { r.Port = -1 }), "port"}, {with(func(r *SiteRequest) { r.Port = 65536 }), "port"}, {with(func(r *SiteRequest) { r.Port = 443 }), "port"},
		{with(func(r *SiteRequest) { r.Kind = "php" }), "kind"}, {with(func(r *SiteRequest) { r.Kind = "" }), "kind"},
		{target(""), "target"}, {target("127.0.0.1:3000"), "target"}, {target("http://127.0.0.1"), "target"}, {target("ftp://127.0.0.1:21"), "target"},
		{target("http://127.0.0.1:0"), "target"}, {target("http://127.0.0.1:65536"), "target"}, {target("http://127.0.0.1:3000/path"), "target"},
		{target("http://user@127.0.0.1:3000"), "target"}, {target("http://$host:3000"), "target"}, {target("http://a:3000;}"), "target"},
		{target("http://a:3000\n"), ""}, {target("http://a\n:3000"), "target"}, {target("http://[::zz]:3000"), "target"}, {target("http://[1.2.3.4]:3000"), "target"},
		{target("unix:/run/docker.sock"), "target"}, {target("http://127.0.0.1:80"), "target"}, {target("http://localhost:80"), "target"}, {target("http://[::1]:80/"), "target"},
		{dir(""), "target"}, {dir("srv/blog"), "target"}, {dir("/srv/none"), "target"}, {dir("/srv/a\"b"), "target"}, {dir("/srv/$uri"), "target"}, {dir("/srv/{x}"), "target"},
		{dir("/srv/a;b"), "target"}, {dir("/srv/a\nb"), "target"}, {dir(`/srv/a\b`), "target"}, {dir("/etc/nginx/nginx.conf"), "target"}, {dir("/srv/../etc"), "target"},
		{https("blog.example.com", 0), "https"},
	} {
		_, err := m.CreateSite(context.Background(), "nginx", c.r, func(int, bool) string { return "a line" })
		if c.field == "" {
			wantSiteConflict(t, err, "port", "a line")
			continue
		}
		var inv *InvalidError
		if !errors.As(err, &inv) || inv.Field != c.field {
			// A directory is looked at last, after the ports.
			if _, err = m.CreateSite(context.Background(), "nginx", c.r, free); !errors.As(err, &inv) || inv.Field != c.field {
				t.Errorf("%+v: %v, want %s to be invalid", c.r, err, c.field)
			}
		}
	}
	for _, r := range []SiteRequest{https("203.0.113.7", 0), https("localhost", 0), https("nas.local", 0)} {
		_, err := m.CreateSite(context.Background(), "caddy", r, free)
		wantInvalid(t, err, "https")
	}
	_, err := m.CreateSite(context.Background(), "caddy", https("blog.example.com", 80), free)
	wantInvalid(t, err, "port")
	if after := h.tree(); !slices.Equal(after, before) || len(h.ran) != 0 {
		t.Errorf("something was written: %q, ran %v", after, h.ran)
	}

	for _, id := range []string{"", "x", "../x-80", "a.example.com-080", "A.example.com-80", "a.example.com-0", "a.example.com-80-", "a/b-80"} {
		if err := m.DeleteSite(context.Background(), "nginx", id); !errors.Is(err, ErrUnknownSite) {
			t.Errorf("delete %q: %v", id, err)
		}
		if _, err := m.UpdateSite(context.Background(), "nginx", id, proxyTo("a.example.com", 80), free); !errors.Is(err, ErrUnknownSite) {
			t.Errorf("update %q: %v", id, err)
		}
	}
	if _, err := m.Sites(context.Background(), "docker"); !errors.Is(err, ErrUnknownApp) {
		t.Errorf("sites of docker: %v", err)
	}
}

func TestSitePortTaken(t *testing.T) {
	h, m := newSiteHost(t)
	ctx := context.Background()
	h.put("/etc/nginx/nginx.conf", nginxMain+"stream {\n\tserver {\n\t\tlisten 8443;\n\t\tproxy_pass 127.0.0.1:9000;\n\t}\n}\n")
	h.put("/etc/nginx/sites-enabled/shop", "server {\n\tlisten 2053 ssl;\n\tserver_name shop.example.com;\n\troot /srv/shop;\n}\n")
	h.listen(80, "tcp", "nginx", "nginx.service")
	h.listen(8443, "tcp", "nginx", "nginx.service")
	h.listen(8080, "tcp", "python3", "bot.service")
	h.listen(443, "tcp", "xray", "mintyx.service")
	h.listen(9443, "udp", "xray", "mintyx.service")

	if _, err := m.CreateSite(ctx, "nginx", proxyTo("a.example.com", 80), free); err != nil {
		t.Errorf("a port nginx itself holds: %v", err)
	}
	_, err := m.CreateSite(ctx, "nginx", proxyTo("a.example.com", 8080), free)
	wantSiteConflict(t, err, "port", "port 8080/tcp is in use by python3 (bot.service)")
	_, err = m.CreateSite(ctx, "nginx", proxyTo("a.example.com", 8443), free)
	wantSiteConflict(t, err, "port", "nginx itself")
	_, err = m.CreateSite(ctx, "nginx", proxyTo("a.example.com", 2053), free)
	wantSiteConflict(t, err, "port", "HTTPS")

	line := func(port int, udp bool) string {
		if port == 80 && !udp {
			return "东京"
		}
		return ""
	}
	_, err = m.CreateSite(ctx, "nginx", proxyTo("b.example.com", 80), line)
	wantSiteConflict(t, err, "port", `port 80/tcp belongs to the line "东京"`)
	// A site that has the port already may be changed.
	if _, err := m.UpdateSite(ctx, "nginx", "a.example.com-80", SiteRequest{Domain: "a.example.com", Kind: SiteProxy, Target: "http://127.0.0.1:4000"}, line); err != nil {
		t.Errorf("changing a site on its own port: %v", err)
	}

	// HTTPS takes the port over UDP as well, and port 80.
	https := proxyTo("a.example.com", 443)
	https.HTTPS = true
	_, err = m.CreateSite(ctx, "caddy", https, free)
	wantSiteConflict(t, err, "port", "port 443/tcp is in use by xray (mintyx.service)")
	https.Port = 9443
	_, err = m.CreateSite(ctx, "caddy", https, free)
	wantSiteConflict(t, err, "port", "port 9443/udp is in use by xray")
	https.Port = 8444
	_, err = m.CreateSite(ctx, "caddy", https, free)
	wantSiteConflict(t, err, "port", "port 80/tcp is in use by nginx (nginx.service)")
}

// A file of the panel's that someone moved to a socket by hand has no port of its own any more.
func TestUpdateSiteWithoutAPort(t *testing.T) {
	h, m := newSiteHost(t)
	h.put("/etc/nginx/conf.d/mintyx-a.example.com-80.conf", "server {\n\tlisten unix:/run/a.sock;\n\tserver_name a.example.com;\n}\n")
	got, err := m.UpdateSite(context.Background(), "nginx", "a.example.com-80", proxyTo("a.example.com", 80), free)
	if err != nil || !slices.Equal(got.Ports, []int{80}) {
		t.Errorf("site = %+v, %v", got, err)
	}
}

func TestSiteDirectories(t *testing.T) {
	for dir, want := range map[string]bool{
		"/srv": true, "/srv/blog": true, "/var/www": true, "/var/www/html": true, "/home/kira/site": true, "/opt/app/dist": true, "/usr/share/nginx/html": true, "/data/www": true,
		"/": false, "/etc": false, "/etc/nginx": false, "/root": false, "/root/site": false, "/home": false, "/home/kira": false, "/home/kira/.ssh": false,
		"/srv/.git": false, "/var": false, "/var/lib/mintyx": false, "/var/log": false, "/usr": false, "/usr/share": false, "/usr/bin": false, "/opt": false,
		"/proc/self": false, "/lib/x": false, "/lib64": false, "/tmp/x": false, "/run/x": false,
	} {
		if got := servableDir(dir); got != want {
			t.Errorf("servableDir(%s) = %v", dir, got)
		}
	}

	h, m := newSiteHost(t)
	h.put("/srv/file", "")
	for link, to := range map[string]string{"/srv/conf": "../etc", "/srv/all": "..", "/srv/fine": "blog"} {
		if err := os.Symlink(to, filepath.Join(h.root, link)); err != nil {
			t.Fatal(err)
		}
	}
	h.closed = []string{"/srv/blog"}
	for _, dir := range []string{"/srv/conf", "/srv/all", "/srv/file", "/srv/blog"} {
		_, err := m.CreateSite(context.Background(), "nginx", SiteRequest{Domain: "a.example.com", Kind: SiteStatic, Target: dir}, free)
		wantInvalid(t, err, "target")
	}
	if _, err := m.CreateSite(context.Background(), "nginx", SiteRequest{Domain: "a.example.com", Kind: SiteStatic, Target: "/srv/fine"}, free); err != nil {
		t.Error(err)
	}
}

// A line that takes over a port stops the server, whose sites can then be seen and taken away.
func TestSitesOfAStoppedServer(t *testing.T) {
	h, m := newSiteHost(t)
	ctx := context.Background()
	if _, err := m.CreateSite(ctx, "nginx", proxyTo("a.example.com", 8443), free); err != nil {
		t.Fatal(err)
	}
	h.stopped = true
	if list, err := m.Sites(ctx, "nginx"); err != nil || list.Running || !list.Installed || len(list.Sites) != 2 {
		t.Errorf("sites = %+v, %v", list, err)
	}
	if _, err := m.CreateSite(ctx, "nginx", proxyTo("b.example.com", 80), free); !errors.Is(err, ErrState) {
		t.Errorf("create: %v", err)
	}
	if err := m.ReloadSites(ctx, "nginx"); !errors.Is(err, ErrState) {
		t.Errorf("reload: %v", err)
	}
	if err := m.DeleteSite(ctx, "nginx", "a.example.com-8443"); err != nil {
		t.Errorf("delete: %v", err)
	}
	if len(h.ran) != 1 {
		t.Errorf("reloaded a stopped server")
	}
}

func TestNginxSitesAreRead(t *testing.T) {
	h, m := newSiteHost(t)
	h.put("/etc/nginx/snippets/tls.conf", "listen 443 ssl http2;\nssl_certificate /etc/ssl/a.pem; # not listen 1;\n")
	h.put("/etc/nginx/conf.d/mintyx-notes.conf", "server { listen 81; server_name notes.example.com; location / { proxy_pass http://127.0.0.1:1; } }\n")
	h.put("/etc/nginx/sites-enabled/shop", `upstream app { server 127.0.0.1:3000; server unix:/run/app.sock; }
server {
    server_name shop.example.com "www.Shop.example.com";
    include snippets/tls.conf;
    location / { proxy_set_header X "a;b}{"; proxy_pass http://app; }
    location ~ "^/v[0-9]{1,3}/" { proxy_pass http://127.0.0.1:4000; }
}
server {
    if ($host = shop.example.com) { return 301 https://$host$request_uri; } # managed by Certbot
    listen 80;
    server_name shop.example.com;
    return 404; # managed by Certbot
}
server {
    listen 127.0.0.1:8080; listen [::1]:8081; listen unix:/run/n.sock;
    server_name php.example.com;
    root /srv/php;
    location / { try_files $uri ${uri}/ /index.php; }
    location ~ \.php$ { fastcgi_pass unix:/run/php.sock; }
}
server { server_name plain.example.com; location / { root '/srv/it\'s here'; } }
`)
	h.put("/etc/nginx/nginx.conf", nginxMain+"stream { server { listen 5353 udp; proxy_pass 127.0.0.1:53; } }\n")
	list, err := m.Sites(context.Background(), "nginx")
	if err != nil {
		t.Fatal(err)
	}
	shop := "/etc/nginx/sites-enabled/shop"
	want := []Site{
		// Named like the panel's own, but not one the panel could have made.
		{Domains: []string{"notes.example.com"}, Ports: []int{81}, Kind: SiteProxy, Target: "http://127.0.0.1:1", File: "/etc/nginx/conf.d/mintyx-notes.conf"},
		{Ports: []int{80}, Kind: SiteStatic, Target: "/var/www/html", File: "/etc/nginx/sites-enabled/default"},
		{Domains: []string{"shop.example.com", "www.shop.example.com"}, Ports: []int{443}, HTTPS: true, Kind: SiteProxy, Target: "http://app", File: shop},
		{Domains: []string{"shop.example.com"}, Ports: []int{80}, Kind: SiteOther, File: shop},
		{Domains: []string{"php.example.com"}, Ports: []int{8080, 8081}, Kind: SiteOther, File: shop},
		{Domains: []string{"plain.example.com"}, Ports: []int{80}, Kind: SiteStatic, Target: "/srv/it's here", File: shop},
	}
	if len(list.Sites) != len(want) {
		t.Fatalf("sites = %+v", list.Sites)
	}
	for i := range want {
		if fmt.Sprintf("%+v", list.Sites[i]) != fmt.Sprintf("%+v", want[i]) {
			t.Errorf("site %d = %+v\nwant %+v", i, list.Sites[i], want[i])
		}
	}
}

// caddyAdapted is what Caddy 2.6.2 printed for a Caddyfile with sites of every kind, two of them
// in the panel's files.
const caddyAdapted = `{"apps":{"http":{"servers":{"srv0":{"listen":[":443"],"routes":[{"match":[{"host":["shop.example.com","www.shop.example.com"]}],"handle":[{"handler":"subroute","routes":[{"handle":[{"handler":"vars","root":"/srv/我的 网站"}]},{"handle":[{"handler":"static_response","status_code":404}],"match":[{"not":[{"path":["/.well-known/*"]}],"path_regexp":{"pattern":"/\\."}}]},{"handle":[{"handler":"file_server","hide":["/etc/caddy/Caddyfile"]}]}]}],"terminal":true}]},` +
	`"srv1":{"listen":[":80"],"routes":[{"match":[{"host":["blog.example.com"]}],"handle":[{"handler":"subroute","routes":[{"handle":[{"handler":"reverse_proxy","headers":{"request":{"set":{"X-Real-Ip":["{http.request.remote.host}"]}}},"upstreams":[{"dial":"127.0.0.1:3000"}]}]}]}],"terminal":true},{"handle":[{"handler":"subroute","routes":[{"handle":[{"handler":"vars","root":"/usr/share/caddy"},{"handler":"file_server","hide":["/etc/caddy/Caddyfile"]}]}]}],"terminal":true}]},` +
	`"srv2":{"listen":[":8080"],"routes":[{"match":[{"host":["old.example.com"]}],"handle":[{"handler":"subroute","routes":[{"handle":[{"handler":"static_response","headers":{"Location":["https://alt.example.com{http.request.uri}"]},"status_code":302}]}]}],"terminal":true},{"match":[{"host":["php.example.com"]}],"handle":[{"handler":"subroute","routes":[{"handle":[{"handler":"vars","root":"/srv/php"}]},{"handle":[{"handler":"reverse_proxy","transport":{"protocol":"fastcgi","split_path":[".php"]},"upstreams":[{"dial":"unix//run/php.sock"}]}],"match":[{"path":["*.php"]}]},{"handle":[{"handler":"file_server"}]}]}],"terminal":true},{"match":[{"host":["mix.example.com"]}],"handle":[{"handler":"subroute","routes":[{"handle":[{"handler":"vars","root":"/srv/mix"}]},{"handle":[{"handler":"reverse_proxy","upstreams":[{"dial":"127.0.0.1:4000"}]}],"match":[{"path":["/api/*"]}]},{"handle":[{"handler":"file_server"}]}]}],"terminal":true},{"match":[{"host":["1.2.3.4"]}],"handle":[{"handler":"subroute","routes":[{"handle":[{"handler":"reverse_proxy","upstreams":[{"dial":"[::1]:3000"},{"dial":"[::1]:3001"}]}]}]}],"terminal":true}],"automatic_https":{"skip":["old.example.com","php.example.com","mix.example.com","1.2.3.4"]}},` +
	`"srv3":{"listen":[":8443"],"routes":[{"match":[{"host":["alt.example.com"]}],"handle":[{"handler":"subroute","routes":[{"handle":[{"handler":"reverse_proxy","transport":{"protocol":"http","tls":{"insecure_skip_verify":true}},"upstreams":[{"dial":"127.0.0.1:9443"}]}]}]}],"terminal":true}]}}},"tls":{"automation":{"policies":[{"subjects":["shop.example.com","www.shop.example.com","alt.example.com"],"issuers":[{"ca":"https://127.0.0.1:9/dir","module":"acme"}]}]}}}}`

func TestCaddySitesAreRead(t *testing.T) {
	h, m := newSiteHost(t)
	h.adapted = caddyAdapted
	w := caddySites{m}
	for _, r := range []SiteRequest{proxyTo("blog.example.com", 80), {Domain: "alt.example.com", Port: 8443, Kind: SiteProxy, Target: "https://127.0.0.1:9443", HTTPS: true}} {
		h.put(w.file(r.id()), w.render(r))
	}
	list, err := m.Sites(context.Background(), "caddy")
	if err != nil || list.ConfigError != "" {
		t.Fatal(err, list.ConfigError)
	}
	want := []Site{
		{ID: "alt.example.com-8443", Domains: []string{"alt.example.com"}, Ports: []int{8443}, HTTPS: true, Kind: SiteProxy, Target: "https://127.0.0.1:9443", File: "/etc/caddy/mintyx/alt.example.com-8443.caddy"},
		{ID: "blog.example.com-80", Domains: []string{"blog.example.com"}, Ports: []int{80}, Kind: SiteProxy, Target: "http://127.0.0.1:3000", File: "/etc/caddy/mintyx/blog.example.com-80.caddy"},
		{Ports: []int{80}, Kind: SiteStatic, Target: "/usr/share/caddy", File: caddyfile},
		{Domains: []string{"shop.example.com", "www.shop.example.com"}, Ports: []int{443}, HTTPS: true, Kind: SiteStatic, Target: "/srv/我的 网站", File: caddyfile},
		{Domains: []string{"1.2.3.4"}, Ports: []int{8080}, Kind: SiteOther, File: caddyfile},
		{Domains: []string{"mix.example.com"}, Ports: []int{8080}, Kind: SiteOther, File: caddyfile},
		{Domains: []string{"old.example.com"}, Ports: []int{8080}, Kind: SiteOther, File: caddyfile},
		{Domains: []string{"php.example.com"}, Ports: []int{8080}, Kind: SiteOther, File: caddyfile},
	}
	if len(list.Sites) != len(want) {
		t.Fatalf("sites = %+v", list.Sites)
	}
	for i := range want {
		if fmt.Sprintf("%+v", list.Sites[i]) != fmt.Sprintf("%+v", want[i]) {
			t.Errorf("site %d = %+v\nwant %+v", i, list.Sites[i], want[i])
		}
	}

	// With other files taken in, Caddy does not say which one a site is from.
	h.put("/etc/caddy/Caddyfile", caddyDefault+"\nimport mintyx/*.caddy\nimport sites/*\n")
	if list, _ := m.Sites(context.Background(), "caddy"); list.Sites[2].File != "" {
		t.Errorf("file = %q", list.Sites[2].File)
	}
}

// The panel's own command would load such sites with nothing in place of the variables.
func TestCaddyWithEnvironmentVariablesIsLeftAlone(t *testing.T) {
	h, m := newSiteHost(t)
	h.put("/etc/caddy/sites/a", "{$DOMAIN} {\n}\n")
	before := h.tree()
	_, err := m.CreateSite(context.Background(), "caddy", proxyTo("a.example.com", 80), free)
	wantInvalid(t, err, "config")
	wantInvalid(t, m.ReloadSites(context.Background(), "caddy"), "config")
	if !slices.Equal(h.tree(), before) || len(h.ran) != 0 {
		t.Errorf("changed: %q, ran %v", h.tree(), h.ran)
	}
}

func TestNginxLog(t *testing.T) {
	h, m := newSiteHost(t)
	if lines, err := m.SiteLog(context.Background(), "nginx"); err != nil || lines == nil || len(lines) != 0 {
		t.Errorf("without logs: %v, %v", lines, err)
	}
	visits := []string{
		`127.0.0.1 - - [23/Dec/2026:07:42:30 -0800] "GET / HTTP/1.1" 200 615 "-" "curl/8.14.1"`,
		`127.0.0.1 - - [23/Dec/2026:07:42:33 -0800] "GET /nope HTTP/1.1" 404 146 "-" "curl/8.14.1"`,
	}
	failures := []string{
		`2026/12/23 07:42:29 [notice] 3631#3631: using inherited sockets from "5;6;"`,
		`2026/12/23 07:42:31 [error] 21412#21412: *42 connect() failed (111: Connection refused) while connecting to upstream`,
		`a line without a time`,
	}
	zone := time.FixedZone("", -8*3600)
	want := []string{failures[0], visits[0], failures[1], failures[2], visits[1]}
	if got := mergeNginxLogs(visits, failures, zone); !slices.Equal(got, want) {
		t.Errorf("log = %q\nwant %q", got, want)
	}

	h.put(nginxAccessLog, strings.Repeat(visits[0]+"\n", 3000)+visits[1]+"\n")
	h.put(nginxErrorLog, "")
	lines, err := m.SiteLog(context.Background(), "nginx")
	if err != nil || len(lines) != siteLogLines || lines[siteLogLines-1] != visits[1] || lines[0] != visits[0] {
		t.Errorf("%d lines, %v", len(lines), err)
	}
	if lines, err := m.SiteLog(context.Background(), "caddy"); err != nil || len(lines) != 1 {
		t.Errorf("caddy: %q, %v", lines, err)
	}
}
