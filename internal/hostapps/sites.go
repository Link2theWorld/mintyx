package hostapps

import (
	"context"
	"errors"
	"fmt"
	"io"
	"net/netip"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"
	"unicode"
	"unicode/utf8"

	"github.com/Link2theWorld/mintyx/internal/hostport"
)

// What a site serves. SiteOther is one the panel only shows: a redirect, PHP, several things at once.
const (
	SiteProxy  = "proxy"
	SiteStatic = "static"
	SiteOther  = "other"
)

// Site is one site of the nginx or Caddy of the catalog, as its configuration has it.
type Site struct {
	// ID names a site the panel made, "" for any other. The panel changes only its own.
	ID string
	// Domains are the names it answers to; none means it answers to every name.
	Domains []string
	Ports   []int
	HTTPS   bool
	Kind    string
	// Target is the upstream of a SiteProxy, the directory of a SiteStatic, else "".
	Target string
	// File is where the site is written, "" when the server does not say.
	File string
}

// Sites is a web server and its sites.
type Sites struct {
	Installed bool
	Running   bool
	// ConfigError is what the server's own check says is wrong with its configuration, "" when
	// it passes. The sites are then the panel's own alone if the server lists none.
	ConfigError string
	Sites       []Site
}

// SiteRequest is a site to make, or what to make of one there already.
type SiteRequest struct {
	Domain string
	// Port is where visitors reach it; 0 means 443 with HTTPS and 80 without.
	Port   int
	Kind   string
	Target string
	// HTTPS has Caddy get a certificate for Domain.
	HTTPS bool
}

// LineOn names the line of the panel that has a port, "" when none does.
type LineOn func(port int, udp bool) string

var ErrUnknownSite = errors.New("hostapps: no such site of the panel's")

// SiteConflictError is a request that something already on this server stands in the way of.
type SiteConflictError struct{ Field, Msg string }

func (e *SiteConflictError) Error() string { return "hostapps: " + e.Field + ": " + e.Msg }

const (
	httpPort  = 80
	httpsPort = 443

	sitePrefix  = "mintyx-"
	siteComment = "# Written by Mintyx, which writes this file anew whenever the site is changed in the panel.\n"
	// siteTimeout bounds one change: a check looks up the upstreams' names.
	siteTimeout  = 60 * time.Second
	siteLogLines = 200
	maxSiteDir   = 512
	// A domain may have 253 characters, but it is part of a file name, which may have 255.
	maxSiteDomain = 200
)

// siteMu keeps two changes from judging each other's half-made ones.
var siteMu sync.Mutex

// webServer is what sites need of nginx or Caddy.
type webServer interface {
	// read has the server check its configuration and lists the sites in it. When the check fails
	// it returns a *ToolError and what sites it could still find, the panel's own at least.
	read(ctx context.Context) (webConfig, error)
	file(id string) string
	render(r SiteRequest) string
	// include has the server's main configuration take in the panel's files.
	include(c *fileChange) error
	reload(ctx context.Context) error
	log(ctx context.Context) ([]string, error)
}

type webConfig struct {
	sites []Site
	// account is who the server reads a directory as.
	account string
	// taken are ports the server itself holds for something other than sites.
	taken []int
}

func (m *Manager) webServer(id string) (webServer, error) {
	var w webServer
	switch id {
	case "nginx":
		w = nginxSites{m}
	case "caddy":
		w = caddySites{m}
	default:
		return nil, ErrUnknownApp
	}
	if m.Unsupported() != "" {
		return nil, ErrUnsupported
	}
	return w, nil
}

// Sites lists the sites of server, also while it is stopped: a line that takes over its port
// stops it, and the site in the way has to be seen to be moved.
func (m *Manager) Sites(ctx context.Context, server string) (Sites, error) {
	w, err := m.webServer(server)
	if err != nil {
		return Sites{}, err
	}
	st, _ := m.Get(ctx, server)
	out := Sites{Installed: st.Installed, Running: st.Service == ServiceRunning}
	if !out.Installed {
		return out, nil
	}
	ctx, cancel := context.WithTimeout(ctx, siteTimeout)
	defer cancel()
	conf, err := w.read(ctx)
	var te *ToolError
	if errors.As(err, &te) {
		out.ConfigError = te.Error()
	} else if err != nil {
		return Sites{}, err
	}
	out.Sites = conf.sites
	return out, nil
}

// CreateSite adds a site and has the server take it up.
func (m *Manager) CreateSite(ctx context.Context, server string, r SiteRequest, lineOn LineOn) (Site, error) {
	return m.changeSite(ctx, server, "", &r, lineOn)
}

// UpdateSite makes r of the site id. With another domain or port its ID changes too.
func (m *Manager) UpdateSite(ctx context.Context, server, id string, r SiteRequest, lineOn LineOn) (Site, error) {
	if _, _, ok := parseSiteID(id); !ok {
		return Site{}, ErrUnknownSite
	}
	return m.changeSite(ctx, server, id, &r, lineOn)
}

// DeleteSite takes the site id out of the server. A static site's directory stays.
func (m *Manager) DeleteSite(ctx context.Context, server, id string) error {
	if _, _, ok := parseSiteID(id); !ok {
		return ErrUnknownSite
	}
	_, err := m.changeSite(ctx, server, id, nil, nil)
	return err
}

// changeSite puts r in place of the site id. "" stands for no site before, nil for none after.
// Files go in first and are checked where the server reads them; what it refuses is taken back.
func (m *Manager) changeSite(ctx context.Context, server, id string, r *SiteRequest, lineOn LineOn) (Site, error) {
	w, err := m.webServer(server)
	if err != nil {
		return Site{}, err
	}
	if r != nil {
		checked, err := r.check(server)
		if err != nil {
			return Site{}, err
		}
		r = &checked
	}
	siteMu.Lock()
	defer siteMu.Unlock()
	st, _ := m.Get(ctx, server)
	running := st.Service == ServiceRunning
	if !st.Installed || r != nil && !running {
		return Site{}, ErrState
	}

	// Closing the window must not stop a change half way, with a file in place nobody checked.
	whole := context.WithoutCancel(ctx)
	ctx, cancel := context.WithTimeout(whole, siteTimeout)
	defer cancel()
	var te *ToolError
	conf, err := w.read(ctx)
	if err != nil && !errors.As(err, &te) {
		return Site{}, err
	}
	var old *Site
	if id != "" {
		i := slices.IndexFunc(conf.sites, func(s Site) bool { return s.ID == id })
		if i < 0 {
			return Site{}, ErrUnknownSite
		}
		old = &conf.sites[i]
	}
	if r != nil {
		if err := m.siteFits(ctx, server, conf, old, *r, lineOn); err != nil {
			return Site{}, err
		}
	}

	c := &fileChange{root: m.fsRoot}
	giveUp := func(err error) (Site, error) {
		if uerr := c.undo(); uerr != nil {
			return Site{}, fmt.Errorf("hostapps: take back a change to %s: %w", server, uerr)
		}
		return Site{}, err
	}
	if r != nil {
		if err := w.include(c); err != nil {
			return giveUp(err)
		}
		if err := c.write(w.file(r.id()), w.render(*r)); err != nil {
			return giveUp(err)
		}
	}
	if old != nil && (r == nil || r.id() != id) {
		if err := c.remove(w.file(id)); err != nil {
			return giveUp(err)
		}
	}

	conf, err = w.read(ctx)
	if errors.As(err, &te) {
		return giveUp(&InvalidError{"config", te.Error()})
	}
	if err != nil {
		return giveUp(err)
	}
	var made Site
	if r != nil {
		i := slices.IndexFunc(conf.sites, func(s Site) bool { return s.ID == r.id() })
		if i < 0 {
			return giveUp(&InvalidError{"config", server + "'s main configuration does not read " + path.Dir(w.file(r.id()))})
		}
		made = conf.sites[i]
	}
	if !running {
		return made, nil
	}
	if err := w.reload(ctx); err != nil {
		site, err := giveUp(err)
		// Debian's Caddy 2.6 leaves systemd waiting for the end of a reload that failed, until
		// one succeeds. For nginx it makes sure that what runs is what the files say.
		ctx, cancel := context.WithTimeout(whole, siteTimeout)
		defer cancel()
		_ = w.reload(ctx)
		return site, err
	}
	return made, nil
}

// ReloadSites has the server take up its configuration as it is on disk, once it passes the check.
func (m *Manager) ReloadSites(ctx context.Context, server string) error {
	w, err := m.webServer(server)
	if err != nil {
		return err
	}
	siteMu.Lock()
	defer siteMu.Unlock()
	if st, _ := m.Get(ctx, server); st.Service != ServiceRunning {
		return ErrState
	}
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), siteTimeout)
	defer cancel()
	_, err = w.read(ctx)
	var te *ToolError
	if errors.As(err, &te) {
		return &InvalidError{"config", te.Error()}
	}
	if err != nil {
		return err
	}
	return w.reload(ctx)
}

// SiteLog is the end of the server's log.
func (m *Manager) SiteLog(ctx context.Context, server string) ([]string, error) {
	w, err := m.webServer(server)
	if err != nil {
		return nil, err
	}
	if st, _ := m.Get(ctx, server); !st.Installed {
		return nil, ErrState
	}
	return w.log(ctx)
}

func (r SiteRequest) id() string { return r.Domain + "-" + strconv.Itoa(r.Port) }

// parseSiteID takes apart what SiteRequest.id put together, and nothing else.
func parseSiteID(id string) (domain string, port int, ok bool) {
	i := strings.LastIndexByte(id, '-')
	if i < 0 {
		return "", 0, false
	}
	port, err := strconv.Atoi(id[i+1:])
	r := SiteRequest{Domain: id[:i], Port: port}
	if err != nil || port < 1 || port > 65535 || !validSiteDomain(r.Domain) || r.id() != id {
		return "", 0, false
	}
	return r.Domain, port, true
}

var (
	domainLabel  = regexp.MustCompile(`^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$`)
	upstreamURL  = regexp.MustCompile(`^(https?)://(\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9][A-Za-z0-9._-]*):([0-9]{1,5})/?$`)
	onlyDigits   = regexp.MustCompile(`^[0-9]+$`)
	privateZones = []string{"localhost", "local", "internal", "lan", "test", "example", "invalid", "home.arpa"}
)

// validSiteDomain accepts lower-case host names and IPv4 addresses: nothing that means anything
// to nginx or Caddy, a wildcard included.
func validSiteDomain(d string) bool {
	if len(d) > maxSiteDomain {
		return false
	}
	labels := strings.Split(d, ".")
	for _, l := range labels {
		if len(l) > 63 || !domainLabel.MatchString(l) {
			return false
		}
	}
	if onlyDigits.MatchString(labels[len(labels)-1]) {
		_, err := netip.ParseAddr(d)
		return err == nil
	}
	return true
}

// publicDomain says whether a certificate authority can be asked about a valid domain.
func publicDomain(d string) bool {
	if _, err := netip.ParseAddr(d); err == nil || !strings.Contains(d, ".") {
		return false
	}
	return !slices.ContainsFunc(privateZones, func(z string) bool { return strings.HasSuffix(d, "."+z) })
}

// check brings the request into the one form the panel writes. Everything that ends up in a
// configuration file is matched against what it may consist of, so none of it can end a value.
func (r SiteRequest) check(server string) (SiteRequest, error) {
	r.Domain = strings.TrimSuffix(strings.ToLower(strings.TrimSpace(r.Domain)), ".")
	if !validSiteDomain(r.Domain) {
		return r, &InvalidError{"domain", "a host name such as blog.example.com, or an IPv4 address; a name in other letters goes in its xn-- form"}
	}
	if r.HTTPS && server != "caddy" {
		return r, &InvalidError{"https", "only Caddy gets certificates by itself"}
	}
	if r.HTTPS && !publicDomain(r.Domain) {
		return r, &InvalidError{"https", "a certificate needs a public domain name that leads to this server"}
	}
	if r.Port == 0 {
		r.Port = httpPort
		if r.HTTPS {
			r.Port = httpsPort
		}
	}
	switch {
	case r.Port < 1 || r.Port > 65535:
		return r, &InvalidError{"port", "a port from 1 to 65535"}
	case r.HTTPS && r.Port == httpPort:
		return r, &InvalidError{"port", "port 80 is for HTTP; HTTPS is usually on 443"}
	case !r.HTTPS && r.Port == httpsPort:
		return r, &InvalidError{"port", "port 443 is for HTTPS; HTTP is usually on 80"}
	}
	r.Target = strings.TrimSpace(r.Target)
	switch r.Kind {
	case SiteProxy:
		f := upstreamURL.FindStringSubmatch(r.Target)
		if f == nil {
			return r, &InvalidError{"target", "http:// or https://, a host and a port, e.g. http://127.0.0.1:3000"}
		}
		port, _ := strconv.Atoi(f[3])
		if a, ok := strings.CutPrefix(f[2], "["); ok {
			if ip, err := netip.ParseAddr(strings.TrimSuffix(a, "]")); err != nil || !ip.Is6() {
				return r, &InvalidError{"target", "not an IPv6 address: " + f[2]}
			}
		}
		if port < 1 || port > 65535 {
			return r, &InvalidError{"target", "a port from 1 to 65535"}
		}
		r.Target = f[1] + "://" + f[2] + ":" + strconv.Itoa(port)
		if localUpstream(r.Target) && slices.ContainsFunc(portsFor(r.Port, r.HTTPS), func(p sitePort) bool { return !p.udp && p.port == port }) {
			return r, &InvalidError{"target", "that is this site's own port; it would pass visitors to itself forever"}
		}
	case SiteStatic:
		if !validSiteDir(r.Target) {
			return r, &InvalidError{"target", "a full path such as /srv/blog, of letters, digits, spaces and . _ - + @ ( )"}
		}
		r.Target = path.Clean(r.Target)
		if !servableDir(r.Target) {
			return r, &InvalidError{"target", "not a directory for a web site: it holds, or may hold, what visitors must not see"}
		}
	default:
		return r, &InvalidError{"kind", "proxy or static"}
	}
	return r, nil
}

// localUpstream says whether a checked upstream is this server itself.
func localUpstream(target string) bool {
	host := upstreamURL.FindStringSubmatch(target)[2]
	if strings.EqualFold(host, "localhost") {
		return true
	}
	ip, err := netip.ParseAddr(strings.Trim(host, "[]"))
	return err == nil && (ip.Unmap().IsLoopback() || ip.IsUnspecified())
}

func validSiteDir(p string) bool {
	if !path.IsAbs(p) || len(p) > maxSiteDir || !utf8.ValidString(p) {
		return false
	}
	return !strings.ContainsFunc(p, func(c rune) bool {
		return !unicode.IsLetter(c) && !unicode.IsDigit(c) && !unicode.IsMark(c) && !strings.ContainsRune("/._-+@() ", c)
	})
}

// servableDir says whether a clean path may be a web site. Programs, settings, logs and
// databases may not, nor a directory with all of them or a whole home, nor a hidden one.
func servableDir(p string) bool {
	seg := strings.Split(strings.TrimPrefix(p, "/"), "/")
	if slices.ContainsFunc(seg, func(s string) bool { return s == "" || s[0] == '.' }) {
		return false
	}
	switch seg[0] {
	case "bin", "boot", "dev", "etc", "lost+found", "proc", "root", "run", "sbin", "sys",
		// Services see a /tmp of their own.
		"tmp":
		return false
	case "var":
		return len(seg) > 1 && seg[1] == "www"
	case "usr":
		return len(seg) > 2 && seg[1] == "share"
	case "home":
		return len(seg) > 2
	case "opt":
		return len(seg) > 1
	}
	return !strings.HasPrefix(seg[0], "lib")
}

type sitePort struct {
	port int
	udp  bool
}

func (p sitePort) String() string {
	if p.udp {
		return strconv.Itoa(p.port) + "/udp"
	}
	return strconv.Itoa(p.port) + "/tcp"
}

// portsFor are the ports a site takes. Caddy serves HTTPS over UDP too, as HTTP/3, and sends
// visitors of port 80 on to it; a port it cannot have fails its whole configuration.
func portsFor(port int, https bool) []sitePort {
	if !https {
		return []sitePort{{port: port}}
	}
	return []sitePort{{port: port}, {port: port, udp: true}, {port: httpPort}}
}

// siteFits checks r against what is on this server. old is the site r takes the place of.
func (m *Manager) siteFits(ctx context.Context, server string, conf webConfig, old *Site, r SiteRequest, lineOn LineOn) error {
	for _, s := range conf.sites {
		if old != nil && s.ID == old.ID || !slices.Contains(s.Ports, r.Port) {
			continue
		}
		if slices.Contains(s.Domains, r.Domain) {
			return &SiteConflictError{"domain", fmt.Sprintf("%s already has a site for %s on port %d", server, r.Domain, r.Port)}
		}
		if s.HTTPS != r.HTTPS {
			return &SiteConflictError{"port", fmt.Sprintf("another site of %s uses port %d the other way, one with HTTPS and one without", server, r.Port)}
		}
	}
	if slices.Contains(conf.taken, r.Port) {
		return &SiteConflictError{"port", fmt.Sprintf("%s itself passes port %d/tcp on to another program", server, r.Port)}
	}

	var has []sitePort
	if old != nil && len(old.Ports) > 0 { // one edited by hand may listen on a socket alone
		has = portsFor(old.Ports[0], old.HTTPS)
	}
	app, _ := find(server)
	for _, p := range portsFor(r.Port, r.HTTPS) {
		if name := lineOn(p.port, p.udp); name != "" && !slices.Contains(has, p) {
			return &SiteConflictError{"port", fmt.Sprintf("port %s belongs to the line %q", p, name)}
		}
		network := "tcp"
		if p.udp {
			network = "udp"
		}
		holders, err := hostport.ProcHolders(path.Join(m.fsRoot, "proc"), network)(ctx, p.port)
		if errors.Is(err, hostport.ErrUnseen) {
			return &SiteConflictError{"port", fmt.Sprintf("port %s is in use by a program the panel cannot see", p)}
		}
		if err != nil {
			return err
		}
		for _, h := range holders {
			if h.Unit == app.Units[0] {
				continue
			}
			name := h.Name
			if h.Unit != "" {
				name += " (" + h.Unit + ")"
			}
			return &SiteConflictError{"port", fmt.Sprintf("port %s is in use by %s", p, name)}
		}
	}
	if r.Kind == SiteStatic {
		return m.checkSiteDir(ctx, server, conf.account, r.Target)
	}
	return nil
}

// checkSiteDir makes sure the server can show dir, and that no link makes it a different one.
func (m *Manager) checkSiteDir(ctx context.Context, server, account, dir string) error {
	root, err := filepath.EvalSymlinks(m.fsRoot)
	if err != nil {
		return err
	}
	real, err := filepath.EvalSymlinks(filepath.Join(root, dir))
	if err != nil {
		return &InvalidError{"target", "no such directory"}
	}
	if fi, err := os.Stat(real); err != nil || !fi.IsDir() {
		return &InvalidError{"target", "not a directory"}
	}
	rel, err := filepath.Rel(root, real)
	if err != nil || !servableDir("/"+filepath.ToSlash(rel)) {
		return &InvalidError{"target", "a link to a directory that visitors must not see"}
	}
	_, stderr, err := m.runTool(ctx, nil, "runuser", "-u", account, "--", "test", "-r", dir, "-a", "-x", dir)
	// test says nothing when the answer is no; a message is runuser's own trouble.
	if err != nil && len(strings.TrimSpace(string(stderr))) == 0 {
		return &InvalidError{"target", fmt.Sprintf("%s, which runs as the account %s, may not open this directory", server, account)}
	}
	return nil
}

// ownSites reads the panel's own files in dir without the server's help.
func (m *Manager) ownSites(dir, prefix, suffix string, parse func(id, file, text string) (Site, bool)) []Site {
	entries, err := os.ReadDir(path.Join(m.fsRoot, dir))
	if err != nil {
		return nil
	}
	var out []Site
	for _, e := range entries {
		id, ok := ownSiteID(e.Name(), prefix, suffix)
		if !ok || !e.Type().IsRegular() {
			continue
		}
		file := path.Join(dir, e.Name())
		data, err := os.ReadFile(path.Join(m.fsRoot, file))
		if err != nil {
			continue
		}
		if s, ok := parse(id, file, string(data)); ok {
			out = append(out, s)
		}
	}
	return out
}

func ownSiteID(name, prefix, suffix string) (string, bool) {
	id, ok1 := strings.CutPrefix(name, prefix)
	id, ok2 := strings.CutSuffix(id, suffix)
	if !ok1 || !ok2 {
		return "", false
	}
	if _, _, ok := parseSiteID(id); !ok {
		return "", false
	}
	return id, true
}

// fileChange changes files one after another and can put all of them back.
type fileChange struct {
	root string
	back []func() error
}

// write puts text at name whole, readable by all. The directory may be missing, its parent not.
func (c *fileChange) write(name, text string) error {
	p := path.Join(c.root, name)
	if dir := path.Dir(p); os.Mkdir(dir, 0o755) == nil {
		c.back = append(c.back, func() error { return os.Remove(dir) })
		// Past the panel's umask: the server's account has to get in.
		if err := os.Chmod(dir, 0o755); err != nil {
			return err
		}
	}
	back, err := putBack(p)
	if errors.Is(err, os.ErrNotExist) {
		back = func() error { return os.Remove(p) }
	} else if err != nil {
		return err
	}
	if err := swapFile(p, []byte(text), 0o644); err != nil {
		return err
	}
	c.back = append(c.back, back)
	return nil
}

func (c *fileChange) remove(name string) error {
	p := path.Join(c.root, name)
	back, err := putBack(p)
	if err != nil {
		return err
	}
	if err := os.Remove(p); err != nil {
		return err
	}
	c.back = append(c.back, back)
	return nil
}

// append adds text to a file someone else wrote, in place: it stays the same file, with its
// owner, its mode and the link that may lead to it.
func (c *fileChange) append(name, text string) error {
	p := path.Join(c.root, name)
	f, err := os.OpenFile(p, os.O_WRONLY|os.O_APPEND, 0)
	if err != nil {
		return err
	}
	fi, err := f.Stat()
	if err == nil {
		c.back = append(c.back, func() error { return os.Truncate(p, fi.Size()) })
		_, err = io.WriteString(f, text)
	}
	if cerr := f.Close(); err == nil {
		err = cerr
	}
	return err
}

func (c *fileChange) undo() error {
	var errs []error
	for _, back := range slices.Backward(c.back) {
		errs = append(errs, back())
	}
	c.back = nil
	return errors.Join(errs...)
}

// putBack remembers the file at p. A link or anything else that is no file is not the panel's.
func putBack(p string) (func() error, error) {
	fi, err := os.Lstat(p)
	if err != nil {
		return nil, err
	}
	if !fi.Mode().IsRegular() {
		return nil, ErrState
	}
	data, err := os.ReadFile(p)
	if err != nil {
		return nil, err
	}
	return func() error { return swapFile(p, data, fi.Mode().Perm()) }, nil
}

func swapFile(p string, data []byte, mode os.FileMode) error {
	// The name starts with a dot, which neither server's pattern matches.
	f, err := os.CreateTemp(filepath.Dir(p), "."+sitePrefix+"*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	_, err = f.Write(data)
	if err == nil {
		err = f.Chmod(mode)
	}
	if err == nil {
		err = f.Sync()
	}
	if cerr := f.Close(); err == nil {
		err = cerr
	}
	if err != nil {
		return err
	}
	return os.Rename(f.Name(), p)
}

func clipLine(line string) string {
	line = strings.TrimRight(line, "\r\n")
	if len(line) > maxLineLen {
		line = line[:maxLineLen] + "…"
	}
	return line
}
