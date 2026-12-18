package deploy

import (
	"context"
	"encoding/json"
	"errors"
	"io/fs"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"golang.org/x/crypto/ssh"

	"github.com/Link2theWorld/mintyx/internal/deploy/deploytest"
)

func TestParsePanelInfo(t *testing.T) {
	tests := []struct {
		name     string
		execLine string
		cmdline  string
		want     panelInfo
		wantErr  bool
	}{
		{
			name:     "default unit",
			execLine: "/usr/local/bin/mintyx -data /var/lib/mintyx -listen 127.0.0.1:8088 -xray /usr/local/lib/mintyx/xray",
			want:     panelInfo{Binary: "/usr/local/bin/mintyx", DataDir: "/var/lib/mintyx", ListenAddr: "127.0.0.1:8088"},
		},
		{
			name:     "custom listen and data with equals",
			execLine: "/opt/mintyx/mintyx --data=/srv/mintyx --listen=127.0.0.1:9090",
			want:     panelInfo{Binary: "/opt/mintyx/mintyx", DataDir: "/srv/mintyx", ListenAddr: "127.0.0.1:9090"},
		},
		{
			name:     "wildcard port maps to loopback",
			execLine: "/usr/local/bin/mintyx -listen :9443",
			want:     panelInfo{Binary: "/usr/local/bin/mintyx", DataDir: DataDir, ListenAddr: "127.0.0.1:9443"},
		},
		{
			name:     "wildcard ipv4 and ipv6",
			execLine: "/usr/local/bin/mintyx -listen [::]:8090",
			want:     panelInfo{Binary: "/usr/local/bin/mintyx", DataDir: DataDir, ListenAddr: "[::1]:8090"},
		},
		{
			name:     "ipv6 loopback",
			execLine: `-/usr/local/bin/mintyx -listen "[::1]:8089"`,
			want:     panelInfo{Binary: "/usr/local/bin/mintyx", DataDir: DataDir, ListenAddr: "[::1]:8089"},
		},
		{
			name:     "cmdline overrides execLine",
			execLine: "/usr/local/bin/mintyx -listen 127.0.0.1:8088",
			cmdline:  "/usr/local/bin/mintyx\x1f-data\x1f/srv/live\x1f-listen\x1f127.0.0.1:9111\x1f",
			want:     panelInfo{Binary: "/usr/local/bin/mintyx", DataDir: "/srv/live", ListenAddr: "127.0.0.1:9111"},
		},
		{
			name:     "empty falls back to defaults",
			execLine: "",
			want:     panelInfo{Binary: PanelBinaryPath, DataDir: DataDir, ListenAddr: PanelAddr},
		},
		{
			name:     "unsafe listen address rejected",
			execLine: `/usr/local/bin/mintyx -listen "127.0.0.1,foo:8088"`,
			wantErr:  true,
		},
		{
			name:     "port out of range rejected",
			execLine: "/usr/local/bin/mintyx -listen 127.0.0.1:70000",
			wantErr:  true,
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, err := parsePanelInfo(tt.execLine, tt.cmdline)
			if tt.wantErr {
				if err == nil {
					t.Fatalf("got %+v, want error", got)
				}
				return
			}
			if err != nil {
				t.Fatalf("parsePanelInfo: %v", err)
			}
			if got != tt.want {
				t.Fatalf("got %+v, want %+v", got, tt.want)
			}
		})
	}
}

func TestFormatAuthorizedKeyLine(t *testing.T) {
	pub, _, _, err := generateLinkKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)

	line, err := formatAuthorizedKeyLine("127.0.0.1:8088", pub, "东京", now)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(line, `restrict,port-forwarding,permitopen="127.0.0.1:8088" ssh-ed25519 `) {
		t.Fatalf("line = %q", line)
	}
	if !strings.HasSuffix(line, " myntra 东京 2026-12-06") {
		t.Fatalf("line = %q", line)
	}
	parsedPub, comment, opts, _, err := ssh.ParseAuthorizedKey([]byte(line))
	if err != nil {
		t.Fatalf("ParseAuthorizedKey: %v", err)
	}
	if string(parsedPub.Marshal()) != string(pub.Marshal()) {
		t.Fatal("parsed public key does not match original")
	}
	wantOpts := []string{"restrict", "port-forwarding", `permitopen="127.0.0.1:8088"`}
	if !slices.Equal(opts, wantOpts) {
		t.Fatalf("options = %q, want %q", opts, wantOpts)
	}
	if comment != "myntra 东京 2026-12-06" {
		t.Fatalf("comment = %q", comment)
	}

	// Control characters and newlines in display name cannot inject a second authorized_keys line.
	dirty, err := formatAuthorizedKeyLine("[::1]:9090", pub, "foo\nssh-ed25519 AAAA evil\r\tbar", now)
	if err != nil {
		t.Fatal(err)
	}
	if strings.ContainsAny(dirty, "\r\n") {
		t.Fatalf("sanitized line contains line break: %q", dirty)
	}
	if !strings.HasPrefix(dirty, `restrict,port-forwarding,permitopen="[::1]:9090" ssh-ed25519 `) {
		t.Fatalf("ipv6 line = %q", dirty)
	}
}

var hexIDPattern = regexp.MustCompile(`^[0-9a-f]{32}$`)

func TestPairingBundleBuildAndAtomicWrite(t *testing.T) {
	_, privPEM, _, err := generateLinkKeyPair()
	if err != nil {
		t.Fatal(err)
	}
	now := time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC)
	bundle, err := buildPairingBundle(now, "东京", "203.0.113.7", 22, "ssh-ed25519 AAAAC3test", string(privPEM), "127.0.0.1:8088", "mtx_secret", []string{"vless://a@b:443?sni=x&pbk=y"})
	if err != nil {
		t.Fatal(err)
	}
	if bundle.Version != 1 || !hexIDPattern.MatchString(bundle.ID) || bundle.CreatedAt != "2026-12-06T10:00:00Z" || bundle.SSH.User != MyntraLinkUser {
		t.Fatalf("bundle = %+v", bundle)
	}
	if !strings.HasPrefix(bundle.SSH.PrivateKey, "-----BEGIN OPENSSH PRIVATE KEY-----\n") || !strings.HasSuffix(bundle.SSH.PrivateKey, "-----END OPENSSH PRIVATE KEY-----\n") {
		t.Fatalf("private key is not OpenSSH PEM: %q", bundle.SSH.PrivateKey)
	}

	inbox := filepath.Join(t.TempDir(), "Myntra", "pairing")
	path, err := writePairingBundle(inbox, bundle)
	if err != nil {
		t.Fatalf("writePairingBundle: %v", err)
	}
	if filepath.Base(path) != bundle.ID+".json" {
		t.Fatalf("written path = %q", path)
	}
	if _, err := os.Stat(path + ".tmp"); !os.IsNotExist(err) {
		t.Fatalf("temp file left behind: %v", err)
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(raw), `\u0026`) {
		t.Fatalf("JSON escaped ampersand in URL: %s", raw)
	}
	var decoded PairingBundle
	if err := json.Unmarshal(raw, &decoded); err != nil {
		t.Fatalf("decode written bundle: %v", err)
	}
	if decoded.ID != bundle.ID || decoded.Panel.Token != "mtx_secret" || len(decoded.Links) != 1 {
		t.Fatalf("decoded = %+v", decoded)
	}

	if runtime.GOOS != "windows" {
		dirInfo, err := os.Stat(inbox)
		if err != nil || dirInfo.Mode().Perm() != 0o700 {
			t.Fatalf("inbox mode = %v (%v), want 700", dirInfo, err)
		}
		fileInfo, err := os.Stat(path)
		if err != nil || fileInfo.Mode().Perm() != 0o600 {
			t.Fatalf("bundle file mode = %v (%v), want 600", fileInfo, err)
		}
	}

	// Empty links serialize as [] rather than null.
	emptyBundle, err := buildPairingBundle(now, "empty", "203.0.113.7", 22, "ssh-ed25519 AAAA", string(privPEM), "127.0.0.1:8088", "mtx_x", nil)
	if err != nil {
		t.Fatal(err)
	}
	emptyRaw, err := encodeBundleJSON(emptyBundle)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(emptyRaw), `"links":[]`) {
		t.Fatalf("empty links JSON = %s, want []", emptyRaw)
	}

	// Refuses a symlinked inbox directory.
	if runtime.GOOS != "windows" {
		targetDir := t.TempDir()
		linkInbox := filepath.Join(t.TempDir(), "link-inbox")
		if err := os.Symlink(targetDir, linkInbox); err == nil {
			if _, err := writePairingBundle(linkInbox, bundle); err == nil {
				t.Fatal("symlinked inbox directory was accepted")
			}
		}
	}
}

func writeResultAtomically(t *testing.T, inbox, id string, res PairingResult) {
	t.Helper()
	data, err := json.Marshal(res)
	if err != nil {
		t.Fatal(err)
	}
	final := filepath.Join(inbox, id+".result.json")
	tmp := final + ".tmp"
	if err := os.WriteFile(tmp, data, 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.Rename(tmp, final); err != nil {
		t.Fatal(err)
	}
}

func TestHandoffToMyntra(t *testing.T) {
	makeBundle := func(t *testing.T) PairingBundle {
		t.Helper()
		b, err := buildPairingBundle(time.Now(), "Tokyo", "203.0.113.7", 22, "ssh-ed25519 AAAA", "priv", "127.0.0.1:8088", "mtx_t", nil)
		if err != nil {
			t.Fatal(err)
		}
		return b
	}

	t.Run("success reads and deletes result file", func(t *testing.T) {
		inbox := t.TempDir()
		b := makeBundle(t)
		opened := false
		opt := PairMyntraOptions{
			InboxDir:     inbox,
			WaitTimeout:  5 * time.Second,
			PollInterval: 10 * time.Millisecond,
			OpenPair: func(context.Context) error {
				opened = true
				req := filepath.Join(inbox, b.ID+".json")
				if _, err := os.Stat(req); err != nil {
					t.Errorf("request file missing when opener ran: %v", err)
				}
				_ = os.Remove(req)
				go func() {
					time.Sleep(25 * time.Millisecond)
					writeResultAtomically(t, inbox, b.ID, PairingResult{
						Version: 1, ID: b.ID, OK: true, ServerID: "srv-1", ImportedLinks: 2,
					})
				}()
				return nil
			},
		}
		res, _, unconsumed, err := handoffToMyntra(testContext(t), b, opt)
		if err != nil || unconsumed || !opened {
			t.Fatalf("handoff = %+v, unconsumed=%v, opened=%v, err=%v", res, unconsumed, opened, err)
		}
		if res.ServerID != "srv-1" || res.ImportedLinks != 2 {
			t.Fatalf("res = %+v", res)
		}
		if entries, _ := os.ReadDir(inbox); len(entries) != 0 {
			t.Fatalf("inbox still has files after success: %v", entries)
		}
	})

	t.Run("Myntra error returns MyntraRejectedError and deletes result", func(t *testing.T) {
		inbox := t.TempDir()
		b := makeBundle(t)
		opt := PairMyntraOptions{
			InboxDir:     inbox,
			WaitTimeout:  5 * time.Second,
			PollInterval: 10 * time.Millisecond,
			OpenPair: func(context.Context) error {
				_ = os.Remove(filepath.Join(inbox, b.ID+".json"))
				writeResultAtomically(t, inbox, b.ID, PairingResult{
					Version: 1, ID: b.ID, OK: false,
					Error: &PairingResultError{Code: "ssh", Message: "host key mismatch"},
				})
				return nil
			},
		}
		_, _, _, err := handoffToMyntra(testContext(t), b, opt)
		var rej *MyntraRejectedError
		if !errors.As(err, &rej) || rej.Code != "ssh" || rej.Message != "host key mismatch" {
			t.Fatalf("err = %v, want *MyntraRejectedError(ssh)", err)
		}
		if entries, _ := os.ReadDir(inbox); len(entries) != 0 {
			t.Fatalf("inbox not cleaned up after rejection: %v", entries)
		}
	})

	t.Run("timeout removes leftover request file and returns ErrMyntraNotResponding", func(t *testing.T) {
		inbox := t.TempDir()
		b := makeBundle(t)
		opt := PairMyntraOptions{
			InboxDir:     inbox,
			WaitTimeout:  80 * time.Millisecond,
			PollInterval: 15 * time.Millisecond,
			OpenPair:     func(context.Context) error { return nil },
		}
		_, _, unconsumed, err := handoffToMyntra(testContext(t), b, opt)
		if !errors.Is(err, ErrMyntraNotResponding) || !unconsumed {
			t.Fatalf("err = %v, unconsumed = %v; want ErrMyntraNotResponding + unconsumed=true", err, unconsumed)
		}
		if entries, _ := os.ReadDir(inbox); len(entries) != 0 {
			t.Fatalf("request file left behind on timeout: %v", entries)
		}
	})

	t.Run("opener error removes request file immediately", func(t *testing.T) {
		inbox := t.TempDir()
		b := makeBundle(t)
		opt := PairMyntraOptions{
			InboxDir:    inbox,
			WaitTimeout: time.Second,
			OpenPair:    func(context.Context) error { return ErrMyntraNotInstalled },
		}
		_, _, unconsumed, err := handoffToMyntra(testContext(t), b, opt)
		if !errors.Is(err, ErrMyntraNotInstalled) || !unconsumed {
			t.Fatalf("err = %v, unconsumed = %v; want ErrMyntraNotInstalled", err, unconsumed)
		}
		if entries, _ := os.ReadDir(inbox); len(entries) != 0 {
			t.Fatalf("request file left behind when opener failed: %v", entries)
		}
	})
}

func TestHandoffGoesToTheFirstInstalledEdition(t *testing.T) {
	b, err := buildPairingBundle(time.Now(), "srv", "vps.example", 22, "ssh-ed25519 AAAA", "key", "127.0.0.1:8088", "mtx_token", nil)
	if err != nil {
		t.Fatal(err)
	}
	support := t.TempDir()
	concordInbox := filepath.Join(support, concordMyntra.Folder, "pairing")
	standardInbox := filepath.Join(support, standardMyntra.Folder, "pairing")
	var opened []string
	targets := []pairTarget{
		{edition: concordMyntra, inbox: concordInbox, open: func(context.Context) error {
			opened = append(opened, concordMyntra.Scheme)
			return ErrMyntraNotInstalled
		}},
		{edition: standardMyntra, inbox: standardInbox, open: func(context.Context) error {
			opened = append(opened, standardMyntra.Scheme)
			_ = os.Remove(filepath.Join(standardInbox, b.ID+".json"))
			writeResultAtomically(t, standardInbox, b.ID, PairingResult{Version: 1, ID: b.ID, OK: true, ServerID: "srv-1"})
			return nil
		}},
	}

	res, edition, unconsumed, err := handoffTo(testContext(t), b, targets, 5*time.Second, 10*time.Millisecond)
	if err != nil || unconsumed || res.ServerID != "srv-1" || edition != standardMyntra {
		t.Fatalf("handoff = %+v, edition = %+v, unconsumed = %v, err = %v", res, edition, unconsumed, err)
	}
	if strings.Join(opened, ",") != "myntra-concord,myntra" {
		t.Fatalf("opened %v, want Concord first and then the standard edition", opened)
	}
	if _, err := os.Lstat(filepath.Join(support, concordMyntra.Folder)); !errors.Is(err, fs.ErrNotExist) {
		t.Fatalf("the folder written for the missing Concord is still there: %v", err)
	}
}

func TestHandoffKeepsAnInboxThatWasAlreadyThere(t *testing.T) {
	b, err := buildPairingBundle(time.Now(), "srv", "vps.example", 22, "ssh-ed25519 AAAA", "key", "127.0.0.1:8088", "mtx_token", nil)
	if err != nil {
		t.Fatal(err)
	}
	inbox := t.TempDir()
	targets := []pairTarget{{edition: concordMyntra, inbox: inbox, open: func(context.Context) error {
		return ErrMyntraNotInstalled
	}}}

	_, _, unconsumed, err := handoffTo(testContext(t), b, targets, time.Second, 10*time.Millisecond)
	if !errors.Is(err, ErrMyntraNotInstalled) || !unconsumed {
		t.Fatalf("err = %v, unconsumed = %v; want ErrMyntraNotInstalled", err, unconsumed)
	}
	entries, err := os.ReadDir(inbox)
	if err != nil || len(entries) != 0 {
		t.Fatalf("inbox = %v, %v; want it kept and empty", entries, err)
	}
}

func TestPairTargetsWithOverridesUseTheStandardEdition(t *testing.T) {
	inbox := t.TempDir()
	targets, err := PairMyntraOptions{InboxDir: inbox, OpenPair: func(context.Context) error { return nil }}.pairTargets()
	if err != nil || len(targets) != 1 || targets[0].edition != standardMyntra || targets[0].inbox != inbox {
		t.Fatalf("targets = %+v, err = %v", targets, err)
	}
}

func TestEditionsRememberPairingsApart(t *testing.T) {
	if got := standardMyntra.recordKey("VPS.Example", 22); got != pairingKey("vps.example", 22) {
		t.Fatalf("standard record key = %q, want the key earlier deployers wrote", got)
	}
	if concordMyntra.recordKey("vps.example", 22) == standardMyntra.recordKey("vps.example", 22) {
		t.Fatal("Concord and the standard edition share a record key")
	}
	for _, e := range myntraEditions {
		if u := e.pairURL(); !strings.HasSuffix(u, "://pair") || strings.ContainsAny(u, "?#") {
			t.Fatalf("pair URL %q must carry no query or fragment", u)
		}
	}
	if myntraEditions[0] != concordMyntra {
		t.Fatalf("editions = %+v, want Concord first", myntraEditions)
	}
}

// fakeMyntraInbox returns PairMyntraOptions backed by a temp inbox dir whose opener captures the
// written bundle, deletes it, and writes an OK result file.
func fakeMyntraInbox(t *testing.T, onBundle func(PairingBundle)) PairMyntraOptions {
	t.Helper()
	inbox := t.TempDir()
	return PairMyntraOptions{
		InboxDir:     inbox,
		WaitTimeout:  5 * time.Second,
		PollInterval: 10 * time.Millisecond,
		OpenPair: func(context.Context) error {
			entries, err := os.ReadDir(inbox)
			if err != nil {
				return err
			}
			for _, e := range entries {
				if !strings.HasSuffix(e.Name(), ".json") || strings.HasSuffix(e.Name(), ".result.json") {
					continue
				}
				p := filepath.Join(inbox, e.Name())
				data, err := os.ReadFile(p)
				if err != nil {
					return err
				}
				_ = os.Remove(p)
				var b PairingBundle
				if err := json.Unmarshal(data, &b); err != nil {
					return err
				}
				if onBundle != nil {
					onBundle(b)
				}
				writeResultAtomically(t, inbox, b.ID, PairingResult{
					Version:       1,
					ID:            b.ID,
					OK:            true,
					ServerID:      "srv-" + b.ID[:8],
					ImportedLinks: len(b.Links),
				})
			}
			return nil
		},
	}
}

func TestPairMyntraEndToEnd(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	ctx := testContext(t)
	if _, err := c.Deploy(ctx, Request{Region: "jp", ClientName: "Myntra", PanelBinary: fakePayload}); err != nil {
		t.Fatalf("Deploy: %v", err)
	}

	var gotBundle PairingBundle
	opt := fakeMyntraInbox(t, func(b PairingBundle) { gotBundle = b })
	opt.Name = "东京"
	opt.Now = func() time.Time { return time.Date(2026, 12, 6, 10, 0, 0, 0, time.UTC) }

	res, err := c.PairMyntra(ctx, opt)
	if err != nil {
		t.Fatalf("PairMyntra: %v", err)
	}
	if res.DisplayName != "东京" || res.ImportedLinks != 1 || res.LinksCount != 1 || res.PanelAddress != PanelAddr || res.TokenName != "Myntra" || res.VisitorName != "Myntra" || res.ServerID == "" {
		t.Fatalf("res = %+v", res)
	}

	// Verify the bundle matches contract v1 exactly.
	if gotBundle.Version != 1 || !hexIDPattern.MatchString(gotBundle.ID) || gotBundle.CreatedAt != "2026-12-06T10:00:00Z" || gotBundle.Name != "东京" {
		t.Fatalf("bundle header = %+v", gotBundle)
	}
	if gotBundle.SSH.Host != "127.0.0.1" || gotBundle.SSH.Port != v.SSH.Port() || gotBundle.SSH.User != MyntraLinkUser || gotBundle.SSH.HostKey != v.SSH.HostKeyAuthorized() {
		t.Fatalf("bundle ssh = %+v, want hostKey %q", gotBundle.SSH, v.SSH.HostKeyAuthorized())
	}
	if gotBundle.Panel.Address != PanelAddr || !strings.HasPrefix(gotBundle.Panel.Token, "mtx_") {
		t.Fatalf("bundle panel = %+v", gotBundle.Panel)
	}
	if len(gotBundle.Links) != 1 || !strings.HasPrefix(gotBundle.Links[0], "vless://") {
		t.Fatalf("bundle links = %v", gotBundle.Links)
	}

	// Verify the authorized_keys line written on the server matches the contract.
	akBytes, ok := v.File(MyntraLinkHome + "/.ssh/authorized_keys")
	if !ok {
		t.Fatal("mintyx-link authorized_keys was not written")
	}
	lines := strings.Split(strings.TrimSpace(string(akBytes)), "\n")
	if len(lines) != 1 || !strings.HasPrefix(lines[0], `restrict,port-forwarding,permitopen="127.0.0.1:8088" ssh-ed25519 `) || !strings.HasSuffix(lines[0], " myntra 东京 2026-12-06") {
		t.Fatalf("authorized_keys = %q", string(akBytes))
	}

	// Verify the handed-off key really works as Myntra will use it, and CANNOT forward elsewhere or exec.
	signer, err := ssh.ParsePrivateKey([]byte(gotBundle.SSH.PrivateKey))
	if err != nil {
		t.Fatalf("parse handed-off private key: %v", err)
	}
	pinnedKey, _, _, _, err := ssh.ParseAuthorizedKey([]byte(gotBundle.SSH.HostKey))
	if err != nil {
		t.Fatalf("parse handed-off hostKey: %v", err)
	}
	sc, err := ssh.Dial("tcp", c.Target().Addr(), &ssh.ClientConfig{
		User:            gotBundle.SSH.User,
		Auth:            []ssh.AuthMethod{ssh.PublicKeys(signer)},
		HostKeyCallback: ssh.FixedHostKey(pinnedKey),
		Timeout:         5 * time.Second,
	})
	if err != nil {
		t.Fatalf("dial as mintyx-link with handed-off bundle: %v", err)
	}
	defer sc.Close()
	if _, err := sc.Dial("tcp", "127.0.0.1:9999"); err == nil {
		t.Fatal("restricted key was allowed to forward to a non-panel address")
	}
	if sess, err := sc.NewSession(); err == nil {
		if runErr := sess.Run("true"); runErr == nil {
			t.Fatal("restricted key was allowed to run a command")
		}
		_ = sess.Close()
	}

	// Re-running PairMyntra is idempotent: appends a second key line, increments token name to "Myntra 2", reuses visitor "Myntra".
	opt2 := fakeMyntraInbox(t, nil)
	opt2.Name = "MacBook"
	res2, err := c.PairMyntra(ctx, opt2)
	if err != nil {
		t.Fatalf("second PairMyntra: %v", err)
	}
	if res2.TokenName != "Myntra 2" || res2.ImportedLinks != 1 {
		t.Fatalf("second res = %+v, want TokenName=Myntra 2", res2)
	}
	akBytes2, _ := v.File(MyntraLinkHome + "/.ssh/authorized_keys")
	if got := strings.Split(strings.TrimSpace(string(akBytes2)), "\n"); len(got) != 2 {
		t.Fatalf("authorized_keys after second pair has %d lines, want 2:\n%s", len(got), akBytes2)
	}
	// Visitor count stays 1 (Myntra was reused, not duplicated).
	p := newPanelClient(PanelAddr, gotBundle.Panel.Token, func(dCtx context.Context, addr string) (net.Conn, error) {
		return sc.DialContext(dCtx, "tcp", addr)
	})
	defer p.close()
	var cl struct {
		Clients []struct{ Name string } `json:"clients"`
	}
	if err := p.do(ctx, http.MethodGet, "/api/clients", nil, &cl); err != nil {
		t.Fatal(err)
	}
	if len(cl.Clients) != 1 || cl.Clients[0].Name != "Myntra" {
		t.Fatalf("clients = %+v, want only Myntra", cl.Clients)
	}
}

// SkipVisitor pairs the server alone: a visitor named like Myntra's default, which a pairing would
// otherwise reuse and hand off the link of, is left as it is, no visitor is added, and Myntra gets
// an empty links array, while the tunnel is verified as on any pairing.
func TestPairMyntraWithoutVisitor(t *testing.T) {
	t.Run("leaves the visitors alone and hands off no links", func(t *testing.T) {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		ctx := testContext(t)
		if _, err := c.Deploy(ctx, Request{PanelBinary: fakePayload, ClientName: DefaultMyntraClientName}); err != nil {
			t.Fatalf("Deploy: %v", err)
		}
		visitors := v.ClientNames()
		if !slices.Equal(visitors, []string{DefaultMyntraClientName}) {
			t.Fatalf("visitors after deploy = %v", visitors)
		}

		var got PairingBundle
		opt := fakeMyntraInbox(t, func(b PairingBundle) { got = b })
		opt.SkipVisitor = true
		opt.ClientName = "Laptop"
		res, err := c.PairMyntra(ctx, opt)
		if err != nil {
			t.Fatalf("PairMyntra: %v", err)
		}
		if res.LinksCount != 0 || res.ImportedLinks != 0 || res.VisitorName != "" || res.TokenName != "Myntra" || res.ServerID == "" {
			t.Fatalf("res = %+v, want a pairing without a visitor or links", res)
		}
		if got.Links == nil || len(got.Links) != 0 {
			t.Fatalf("bundle links = %#v, want an empty array", got.Links)
		}
		if after := v.ClientNames(); !slices.Equal(after, visitors) {
			t.Fatalf("visitors = %v, want %v as they were", after, visitors)
		}
		// The status check through the tunnel is the one call the token makes.
		tokens, err := v.Tokens(ctx)
		if err != nil {
			t.Fatal(err)
		}
		if len(tokens) != 1 || tokens[0].Name != "Myntra" || tokens[0].LastUsedAt == nil {
			t.Fatalf("tokens = %+v, want one Myntra token, used through the tunnel", tokens)
		}
		if !linkKeyWorks(t, c, got) {
			t.Fatal("the key handed to Myntra does not log in")
		}
	})

	t.Run("still refuses a link that can run commands", func(t *testing.T) {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		ctx := testContext(t)
		if _, err := c.Deploy(ctx, Request{PanelBinary: fakePayload}); err != nil {
			t.Fatal(err)
		}
		v.Set(func(v *deploytest.VPS) { v.LinkAllowExec = true })

		handedOff := false
		opt := fakeMyntraInbox(t, func(PairingBundle) { handedOff = true })
		opt.SkipVisitor = true
		_, err := c.PairMyntra(ctx, opt)
		var verifyErr *LinkVerifyError
		if !errors.As(err, &verifyErr) || !strings.Contains(verifyErr.Reason, "execute") {
			t.Fatalf("err = %v, want *LinkVerifyError about command execution", err)
		}
		if handedOff {
			t.Fatal("bundle was handed off despite the failed exec check")
		}
		if ak, _ := v.File(MyntraLinkHome + "/.ssh/authorized_keys"); strings.TrimSpace(string(ak)) != "" {
			t.Fatalf("unrestricted key was not removed: %q", ak)
		}
		if names := v.APITokenNames(); len(names) != 0 {
			t.Fatalf("API tokens left after a failed pairing: %v", names)
		}
	})
}

func TestPairMyntraCustomPanelListenAddress(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	ctx := testContext(t)
	if _, err := c.Deploy(ctx, Request{PanelBinary: fakePayload}); err != nil {
		t.Fatal(err)
	}
	v.SetPanelListenAddr("127.0.0.1:9090")

	var got PairingBundle
	opt := fakeMyntraInbox(t, func(b PairingBundle) { got = b })
	res, err := c.PairMyntra(ctx, opt)
	if err != nil {
		t.Fatalf("PairMyntra on custom port: %v", err)
	}
	if res.PanelAddress != "127.0.0.1:9090" || got.Panel.Address != "127.0.0.1:9090" {
		t.Fatalf("panel address = %q / %q, want 127.0.0.1:9090", res.PanelAddress, got.Panel.Address)
	}
	ak, _ := v.File(MyntraLinkHome + "/.ssh/authorized_keys")
	if !strings.Contains(string(ak), `permitopen="127.0.0.1:9090"`) {
		t.Fatalf("authorized_keys = %q, want permitopen=127.0.0.1:9090", ak)
	}
}

func TestPairMyntraWhenGlobalForwardingDisabled(t *testing.T) {
	t.Run("writes scoped drop-in for mintyx-link only and handles reload drop", func(t *testing.T) {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		ctx := testContext(t)
		if _, err := c.Deploy(ctx, Request{PanelBinary: fakePayload}); err != nil {
			t.Fatal(err)
		}
		v.DisableForwarding()
		v.Set(func(v *deploytest.VPS) { v.DropSSHConnectionAfterLinkSSHD = true })

		res, err := c.PairMyntra(ctx, fakeMyntraInbox(t, nil))
		if err != nil {
			t.Fatalf("PairMyntra with global forwarding disabled: %v", err)
		}
		if res.ImportedLinks != 1 {
			t.Fatalf("res = %+v", res)
		}
		if dropIn, ok := v.File(MyntraLinkSSHDDropIn); !ok || !strings.Contains(string(dropIn), "Match User mintyx-link") {
			t.Fatalf("drop-in = %q (ok=%v)", dropIn, ok)
		}
		// Other accounts must remain untouched (still forbidden from forwarding).
		if v.SSH.ForwardingAllowedFor(deploytest.User) {
			t.Fatal("forwarding was enabled for another account")
		}
		if !v.SSH.ForwardingAllowedFor(MyntraLinkUser) {
			t.Fatal("forwarding was not enabled for mintyx-link")
		}
	})

	t.Run("fails cleanly when sshd_config does not include sshd_config.d", func(t *testing.T) {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		ctx := testContext(t)
		if _, err := c.Deploy(ctx, Request{PanelBinary: fakePayload}); err != nil {
			t.Fatal(err)
		}
		v.DisableForwarding()
		v.Set(func(v *deploytest.VPS) { v.NoSSHDInclude = true })

		_, err := c.PairMyntra(ctx, fakeMyntraInbox(t, nil))
		var fwdErr *SSHDForwardingError
		if !errors.As(err, &fwdErr) {
			t.Fatalf("err = %v, want *SSHDForwardingError", err)
		}
		if _, ok := v.File(MyntraLinkSSHDDropIn); ok {
			t.Fatal("drop-in was left behind when sshd_config has no Include")
		}
		if ak, _ := v.File(MyntraLinkHome + "/.ssh/authorized_keys"); strings.TrimSpace(string(ak)) != "" {
			t.Fatalf("key was left behind after sshd failure: %q", ak)
		}
	})
}

func TestPairMyntraRefusesUnrestrictedExecAndEdgeCases(t *testing.T) {
	t.Run("refuses to pair if mintyx-link can execute commands and revokes key", func(t *testing.T) {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		ctx := testContext(t)
		if _, err := c.Deploy(ctx, Request{PanelBinary: fakePayload}); err != nil {
			t.Fatal(err)
		}
		v.Set(func(v *deploytest.VPS) { v.LinkAllowExec = true })

		handedOff := false
		opt := fakeMyntraInbox(t, func(PairingBundle) { handedOff = true })
		_, err := c.PairMyntra(ctx, opt)
		var verifyErr *LinkVerifyError
		if !errors.As(err, &verifyErr) || !strings.Contains(verifyErr.Reason, "execute") {
			t.Fatalf("err = %v, want *LinkVerifyError about command execution", err)
		}
		if handedOff {
			t.Fatal("bundle was handed off despite failed exec check")
		}
		if ak, _ := v.File(MyntraLinkHome + "/.ssh/authorized_keys"); strings.TrimSpace(string(ak)) != "" {
			t.Fatalf("unrestricted key was not revoked: %q", ak)
		}
		if names := v.APITokenNames(); len(names) != 0 {
			t.Fatalf("API tokens left after a failed pairing: %v", names)
		}
	})

	t.Run("stops before touching server when Myntra is not installed", func(t *testing.T) {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		opt := PairMyntraOptions{
			CheckAvailable: func() error { return ErrMyntraNotInstalled },
		}
		_, err := c.PairMyntra(testContext(t), opt)
		if !errors.Is(err, ErrMyntraNotInstalled) {
			t.Fatalf("err = %v, want ErrMyntraNotInstalled", err)
		}
		if ran := v.RanNames(); len(ran) != 0 {
			t.Fatalf("server scripts ran although Myntra is not installed: %v", ran)
		}
	})

	t.Run("not deployed and too old panel", func(t *testing.T) {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		ctx := testContext(t)
		if _, err := c.PairMyntra(ctx, fakeMyntraInbox(t, nil)); !errors.Is(err, ErrNotDeployed) {
			t.Fatalf("bare server err = %v, want ErrNotDeployed", err)
		}
		if slices.Contains(v.RanNames(), "myntra-link-user") {
			t.Fatal("created mintyx-link on a server without Mintyx")
		}

		if _, err := c.Deploy(ctx, Request{PanelBinary: fakePayload}); err != nil {
			t.Fatal(err)
		}
		v.Set(func(v *deploytest.VPS) { v.PanelTooOld = true })
		if _, err := c.PairMyntra(ctx, fakeMyntraInbox(t, nil)); !errors.Is(err, ErrPanelTooOld) {
			t.Fatalf("old panel err = %v, want ErrPanelTooOld", err)
		}
	})

	t.Run("panel with no lines hands off empty links array", func(t *testing.T) {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		ctx := testContext(t)
		if _, err := c.Deploy(ctx, Request{PanelBinary: fakePayload, SkipFirstLine: true}); err != nil {
			t.Fatal(err)
		}
		var got PairingBundle
		opt := fakeMyntraInbox(t, func(b PairingBundle) { got = b })
		res, err := c.PairMyntra(ctx, opt)
		if err != nil {
			t.Fatalf("PairMyntra with no lines: %v", err)
		}
		if res.LinksCount != 0 || res.ImportedLinks != 0 || got.Links == nil || len(got.Links) != 0 {
			t.Fatalf("res = %+v, links = %#v; want non-nil empty slice", res, got.Links)
		}
	})

	t.Run("timeout on unconsumed request cleans up key on server", func(t *testing.T) {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		ctx := testContext(t)
		if _, err := c.Deploy(ctx, Request{PanelBinary: fakePayload}); err != nil {
			t.Fatal(err)
		}
		inbox := t.TempDir()
		_, err := c.PairMyntra(ctx, PairMyntraOptions{
			InboxDir:     inbox,
			WaitTimeout:  60 * time.Millisecond,
			PollInterval: 10 * time.Millisecond,
			OpenPair:     func(context.Context) error { return nil },
		})
		if !errors.Is(err, ErrMyntraNotResponding) {
			t.Fatalf("err = %v, want ErrMyntraNotResponding", err)
		}
		if ak, _ := v.File(MyntraLinkHome + "/.ssh/authorized_keys"); strings.TrimSpace(string(ak)) != "" {
			t.Fatalf("unconsumed key was not cleaned up: %q", ak)
		}
		if names := v.APITokenNames(); len(names) != 0 {
			t.Fatalf("API tokens left after Myntra did not answer: %v", names)
		}
		// A retry after a failed attempt gets the plain name again instead of "Myntra 2".
		var got PairingBundle
		if _, err := c.PairMyntra(ctx, fakeMyntraInbox(t, func(b PairingBundle) { got = b })); err != nil {
			t.Fatalf("retry: %v", err)
		}
		if names := v.APITokenNames(); !slices.Equal(names, []string{"Myntra"}) || got.Panel.Token == "" {
			t.Fatalf("tokens after retry = %v", names)
		}
	})

	t.Run("refuses a panel that serves HTTPS itself before changing the server", func(t *testing.T) {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		ctx := testContext(t)
		if _, err := c.Deploy(ctx, Request{PanelBinary: fakePayload}); err != nil {
			t.Fatal(err)
		}
		v.Set(func(v *deploytest.VPS) { v.PanelTLS = true })
		before := len(v.RanNames())
		if _, err := c.PairMyntra(ctx, fakeMyntraInbox(t, nil)); !errors.Is(err, ErrPanelServesTLS) {
			t.Fatalf("err = %v, want ErrPanelServesTLS", err)
		}
		if ran := v.RanNames()[before:]; !slices.Equal(ran, []string{"panel-info"}) {
			t.Fatalf("scripts run for a TLS panel = %v, want only panel-info", ran)
		}
		if names := v.APITokenNames(); len(names) != 0 {
			t.Fatalf("API tokens created for a TLS panel: %v", names)
		}
	})
}

// linkKeyWorks reports whether the bundle's key still logs in as mintyx-link.
func linkKeyWorks(t *testing.T, c *Client, b PairingBundle) bool {
	t.Helper()
	signer, err := ssh.ParsePrivateKey([]byte(b.SSH.PrivateKey))
	if err != nil {
		t.Fatal(err)
	}
	hostKey, _, _, _, err := ssh.ParseAuthorizedKey([]byte(b.SSH.HostKey))
	if err != nil {
		t.Fatal(err)
	}
	sc, err := ssh.Dial("tcp", c.Target().Addr(), &ssh.ClientConfig{
		User:            b.SSH.User,
		Auth:            []ssh.AuthMethod{ssh.PublicKeys(signer)},
		HostKeyCallback: ssh.FixedHostKey(hostKey),
		Timeout:         5 * time.Second,
	})
	if err != nil {
		return false
	}
	sc.Close()
	return true
}

func TestPairMyntraTakesBackThisComputersPreviousPairing(t *testing.T) {
	setup := func(t *testing.T) (*deploytest.VPS, *Client, func(records string) (*PairMyntraResult, PairingBundle)) {
		v := deploytest.New(t)
		c := dialVPS(t, v, testKnownHosts(t))
		ctx := testContext(t)
		if _, err := c.Deploy(ctx, Request{PanelBinary: fakePayload}); err != nil {
			t.Fatal(err)
		}
		return v, c, func(records string) (*PairMyntraResult, PairingBundle) {
			t.Helper()
			var b PairingBundle
			opt := fakeMyntraInbox(t, func(got PairingBundle) { b = got })
			opt.RecordsPath = records
			res, err := c.PairMyntra(ctx, opt)
			if err != nil {
				t.Fatalf("PairMyntra: %v", err)
			}
			if !linkKeyWorks(t, c, b) {
				t.Fatal("the key just handed to Myntra does not log in")
			}
			return res, b
		}
	}
	keyLines := func(v *deploytest.VPS) int {
		ak, _ := v.File(MyntraLinkHome + "/.ssh/authorized_keys")
		n := 0
		for line := range strings.SplitSeq(string(ak), "\n") {
			if strings.TrimSpace(line) != "" {
				n++
			}
		}
		return n
	}

	t.Run("revokes the token and removes the key Myntra replaced", func(t *testing.T) {
		v, c, pair := setup(t)
		records := filepath.Join(t.TempDir(), "myntra_pairings.json")
		first, firstBundle := pair(records)
		if first.Previous != nil {
			t.Fatalf("first pairing reported an earlier one: %+v", first.Previous)
		}
		second, secondBundle := pair(records)
		if p := second.Previous; p == nil || p.TokenName != "Myntra" || !p.TokenRevoked || !p.KeyRemoved || p.Problem != "" {
			t.Fatalf("previous = %+v, want token Myntra revoked and its key removed", second.Previous)
		}
		if names := v.APITokenNames(); !slices.Equal(names, []string{"Myntra 2"}) {
			t.Fatalf("tokens = %v, want only the second pairing's", names)
		}
		if n := keyLines(v); n != 1 {
			t.Fatalf("authorized_keys has %d lines, want only the second pairing's", n)
		}
		if linkKeyWorks(t, c, firstBundle) {
			t.Fatal("the first pairing's key still logs in")
		}
		data, err := os.ReadFile(records)
		if err != nil {
			t.Fatal(err)
		}
		for _, secret := range []string{firstBundle.Panel.Token, secondBundle.Panel.Token, "PRIVATE KEY"} {
			if strings.Contains(string(data), secret) {
				t.Fatalf("pairing records hold a secret:\n%s", data)
			}
		}
	})

	t.Run("leaves another computer's pairing alone", func(t *testing.T) {
		v, c, pair := setup(t)
		here := filepath.Join(t.TempDir(), "here.json")
		elsewhere := filepath.Join(t.TempDir(), "elsewhere.json")
		pair(here)
		_, other := pair(elsewhere)
		again, _ := pair(here)
		if p := again.Previous; p == nil || p.TokenName != "Myntra" || !p.TokenRevoked {
			t.Fatalf("previous = %+v, want this computer's token Myntra revoked", again.Previous)
		}
		if names := v.APITokenNames(); !slices.Equal(names, []string{"Myntra 2", "Myntra 3"}) {
			t.Fatalf("tokens = %v, want the other computer's Myntra 2 kept", names)
		}
		if !linkKeyWorks(t, c, other) {
			t.Fatal("the other computer's key was removed")
		}
	})

	t.Run("a pairing that fails changes nothing", func(t *testing.T) {
		v, c, pair := setup(t)
		records := filepath.Join(t.TempDir(), "myntra_pairings.json")
		_, first := pair(records)
		_, err := c.PairMyntra(testContext(t), PairMyntraOptions{
			InboxDir:     t.TempDir(),
			WaitTimeout:  60 * time.Millisecond,
			PollInterval: 10 * time.Millisecond,
			OpenPair:     func(context.Context) error { return nil },
			RecordsPath:  records,
		})
		if !errors.Is(err, ErrMyntraNotResponding) {
			t.Fatalf("err = %v, want ErrMyntraNotResponding", err)
		}
		if names := v.APITokenNames(); !slices.Equal(names, []string{"Myntra"}) || !linkKeyWorks(t, c, first) {
			t.Fatalf("tokens = %v after a failed pairing; the first pairing must still work", names)
		}
		if again, _ := pair(records); again.Previous == nil || again.Previous.TokenName != "Myntra" {
			t.Fatalf("previous = %+v, want the first pairing still on record", again.Previous)
		}
	})

	t.Run("another host key at the address is another machine", func(t *testing.T) {
		v, _, pair := setup(t)
		records := filepath.Join(t.TempDir(), "myntra_pairings.json")
		pair(records)
		data, err := os.ReadFile(records)
		if err != nil {
			t.Fatal(err)
		}
		var f pairingRecordsFile
		if err := json.Unmarshal(data, &f); err != nil || len(f.Servers) != 1 {
			t.Fatalf("records = %s, %v", data, err)
		}
		for key, r := range f.Servers {
			r.HostKey = "SHA256:another-machine"
			f.Servers[key] = r
		}
		if err := writeJSONFile(records, f); err != nil {
			t.Fatal(err)
		}
		if again, _ := pair(records); again.Previous != nil {
			t.Fatalf("previous = %+v, want nothing taken back", again.Previous)
		}
		if names := v.APITokenNames(); len(names) != 2 || keyLines(v) != 2 {
			t.Fatalf("tokens = %v, %d key lines; want both pairings kept", names, keyLines(v))
		}
	})

	t.Run("a panel that revokes by id only keeps the token", func(t *testing.T) {
		v, _, pair := setup(t)
		records := filepath.Join(t.TempDir(), "myntra_pairings.json")
		pair(records)
		v.Set(func(v *deploytest.VPS) { v.PanelRevokesByIDOnly = true })
		again, _ := pair(records)
		if p := again.Previous; p == nil || p.TokenRevoked || !p.KeyRemoved || !strings.Contains(p.Problem, "too old") {
			t.Fatalf("previous = %+v, want the key removed and the token kept because the panel is too old", again.Previous)
		}
		if names := v.APITokenNames(); !slices.Equal(names, []string{"Myntra", "Myntra 2"}) || keyLines(v) != 1 {
			t.Fatalf("tokens = %v, %d key lines", names, keyLines(v))
		}
	})

	t.Run("a key line edited by hand is still removed", func(t *testing.T) {
		v, c, pair := setup(t)
		records := filepath.Join(t.TempDir(), "myntra_pairings.json")
		_, first := pair(records)
		ak := MyntraLinkHome + "/.ssh/authorized_keys"
		line, _ := v.File(ak)
		pub, _, _, _, err := ssh.ParseAuthorizedKey(line)
		if err != nil {
			t.Fatal(err)
		}
		v.WriteFile(ak, []byte("restrict,port-forwarding "+strings.TrimSpace(string(ssh.MarshalAuthorizedKey(pub)))+" renamed by the admin\n"))
		again, _ := pair(records)
		if p := again.Previous; p == nil || !p.KeyRemoved || !p.TokenRevoked || p.Problem != "" {
			t.Fatalf("previous = %+v, want the edited key removed", again.Previous)
		}
		if left, _ := v.File(ak); strings.Contains(string(left), "renamed by the admin") || keyLines(v) != 1 {
			t.Fatalf("authorized_keys = %q, want only the new pairing's line", left)
		}
		if linkKeyWorks(t, c, first) {
			t.Fatal("the edited key still logs in")
		}
	})

	t.Run("a key already deleted by hand counts as removed", func(t *testing.T) {
		v, _, pair := setup(t)
		records := filepath.Join(t.TempDir(), "myntra_pairings.json")
		pair(records)
		v.WriteFile(MyntraLinkHome+"/.ssh/authorized_keys", nil)
		again, _ := pair(records)
		if p := again.Previous; p == nil || !p.KeyRemoved || !p.TokenRevoked || p.Problem != "" {
			t.Fatalf("previous = %+v, want nothing left to do", p)
		}
	})

	t.Run("a second pairing of the server is turned away while the first runs", func(t *testing.T) {
		v, c, _ := setup(t)
		records := filepath.Join(t.TempDir(), "myntra_pairings.json")
		ctx := testContext(t)
		first := fakeMyntraInbox(t, nil)
		first.RecordsPath = records
		inHandoff, finish := make(chan struct{}), make(chan struct{})
		letFinish := sync.OnceFunc(func() { close(finish) })
		deliver := first.OpenPair
		first.OpenPair = func(ctx context.Context) error {
			close(inHandoff)
			<-finish
			return deliver(ctx)
		}
		done := make(chan error, 1)
		var wg sync.WaitGroup
		wg.Go(func() {
			_, err := c.PairMyntra(ctx, first)
			done <- err
		})
		t.Cleanup(func() {
			letFinish()
			wg.Wait()
		})
		select {
		case <-inHandoff:
		case err := <-done:
			t.Fatalf("the first pairing ended before its handoff: %v", err)
		}

		second := fakeMyntraInbox(t, nil)
		second.RecordsPath = records
		if _, err := dialVPS(t, v, testKnownHosts(t)).PairMyntra(ctx, second); !errors.Is(err, ErrPairingInProgress) {
			t.Fatalf("err = %v, want ErrPairingInProgress", err)
		}
		if entries, _ := os.ReadDir(second.InboxDir); len(entries) != 0 {
			t.Fatalf("the second pairing handed Myntra %v", entries)
		}
		if names := v.APITokenNames(); !slices.Equal(names, []string{"Myntra"}) {
			t.Fatalf("tokens = %v, want only the first pairing's", names)
		}

		letFinish()
		if err := <-done; err != nil {
			t.Fatalf("first PairMyntra: %v", err)
		}
		third := fakeMyntraInbox(t, nil)
		third.RecordsPath = records
		res, err := c.PairMyntra(ctx, third)
		if err != nil || res.Previous == nil || res.Previous.TokenName != "Myntra" || !res.Previous.TokenRevoked {
			t.Fatalf("pairing after the first finished = %+v, %v; want it to take back the first one", res, err)
		}
	})
}

// A panel without publicHost builds share links from the Host it was asked for, so pairing names
// the server there rather than the loopback address it dials through the tunnel.
func TestPanelClientSendsServerHost(t *testing.T) {
	seen := make(chan string, 1)
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		seen <- r.Host
		_, _ = w.Write([]byte(`{}`))
	}))
	defer srv.Close()
	p := newPanelClient(srv.Listener.Addr().String(), "mtx_test", func(ctx context.Context, target string) (net.Conn, error) {
		return (&net.Dialer{}).DialContext(ctx, "tcp", target)
	})
	defer p.close()
	p.host = net.JoinHostPort("203.0.113.7", "8088")
	if err := p.do(testContext(t), http.MethodGet, "/api/clients", nil, nil); err != nil {
		t.Fatal(err)
	}
	if got := <-seen; got != "203.0.113.7:8088" {
		t.Fatalf("Host = %q, want the server's own host", got)
	}
}
