package hostapps

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
)

const (
	caddyProgram = "/usr/bin/caddy"
	caddyDir     = "/etc/caddy"
	caddyfile    = caddyDir + "/Caddyfile"
	caddySiteDir = caddyDir + "/mintyx"
)

// caddyAccount is what the package runs Caddy as. The panel runs its commands as that account
// too: a check opens the log files the configuration names, and ones root creates would keep the
// service from starting.
var caddyAccount = Account{Name: "caddy", Home: "/var/lib/caddy"}

// caddySites is the Caddy of the catalog. The one the panel runs for Naive lines has its own
// configuration elsewhere and is not touched.
type caddySites struct{ m *Manager }

func (c caddySites) file(id string) string { return caddySiteDir + "/" + id + ".caddy" }

func (c caddySites) run(ctx context.Context, verb string, args ...string) ([]byte, error) {
	args = append([]string{caddyProgram, verb, "--config", caddyfile, "--adapter", "caddyfile"}, args...)
	argv := asAccount(caddyAccount, nil, args...)
	out, err := c.m.tool(ctx, nil, argv[0], argv[1:]...)
	var te *ToolError
	if errors.As(err, &te) {
		// The reason comes after the log lines, which are JSON.
		if i := strings.LastIndex("\n"+te.Output, "\nError: "); i >= 0 {
			te.Output = strings.TrimSpace(te.Output[i:])
		}
	}
	return out, err
}

// reload does what the service's ExecReload does, but not through systemctl, which waits for
// minutes on a reload Debian's Caddy 2.6 has refused.
func (c caddySites) reload(ctx context.Context) error {
	_, err := c.run(ctx, "reload", "--force")
	return err
}

func (c caddySites) read(ctx context.Context) (webConfig, error) {
	own := c.m.ownSites(caddySiteDir, "", ".caddy", parseCaddySite)
	conf := webConfig{account: caddyAccount.Name, sites: own}
	if file := c.usesEnvironment(); file != "" {
		return conf, &ToolError{Command: "caddy", Output: file + " takes values from environment variables ({$...}), which only the service has; check and reload it over SSH"}
	}
	out, err := c.run(ctx, "adapt")
	if err != nil {
		return conf, err
	}
	others, err := parseCaddyJSON(out)
	if err != nil {
		return conf, err
	}
	file := c.mainFile()
	for _, s := range others {
		mine := slices.ContainsFunc(own, func(o Site) bool {
			return slices.Equal(o.Ports, s.Ports) && slices.Equal(o.Domains, s.Domains)
		})
		if !mine {
			s.File = file
			conf.sites = append(conf.sites, s)
		}
	}
	_, err = c.run(ctx, "validate")
	return conf, err
}

// usesEnvironment finds a file with {$NAME} in it. The panel's own command does not have the
// variables of the service, and would load the sites with nothing in their place.
func (c caddySites) usesEnvironment() string {
	found := ""
	root := path.Join(c.m.fsRoot, caddyDir)
	_ = filepath.WalkDir(root, func(p string, e fs.DirEntry, err error) error {
		if err != nil {
			return nil
		}
		// Stat follows a link, which a Caddyfile kept elsewhere may be.
		if fi, err := os.Stat(p); err != nil || !fi.Mode().IsRegular() || fi.Size() > 1<<20 {
			return nil
		}
		if data, err := os.ReadFile(p); err == nil && bytes.Contains(data, []byte("{$")) {
			rel, _ := filepath.Rel(root, p)
			found = path.Join(caddyDir, filepath.ToSlash(rel))
			return fs.SkipAll
		}
		return nil
	})
	return found
}

// imports are what the Caddyfile imports: patterns of files, and names of snippets.
func (c caddySites) imports() ([]string, error) {
	data, err := os.ReadFile(path.Join(c.m.fsRoot, caddyfile))
	if err != nil {
		return nil, err
	}
	var out []string
	for line := range strings.Lines(string(data)) {
		if f := strings.Fields(line); len(f) > 1 && f[0] == "import" {
			out = append(out, strings.Trim(f[1], "\"`"))
		}
	}
	return out, nil
}

func ownImport(pattern string) bool {
	if !path.IsAbs(pattern) {
		pattern = path.Join(caddyDir, pattern)
	}
	ok, _ := path.Match(pattern, caddySiteDir+"/blog.example.com-80.caddy")
	return ok
}

// mainFile is where a site that is not the panel's must be written: the Caddyfile, unless that
// takes in other files, since Caddy does not say which one a site came from.
func (c caddySites) mainFile() string {
	imports, err := c.imports()
	if err != nil || slices.ContainsFunc(imports, func(i string) bool { return !ownImport(i) }) {
		return ""
	}
	return caddyfile
}

func (c caddySites) include(change *fileChange) error {
	imports, err := c.imports()
	if errors.Is(err, fs.ErrNotExist) {
		return &InvalidError{"config", "no " + caddyfile}
	}
	if err != nil || slices.ContainsFunc(imports, ownImport) {
		return err
	}
	return change.append(caddyfile, "\n\n# The sites made in the Mintyx panel.\nimport "+caddySiteDir+"/*.caddy\n")
}

// render writes the site's file. Caddy passes WebSockets on and tells the upstream the visitor's
// address, host and scheme by itself; X-Real-IP is for the programs that look for that instead.
func (c caddySites) render(r SiteRequest) string {
	var b strings.Builder
	scheme := "http"
	if r.HTTPS {
		scheme = "https"
	}
	fmt.Fprintf(&b, "%s%s://%s:%d {\n", siteComment, scheme, r.Domain, r.Port)
	if r.Kind == SiteStatic {
		b.WriteString("\troot * \"" + r.Target + `"

	# Hidden files, such as .git and .env, are not for visitors.
	@hidden {
		path_regexp /\.
		not path /.well-known /.well-known/*
	}
	respond @hidden 404

	file_server
}
`)
		return b.String()
	}
	b.WriteString("\treverse_proxy " + r.Target + " {\n\t\theader_up X-Real-IP {remote_host}\n")
	if strings.HasPrefix(r.Target, "https:") && localUpstream(r.Target) {
		b.WriteString("\t\t# No authority vouches for a program on this server; nginx does not ask either.\n" +
			"\t\ttransport http {\n\t\t\ttls_insecure_skip_verify\n\t\t}\n")
	}
	b.WriteString("\t}\n}\n")
	return b.String()
}

// parseCaddySite reads a file render wrote, also after someone added to it.
func parseCaddySite(id, file, text string) (Site, bool) {
	domain, port, _ := parseSiteID(id)
	s := Site{ID: id, Domains: []string{domain}, Ports: []int{port}, Kind: SiteOther, File: file}
	for line := range strings.Lines(text) {
		line = strings.TrimSpace(line)
		if strings.HasPrefix(line, "https://") {
			s.HTTPS = true
		}
		if v, ok := strings.CutPrefix(line, "reverse_proxy "); ok {
			s.Kind, s.Target = SiteProxy, strings.TrimSpace(strings.TrimSuffix(v, "{"))
		}
		if v, ok := strings.CutPrefix(line, "root * "); ok {
			s.Kind, s.Target = SiteStatic, strings.Trim(v, `"`)
		}
	}
	return s, true
}

// The parts of Caddy's own JSON configuration that tell a site.
type caddyConfig struct {
	Apps struct {
		HTTP struct {
			Servers map[string]caddyServer `json:"servers"`
		} `json:"http"`
	} `json:"apps"`
}

type caddyServer struct {
	Listen    []string          `json:"listen"`
	Routes    []caddyRoute      `json:"routes"`
	TLS       []json.RawMessage `json:"tls_connection_policies"`
	AutoHTTPS struct {
		Disable bool     `json:"disable"`
		Skip    []string `json:"skip"`
	} `json:"automatic_https"`
}

type caddyRoute struct {
	Match []struct {
		Host []string `json:"host"`
	} `json:"match"`
	Handle []caddyHandler `json:"handle"`
}

type caddyHandler struct {
	Handler   string       `json:"handler"`
	Root      string       `json:"root"`
	Routes    []caddyRoute `json:"routes"`
	Upstreams []struct {
		Dial string `json:"dial"`
	} `json:"upstreams"`
	Transport struct {
		Protocol string          `json:"protocol"`
		TLS      json.RawMessage `json:"tls"`
	} `json:"transport"`
}

// parseCaddyJSON lists the sites in what `caddy adapt` prints. A Caddyfile's site is one route
// of the server for its port.
func parseCaddyJSON(data []byte) ([]Site, error) {
	var conf caddyConfig
	if err := json.Unmarshal(data, &conf); err != nil {
		return nil, fmt.Errorf("hostapps: caddy adapt: %w", err)
	}
	var out []Site
	for _, srv := range conf.Apps.HTTP.Servers {
		var ports []int
		for _, l := range srv.Listen {
			if port, err := strconv.Atoi(l[strings.LastIndexByte(l, ':')+1:]); err == nil {
				ports = append(ports, port)
			}
		}
		slices.Sort(ports)
		for _, r := range srv.Routes {
			s := Site{Ports: slices.Compact(slices.Clone(ports))}
			for _, m := range r.Match {
				s.Domains = append(s.Domains, m.Host...)
			}
			s.Kind, s.Target = caddyKind(r)
			// Caddy turns HTTPS on for every name it is not told to leave out, except on port 80.
			s.HTTPS = len(srv.TLS) > 0 || len(s.Domains) > 0 && !srv.AutoHTTPS.Disable && !slices.Equal(s.Ports, []int{httpPort}) &&
				!slices.ContainsFunc(s.Domains, func(d string) bool { return slices.Contains(srv.AutoHTTPS.Skip, d) })
			out = append(out, s)
		}
	}
	// Servers come as a map, and in it by how exact their names are rather than as written.
	slices.SortFunc(out, func(a, b Site) int {
		if c := slices.Compare(a.Ports, b.Ports); c != 0 {
			return c
		}
		return slices.Compare(a.Domains, b.Domains)
	})
	return out, nil
}

func caddyKind(r caddyRoute) (kind, target string) {
	var proxies, roots []string
	files, other := false, false
	var walk func(caddyRoute)
	walk = func(r caddyRoute) {
		for _, h := range r.Handle {
			switch h.Handler {
			case "vars":
				if h.Root != "" {
					roots = append(roots, h.Root)
				}
			case "file_server":
				files = true
				if h.Root != "" {
					roots = append(roots, h.Root)
				}
			case "reverse_proxy":
				if h.Transport.Protocol == "fastcgi" || len(h.Upstreams) != 1 {
					other = true
					continue
				}
				scheme := "http://"
				if len(h.Transport.TLS) > 0 {
					scheme = "https://"
				}
				if strings.HasPrefix(h.Upstreams[0].Dial, "unix/") {
					scheme = ""
				}
				proxies = append(proxies, scheme+h.Upstreams[0].Dial)
			}
			for _, in := range h.Routes {
				walk(in)
			}
		}
	}
	walk(r)
	switch {
	case other:
	case !files && len(proxies) == 1:
		return SiteProxy, proxies[0]
	case files && len(proxies) == 0 && len(roots) == 1:
		return SiteStatic, roots[0]
	}
	return SiteOther, ""
}

func (c caddySites) log(ctx context.Context) ([]string, error) {
	out, err := c.m.tool(ctx, nil, "journalctl", "-u", "caddy.service", "-n", strconv.Itoa(siteLogLines), "--no-pager", "-q", "-o", "short-iso")
	if err != nil {
		return nil, err
	}
	lines := []string{}
	for line := range strings.Lines(string(out)) {
		lines = append(lines, clipLine(line))
	}
	return lines, nil
}
