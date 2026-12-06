// Package hostfw lets a line's port in through the host's firewall when it is ufw or firewalld,
// the two the panel knows how to drive. Any other firewall, such as hand-written nftables rules,
// is left alone: the panel then tells the admin which ports to open.
package hostfw

import (
	"context"
	"errors"
	"fmt"
	"os/exec"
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
	open    []portRange
}

type portRange struct {
	from, to int
	proto    string // "" for both
}

// NewSnapshot is a firewall b that lets in exactly the rules open, as a stand-in host would.
func NewSnapshot(b Backend, open ...Rule) Snapshot {
	s := Snapshot{Backend: b}
	for _, r := range open {
		s.open = append(s.open, portRange{from: r.Port, to: r.Port, proto: r.Proto})
	}
	return s
}

// Allows says whether the firewall lets r in from anywhere. With no recognised firewall it is
// false: the panel cannot tell.
func (s Snapshot) Allows(r Rule) bool {
	for _, p := range s.open {
		if (p.proto == "" || p.proto == r.Proto) && p.from <= r.Port && r.Port <= p.to {
			return true
		}
	}
	return false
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

// parseUFW reads the IPv4 rules of `ufw status` that let a port in from anywhere:
//
//	To                         Action      From
//	--                         ------      ----
//	22/tcp                     ALLOW       Anywhere
//	8000:8100/udp              ALLOW       Anywhere                   # relays
//	443                        LIMIT       Anywhere
//	22/tcp (v6)                ALLOW       Anywhere (v6)
func parseUFW(status string) []portRange {
	var out []portRange
	for _, line := range strings.Split(status, "\n") {
		line, _, _ = strings.Cut(line, "#")
		cols := splitColumns(line)
		if len(cols) < 3 {
			continue
		}
		to, action, from := cols[0], cols[1], cols[2]
		if strings.HasSuffix(to, "(v6)") || from != "Anywhere" {
			continue
		}
		if a := strings.Fields(action); len(a) == 0 || (a[0] != "ALLOW" && a[0] != "LIMIT") || (len(a) > 1 && a[1] != "IN") {
			continue
		}
		// "8443/udp", "1.2.3.4 8443/udp" (one address) or "8443/udp on eth0"; app profiles such
		// as "Nginx Full" have no port to read and are skipped.
		for _, f := range strings.Fields(to) {
			out = append(out, parsePorts(f, ":")...)
		}
	}
	return out
}

// splitColumns splits a line of `ufw status` at runs of two or more spaces.
func splitColumns(line string) []string {
	var cols []string
	for _, c := range strings.Split(strings.TrimSpace(line), "  ") {
		if c = strings.TrimSpace(c); c != "" {
			cols = append(cols, c)
		}
	}
	return cols
}

// parseFirewalld reads `firewall-cmd --list-ports`: "443/tcp 8443/udp 2000-2100/tcp".
func parseFirewalld(list string) []portRange {
	var out []portRange
	for _, f := range strings.Fields(list) {
		if strings.Contains(f, "/") {
			out = append(out, parsePorts(f, "-")...)
		}
	}
	return out
}

// parsePorts reads "443", "443/tcp", "80,443/tcp" or "8000<sep>8100/udp"; anything else is none.
func parsePorts(spec, sep string) []portRange {
	ports, proto, _ := strings.Cut(spec, "/")
	if proto != "" && proto != "tcp" && proto != "udp" {
		return nil
	}
	var out []portRange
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
		out = append(out, portRange{from: from, to: to, proto: proto})
	}
	return out
}
