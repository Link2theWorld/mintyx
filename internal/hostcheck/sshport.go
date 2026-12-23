package hostcheck

import (
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
)

// SSHPortOptions are for tests; the zero value looks at the real host.
type SSHPortOptions struct {
	// Config returns sshd's effective configuration as `sshd -T` prints it; nil runs sshd.
	Config Runner
	// Sockets returns what `systemctl show` says of the SSH socket units; nil runs systemctl.
	Sockets Runner
	// ProcDir is where procfs is mounted; "" is /proc.
	ProcDir string
}

// SSHPorts are the TCP ports SSH is reached on, lowest first: the ones sshd is configured for, the
// ones it listens on now, which differ until it is restarted, and the ones systemd listens on for
// it. When none can be found it is 22: closing a firewall relies on this to leave the way in open.
func SSHPorts(ctx context.Context, o SSHPortOptions) []int {
	if o.Config == nil {
		o.Config = runSSHD
	}
	if o.Sockets == nil {
		o.Sockets = showSSHSockets
	}
	if o.ProcDir == "" {
		o.ProcDir = "/proc"
	}
	ctx, cancel := context.WithTimeout(ctx, runTimeout)
	defer cancel()
	ports := sshListeners(o.ProcDir)
	if out, err := o.Config(ctx); err == nil {
		ports = append(ports, configuredPorts(out)...)
	}
	if out, err := o.Sockets(ctx); err == nil {
		ports = append(ports, socketPorts(out)...)
	}
	if len(ports) == 0 {
		return []int{22}
	}
	slices.Sort(ports)
	return slices.Compact(ports)
}

// configuredPorts reads "port 22" and "listenaddress [::]:22" of `sshd -T`.
func configuredPorts(out string) []int {
	var ports []int
	for line := range strings.Lines(out) {
		key, value, _ := strings.Cut(strings.TrimSpace(line), " ")
		switch strings.ToLower(key) {
		case "port":
			ports = appendPort(ports, value)
		case "listenaddress":
			// Newer versions add " rdomain <name>".
			addr, _, _ := strings.Cut(value, " ")
			ports = appendPort(ports, addr[strings.LastIndexByte(addr, ':')+1:])
		}
	}
	return ports
}

func showSSHSockets(ctx context.Context) (string, error) {
	out, err := exec.CommandContext(ctx, "systemctl", "show", "-p", "ActiveState", "-p", "Listen", "ssh.socket", "sshd.socket").Output()
	return string(out), err
}

// socketPorts reads "Listen=[::]:22 (Stream)" of the units that are active. A unit that listens
// on several addresses prints a line for each; an empty line ends a unit.
func socketPorts(out string) []int {
	var ports []int
	for unit := range strings.SplitSeq(out, "\n\n") {
		if !slices.Contains(strings.Fields(unit), "ActiveState=active") {
			continue
		}
		for _, f := range strings.Fields(unit) {
			f = strings.TrimPrefix(f, "Listen=")
			if i := strings.LastIndexByte(f, ':'); i >= 0 {
				ports = appendPort(ports, f[i+1:])
			}
		}
	}
	return ports
}

func appendPort(ports []int, s string) []int {
	if p, err := strconv.Atoi(strings.TrimSpace(s)); err == nil && p > 0 && p < 1<<16 {
		return append(ports, p)
	}
	return ports
}

// sshListeners finds the ports a running SSH server listens on.
func sshListeners(proc string) []int {
	byInode := map[string]int{}
	for _, name := range []string{"net/tcp", "net/tcp6"} {
		data, err := os.ReadFile(filepath.Join(proc, name))
		if err != nil {
			continue
		}
		for line := range strings.Lines(string(data)) {
			f := strings.Fields(line)
			if len(f) < 10 || f[3] != "0A" {
				continue
			}
			if p, err := strconv.ParseUint(f[1][strings.LastIndexByte(f[1], ':')+1:], 16, 16); err == nil {
				byInode["socket:["+f[9]+"]"] = int(p)
			}
		}
	}
	entries, err := os.ReadDir(proc)
	if err != nil {
		return nil
	}
	var ports []int
	for _, e := range entries {
		if _, err := strconv.Atoi(e.Name()); err != nil {
			continue
		}
		dir := filepath.Join(proc, e.Name())
		comm, _ := os.ReadFile(filepath.Join(dir, "comm"))
		if name := strings.TrimSpace(string(comm)); name != "sshd" && name != "dropbear" {
			continue
		}
		fds, err := os.ReadDir(filepath.Join(dir, "fd"))
		if err != nil {
			continue
		}
		for _, fd := range fds {
			if target, err := os.Readlink(filepath.Join(dir, "fd", fd.Name())); err == nil && byInode[target] != 0 {
				ports = append(ports, byInode[target])
			}
		}
	}
	return ports
}
