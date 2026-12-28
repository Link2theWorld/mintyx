// Package deploytest is a pretend VPS for tests: a loopback SSH server that reacts to the
// deployer's scripts the way a Linux host would, with a real panel behind its "loopback".
package deploytest

import (
	"bufio"
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http/httptest"
	"net/netip"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"golang.org/x/crypto/ssh"

	"github.com/Link2theWorld/mintyx/internal/app"
	"github.com/Link2theWorld/mintyx/internal/certauto"
	"github.com/Link2theWorld/mintyx/internal/deploy/sshtest"
	"github.com/Link2theWorld/mintyx/internal/hostfw"
	"github.com/Link2theWorld/mintyx/internal/hostport"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/panel"
	"github.com/Link2theWorld/mintyx/internal/store"
)

const (
	User     = "deployer"
	Password = "vps-login-password"
)

// Ran is one script the VPS executed, with the variables it was given.
type Ran struct {
	Name   string
	AsRoot bool
	Vars   map[string]string
}

// VPS holds the knobs a test turns. Change them only through the methods or before connecting.
type VPS struct {
	SSH *sshtest.Server

	mu sync.Mutex
	// Root makes the login user uid 0; otherwise sudo decides.
	Root           bool
	SudoNoPassword bool
	// SudoPassword is what `sudo -S` accepts; "" means the user may not use sudo at all.
	SudoPassword string
	OS           string
	Machine      string
	Systemd      bool
	// Firewall is "ufw", "firewalld" or "" for none active.
	Firewall string
	// CorruptUploads flips a byte of every upload in transit.
	CorruptUploads bool
	// CoverSite is what the panel's draft suggests; "" makes it suggest nothing.
	CoverSite string

	// IgnoreAuthorizedKeys emulates an sshd that does not honour the user's authorized_keys.
	IgnoreAuthorizedKeys bool
	// BreakKeysWithPasswords emulates a server where turning passwords off also kills key login.
	BreakKeysWithPasswords bool
	// DropSSHConnectionAfterKeyLoginApply emulates a short listener gap during sshd reload.
	DropSSHConnectionAfterKeyLoginApply bool
	// OtherConfigKeepsPasswords emulates another sshd config file that wins over the drop-in.
	OtherConfigKeepsPasswords bool
	// SSHDSilent emulates an sshd whose `sshd -T` fails, so its settings cannot be read.
	SSHDSilent bool
	// XrayInstalled is the digest of the Xray on the server, "" for none.
	XrayInstalled string
	// CaddyUnreachable emulates a server that cannot download Caddy for Naive lines.
	CaddyUnreachable bool
	// CaddyInstalled is the digest of the caddy-naive on the server, "" for none.
	CaddyInstalled string
	// ReleasePanels maps "TAG/mintyx-linux-<arch>" to the binary served for panel-release-install.
	ReleasePanels map[string][]byte
	// ReleaseChecksums maps "TAG" to the raw SHA256SUMS.txt served for panel-release-install;
	// when nil, digests are derived automatically from ReleasePanels entries under TAG.
	ReleaseChecksums map[string]string
	// ReleaseUnreachable emulates a server unable to reach GitHub Releases for panel downloads.
	ReleaseUnreachable bool
	// CertProblem makes the panel fail to get a certificate for that reason (a certauto.Problem);
	// "" gets every certificate asked for.
	CertProblem certauto.Problem
	// PanelListenAddr is the loopback address the fake panel answers on; empty means "127.0.0.1:8088".
	PanelListenAddr string
	// OnResetPassword substitutes for the password write; false means the store could not be verified.
	OnResetPassword func(dataDir string, verifyRunning bool) bool
	// PanelTooOld emulates an older panel binary that lacks `mintyx token create`.
	PanelTooOld bool
	// PanelRevokesByIDOnly emulates a panel binary whose `mintyx token revoke` lacks -sha256.
	PanelRevokesByIDOnly bool
	// PanelTLS emulates a panel started with -tls-cert, serving HTTPS on its listen address.
	PanelTLS bool
	// ForwardingOff emulates global `AllowTcpForwarding no` in sshd_config.
	ForwardingOff bool
	// NoSSHDInclude emulates an sshd_config that does not include /etc/ssh/sshd_config.d/.
	NoSSHDInclude bool
	// OtherConfigBlocksForwarding emulates another sshd file keeping forwarding off for mintyx-link.
	OtherConfigBlocksForwarding bool
	// LinkAllowExec emulates a misconfigured mintyx-link account whose shell allows running commands.
	LinkAllowExec bool
	// DropSSHConnectionAfterLinkSSHD emulates a brief sshd reload disconnect after myntra-link-sshd.
	DropSSHConnectionAfterLinkSSHD bool
	// OnFirstStart runs as the service script starts the panel for the first time, given the
	// panel's URL: someone else on the server reaching the fresh panel before the deployer does.
	// It runs under the VPS's lock, so it may call SetupKey but no other method.
	OnFirstStart func(panelURL string)

	// started is whether the panel ever ran, which created its database.
	started bool
	// setupKeyFile is where the panel keeps its setup key; it never changes after New.
	setupKeyFile string
	files        map[string][]byte
	geoInstalled bool
	panelRunning bool
	// runningPanel is the binary the panel process was started from; replacing the file does not change it.
	runningPanel []byte
	openedPorts  []string
	ran          []Ran
	uploads      int
	panelAddr    string
	// st is the panel's database, which the reset-password script edits the way the real
	// panel program does from a second process.
	st *store.Store
	// certs are the domains the panel got a certificate for, in order.
	certs []string
}

// New starts the VPS with a non-root login that may sudo with its password.
func New(t testing.TB) *VPS {
	t.Helper()
	v := &VPS{
		SSH:          sshtest.New(t),
		SudoPassword: Password,
		OS:           "Linux",
		Machine:      "x86_64",
		Systemd:      true,
		CoverSite:    "www.campus.example",
		files:        map[string][]byte{},
	}
	v.SSH.SetPassword(User, Password)
	v.SSH.Handle(v.exec)

	data := t.TempDir()
	st, err := store.Open(filepath.Join(data, "panel.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	v.st = st
	v.setupKeyFile = filepath.Join(data, panel.SetupKeyFileName)
	srv, err := panel.New(panel.Config{
		Store: st, Engine: idleEngine{}, Keys: app.Keys{}, ReservedPorts: []int{8088, 10085},
		SetupKeyFile: v.setupKeyFile,
		// The fake server's 443 is free; nothing on the machine running the tests may be stopped,
		// and its firewall is left alone.
		Ports:    freePorts{},
		Firewall: noFirewall{},
		Certs:    vpsCerts{v},
		CoverSite: func(context.Context, string) string {
			v.mu.Lock()
			defer v.mu.Unlock()
			return v.CoverSite
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	hs := httptest.NewServer(srv)
	t.Cleanup(hs.Close)
	v.panelAddr = hs.Listener.Addr().String()

	// The panel is only reachable the way the deployer must reach it: the server's own loopback.
	v.SSH.Forward(func(addr string) (net.Conn, error) {
		v.mu.Lock()
		running := v.panelRunning
		wantAddr := v.PanelListenAddr
		if wantAddr == "" {
			wantAddr = "127.0.0.1:8088"
		}
		v.mu.Unlock()
		if addr != wantAddr || !running {
			return nil, errors.New("connection refused")
		}
		return net.Dial("tcp", v.panelAddr)
	})
	return v
}

// vpsCerts gets certificates without Let's Encrypt, or fails as CertProblem says.
type vpsCerts struct{ v *VPS }

func (c vpsCerts) Paths(domain string) (string, string) {
	return "/var/lib/mintyx/certs/" + domain + "/fullchain.pem", "/var/lib/mintyx/certs/" + domain + "/privkey.pem"
}

func (c vpsCerts) Due(domain string) bool {
	c.v.mu.Lock()
	defer c.v.mu.Unlock()
	return !slices.Contains(c.v.certs, domain)
}

func (c vpsCerts) NotAfter(domain string) (time.Time, error) {
	if c.Due(domain) {
		return time.Time{}, os.ErrNotExist
	}
	return time.Now().Add(90 * 24 * time.Hour), nil
}

func (c vpsCerts) Ensure(_ context.Context, domain string, _ []netip.Addr) (bool, error) {
	c.v.mu.Lock()
	defer c.v.mu.Unlock()
	if p := c.v.CertProblem; p != "" {
		return false, &certauto.Error{Problem: p, Domain: domain, Detail: "deploytest"}
	}
	if slices.Contains(c.v.certs, domain) {
		return false, nil
	}
	c.v.certs = append(c.v.certs, domain)
	return true, nil
}

// Certs are the domains the panel got a certificate for, in order.
func (v *VPS) Certs() []string {
	v.mu.Lock()
	defer v.mu.Unlock()
	return slices.Clone(v.certs)
}

type idleEngine struct{}

func (idleEngine) Sync(context.Context) error                                { return nil }
func (idleEngine) Check(context.Context) error                               { return nil }
func (idleEngine) Restart(context.Context) error                             { return nil }
func (idleEngine) Traffic(context.Context) (map[string]model.Traffic, error) { return nil, nil }
func (idleEngine) Status(context.Context) panel.EngineStatus {
	return panel.EngineStatus{Running: true, BinaryFound: true, Naive: &panel.NaiveStatus{BinaryFound: true}}
}
func (idleEngine) Logs() []string { return nil }

type freePorts struct{}

func (freePorts) FreeTCP(context.Context, int, []int) ([]hostport.Stopped, error) { return nil, nil }

type noFirewall struct{}

func (noFirewall) Look(context.Context) hostfw.Snapshot { return hostfw.Snapshot{} }
func (noFirewall) Open(context.Context, hostfw.Backend, hostfw.Rule) error {
	return errors.New("deploytest: no firewall")
}
func (noFirewall) Close(context.Context, hostfw.Backend, hostfw.Rule) error {
	return errors.New("deploytest: no firewall")
}
func (noFirewall) List(context.Context) (hostfw.Backend, []hostfw.Opening) { return hostfw.None, nil }
func (noFirewall) Withdraw(context.Context, hostfw.Backend, hostfw.Opening) error {
	return errors.New("deploytest: no firewall")
}

// Set changes knobs under the lock, for tests that flip behaviour while connected.
func (v *VPS) Set(change func(*VPS)) {
	v.mu.Lock()
	defer v.mu.Unlock()
	change(v)
}

func (v *VPS) File(path string) ([]byte, bool) {
	v.mu.Lock()
	defer v.mu.Unlock()
	b, ok := v.files[path]
	return b, ok
}

// WriteFile replaces a file on the server the way an administrator editing it by hand would.
func (v *VPS) WriteFile(path string, data []byte) {
	v.mu.Lock()
	defer v.mu.Unlock()
	v.files[path] = data
}

// TempUploads lists the temporary upload files still on the server.
func (v *VPS) TempUploads() []string {
	v.mu.Lock()
	defer v.mu.Unlock()
	var out []string
	for path := range v.files {
		if strings.HasPrefix(path, "/tmp/mintyx-upload.") {
			out = append(out, path)
		}
	}
	return out
}

// SetupKey is what the panel's setup key file holds, "" when there is none: what root on the
// server could read. It takes no lock, so OnFirstStart may call it.
func (v *VPS) SetupKey() string {
	b, err := os.ReadFile(v.setupKeyFile)
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(b))
}

// Ran returns the scripts executed so far, oldest first.
func (v *VPS) Ran() []Ran {
	v.mu.Lock()
	defer v.mu.Unlock()
	return append([]Ran(nil), v.ran...)
}

// APITokenNames lists the names of the API tokens in the panel's database.
func (v *VPS) APITokenNames() []string {
	ts, err := v.st.ListAPITokens(context.Background())
	if err != nil {
		return nil
	}
	names := make([]string, 0, len(ts))
	for _, t := range ts {
		names = append(names, t.Name)
	}
	return names
}

// ClientNames lists the names of the visitors in the panel's database, oldest first.
func (v *VPS) ClientNames() []string {
	cs, err := v.st.ListClients(context.Background())
	if err != nil {
		return nil
	}
	names := make([]string, 0, len(cs))
	for _, c := range cs {
		names = append(names, c.Name)
	}
	return names
}

// RanNames is Ran reduced to script names.
func (v *VPS) RanNames() []string {
	var names []string
	for _, r := range v.Ran() {
		names = append(names, r.Name)
	}
	return names
}

func (v *VPS) OpenedPorts() []string {
	v.mu.Lock()
	defer v.mu.Unlock()
	return append([]string(nil), v.openedPorts...)
}

// RunningPanel is the binary the panel process is executing, nil while it is stopped.
func (v *VPS) RunningPanel() []byte {
	v.mu.Lock()
	defer v.mu.Unlock()
	return v.runningPanel
}

func (v *VPS) Uploads() int {
	v.mu.Lock()
	defer v.mu.Unlock()
	return v.uploads
}

// Xray is the digest of the Xray on the server, "" for none.
func (v *VPS) Xray() string {
	v.mu.Lock()
	defer v.mu.Unlock()
	return v.XrayInstalled
}

// Caddy is the digest of the caddy-naive on the server, "" for none.
func (v *VPS) Caddy() string {
	v.mu.Lock()
	defer v.mu.Unlock()
	return v.CaddyInstalled
}

// DisableForwarding emulates global `AllowTcpForwarding no` on this fake VPS.
func (v *VPS) DisableForwarding() {
	v.mu.Lock()
	v.ForwardingOff = true
	v.mu.Unlock()
	v.SSH.DisableGlobalForwarding()
}

// SetPanelListenAddr changes the fake panel's loopback listen address and rewrites its unit file if present.
func (v *VPS) SetPanelListenAddr(addr string) {
	v.mu.Lock()
	defer v.mu.Unlock()
	old := v.PanelListenAddr
	if old == "" {
		old = "127.0.0.1:8088"
	}
	v.PanelListenAddr = addr
	const unitPath = "/etc/systemd/system/mintyx.service"
	if unit, ok := v.files[unitPath]; ok {
		v.files[unitPath] = bytes.ReplaceAll(unit, []byte("-listen "+old), []byte("-listen "+addr))
	}
}

// Tokens lists all API tokens stored in the fake panel's database.
func (v *VPS) Tokens(ctx context.Context) ([]model.APIToken, error) {
	return v.st.ListAPITokens(ctx)
}

func (v *VPS) exec(e *sshtest.Exec) int {
	v.mu.Lock()
	root, noPass, sudoPass := v.Root, v.SudoNoPassword, v.SudoPassword
	v.mu.Unlock()
	in := bufio.NewReader(e.Stdin)

	const sudoPrefix = "sudo -k -S -p '' "
	switch cmd := e.Command; {
	case cmd == "true":
		return 0
	case cmd == "id -u":
		if root {
			fmt.Fprintln(e.Stdout, "0")
		} else {
			fmt.Fprintln(e.Stdout, "1000")
		}
		return 0
	case cmd == "sudo -k -n true":
		if root || noPass {
			return 0
		}
		fmt.Fprintln(e.Stderr, "sudo: a password is required")
		return 1
	case cmd == "sudo -n sh -s":
		if !root && !noPass {
			fmt.Fprintln(e.Stderr, "sudo: a password is required")
			return 1
		}
		return v.script(e, in, true)
	case strings.HasPrefix(cmd, sudoPrefix):
		// Like sudo, take exactly one line as the password and leave the rest for the command.
		line, _ := in.ReadString('\n')
		if sudoPass == "" || strings.TrimSuffix(line, "\n") != sudoPass {
			fmt.Fprintln(e.Stderr, "Sorry, try again.")
			return 1
		}
		switch strings.TrimPrefix(cmd, sudoPrefix) {
		case "true":
			return 0
		case "sh -c 'IFS= read -r _; exec sh -s'":
			if _, err := in.ReadString('\n'); err != nil {
				return 1
			}
			return v.script(e, in, true)
		}
	case cmd == "sh -s":
		return v.script(e, in, root)
	case strings.HasPrefix(cmd, "rm -f '/tmp/mintyx-upload."):
		v.mu.Lock()
		delete(v.files, strings.Trim(strings.TrimPrefix(cmd, "rm -f "), "'"))
		v.mu.Unlock()
		return 0
	case strings.Contains(cmd, "mktemp /tmp/mintyx-upload."):
		data, _ := io.ReadAll(in)
		v.mu.Lock()
		v.uploads++
		if v.CorruptUploads && len(data) > 0 {
			data[len(data)/2] ^= 0xff
		}
		path := fmt.Sprintf("/tmp/mintyx-upload.%06d", v.uploads)
		v.files[path] = data
		v.mu.Unlock()
		fmt.Fprintln(e.Stdout, path)
		return 0
	}
	fmt.Fprintf(e.Stderr, "sh: command not understood by the fake VPS: %s\n", e.Command)
	return 127
}

// parseScript reads the `# mintyx:name` header and the quoted NAME='value' assignments after it.
func parseScript(text string) (name string, vars map[string]string, ok bool) {
	rest, found := strings.CutPrefix(text, "# mintyx:")
	if !found {
		return "", nil, false
	}
	name, rest, _ = strings.Cut(rest, "\n")
	rest = strings.TrimPrefix(rest, "set -eu\n")
	vars = map[string]string{}
	for {
		eq := strings.Index(rest, "='")
		if eq <= 0 || strings.ContainsAny(rest[:eq], " \n\t$(") {
			return name, vars, true
		}
		key := rest[:eq]
		rest = rest[eq+2:]
		var val strings.Builder
		for {
			end := strings.IndexByte(rest, '\'')
			if end < 0 {
				return name, vars, false
			}
			val.WriteString(rest[:end])
			rest = rest[end+1:]
			if strings.HasPrefix(rest, `\''`) {
				val.WriteByte('\'')
				rest = rest[3:]
				continue
			}
			break
		}
		vars[key] = val.String()
		rest = strings.TrimPrefix(rest, "\n")
	}
}

var rootOnly = map[string]bool{
	"install-file": true, "panel-release-install": true, "xray-install": true, "caddy-install": true, "service": true, "firewall": true,
	"keylogin-apply": true, "keylogin-rollback": true, "reset-password": true, "sshd-settings": true,
	"panel-info": true, "token-create": true, "token-revoke": true, "token-revoke-hash": true, "myntra-link-user": true,
	"myntra-link-remove-key": true, "myntra-link-sshd": true, "setup-key": true,
}

func (v *VPS) script(e *sshtest.Exec, in io.Reader, asRoot bool) int {
	text, _ := io.ReadAll(in)
	name, vars, ok := parseScript(string(text))
	if !ok {
		fmt.Fprintln(e.Stderr, "sh: not a mintyx script")
		return 2
	}
	v.mu.Lock()
	defer v.mu.Unlock()
	v.ran = append(v.ran, Ran{Name: name, AsRoot: asRoot, Vars: vars})
	if rootOnly[name] && !asRoot {
		fmt.Fprintln(e.Stderr, "Permission denied")
		return 1
	}
	say := func(format string, a ...any) { fmt.Fprintf(e.Stdout, format+"\n", a...) }

	switch name {
	case "inspect":
		say("os=%s", v.OS)
		say("arch=%s", v.Machine)
		if v.Systemd {
			say("systemd=1")
		} else {
			say("systemd=0")
		}
	case "file-sha256":
		if data, ok := v.files[vars["FILE"]]; ok {
			sum := sha256.Sum256(data)
			say("sha256=%s", hex.EncodeToString(sum[:]))
		} else {
			say("sha256=")
		}
	case "install-file":
		data := v.files[vars["SRC"]]
		delete(v.files, vars["SRC"])
		sum := sha256.Sum256(data)
		if hex.EncodeToString(sum[:]) != vars["SHA256"] {
			say("checksum=mismatch")
			return 3
		}
		v.files[vars["DEST"]] = data
		say("checksum=ok")
	case "panel-release-install":
		return v.panelReleaseInstall(e, vars)
	case "xray-install":
		switch v.XrayInstalled {
		case vars["PINNED"]:
			say("xray=present")
		case "":
			say("xray=installed")
		default:
			say("xray=updated")
		}
		v.XrayInstalled = vars["PINNED"]
		switch {
		case !v.geoInstalled:
			v.geoInstalled = true
			say("geo=installed")
		case vars["UPDATE_GEO"] == "1":
			say("geo=updated")
		default:
			say("geo=kept")
		}
	case "caddy-install":
		switch {
		case v.CaddyInstalled == vars["PINNED"]:
			say("caddy=present")
		case v.CaddyUnreachable:
			say("problem=download")
			fmt.Fprintln(e.Stderr, "curl: (6) Could not resolve host: github.com")
			return 11
		case v.CaddyInstalled != "":
			v.CaddyInstalled = vars["PINNED"]
			say("caddy=updated")
		default:
			v.CaddyInstalled = vars["PINNED"]
			say("caddy=installed")
		}
	case "service":
		if _, ok := v.files["/usr/local/bin/mintyx"]; !ok {
			fmt.Fprintln(e.Stderr, "Job for mintyx.service failed: executable not found")
			return 1
		}
		changed := string(v.files[vars["UNIT_PATH"]]) != vars["UNIT"]
		v.files[vars["UNIT_PATH"]] = []byte(vars["UNIT"])
		stale := v.panelRunning && !bytes.Equal(v.runningPanel, v.files[vars["BIN"]])
		restart := changed || vars["RESTART"] == "1" || stale
		if restart || !v.panelRunning {
			v.runningPanel = v.files[vars["BIN"]]
		}
		if v.started {
			say("database=existing")
		} else {
			say("database=new")
		}
		v.panelRunning = true
		if !v.started {
			v.started = true
			if v.OnFirstStart != nil {
				v.OnFirstStart("http://" + v.panelAddr)
			}
		}
		if restart {
			say("service=restarted")
		} else {
			say("service=started")
		}
	case "setup-key":
		key := ""
		if vars["DATA"] == "/var/lib/mintyx" {
			key = v.SetupKey()
		}
		say("key=%s", key)
	case "service-log":
		say("mintyx.service: (fake journal)")
	case "firewall":
		if v.Firewall == "" {
			say("firewall=none")
		} else {
			v.openedPorts = append(v.openedPorts, vars["PORT"]+"/tcp")
			say("firewall=%s", v.Firewall)
		}
	case "authorized-keys-add":
		if key, _, _, _, err := ssh.ParseAuthorizedKey([]byte(vars["KEY"])); err == nil && !v.IgnoreAuthorizedKeys {
			v.SSH.AuthorizeKey(e.User, key)
		}
		v.files["~/.ssh/authorized_keys"] = append(v.files["~/.ssh/authorized_keys"], vars["KEY"]+"\n"...)
		say("key=added")
	case "authorized-keys-remove":
		if key, _, _, _, err := ssh.ParseAuthorizedKey([]byte(vars["KEY"])); err == nil {
			v.SSH.RevokeKey(e.User, key)
		}
		kept := strings.ReplaceAll(string(v.files["~/.ssh/authorized_keys"]), vars["KEY"]+"\n", "")
		v.files["~/.ssh/authorized_keys"] = []byte(kept)
		say("key=removed")
	case "keylogin-apply":
		if v.OtherConfigKeepsPasswords {
			say("result=still-on")
			say("files=/etc/ssh/sshd_config.d/50-cloud-init.conf ")
			break
		}
		v.files[vars["DROPIN"]] = []byte("PasswordAuthentication no\n")
		v.SSH.DisablePassword()
		if v.DropSSHConnectionAfterKeyLoginApply {
			v.SSH.DropNextConnections(1)
		}
		if v.BreakKeysWithPasswords {
			v.SSH.RevokeAllKeys(e.User)
		}
		say("result=applied")
	case "reset-password":
		if v.OnResetPassword != nil {
			if v.OnResetPassword(vars["DATA"], vars["PROC"] != "") {
				say("user=test-admin")
				say("password=synthetic")
			} else {
				say("problem=unverified-store")
			}
			break
		}
		if _, ok := v.files["/usr/local/bin/mintyx"]; !ok || !v.panelRunning {
			say("problem=not-installed")
			break
		}
		user, password, err := panel.ResetAdminPassword(context.Background(), v.st)
		if err != nil {
			fmt.Fprintln(e.Stderr, "mintyx:", err)
			return 1
		}
		say("user=%s", user)
		say("password=%s", password)
	case "sshd-settings":
		if v.SSHDSilent {
			fmt.Fprintln(e.Stderr, "sshd: no hostkeys available -- exiting.")
			return 1
		}
		password := "yes"
		if v.SSH.PasswordDisabled() {
			password = "no"
		}
		say("passwordauthentication %s", password)
		say("kbdinteractiveauthentication no")
		say("usepam yes")
	case "keylogin-rollback":
		delete(v.files, vars["DROPIN"])
		v.SSH.EnablePassword()
		say("result=rolled-back")
	case "panel-info":
		unit := string(v.files[vars["UNIT_PATH"]])
		execLine := ""
		for line := range strings.SplitSeq(unit, "\n") {
			trimmed := strings.TrimSpace(line)
			if rest, ok := strings.CutPrefix(trimmed, "ExecStart="); ok && strings.TrimSpace(rest) != "" {
				execLine = strings.TrimSpace(rest)
			}
		}
		if execLine == "" && v.PanelListenAddr != "" && v.panelRunning {
			execLine = "/usr/local/bin/mintyx -data /var/lib/mintyx -listen " + v.PanelListenAddr
		}
		if v.PanelTLS && execLine != "" {
			execLine += " -tls-cert /etc/mintyx/cert.pem -tls-key /etc/mintyx/key.pem"
		}
		say("exec=%s", execLine)
	case "token-create":
		if _, ok := v.files[vars["BIN"]]; !ok || !v.panelRunning {
			say("problem=not-installed")
			break
		}
		if v.PanelTooOld {
			say("problem=too-old")
			break
		}
		tok, secret, err := panel.CreateAPIToken(context.Background(), v.st, vars["NAME"], model.TokenScope(vars["SCOPE"]))
		switch {
		case errors.Is(err, panel.ErrNoAdmin):
			say("problem=not-deployed")
		case errors.Is(err, panel.ErrTooManyTokens):
			say("problem=too-many-tokens")
		case err != nil:
			fmt.Fprintln(e.Stderr, "mintyx:", err)
			return 1
		default:
			raw, _ := json.Marshal(map[string]any{
				"id": tok.ID, "name": tok.Name, "scope": tok.Scope, "token": secret,
			})
			say("token_json=%s", string(raw))
		}
	case "token-revoke":
		id, err := strconv.ParseInt(vars["ID"], 10, 64)
		if err != nil {
			fmt.Fprintln(e.Stderr, "mintyx: bad -id")
			return 1
		}
		if _, err := panel.RevokeAPIToken(context.Background(), v.st, id); err != nil {
			fmt.Fprintln(e.Stderr, "mintyx:", err)
			return 1
		}
		say("revoked=yes")
	case "token-revoke-hash":
		if v.PanelRevokesByIDOnly {
			say("revoked=unsupported")
			break
		}
		_, err := panel.RevokeAPITokenByHash(context.Background(), v.st, vars["SHA256"])
		switch {
		case errors.Is(err, panel.ErrTokenHashNotFound):
			say("revoked=gone")
		case err != nil:
			fmt.Fprintln(e.Stderr, "mintyx:", err)
			return 1
		default:
			say("revoked=yes")
		}
	case "myntra-link-user":
		key, _, opts, _, err := ssh.ParseAuthorizedKey([]byte(vars["KEY"]))
		if err != nil {
			fmt.Fprintf(e.Stderr, "invalid authorized_keys line: %v\n", err)
			return 1
		}
		keyOpts := parseTestKeyOptions(opts, v.LinkAllowExec)
		v.SSH.AuthorizeKeyWithOptions(vars["USER"], key, keyOpts)
		akPath := vars["HOME_DIR"] + "/.ssh/authorized_keys"
		existing := string(v.files[akPath])
		if !slices.Contains(strings.Split(existing, "\n"), vars["KEY"]) {
			v.files[akPath] = append(v.files[akPath], vars["KEY"]+"\n"...)
		}
		say("home=%s", vars["HOME_DIR"])
		say("key=added")
	case "myntra-link-remove-key":
		key, _, _, _, err := ssh.ParseAuthorizedKey([]byte(vars["PUBKEY"]))
		if err != nil {
			fmt.Fprintln(e.Stderr, "PUBKEY is not a public key")
			return 1
		}
		v.SSH.RevokeKey(vars["USER"], key)
		akPath := vars["HOME_DIR"] + "/.ssh/authorized_keys"
		var kept []string
		lines := strings.SplitAfter(string(v.files[akPath]), "\n")
		for _, line := range lines {
			if !strings.Contains(line, vars["PUBKEY"]) {
				kept = append(kept, line)
			}
		}
		if len(kept) == len(lines) {
			say("key=absent")
			break
		}
		v.files[akPath] = []byte(strings.Join(kept, ""))
		say("key=removed")
	case "myntra-link-sshd":
		if !v.ForwardingOff || v.SSH.ForwardingAllowedFor(vars["USER"]) {
			say("result=already-allowed")
			break
		}
		if v.NoSSHDInclude {
			say("result=no-include")
			break
		}
		if v.OtherConfigBlocksForwarding {
			say("result=still-off")
			break
		}
		v.files[vars["DROPIN"]] = []byte("Match User " + vars["USER"] + "\n    AllowTcpForwarding local\n")
		v.SSH.AllowUserForwarding(vars["USER"])
		if v.DropSSHConnectionAfterLinkSSHD {
			v.SSH.DropNextConnections(1)
		}
		say("result=applied")
	default:
		fmt.Fprintf(e.Stderr, "sh: unknown mintyx script %q\n", name)
		return 127
	}
	return 0
}

func parseTestKeyOptions(opts []string, allowExec bool) sshtest.KeyOptions {
	ko := sshtest.KeyOptions{AllowExec: allowExec, AllowForward: true}
	restricted := false
	portForwarding := false
	for _, o := range opts {
		switch {
		case o == "restrict":
			restricted = true
		case o == "port-forwarding":
			portForwarding = true
		case strings.HasPrefix(o, `permitopen="`) && strings.HasSuffix(o, `"`):
			ko.PermitOpen = append(ko.PermitOpen, strings.TrimSuffix(strings.TrimPrefix(o, `permitopen="`), `"`))
		}
	}
	if restricted {
		ko.AllowForward = portForwarding
	}
	return ko
}

func (v *VPS) panelReleaseInstall(e *sshtest.Exec, vars map[string]string) int {
	say := func(format string, a ...any) { fmt.Fprintf(e.Stdout, format+"\n", a...) }
	dest, tag, asset, pinned := vars["DEST"], vars["TAG"], vars["ASSET"], vars["PINNED"]
	haveSHA := ""
	if cur, ok := v.files[dest]; ok {
		sum := sha256.Sum256(cur)
		haveSHA = hex.EncodeToString(sum[:])
	}
	if pinned != "" && haveSHA != "" && haveSHA == pinned {
		say("panel=unchanged")
		return 0
	}
	expected := pinned
	if expected == "" {
		if v.ReleaseUnreachable {
			say("problem=checksums-download")
			fmt.Fprintln(e.Stderr, "curl: (6) Could not resolve host: github.com")
			return 11
		}
		sums, ok := v.releaseChecksumsFor(tag)
		if !ok {
			say("problem=checksums-download")
			fmt.Fprintln(e.Stderr, "curl: (22) The requested URL returned error: 404")
			return 11
		}
		published := lookupChecksumEntry(sums, asset)
		if !isHex64(published) {
			say("problem=checksums")
			fmt.Fprintf(e.Stderr, "SHA256SUMS.txt has no valid SHA-256 entry for %s\n", asset)
			return 15
		}
		expected = published
		if haveSHA != "" && haveSHA == expected {
			say("panel=unchanged")
			return 0
		}
	}
	if v.ReleaseUnreachable {
		say("problem=download")
		fmt.Fprintln(e.Stderr, "curl: (6) Could not resolve host: github.com")
		return 11
	}
	data, ok := v.ReleasePanels[tag+"/"+asset]
	if !ok {
		say("problem=download")
		fmt.Fprintln(e.Stderr, "curl: (22) The requested URL returned error: 404")
		return 11
	}
	sum := sha256.Sum256(data)
	actual := hex.EncodeToString(sum[:])
	if actual != expected {
		say("problem=digest")
		fmt.Fprintf(e.Stderr, "panel download digest: got %s, expected %s\n", actual, expected)
		return 12
	}
	was := "installed"
	if _, had := v.files[dest]; had {
		was = "updated"
	}
	v.files[dest] = append([]byte(nil), data...)
	say("panel=%s", was)
	return 0
}

func (v *VPS) releaseChecksumsFor(tag string) (string, bool) {
	if v.ReleaseChecksums != nil {
		sums, ok := v.ReleaseChecksums[tag]
		return sums, ok
	}
	var b strings.Builder
	prefix := tag + "/"
	found := false
	for key, data := range v.ReleasePanels {
		if name, ok := strings.CutPrefix(key, prefix); ok {
			sum := sha256.Sum256(data)
			fmt.Fprintf(&b, "%s  %s\n", hex.EncodeToString(sum[:]), name)
			found = true
		}
	}
	return b.String(), found
}

func lookupChecksumEntry(sums, asset string) string {
	for line := range strings.SplitSeq(sums, "\n") {
		fields := strings.Fields(strings.TrimSpace(line))
		if len(fields) < 2 {
			continue
		}
		name := strings.TrimPrefix(strings.TrimPrefix(fields[1], "*"), "./")
		if name == asset {
			return strings.ToLower(fields[0])
		}
	}
	return ""
}

func isHex64(s string) bool {
	if len(s) != 64 {
		return false
	}
	for _, r := range s {
		if !(r >= '0' && r <= '9' || r >= 'a' && r <= 'f') {
			return false
		}
	}
	return true
}
