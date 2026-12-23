package hostapps

import (
	"bytes"
	"context"
	"errors"
	"io"
	"io/fs"
	"os"
	"path"
	"slices"
	"strconv"
	"strings"
	"time"
)

const (
	nginxConf      = "/etc/nginx/nginx.conf"
	nginxSiteDir   = "/etc/nginx/conf.d"
	nginxAccount   = "www-data" // Debian's; nginx.org's package sets another with the user directive
	nginxAccessLog = "/var/log/nginx/access.log"
	nginxErrorLog  = "/var/log/nginx/error.log"
	// maxLogTail is how much of the end of each log is read for its last lines.
	maxLogTail = 128 << 10
)

type nginxSites struct{ m *Manager }

func (n nginxSites) file(id string) string {
	return nginxSiteDir + "/" + sitePrefix + id + ".conf"
}

// include has nothing to do: every package's nginx.conf reads conf.d. One changed not to shows
// in that the site is missing from what nginx -T prints.
func (nginxSites) include(*fileChange) error { return nil }

func (n nginxSites) reload(ctx context.Context) error {
	_, err := n.m.tool(ctx, nil, "systemctl", "reload", "nginx.service")
	return err
}

// read takes the sites from nginx -T, which checks the configuration and prints every file of
// it, but prints nothing when the check fails.
func (n nginxSites) read(ctx context.Context) (webConfig, error) {
	out, err := n.m.tool(ctx, nil, "nginx", "-T")
	if err != nil {
		return webConfig{account: nginxAccount, sites: n.m.ownSites(nginxSiteDir, sitePrefix, ".conf", func(_, file, text string) (Site, bool) {
			for _, d := range parseNginx(text, file) {
				if d.name() == "server" {
					return nginxSite(d), true
				}
			}
			return Site{}, false
		})}, err
	}
	conf := webConfig{account: nginxAccount}
	for _, d := range parseNginxDump(string(out)) {
		switch d.name() {
		case "user":
			if len(d.args) > 1 {
				conf.account = d.args[1]
			}
		case "http":
			for _, s := range d.block {
				if s.name() == "server" {
					conf.sites = append(conf.sites, nginxSite(s))
				}
			}
		case "stream", "mail":
			for _, s := range d.block {
				if s.name() == "server" {
					ports, _ := nginxListen(s)
					conf.taken = append(conf.taken, ports...)
				}
			}
		}
	}
	return conf, nil
}

// render writes the site's file. The checked values hold nothing that ends a directive, a quote
// or a block, and no $.
func (n nginxSites) render(r SiteRequest) string {
	var b strings.Builder
	b.WriteString(siteComment)
	if r.Kind == SiteProxy {
		// Each file brings the maps, so that none depends on another; nginx takes the same one twice.
		// $host is the name nginx went by, while $http_host may be any other the visitor sent along
		// with a full address in the request line; only its port is taken over.
		b.WriteString(`map $http_upgrade $mintyx_connection {
    default upgrade;
    ''      close;
}
map $http_host $mintyx_port {
    default "";
    "~(:[0-9]+)$" $1;
}

`)
	}
	port := strconv.Itoa(r.Port)
	b.WriteString("server {\n    listen " + port + ";\n")
	// Without IPv6 in the kernel nginx cannot open the socket and does not start.
	if _, err := os.Stat(path.Join(n.m.fsRoot, "/proc/net/if_inet6")); err == nil {
		b.WriteString("    listen [::]:" + port + ";\n")
	}
	b.WriteString("    server_name " + r.Domain + ";\n")
	if r.Kind == SiteStatic {
		b.WriteString(`    root "` + r.Target + `";
    index index.html index.htm;

    location / {
        try_files $uri $uri/ =404;
    }

    # Hidden files, such as .git and .env, are not for visitors.
    location ~ "/\.(?!well-known(/|$))" {
        return 404;
    }
}
`)
		return b.String()
	}
	b.WriteString(`    # The program behind decides how much it takes.
    client_max_body_size 0;

    location / {
        proxy_pass ` + r.Target + `;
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
`)
	if strings.HasPrefix(r.Target, "https:") {
		b.WriteString("        proxy_ssl_server_name on;\n")
	}
	b.WriteString("    }\n}\n")
	return b.String()
}

// nginxDirective is one directive of a configuration, with what its block holds if it has one.
type nginxDirective struct {
	args  []string // its name first
	block []nginxDirective
	file  string
}

func (d nginxDirective) name() string {
	if len(d.args) == 0 {
		return ""
	}
	return d.args[0]
}

type nginxParser struct {
	text string
	pos  int
	file string
}

// parseNginx reads a configuration nginx has accepted; of any other it makes what it can.
func parseNginx(text, file string) []nginxDirective {
	p := nginxParser{text: text, file: file}
	return p.block()
}

func (p *nginxParser) block() []nginxDirective {
	var out []nginxDirective
	var args []string
	for {
		word, kind := p.next()
		switch kind {
		case 'w':
			args = append(args, word)
		case ';':
			if len(args) > 0 {
				out = append(out, nginxDirective{args: args, file: p.file})
			}
			args = nil
		case '{':
			out = append(out, nginxDirective{args: args, block: p.block(), file: p.file})
			args = nil
		default:
			return out
		}
	}
}

// next returns the next word, as kind 'w', or one of ; { }, or 0 at the end.
func (p *nginxParser) next() (word string, kind byte) {
	for p.pos < len(p.text) {
		switch c := p.text[p.pos]; c {
		case ' ', '\t', '\r', '\n':
			p.pos++
		case '#':
			i := strings.IndexByte(p.text[p.pos:], '\n')
			if i < 0 {
				p.pos = len(p.text)
				break
			}
			p.pos += i
		case ';', '{', '}':
			p.pos++
			return "", c
		case '"', '\'':
			p.pos++
			return p.until(func(b byte, _ int) bool { return b == c }, true), 'w'
		default:
			return p.until(func(b byte, i int) bool {
				return strings.IndexByte(" \t\r\n;", b) >= 0 || b == '{' && p.text[i-1] != '$'
			}, false), 'w'
		}
	}
	return "", 0
}

// until takes the text up to the first byte end accepts, over any behind a backslash. That byte
// is taken as well in a quoted word, where a backslash may hide a quote.
func (p *nginxParser) until(end func(b byte, i int) bool, quoted bool) string {
	var b strings.Builder
	for ; p.pos < len(p.text); p.pos++ {
		c := p.text[p.pos]
		if c == '\\' && p.pos+1 < len(p.text) {
			p.pos++
			if next := p.text[p.pos]; !quoted || next != '"' && next != '\'' && next != '\\' {
				b.WriteByte(c)
			}
			b.WriteByte(p.text[p.pos])
			continue
		}
		if end(c, p.pos) {
			if quoted {
				p.pos++
			}
			break
		}
		b.WriteByte(c)
	}
	return b.String()
}

// nginxDump is what nginx -T prints: each file once, under a comment with its name.
type nginxDump struct {
	order []string
	files map[string][]nginxDirective
}

// parseNginxDump puts the files back together the way nginx reads them, each include replaced
// with what it takes in.
func parseNginxDump(text string) []nginxDirective {
	d := nginxDump{files: map[string][]nginxDirective{}}
	name := ""
	var body strings.Builder
	add := func() {
		if name != "" {
			d.order = append(d.order, name)
			d.files[name] = parseNginx(body.String(), name)
		}
		body.Reset()
	}
	for line := range strings.Lines(text) {
		if f, ok := strings.CutPrefix(line, "# configuration file "); ok {
			if f, ok = strings.CutSuffix(strings.TrimRight(f, "\r\n"), ":"); ok && path.IsAbs(f) {
				add()
				name = f
				continue
			}
		}
		body.WriteString(line)
	}
	add()
	if len(d.order) == 0 {
		return nil
	}
	return d.expand(d.files[d.order[0]], 0)
}

func (d nginxDump) expand(in []nginxDirective, depth int) []nginxDirective {
	var out []nginxDirective
	for _, dir := range in {
		if dir.name() != "include" || len(dir.args) != 2 {
			dir.block = d.expand(dir.block, depth)
			out = append(out, dir)
			continue
		}
		pattern := dir.args[1]
		if !path.IsAbs(pattern) {
			pattern = path.Join(path.Dir(nginxConf), pattern)
		}
		for _, name := range d.order {
			// nginx refuses files that include each other, so the depth is only a safeguard.
			if ok, _ := path.Match(pattern, name); ok && depth < 16 {
				out = append(out, d.expand(d.files[name], depth+1)...)
			}
		}
	}
	return out
}

func nginxSite(server nginxDirective) Site {
	s := Site{File: server.file, Kind: SiteOther}
	if path.Dir(s.File) == nginxSiteDir {
		s.ID, _ = ownSiteID(path.Base(s.File), sitePrefix, ".conf")
	}
	s.Ports, s.HTTPS = nginxListen(server)
	root, front := "", ""
	elsewhere := false // some of it is passed on, or answered without a file
	for _, d := range server.block {
		switch d.name() {
		case "server_name":
			for _, name := range d.args[1:] {
				// "_" is how a server for every name is commonly written.
				if name != "" && name != "_" {
					s.Domains = append(s.Domains, strings.ToLower(name))
				}
			}
		case "root":
			if root == "" && len(d.args) > 1 {
				root = d.args[1]
			}
		case "return", "rewrite":
			elsewhere = true
		case "location":
			whole := len(d.args) == 2 && d.args[1] == "/"
			if nginxPasses(d.block) {
				elsewhere = true
			}
			for _, in := range d.block {
				if !whole || len(in.args) < 2 {
					continue
				}
				switch in.name() {
				case "proxy_pass":
					front = in.args[1]
				case "root":
					root = in.args[1]
				case "return", "alias":
					elsewhere = true
				}
			}
		}
	}
	switch {
	case front != "":
		s.Kind, s.Target = SiteProxy, front
	case root != "" && !elsewhere:
		s.Kind, s.Target = SiteStatic, root
	}
	return s
}

// nginxPasses says whether a location hands requests to another program.
func nginxPasses(block []nginxDirective) bool {
	return slices.ContainsFunc(block, func(d nginxDirective) bool {
		return strings.HasSuffix(d.name(), "_pass") || nginxPasses(d.block)
	})
}

// nginxListen are the ports of a server block and whether it speaks TLS on them.
func nginxListen(server nginxDirective) (ports []int, tls bool) {
	listens := false
	for _, d := range server.block {
		if len(d.args) < 2 {
			continue
		}
		if d.name() == "ssl" && d.args[1] == "on" {
			tls = true
		}
		if d.name() != "listen" {
			continue
		}
		listens = true
		if slices.Contains(d.args[2:], "ssl") || slices.Contains(d.args[2:], "quic") {
			tls = true
		}
		if port := nginxPort(d.args[1]); port != 0 && !slices.Contains(ports, port) {
			ports = append(ports, port)
		}
	}
	if !listens {
		ports = []int{httpPort}
	}
	slices.Sort(ports)
	return ports, tls
}

// nginxPort is the port of a listen address: 80, *:80, 127.0.0.1:80, [::]:80. An address alone
// means port 80; a unix socket has none.
func nginxPort(addr string) int {
	if strings.HasPrefix(addr, "unix:") {
		return 0
	}
	if port, err := strconv.Atoi(addr); err == nil {
		return port
	}
	if i := strings.LastIndexByte(addr, ':'); i > strings.LastIndexByte(addr, ']') {
		port, _ := strconv.Atoi(addr[i+1:])
		return port
	}
	return httpPort
}

// log is the end of both of nginx's logs, the visits and the errors, in the order they happened.
func (n nginxSites) log(context.Context) ([]string, error) {
	visits, err := n.m.logTail(nginxAccessLog)
	if err != nil {
		return nil, err
	}
	failures, err := n.m.logTail(nginxErrorLog)
	if err != nil {
		return nil, err
	}
	return mergeNginxLogs(visits, failures, time.Local), nil
}

// logTail is the last lines of a log, none when it is not there.
func (m *Manager) logTail(name string) ([]string, error) {
	f, err := os.Open(path.Join(m.fsRoot, name))
	if errors.Is(err, fs.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	defer f.Close()
	fi, err := f.Stat()
	if err != nil {
		return nil, err
	}
	skip := max(fi.Size()-maxLogTail, 0)
	data, err := io.ReadAll(io.NewSectionReader(f, skip, maxLogTail))
	if err != nil {
		return nil, err
	}
	if skip > 0 {
		// The first line is cut off.
		_, data, _ = bytes.Cut(data, []byte("\n"))
	}
	var out []string
	for line := range strings.Lines(string(data)) {
		out = append(out, clipLine(line))
	}
	return out[max(len(out)-siteLogLines, 0):], nil
}

func mergeNginxLogs(visits, failures []string, zone *time.Location) []string {
	type entry struct {
		at   time.Time
		line string
	}
	var all []entry
	add := func(lines []string, when func(string) (time.Time, error)) {
		// A line without a time belongs to the one before it.
		var last time.Time
		for _, l := range lines {
			if at, err := when(l); err == nil {
				last = at
			}
			all = append(all, entry{last, l})
		}
	}
	add(visits, func(l string) (time.Time, error) {
		_, l, _ = strings.Cut(l, "[")
		l, _, _ = strings.Cut(l, "]")
		return time.Parse("02/Jan/2006:15:04:05 -0700", l)
	})
	add(failures, func(l string) (time.Time, error) {
		const layout = "2006/01/02 15:04:05"
		return time.ParseInLocation(layout, l[:min(len(l), len(layout))], zone)
	})
	slices.SortStableFunc(all, func(a, b entry) int { return a.at.Compare(b.at) })
	out := []string{}
	for _, e := range all[max(len(all)-siteLogLines, 0):] {
		out = append(out, e.line)
	}
	return out
}
