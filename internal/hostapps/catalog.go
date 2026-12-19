// Package hostapps installs and runs a short, fixed list of extra software on the server the
// panel lives on, through the distribution's own package manager and systemd, and installs a few
// AI agents through their makers' own channels.
package hostapps

// App is one entry of the catalog. Its name and description live in the frontend's translations.
type App struct {
	ID       string
	Category string
	// Packages are the Debian/Ubuntu package names; the first one decides whether the app is installed.
	Packages []string
	// RemoveToo are packages a removal names as well. Where Packages[0] is an empty package that
	// only depends on the real ones, removing it alone would leave the program installed.
	RemoveToo []string
	// With are packages the install takes from apt as well, because the app does not work without
	// them on every release though apt may not bring them along. A removal leaves them, as apt
	// leaves what came with a package: something else may use them by then.
	With []string
	// Files are settings of the panel's own that the install writes before the package goes in,
	// so the service starts with them. A removal leaves them, as apt leaves the package's own, and
	// an install keeps one already there, edited or not, as apt keeps a changed configuration file.
	Files []File
	// Units are the systemd units that make up the service, main one first. Empty for a plain tool.
	Units []string
	// Ports are the TCP ports the service binds as soon as it is installed.
	Ports []int
	// Terminal is the command line that shows a tool from apt at work in a terminal, "" when it
	// has none. An AI agent is used through its Vendor.Command.
	Terminal string
	// Vendor is set, instead of Packages, for an app its maker ships outside apt.
	Vendor *Vendor
}

// File is a whole file the install writes, readable by all, as root.
type File struct {
	Path string
	Text string
}

// Vendor is an app installed through its maker's own documented channel rather than apt, which
// SPEC section 7 allows for the AI agents alone. Every command is a literal of the catalog.
type Vendor struct {
	// Command is the program the app adds. Once installed root's shell finds it, in /usr/local/bin.
	Command string
	// Home is where the maker's installer puts Command when that is not on root's PATH; the
	// install links it into /usr/local/bin and the removal takes that link away again.
	Home string
	// Also are other places the maker's documentation installs the same app to, so that a copy
	// put there by hand shows as installed too.
	Also []string
	// InHome are where the maker's installer puts Command when an account other than root runs
	// it, relative to that account's home. Such a copy is the account's own: it is listed, run
	// only as that account, and never removed by the panel.
	InHome []string
	// Needs are Debian packages the install takes from apt first. A removal leaves them, as an apt
	// removal leaves what came with the package.
	Needs []string
	// NeedsFor is the command Needs provide, if any. When it already runs, put there some other
	// way, the install leaves apt alone: Debian's npm, for one, conflicts with the Node.js that
	// NodeSource ships with its own npm.
	NeedsFor string
	// Install and Remove are the maker's commands, each a whole argv. A removal keeps the app's
	// settings and sign-in, which live elsewhere in root's home.
	Install [][]string
	Remove  [][]string
}

const (
	CategoryWeb       = "web"
	CategoryContainer = "container"
	CategoryTools     = "tools"
	CategoryAI        = "ai"
)

const (
	// rootHome is root's home directory, where the makers' installers put the AI agents.
	rootHome = "/root"
	// linkDir is on root's PATH, and on everyone else's.
	linkDir = "/usr/local/bin"
	// scriptDir holds an installer script between its download and its run. Only root can create
	// or change anything in /var/cache.
	scriptDir = "/var/cache/mintyx"
)

// script downloads a maker's installer script and runs it once it is complete. Piped straight
// into bash, as the makers' pages show it, a download cut short would run in part. A redirect
// may not leave HTTPS.
func script(name, url string, args ...string) [][]string {
	file := scriptDir + "/" + name + ".sh"
	return [][]string{
		{"curl", "-fsSL", "--proto", "=https", "--tlsv1.2", url, "--create-dirs", "-o", file},
		append([]string{"bash", file}, args...),
		{"rm", "-f", file},
	}
}

// Catalog is deliberately closed: every command the panel runs as root is built from these
// literals, never from request data.
var Catalog = []App{
	// Before Debian 13 and Ubuntu 24.04 "nginx" only depends on one of nginx-core, -full, -light
	// or -extras. All of them need nginx-common, so removing that takes whichever is there.
	{ID: "nginx", Category: CategoryWeb, Packages: []string{"nginx"}, RemoveToo: []string{"nginx-common"}, Units: []string{"nginx.service"}, Ports: []int{80}},
	{ID: "caddy", Category: CategoryWeb, Packages: []string{"caddy"}, Units: []string{"caddy.service"}, Ports: []int{80}},
	// Stopping docker.service alone leaves the socket unit to start it again on the next client call.
	{ID: "docker", Category: CategoryContainer, Packages: []string{"docker.io"}, Units: []string{"docker.service", "docker.socket"}},
	{ID: "vnstat", Category: CategoryTools, Packages: []string{"vnstat"}, Units: []string{"vnstat.service"}},
	{ID: "iperf3", Category: CategoryTools, Packages: []string{"iperf3"}},
	{ID: "htop", Category: CategoryTools, Packages: []string{"htop"}, Terminal: "htop"},
	// fail2ban's own sshd jail, which Debian and Ubuntu turn on: an address that fails to log in
	// to SSH maxretry times within findtime is shut out of the SSH port for bantime (5, 10 min and
	// 10 min upstream). It does not watch the lines: shutting out the addresses that probe them
	// would answer a censor's probe unlike the site REALITY passes it to.
	//
	// Debian 12's fail2ban 1.0.2-2 reads sshd's messages from /var/log/auth.log, which Debian 12
	// does not keep, and so does not start (Debian bug 1037437). Debian's fix in 1.0.2-3, which
	// Debian 13 and Ubuntu 24.04 ship, is to read them from the journal; the file below does the
	// same everywhere. Where python3-systemd, which reading the journal needs, is only a
	// recommendation (Debian 12, Ubuntu 22.04), a server set to skip recommendations goes without.
	//
	// The ban itself is upstream's iptables-multiport, named here so that it is the same on every
	// release (Debian 13 picks nftables) and comes with what it runs: fail2ban only recommends
	// "nftables | iptables", and Debian 12 has nftables, so apt would leave iptables out and the
	// first ban would fail. The iptables package is the command alone; it starts nothing.
	{ID: "fail2ban", Category: CategoryTools, Packages: []string{"fail2ban"}, With: []string{"python3-systemd", "iptables"},
		Files: []File{{
			// jail.d/*.local is read last, after Debian's jail.d/defaults-debian.conf.
			Path: "/etc/fail2ban/jail.d/mintyx.local",
			Text: "# Written by Mintyx when it installed fail2ban. Mintyx leaves this file alone from then on,\n" +
				"# also when fail2ban is removed and installed again: change it as you need, e.g. add\n" +
				"# port = 2222 when sshd listens there.\n" +
				"[sshd]\n" +
				"enabled = true\n" +
				"# Not every release keeps /var/log/auth.log.\n" +
				"backend = systemd\n" +
				"banaction = iptables-multiport\n",
		}},
		Units: []string{"fail2ban.service"}, Terminal: "fail2ban-client status sshd"},

	// The AI agents are tools: no service, no port. Hermes Agent and OpenClaw can also run a
	// gateway as a service; the user sets that up over SSH with their own commands. The panel
	// looks after the gateways of Hermes Agent it finds (hermes.go), never one of OpenClaw.

	// https://code.claude.com/docs/en/setup: the recommended native installer. It checks the
	// binary against the release manifest's SHA-256, puts it under ~/.local/share/claude with a
	// launcher in ~/.local/bin, and updates it by itself. The removal is that page's.
	{ID: "claude-code", Category: CategoryAI, Vendor: &Vendor{
		Command: "claude",
		Home:    rootHome + "/.local/bin/claude",
		InHome:  []string{".local/bin/claude"},
		Needs:   []string{"curl", "ca-certificates"},
		Install: script("claude-code", "https://claude.ai/install.sh"),
		Remove: [][]string{
			{"rm", "-f", rootHome + "/.local/bin/claude"},
			{"rm", "-rf", rootHome + "/.local/share/claude"},
		},
	}},
	// https://learn.chatgpt.com/docs/codex/cli lists the npm package next to an install script.
	// The script's install has no documented removal. The npm package comes off with
	// npm uninstall -g, the command OpenAI's own install script uses to take it away. Debian's
	// npm installs into /usr/local. --engine-strict turns a Node.js older than the package asks
	// for (16, more than Ubuntu 22.04 has) into a failure that says so. Also: where the install
	// script puts it.
	{ID: "codex", Category: CategoryAI, Vendor: &Vendor{
		Command:  "codex",
		Also:     []string{rootHome + "/.local/bin/codex"},
		InHome:   []string{".local/bin/codex"},
		Needs:    []string{"nodejs", "npm"},
		NeedsFor: "npm",
		Install:  [][]string{{"npm", "install", "-g", "--engine-strict", "@openai/codex"}},
		Remove:   [][]string{{"npm", "uninstall", "-g", "@openai/codex"}},
	}},
	// https://hermesagent.com/docs/getting-started/installation: the install script for servers,
	// fetched from where the README of github.com/NousResearch/hermes-agent points, on Nous
	// Research's own domain.
	// --non-interactive skips the setup wizard and the gateway question. The script itself
	// fetches a pinned, SHA-256-checked uv, and uv a Python and the locked dependencies. The
	// removal is the CLI's own; without --full it keeps the settings and data in ~/.hermes.
	{ID: "hermes-agent", Category: CategoryAI, Vendor: &Vendor{
		Command: "hermes",
		Home:    rootHome + "/.local/bin/hermes",
		InHome:  []string{".local/bin/hermes"},
		Needs:   []string{"git", "curl", "ca-certificates", "libatomic1"},
		Install: script("hermes-agent", "https://hermes-agent.nousresearch.com/install.sh", "--non-interactive"),
		Remove:  [][]string{{rootHome + "/.local/bin/hermes", "uninstall", "--yes"}},
	}},
	// https://docs.openclaw.ai/install/installer: install-cli.sh keeps OpenClaw and a Node.js of
	// its own under one prefix. OpenClaw needs Node.js 24.16 or later, newer than stable Debian or
	// the Ubuntu LTS releases ship; this script fetches it from nodejs.org and checks its SHA-256,
	// where install.sh would add the NodeSource apt source. A prefix of its own (/opt/openclaw is
	// the page's example) keeps the program apart from the settings in ~/.openclaw and holds
	// nothing else, so the removal can take it whole: https://docs.openclaw.ai/install/uninstall
	// only warns against deleting a prefix that is shared. Also: the script's default prefix.
	{ID: "openclaw", Category: CategoryAI, Vendor: &Vendor{
		Command: "openclaw",
		Home:    "/opt/openclaw/bin/openclaw",
		Also:    []string{rootHome + "/.openclaw/bin/openclaw"},
		InHome:  []string{".openclaw/bin/openclaw"},
		Needs:   []string{"git", "curl", "ca-certificates"},
		Install: script("openclaw", "https://openclaw.ai/install-cli.sh", "--prefix", "/opt/openclaw", "--no-onboard"),
		Remove:  [][]string{{"rm", "-rf", "/opt/openclaw"}},
	}},
}

func find(id string) (App, bool) {
	for _, a := range Catalog {
		if a.ID == id {
			return a, true
		}
	}
	return App{}, false
}

// places are where the app's command may be: where root's shell looks first, then where the
// maker's installer puts it, then the other documented places.
func (v *Vendor) places() []string {
	p := []string{linkDir + "/" + v.Command, "/usr/bin/" + v.Command}
	if v.Home != "" {
		p = append(p, v.Home)
	}
	return append(p, v.Also...)
}
