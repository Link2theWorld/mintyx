// Package hostfw lets a line's port in through the host's firewall when it is ufw or firewalld,
// the two the panel knows how to drive. Any other firewall, such as hand-written nftables rules,
// is left alone: the panel then tells the admin which ports to open.
package hostfw

import (
	"context"
	"errors"
	"fmt"
	"os/exec"
	"regexp"
	"slices"
	"strconv"
	"strings"
)

// Backend is the firewall in charge of the host.
type Backend string

const (
	// None means no firewall the panel recognises is on. There may still be one, such as
	// nftables rules of the admin's own.
	None      Backend = ""
	UFW       Backend = "ufw"
	Firewalld Backend = "firewalld"
)

// Rule is a port to let in from anywhere.
type Rule struct {
	Port int
	// Proto is "tcp" or "udp".
	Proto string
}

func (r Rule) String() string { return strconv.Itoa(r.Port) + "/" + r.Proto }

// Comment marks the ufw rules the panel adds, so an admin reading `ufw status` knows whose they are.
const Comment = "mintyx"

// Snapshot is what the firewall lets in at one moment.
type Snapshot struct {
	Backend Backend
	open    []Opening
}

// Opening is a port, or a range of them, the firewall lets in from anywhere.
type Opening struct {
	From, To int
	// Proto is "tcp", "udp" or "" for both.
	Proto string
	// Fixed is a rule Withdraw does not take back: it says more than a port, such as an
	// application profile, several ports at once, one address, one interface or logging.
	Fixed bool
	// limit is ufw's rule that also slows down whoever connects too often.
	limit bool
}

// Covers says whether o lets r in.
func (o Opening) Covers(r Rule) bool {
	return (o.Proto == "" || o.Proto == r.Proto) && o.From <= r.Port && r.Port <= o.To
}

// NewSnapshot is a firewall b that lets in exactly the rules open, as a stand-in host would.
func NewSnapshot(b Backend, open ...Rule) Snapshot {
	s := Snapshot{Backend: b}
	for _, r := range open {
		s.open = append(s.open, Opening{From: r.Port, To: r.Port, Proto: r.Proto})
	}
	return s
}

// Allows says whether the firewall lets r in from anywhere. With no recognised firewall it is
// false: the panel cannot tell.
func (s Snapshot) Allows(r Rule) bool {
	return slices.ContainsFunc(s.open, func(o Opening) bool { return o.Covers(r) })
}

// Options are for tests; the zero value drives the real host.
type Options struct {
	// Exec runs a command and returns its combined output; nil runs it on this host.
	Exec func(ctx context.Context, name string, args ...string) ([]byte, error)
}

// Firewall drives the host's ufw or firewalld. It needs root, as the panel runs on a server.
type Firewall struct {
	exec func(ctx context.Context, name string, args ...string) ([]byte, error)
}

func New(o Options) *Firewall {
	f := &Firewall{exec: o.Exec}
	if f.exec == nil {
		f.exec = func(ctx context.Context, name string, args ...string) ([]byte, error) {
			if _, err := exec.LookPath(name); err != nil {
				return nil, err
			}
			return exec.CommandContext(ctx, name, args...).CombinedOutput()
		}
	}
	return f
}

// Look finds the firewall that is on and what it lets in. ufw wins when both are on, as ufw
// writes the rules then. A firewall that cannot be read counts as none.
func (f *Firewall) Look(ctx context.Context) Snapshot {
	if out, err := f.exec(ctx, "ufw", "status"); err == nil && ufwActive(string(out)) {
		return Snapshot{Backend: UFW, open: parseUFW(string(out))}
	}
	if out, err := f.exec(ctx, "firewall-cmd", "--state"); err == nil && strings.TrimSpace(string(out)) == "running" {
		ports, err := f.exec(ctx, "firewall-cmd", "--list-ports")
		if err != nil {
			return Snapshot{Backend: Firewalld}
		}
		return Snapshot{Backend: Firewalld, open: parseFirewalld(string(ports))}
	}
	return Snapshot{}
}

// List is everything the firewall that is on lets in from anywhere, for showing to the admin. It
// also resolves what Look leaves out: ufw's application profiles and firewalld's services.
func (f *Firewall) List(ctx context.Context) (Backend, []Opening) {
	if out, err := f.exec(ctx, "ufw", "status", "verbose"); err == nil && ufwActive(string(out)) {
		return UFW, parseUFW(string(out))
	}
	snap := f.Look(ctx)
	if snap.Backend != Firewalld {
		return snap.Backend, snap.open
	}
	open := snap.open
	services, err := f.exec(ctx, "firewall-cmd", "--list-services")
	if err != nil {
		return Firewalld, open
	}
	for _, name := range strings.Fields(string(services)) {
		out, err := f.exec(ctx, "firewall-cmd", "--info-service="+name)
		if err != nil {
			continue
		}
		for line := range strings.Lines(string(out)) {
			if ports, ok := strings.CutPrefix(strings.TrimSpace(line), "ports:"); ok {
				for _, o := range parseFirewalld(ports) {
					o.Fixed = true
					open = append(open, o)
				}
			}
		}
	}
	return Firewalld, open
}

// Withdraw takes back an opening List gave, whoever added it.
func (f *Firewall) Withdraw(ctx context.Context, b Backend, o Opening) error {
	if o.Fixed || o.From < 1 || o.To < o.From || o.To > 65535 || (o.Proto != "" && o.Proto != "tcp" && o.Proto != "udp") {
		return fmt.Errorf("hostfw: cannot take back %s", o)
	}
	switch b {
	case UFW:
		action := "allow"
		if o.limit {
			action = "limit"
		}
		return f.run(ctx, "ufw", "delete", action, o.spec(":"))
	case Firewalld:
		if err := f.run(ctx, "firewall-cmd", "--remove-port="+o.spec("-")); err != nil {
			return err
		}
		return f.run(ctx, "firewall-cmd", "--permanent", "--remove-port="+o.spec("-"))
	}
	return fmt.Errorf("hostfw: no firewall to close %s in", o)
}

func (o Opening) String() string { return o.spec("-") }

func (o Opening) spec(sep string) string {
	s := strconv.Itoa(o.From)
	if o.To != o.From {
		s += sep + strconv.Itoa(o.To)
	}
	if o.Proto != "" {
		s += "/" + o.Proto
	}
	return s
}

// Open lets r in, in the running firewall and in the one loaded at boot.
func (f *Firewall) Open(ctx context.Context, b Backend, r Rule) error {
	if err := checkRule(r); err != nil {
		return err
	}
	switch b {
	case UFW:
		return f.run(ctx, "ufw", "allow", r.String(), "comment", Comment)
	case Firewalld:
		if err := f.run(ctx, "firewall-cmd", "--add-port="+r.String()); err != nil {
			return err
		}
		if err := f.run(ctx, "firewall-cmd", "--permanent", "--add-port="+r.String()); err != nil {
			return errors.Join(err, f.run(context.WithoutCancel(ctx), "firewall-cmd", "--remove-port="+r.String()))
		}
		return nil
	}
	return fmt.Errorf("hostfw: no firewall to open %s in", r)
}

// Close takes back a rule Open added. A rule already gone is not an error.
func (f *Firewall) Close(ctx context.Context, b Backend, r Rule) error {
	if err := checkRule(r); err != nil {
		return err
	}
	switch b {
	case UFW:
		return f.run(ctx, "ufw", "delete", "allow", r.String())
	case Firewalld:
		if err := f.run(ctx, "firewall-cmd", "--remove-port="+r.String()); err != nil {
			return err
		}
		return f.run(ctx, "firewall-cmd", "--permanent", "--remove-port="+r.String())
	}
	return fmt.Errorf("hostfw: no firewall to close %s in", r)
}

func checkRule(r Rule) error {
	if r.Port < 1 || r.Port > 65535 || (r.Proto != "tcp" && r.Proto != "udp") {
		return fmt.Errorf("hostfw: bad rule %s", r)
	}
	return nil
}

func (f *Firewall) run(ctx context.Context, name string, args ...string) error {
	out, err := f.exec(ctx, name, args...)
	if err != nil {
		msg := strings.TrimSpace(string(out))
		if msg == "" {
			return fmt.Errorf("%s %s: %w", name, strings.Join(args, " "), err)
		}
		return fmt.Errorf("%s %s: %w: %s", name, strings.Join(args, " "), err, msg)
	}
	return nil
}

func ufwActive(status string) bool {
	first, _, _ := strings.Cut(strings.TrimSpace(status), "\n")
	return strings.TrimSpace(first) == "Status: active"
}

// ufwRule is a rule line of `ufw status`. ufw pads the first column to 26 characters, and one
// longer than that has a single space after it.
var ufwRule = regexp.MustCompile(`^(\S.*?)\s+(ALLOW|LIMIT)(?: IN)?\s+(.*)$`)

// parseUFW reads the IPv4 rules of `ufw status`, or of `ufw status verbose`, that let a port in
// from anywhere:
//
//	To                         Action      From
//	--                         ------      ----
//	22/tcp                     ALLOW       Anywhere
//	8000:8100/udp              ALLOW       Anywhere                   # relays
//	443                        LIMIT       Anywhere
//	80,443/tcp (Nginx Full)    ALLOW IN    Anywhere
//	22/tcp (v6)                ALLOW       Anywhere (v6)
func parseUFW(status string) []Opening {
	var out []Opening
	for line := range strings.Lines(status) {
		line, _, _ = strings.Cut(line, "#")
		m := ufwRule.FindStringSubmatch(strings.TrimSpace(line))
		if m == nil {
			continue
		}
		to, limit := m[1], m[2] == "LIMIT"
		// A rule that also logs has "(log)" in a column of its own; `ufw delete` does not find it by
		// its port, though it exits 0.
		from, logs, _ := strings.Cut(m[3], "  ")
		if from != "Anywhere" || strings.HasSuffix(to, "(v6)") {
			continue
		}
		// "8443/udp", "1.2.3.4 8443/udp" (one address), "8443/udp on eth0" or, in the verbose
		// list, "80,443/tcp (Nginx Full)"; the plain list has a profile's name alone, with no port
		// to read.
		words := strings.Fields(to)
		for i, f := range words {
			if strings.HasPrefix(f, "(") || (i > 0 && words[i-1] == "on") {
				break
			}
			ports := parsePorts(f, ":")
			for _, o := range ports {
				o.limit, o.Fixed = limit, len(words) > 1 || len(ports) > 1 || strings.TrimSpace(logs) != ""
				out = append(out, o)
			}
		}
	}
	return out
}

// parseFirewalld reads `firewall-cmd --list-ports`: "443/tcp 8443/udp 2000-2100/tcp".
func parseFirewalld(list string) []Opening {
	var out []Opening
	for _, f := range strings.Fields(list) {
		if strings.Contains(f, "/") {
			out = append(out, parsePorts(f, "-")...)
		}
	}
	return out
}

// parsePorts reads "443", "443/tcp", "80,443/tcp" or "8000<sep>8100/udp"; anything else is none.
func parsePorts(spec, sep string) []Opening {
	ports, proto, _ := strings.Cut(spec, "/")
	if proto != "" && proto != "tcp" && proto != "udp" {
		return nil
	}
	var out []Opening
	for _, p := range strings.Split(ports, ",") {
		lo, hi, isRange := strings.Cut(p, sep)
		from, err := strconv.Atoi(lo)
		if err != nil {
			return nil
		}
		to := from
		if isRange {
			if to, err = strconv.Atoi(hi); err != nil {
				return nil
			}
		}
		out = append(out, Opening{From: from, To: to, Proto: proto})
	}
	return out
}
