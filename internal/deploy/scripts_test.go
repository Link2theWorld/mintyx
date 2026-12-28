package deploy

import (
	"archive/zip"
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"
)

// These tests run the real script text through the local sh, with stand-ins on PATH for the
// commands that would touch the system. They catch shell mistakes the fake VPS cannot see.

func requireSh(t *testing.T) {
	t.Helper()
	if runtime.GOOS == "windows" {
		t.Skip("needs a POSIX sh")
	}
	if _, err := exec.LookPath("sh"); err != nil {
		t.Skip("no sh on this machine")
	}
}

type localRun struct {
	stdout string
	stderr string
	code   int
}

func runLocally(t *testing.T, s Script, stubDir string, env ...string) localRun {
	t.Helper()
	cmd := exec.Command("sh", "-s")
	cmd.Stdin = strings.NewReader(s.render())
	cmd.Env = append(os.Environ(), env...)
	if stubDir != "" {
		cmd.Env = append(cmd.Env, "PATH="+stubDir+string(os.PathListSeparator)+os.Getenv("PATH"), "STUB="+stubDir)
	}
	var stdout, stderr bytes.Buffer
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	err := cmd.Run()
	r := localRun{stdout: stdout.String(), stderr: stderr.String()}
	if exit, ok := err.(*exec.ExitError); ok {
		r.code = exit.ExitCode()
	} else if err != nil {
		t.Fatal(err)
	}
	return r
}

func (r localRun) value(key string) string { return Output{Stdout: r.stdout}.Values()[key] }

func writeStub(t *testing.T, dir, name, body string) {
	t.Helper()
	if err := os.WriteFile(filepath.Join(dir, name), []byte("#!/bin/sh\n"+body), 0o755); err != nil {
		t.Fatal(err)
	}
}

func TestEveryScriptParses(t *testing.T) {
	requireSh(t)
	bodies := map[string]string{
		"inspect": inspectBody, "install-file": installFileBody, "file-sha256": fileSHA256Body,
		"panel-release-install": panelReleaseInstallBody,
		"xray-install":          xrayInstallBody, "caddy-install": caddyInstallBody, "service": serviceBody, "service-log": serviceLogBody,
		"firewall": firewallBody, "authorized-keys-add": authorizedKeysAddBody,
		"authorized-keys-remove": authorizedKeysRemoveBody, "keylogin-apply": keyLoginApplyBody,
		"keylogin-rollback": keyLoginRollbackBody, "reset-password": resetPasswordBody,
		"sshd-settings": sshdSettingsBody, "panel-info": panelInfoBody,
		"token-create": tokenCreateBody, "token-revoke": tokenRevokeBody, "token-revoke-hash": tokenRevokeHashBody,
		"myntra-link-user": myntraLinkUserBody, "myntra-link-remove-key": myntraLinkRemoveKeyBody,
		"myntra-link-sshd": myntraLinkSSHDBody, "setup-key": setupKeyBody,
	}
	for name, body := range bodies {
		cmd := exec.Command("sh", "-n")
		cmd.Stdin = strings.NewReader(Script{Name: name, Body: body}.render())
		if out, err := cmd.CombinedOutput(); err != nil {
			t.Errorf("%s does not parse: %v\n%s", name, err, out)
		}
	}
	for _, cmdline := range []string{cmdUpload} {
		if out, err := exec.Command("sh", "-n", "-c", cmdline).CombinedOutput(); err != nil {
			t.Errorf("%q does not parse: %v\n%s", cmdline, err, out)
		}
	}
}

// xrayFixture puts what the script downloads into dir as GitHub would serve it, the Xray build and
// the official zip with its .dgst in the real file's layout, and returns their digests.
func xrayFixture(t *testing.T, dir string) (xray, geo string) {
	t.Helper()
	write := func(name string, data []byte) string {
		if err := os.WriteFile(filepath.Join(dir, name), data, 0o644); err != nil {
			t.Fatal(err)
		}
		sum := sha256.Sum256(data)
		return hex.EncodeToString(sum[:])
	}
	xray = write(xrayAssets["amd64"].name, []byte("#!/bin/sh\necho \"Xray "+XrayVersion+" (Xray, Penetrates Everything.) 676eaf6-mintyx2 (go1.27.4 linux/amd64)\"\n"))

	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)
	files := map[string]string{
		"xray":        "#!/bin/sh\necho \"Xray " + XrayVersion + " (Xray, Penetrates Everything.) 676eaf6 (go1.27.3 linux/amd64)\"\n",
		"geoip.dat":   "geoip",
		"geosite.dat": "geosite",
		"README.md":   "readme",
	}
	for name, content := range files {
		h := &zip.FileHeader{Name: name, Method: zip.Deflate}
		h.SetMode(0o755)
		w, err := zw.CreateHeader(h)
		if err != nil {
			t.Fatal(err)
		}
		w.Write([]byte(content))
	}
	if err := zw.Close(); err != nil {
		t.Fatal(err)
	}
	geo = write(geoAsset.name, buf.Bytes())
	write(geoAsset.name+".dgst", []byte("MD5= 17349769d85d6d0c5043b25c30da9673\nSHA1= 4b9d50003e0ba1b67b375bfd0a51019c50a26f57\nSHA2-256= "+geo+
		"\nSHA2-512= 9eb4e81887342a1a01de651bf31e8496817640c7e70c9f1b899a2c99432a305b\n"))
	return xray, geo
}

func TestXrayInstallScript(t *testing.T) {
	requireSh(t)
	if _, err := exec.LookPath("unzip"); err != nil {
		t.Skip("no unzip on this machine")
	}
	// The stand-in curl serves files from $STUB/release by the last path element of the URL.
	const curlStub = `
while [ $# -gt 0 ]; do
  case "$1" in
    -o) dest=$2; shift ;;
    http*) url=$1 ;;
  esac
  shift
done
echo "$url" >> "$STUB/requests"
cp "$STUB/release/${url##*/}" "$dest"
`
	type server struct{ stub, dir, xray, geo string }
	setup := func(t *testing.T) *server {
		s := &server{stub: t.TempDir(), dir: filepath.Join(t.TempDir(), "lib", "mintyx")}
		writeStub(t, s.stub, "curl", curlStub)
		if err := os.Mkdir(filepath.Join(s.stub, "release"), 0o755); err != nil {
			t.Fatal(err)
		}
		s.xray, s.geo = xrayFixture(t, filepath.Join(s.stub, "release"))
		return s
	}
	run := func(t *testing.T, s *server, updateGeo string) localRun {
		t.Helper()
		return runLocally(t, Script{Name: "xray-install", Body: xrayInstallBody, Vars: []Var{
			{"DIR", s.dir}, {"BASE", xrayReleaseBase}, {"TAG", XrayTag}, {"ASSET", xrayAssets["amd64"].name}, {"PINNED", s.xray},
			{"GEO_BASE", geoReleaseBase}, {"VERSION", XrayVersion}, {"GEO_ASSET", geoAsset.name}, {"GEO_PINNED", s.geo},
			{"UPDATE_GEO", updateGeo},
		}}, s.stub)
	}
	writeFiles := func(t *testing.T, dir string, files map[string]string) {
		t.Helper()
		if err := os.MkdirAll(dir, 0o755); err != nil {
			t.Fatal(err)
		}
		for name, content := range files {
			if err := os.WriteFile(filepath.Join(dir, name), []byte(content), 0o755); err != nil {
				t.Fatal(err)
			}
		}
	}
	// installed is every file in the install directory, with its content.
	installed := func(t *testing.T, s *server) map[string]string {
		t.Helper()
		entries, err := os.ReadDir(s.dir)
		if err != nil && !os.IsNotExist(err) {
			t.Fatal(err)
		}
		files := map[string]string{}
		for _, e := range entries {
			b, err := os.ReadFile(filepath.Join(s.dir, e.Name()))
			if err != nil {
				t.Fatal(err)
			}
			files[e.Name()] = string(b)
		}
		return files
	}
	requests := func(s *server) string {
		b, _ := os.ReadFile(filepath.Join(s.stub, "requests"))
		return string(b)
	}
	ownXray := xrayReleaseBase + "/" + XrayTag + "/" + xrayAssets["amd64"].name + "\n"
	officialZip := geoReleaseBase + "/v" + XrayVersion + "/" + geoAsset.name
	geoFiles := officialZip + "\n" + officialZip + ".dgst\n"
	// The official build of the very version the deployer installs.
	const official = "#!/bin/sh\necho \"Xray " + XrayVersion + " (Xray, Penetrates Everything.) 676eaf6 (go1.27.3 linux/amd64)\"\n"

	t.Run("installs verified downloads, then leaves them alone", func(t *testing.T) {
		s := setup(t)
		r := run(t, s, "0")
		if r.code != 0 || r.value("xray") != "installed" || r.value("geo") != "installed" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want xray=installed geo=installed", r.code, r.stdout, r.stderr)
		}
		got := installed(t, s)
		if len(got) != 3 || !strings.Contains(got["xray"], "-mintyx2") || got["geoip.dat"] != "geoip" || got["geosite.dat"] != "geosite" {
			t.Fatalf("installed %q, want our Xray and the release's geo files", got)
		}
		if fi, err := os.Stat(filepath.Join(s.dir, "xray")); err != nil || fi.Mode().Perm() != 0o755 {
			t.Fatalf("installed xray: %v, %v; want mode 755", err, fi)
		}
		want := ownXray + geoFiles
		if requests(s) != want {
			t.Fatalf("downloaded\n%s\nwant\n%s", requests(s), want)
		}

		again := run(t, s, "0")
		if again.code != 0 || again.value("xray") != "present" || again.value("geo") != "kept" {
			t.Fatalf("second run: exit %d, stdout %q; want xray=present geo=kept", again.code, again.stdout)
		}
		if requests(s) != want {
			t.Fatal("the second run downloaded again")
		}
	})

	// The admin's own geo files must survive an Xray upgrade: a different geosite:cn can block
	// sites that were meant to work.
	t.Run("replaces another build of the same version and keeps the geo files already there", func(t *testing.T) {
		s := setup(t)
		writeFiles(t, s.dir, map[string]string{"xray": official, "geoip.dat": "own geoip", "geosite.dat": "own geosite"})
		r := run(t, s, "0")
		if r.code != 0 || r.value("xray") != "updated" || r.value("geo") != "kept" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want xray=updated geo=kept", r.code, r.stdout, r.stderr)
		}
		got := installed(t, s)
		if len(got) != 3 || got["geoip.dat"] != "own geoip" || got["geosite.dat"] != "own geosite" {
			t.Fatalf("files now %q, want the admin's own geo files", got)
		}
		if !strings.Contains(got["xray"], "-mintyx2") {
			t.Fatal("xray was not replaced")
		}
		if requests(s) != ownXray {
			t.Fatalf("downloaded\n%s\nwant only Xray", requests(s))
		}
	})

	t.Run("UPDATE_GEO replaces the geo files and leaves a current Xray alone", func(t *testing.T) {
		s := setup(t)
		if r := run(t, s, "0"); r.code != 0 {
			t.Fatalf("install: exit %d, %s", r.code, r.stderr)
		}
		writeFiles(t, s.dir, map[string]string{"geoip.dat": "own geoip", "geosite.dat": "own geosite"})
		before, _ := os.Stat(filepath.Join(s.dir, "xray"))
		r := run(t, s, "1")
		if r.code != 0 || r.value("xray") != "present" || r.value("geo") != "updated" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want xray=present geo=updated", r.code, r.stdout, r.stderr)
		}
		if got := installed(t, s)["geosite.dat"]; got != "geosite" {
			t.Fatalf("geosite.dat = %q, want the release's", got)
		}
		if after, _ := os.Stat(filepath.Join(s.dir, "xray")); !after.ModTime().Equal(before.ModTime()) {
			t.Error("a current xray was replaced")
		}
		if want := ownXray + geoFiles + geoFiles; requests(s) != want {
			t.Fatalf("downloaded\n%s\nwant Xray only the first time", requests(s))
		}
		again := run(t, s, "1")
		t.Logf("updated assets: %s; identical assets: %s", r.value("geo"), again.value("geo"))
		if again.code != 0 || again.value("geo") != "kept" {
			t.Fatalf("refresh with identical assets: exit %d, stdout %q; want geo=kept", again.code, again.stdout)
		}
	})

	t.Run("a missing geo file is put back without touching the other", func(t *testing.T) {
		s := setup(t)
		if r := run(t, s, "0"); r.code != 0 {
			t.Fatalf("install: exit %d, %s", r.code, r.stderr)
		}
		writeFiles(t, s.dir, map[string]string{"geoip.dat": "own geoip"})
		if err := os.Remove(filepath.Join(s.dir, "geosite.dat")); err != nil {
			t.Fatal(err)
		}
		r := run(t, s, "0")
		if r.code != 0 || r.value("xray") != "present" {
			t.Fatalf("exit %d, stdout %q, stderr %q", r.code, r.stdout, r.stderr)
		}
		if got := installed(t, s); got["geosite.dat"] != "geosite" || got["geoip.dat"] != "own geoip" {
			t.Fatalf("files %q, want the release's geosite and the admin's geoip", got)
		}
	})

	t.Run("keeps the old Xray when the new one does not run", func(t *testing.T) {
		s := setup(t)
		writeFiles(t, s.dir, map[string]string{"xray": official, "geoip.dat": "own geoip", "geosite.dat": "own geosite"})
		broken := []byte("#!/bin/sh\nexit 1\n")
		if err := os.WriteFile(filepath.Join(s.stub, "release", xrayAssets["amd64"].name), broken, 0o644); err != nil {
			t.Fatal(err)
		}
		sum := sha256.Sum256(broken)
		s.xray = hex.EncodeToString(sum[:])
		r := run(t, s, "0")
		if r.code != 14 || r.value("problem") != "not-runnable" {
			t.Fatalf("exit %d, stdout %q; want exit 14 with problem=not-runnable", r.code, r.stdout)
		}
		if got := installed(t, s); len(got) != 3 || got["xray"] != official {
			t.Fatalf("files %q, want the old Xray and nothing left over", got)
		}
	})

	// A download that is not what it should be must leave the server as it was.
	for _, tc := range []struct {
		name  string
		spoil func(t *testing.T, s *server)
	}{
		{"an Xray that differs from the pinned digest", func(_ *testing.T, s *server) { s.xray = strings.Repeat("0", 64) }},
		{"a zip that differs from the pinned digest", func(_ *testing.T, s *server) { s.geo = strings.Repeat("0", 64) }},
		{"a zip that differs from the published digest", func(t *testing.T, s *server) {
			path := filepath.Join(s.stub, "release", geoAsset.name)
			data, err := os.ReadFile(path)
			if err != nil {
				t.Fatal(err)
			}
			data = append(data, 0)
			if err := os.WriteFile(path, data, 0o644); err != nil {
				t.Fatal(err)
			}
			// Pinning the tampered digest isolates the comparison with the .dgst file.
			sum := sha256.Sum256(data)
			s.geo = hex.EncodeToString(sum[:])
		}},
	} {
		t.Run("refuses "+tc.name, func(t *testing.T) {
			s := setup(t)
			tc.spoil(t, s)
			r := run(t, s, "0")
			if r.code != 12 || r.value("problem") != "digest" {
				t.Fatalf("exit %d, stdout %q; want exit 12 with problem=digest", r.code, r.stdout)
			}
			if _, err := os.Stat(s.dir); !os.IsNotExist(err) {
				t.Fatalf("install dir exists after a refused download (err %v)", err)
			}
		})
	}
}

func TestInstallFileScript(t *testing.T) {
	requireSh(t)
	dir := t.TempDir()
	src, dest := filepath.Join(dir, "upload"), filepath.Join(dir, "bin", "mintyx")
	content := []byte("panel")
	sum := sha256.Sum256(content)
	script := func(sha string) Script {
		return Script{Name: "install-file", Body: installFileBody, Vars: []Var{{"SRC", src}, {"DEST", dest}, {"SHA256", sha}, {"MODE", "0755"}}}
	}

	os.WriteFile(src, content, 0o600)
	if r := runLocally(t, script(strings.Repeat("0", 64)), ""); r.code != uploadMismatchExit || r.value("checksum") != "mismatch" {
		t.Fatalf("wrong digest: exit %d stdout %q, want exit %d checksum=mismatch", r.code, r.stdout, uploadMismatchExit)
	}
	if _, err := os.Stat(dest); !os.IsNotExist(err) {
		t.Fatal("a file with the wrong digest was installed")
	}

	os.WriteFile(src, content, 0o600)
	if r := runLocally(t, script(hex.EncodeToString(sum[:])), ""); r.code != 0 || r.value("checksum") != "ok" {
		t.Fatalf("right digest: exit %d stdout %q stderr %q", r.code, r.stdout, r.stderr)
	}
	fi, err := os.Stat(dest)
	if err != nil || fi.Mode().Perm() != 0o755 {
		t.Fatalf("installed file: %v, mode %v; want mode 755", err, fi)
	}
	if _, err := os.Stat(src); !os.IsNotExist(err) {
		t.Fatal("the temporary upload was not removed")
	}
}

func TestAuthorizedKeysScripts(t *testing.T) {
	requireSh(t)
	home := t.TempDir()
	file := filepath.Join(home, ".ssh", "authorized_keys")
	os.Mkdir(filepath.Join(home, ".ssh"), 0o700)
	os.WriteFile(file, []byte("ssh-ed25519 AAAAexisting someone@laptop\n"), 0o600)
	const key = "ssh-ed25519 AAAAnew mintyx-deploy"
	add := Script{Name: "authorized-keys-add", Body: authorizedKeysAddBody, Vars: []Var{{"KEY", key}}}
	remove := Script{Name: "authorized-keys-remove", Body: authorizedKeysRemoveBody, Vars: []Var{{"KEY", key}}}

	for range 2 {
		if r := runLocally(t, add, "", "HOME="+home); r.code != 0 {
			t.Fatalf("add: exit %d, %s", r.code, r.stderr)
		}
	}
	got, _ := os.ReadFile(file)
	if want := "ssh-ed25519 AAAAexisting someone@laptop\n" + key + "\n"; string(got) != want {
		t.Fatalf("after adding twice:\n%q\nwant\n%q", got, want)
	}
	if r := runLocally(t, remove, "", "HOME="+home); r.code != 0 {
		t.Fatalf("remove: exit %d, %s", r.code, r.stderr)
	}
	got, _ = os.ReadFile(file)
	if want := "ssh-ed25519 AAAAexisting someone@laptop\n"; string(got) != want {
		t.Fatalf("after removing:\n%q\nwant\n%q", got, want)
	}
	if fi, _ := os.Stat(file); fi.Mode().Perm() != 0o600 {
		t.Errorf("authorized_keys mode %v after removing, want 600", fi.Mode().Perm())
	}

	// Removing the only line leaves grep nothing to print (exit 1), which is not an error.
	os.WriteFile(file, []byte(key+"\n"), 0o600)
	if r := runLocally(t, remove, "", "HOME="+home); r.code != 0 || r.value("key") != "removed" {
		t.Fatalf("remove the only key: exit %d, %s", r.code, r.stderr)
	}
	if got, _ := os.ReadFile(file); len(got) != 0 {
		t.Fatalf("after removing the only key: %q", got)
	}

	// A read error must fail the script and leave the file as it was, not empty it.
	if os.Geteuid() == 0 {
		return
	}
	const keep = "ssh-ed25519 AAAAexisting someone@laptop\n" + key + "\n"
	os.WriteFile(file, []byte(keep), 0o600)
	os.Chmod(file, 0o200)
	r := runLocally(t, remove, "", "HOME="+home)
	os.Chmod(file, 0o600)
	if r.code == 0 || r.value("key") == "removed" {
		t.Fatalf("unreadable authorized_keys: exit %d stdout %q, want a failure", r.code, r.stdout)
	}
	if got, _ := os.ReadFile(file); string(got) != keep {
		t.Fatalf("unreadable authorized_keys was changed to %q", got)
	}
	if left, _ := filepath.Glob(file + ".mintyx*"); len(left) != 0 {
		t.Errorf("temporary copies left behind: %v", left)
	}

	// A symlinked authorized_keys stays a link, and the key comes out of the file it points to.
	real := filepath.Join(t.TempDir(), "managed_keys")
	os.WriteFile(real, []byte(keep), 0o640)
	os.Remove(file)
	if err := os.Symlink(real, file); err != nil {
		t.Fatal(err)
	}
	if r := runLocally(t, remove, "", "HOME="+home); r.code != 0 {
		t.Fatalf("remove through a symlink: exit %d, %s", r.code, r.stderr)
	}
	if fi, err := os.Lstat(file); err != nil || fi.Mode()&os.ModeSymlink == 0 {
		t.Fatalf("authorized_keys is no longer a symlink: %v %v", fi, err)
	}
	if got, _ := os.ReadFile(real); string(got) != "ssh-ed25519 AAAAexisting someone@laptop\n" {
		t.Fatalf("linked file after removing: %q", got)
	}
	if fi, _ := os.Stat(real); fi.Mode().Perm() != 0o640 {
		t.Errorf("linked file mode %v, want its own 640 kept", fi.Mode().Perm())
	}
	if left, _ := filepath.Glob(file + ".mintyx*"); len(left) != 0 {
		t.Errorf("temporary copies left behind: %v", left)
	}
}

func TestKeyLoginScripts(t *testing.T) {
	requireSh(t)
	// The stand-in sshd rejects a config containing the word in $STUB/reject, and reports
	// passwords off only when the drop-in exists and no "other file" overrides it.
	const sshdStub = `
case "$1" in
-t)
  if [ -f "$STUB/reject" ] && grep -q "$(cat "$STUB/reject")" "$STUB/dropin.conf" 2>/dev/null; then
    echo "Bad configuration option" >&2
    exit 255
  fi ;;
-T)
  if [ -f "$STUB/dropin.conf" ] && [ ! -f "$STUB/other-wins" ]; then
    echo "passwordauthentication no"
  else
    echo "passwordauthentication yes"
  fi ;;
esac
`
	tests := []struct {
		name       string
		reject     string
		otherWins  bool
		wantResult string
		wantDropIn string
		wantReload bool
	}{
		{name: "current sshd", wantResult: "applied", wantDropIn: "KbdInteractiveAuthentication no", wantReload: true},
		{name: "sshd too old for KbdInteractiveAuthentication", reject: "KbdInteractive", wantResult: "applied",
			wantDropIn: "ChallengeResponseAuthentication no", wantReload: true},
		{name: "sshd rejects the file", reject: "PasswordAuthentication", wantResult: "invalid"},
		{name: "another file keeps passwords on", otherWins: true, wantResult: "still-on"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			stub := t.TempDir()
			writeStub(t, stub, "sshd", sshdStub)
			writeStub(t, stub, "systemctl", `echo "$*" >> "$STUB/systemctl.log"`+"\n")
			if tt.reject != "" {
				os.WriteFile(filepath.Join(stub, "reject"), []byte(tt.reject), 0o644)
			}
			if tt.otherWins {
				os.WriteFile(filepath.Join(stub, "other-wins"), nil, 0o644)
			}
			dropIn := filepath.Join(stub, "dropin.conf")
			vars := []Var{{"DROPIN", dropIn}}

			r := runLocally(t, Script{Name: "keylogin-apply", Body: keyLoginApplyBody, Vars: vars}, stub)
			if r.code != 0 || r.value("result") != tt.wantResult {
				t.Fatalf("exit %d, stdout %q, stderr %q; want result=%s", r.code, r.stdout, r.stderr, tt.wantResult)
			}
			content, err := os.ReadFile(dropIn)
			if tt.wantDropIn == "" {
				if !os.IsNotExist(err) {
					t.Fatalf("drop-in left behind after %s: %q", tt.wantResult, content)
				}
			} else if !strings.Contains(string(content), "\nPasswordAuthentication no\n"+tt.wantDropIn+"\n") {
				t.Fatalf("drop-in = %q, want PasswordAuthentication no and %s", content, tt.wantDropIn)
			}
			log, _ := os.ReadFile(filepath.Join(stub, "systemctl.log"))
			if reloaded := string(log) == "reload ssh.service\n"; reloaded != tt.wantReload {
				t.Fatalf("systemctl calls = %q, want reload: %v", log, tt.wantReload)
			}
			if tt.wantResult != "applied" {
				return
			}

			back := runLocally(t, Script{Name: "keylogin-rollback", Body: keyLoginRollbackBody, Vars: vars}, stub)
			if back.code != 0 || back.value("result") != "rolled-back" {
				t.Fatalf("rollback: exit %d, stdout %q, stderr %q", back.code, back.stdout, back.stderr)
			}
			if _, err := os.Stat(dropIn); !os.IsNotExist(err) {
				t.Fatal("rollback left the drop-in in place")
			}
			log, _ = os.ReadFile(filepath.Join(stub, "systemctl.log"))
			if string(log) != "reload ssh.service\nreload ssh.service\n" {
				t.Fatalf("systemctl calls after rollback = %q, want a second reload", log)
			}
		})
	}
}

// A stand-in for the panel program's reset-password command, run through the real script.
func TestResetPasswordScript(t *testing.T) {
	requireSh(t)
	run := func(t *testing.T, panel string, withDB bool) localRun {
		t.Helper()
		dir := t.TempDir()
		bin := filepath.Join(dir, "mintyx")
		data := filepath.Join(dir, "data")
		if panel != "" {
			if err := os.WriteFile(bin, []byte("#!/bin/sh\n"+panel), 0o755); err != nil {
				t.Fatal(err)
			}
		}
		if err := os.MkdirAll(data, 0o700); err != nil {
			t.Fatal(err)
		}
		if withDB {
			if err := os.WriteFile(filepath.Join(data, "mintyx.db"), nil, 0o600); err != nil {
				t.Fatal(err)
			}
		}
		return runLocally(t, Script{Name: "reset-password", Body: resetPasswordBody, Vars: []Var{{"BIN", bin}, {"DATA", data}, {"PROC", ""}}}, "")
	}

	t.Run("reports the new password", func(t *testing.T) {
		r := run(t, `[ "$1" = reset-password ] && [ "$2" = -data ] || exit 9
echo "The admin password was reset." >&2
printf 'username: admin\npassword: K7ZQ4M2XWQ3B6ZQ5RTEN4S7Y2A\n'
`, true)
		if r.code != 0 || r.value("user") != "admin" || r.value("password") != "K7ZQ4M2XWQ3B6ZQ5RTEN4S7Y2A" {
			t.Fatalf("got code %d, stdout %q, stderr %q", r.code, r.stdout, r.stderr)
		}
	})
	t.Run("a missing panel is not an error of the panel", func(t *testing.T) {
		for _, tc := range []struct {
			name   string
			panel  string
			withDB bool
		}{{"no program", "", true}, {"no database", "exit 0\n", false}} {
			if r := run(t, tc.panel, tc.withDB); r.code != 0 || r.value("problem") != "not-installed" {
				t.Errorf("%s: code %d, stdout %q", tc.name, r.code, r.stdout)
			}
		}
	})
	t.Run("a failing panel program fails the script with its message", func(t *testing.T) {
		r := run(t, "echo 'mintyx: the panel has no admin account yet' >&2\nexit 1\n", true)
		if r.code == 0 || r.value("password") != "" || !strings.Contains(r.stderr, "no admin account") {
			t.Fatalf("got code %d, stdout %q, stderr %q", r.code, r.stdout, r.stderr)
		}
	})
}

// A file whose last line has no newline is common (hand-edited, or written by a provider's
// console); appending straight onto it would glue both keys into one unusable line.
func TestAuthorizedKeysAddAfterAnUnterminatedLine(t *testing.T) {
	requireSh(t)
	const existing = "ssh-ed25519 AAAAexisting"
	const key = "ssh-ed25519 AAAAnew mintyx-deploy"
	add := Script{Name: "authorized-keys-add", Body: authorizedKeysAddBody, Vars: []Var{{"KEY", key}}}
	remove := Script{Name: "authorized-keys-remove", Body: authorizedKeysRemoveBody, Vars: []Var{{"KEY", key}}}
	for _, tc := range []struct{ name, before, added, removed string }{
		{"no trailing newline", existing, existing + "\n" + key + "\n", existing + "\n"},
		{"empty file", "", key + "\n", ""},
	} {
		t.Run(tc.name, func(t *testing.T) {
			home := t.TempDir()
			file := filepath.Join(home, ".ssh", "authorized_keys")
			os.Mkdir(filepath.Join(home, ".ssh"), 0o700)
			os.WriteFile(file, []byte(tc.before), 0o600)
			if r := runLocally(t, add, "", "HOME="+home); r.code != 0 {
				t.Fatalf("add: exit %d, %s", r.code, r.stderr)
			}
			if got, _ := os.ReadFile(file); string(got) != tc.added {
				t.Fatalf("after adding:\n%q\nwant\n%q", got, tc.added)
			}
			if r := runLocally(t, remove, "", "HOME="+home); r.code != 0 {
				t.Fatalf("remove: exit %d, %s", r.code, r.stderr)
			}
			if got, _ := os.ReadFile(file); string(got) != tc.removed {
				t.Fatalf("after removing:\n%q\nwant\n%q", got, tc.removed)
			}
		})
	}
}

func TestServiceScriptRestartsAProcessRunningAReplacedBinary(t *testing.T) {
	requireSh(t)
	const bin = "/usr/local/bin/mintyx"
	for _, tc := range []struct{ name, pid, exe, xray, want string }{
		{"not running", "0", "", "", "started"},
		{"running the installed file", "4242", bin, XrayDir + "/xray", "started"},
		// What Linux reports once the file a process was started from has been renamed over.
		{"running a replaced file", "4242", bin + " (deleted)", "", "restarted"},
		{"running a replaced Xray", "4242", bin, XrayDir + "/xray (deleted)", "restarted"},
		{"somebody else's Xray was replaced", "4242", bin, "/opt/xray (deleted)", "started"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			dir := t.TempDir()
			stubs, proc := filepath.Join(dir, "bin"), filepath.Join(dir, "proc")
			os.MkdirAll(stubs, 0o755)
			os.MkdirAll(filepath.Join(proc, "4242"), 0o755)
			os.MkdirAll(filepath.Join(proc, "4250"), 0o755)
			for pid, exe := range map[string]string{"4242": tc.exe, "4250": tc.xray} {
				if exe == "" {
					continue
				}
				if err := os.Symlink(exe, filepath.Join(proc, pid, "exe")); err != nil {
					t.Skip("no symlinks here")
				}
			}
			writeStub(t, stubs, "systemctl", `if [ "$1" = show ]; then echo "MainPID=$STUB_PID"; else echo "$1" >> "$STUB/calls"; fi`+"\n")
			unitPath := filepath.Join(dir, "mintyx.service")
			os.WriteFile(unitPath, []byte(unitFile+"\n"), 0o644)
			s := Script{Name: "service", Body: serviceBody, Vars: []Var{
				{"DATA", filepath.Join(dir, "data")}, {"UNIT_PATH", unitPath}, {"UNIT", unitFile}, {"RESTART", "0"},
				{"BIN", bin}, {"LIB", XrayDir}, {"PROC", proc},
			}}
			r := runLocally(t, s, stubs, "STUB_PID="+tc.pid)
			if r.code != 0 || r.value("service") != tc.want {
				t.Fatalf("exit %d, service=%q, want %q\n%s", r.code, r.value("service"), tc.want, r.stderr)
			}
			calls, _ := os.ReadFile(filepath.Join(stubs, "calls"))
			if want := "enable\n" + strings.TrimSuffix(tc.want, "ed") + "\n"; string(calls) != want {
				t.Fatalf("systemctl calls = %q, want %q", calls, want)
			}
		})
	}
}

// The deployer tells a panel it just installed from one that was there before by whether the
// database existed before the service started.
func TestServiceScriptTellsWhetherTheDatabaseIsNew(t *testing.T) {
	requireSh(t)
	dir := t.TempDir()
	stubs, data := filepath.Join(dir, "bin"), filepath.Join(dir, "data")
	os.MkdirAll(stubs, 0o755)
	// The panel creates its database when it starts.
	writeStub(t, stubs, "systemctl", `if [ "$1" = show ]; then echo "MainPID=0"; elif [ "$1" = start ] || [ "$1" = restart ]; then : > "$STUB_DATA/mintyx.db"; fi`+"\n")
	unitPath := filepath.Join(dir, "mintyx.service")
	s := Script{Name: "service", Body: serviceBody, Vars: []Var{
		{"DATA", data}, {"UNIT_PATH", unitPath}, {"UNIT", unitFile}, {"RESTART", "0"},
		{"BIN", "/usr/local/bin/mintyx"}, {"LIB", XrayDir}, {"PROC", filepath.Join(dir, "proc")},
	}}
	for _, want := range []string{"new", "existing"} {
		r := runLocally(t, s, stubs, "STUB_DATA="+data)
		if r.code != 0 || r.value("database") != want {
			t.Fatalf("exit %d, database=%q, want %q\n%s", r.code, r.value("database"), want, r.stderr)
		}
	}
}

func TestSetupKeyScript(t *testing.T) {
	requireSh(t)
	data := t.TempDir()
	s := Script{Name: "setup-key", Body: setupKeyBody, Vars: []Var{{"DATA", data}}}
	if r := runLocally(t, s, ""); r.code != 0 || r.value("key") != "" || !strings.Contains(r.stdout, "key=") {
		t.Fatalf("without a key file: exit %d, stdout %q, stderr %q", r.code, r.stdout, r.stderr)
	}
	if err := os.WriteFile(filepath.Join(data, "setup-key"), []byte("ABCDEFGHIJKLMNOPQRSTUVWXYZ\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	if r := runLocally(t, s, ""); r.code != 0 || r.value("key") != "ABCDEFGHIJKLMNOPQRSTUVWXYZ" {
		t.Fatalf("with a key file: exit %d, key %q, stderr %q", r.code, r.value("key"), r.stderr)
	}
}

func TestServiceScriptRetriesFailedUnitReload(t *testing.T) {
	requireSh(t)
	dir := t.TempDir()
	const bin = "/usr/local/bin/mintyx"
	proc := filepath.Join(dir, "proc")
	if err := os.MkdirAll(filepath.Join(proc, "4242"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(bin, filepath.Join(proc, "4242", "exe")); err != nil {
		t.Skip("no symlinks here")
	}
	writeStub(t, dir, "systemctl", `
echo "$1" >> "$STUB/calls"
case "$1" in
  show) echo MainPID=4242 ;;
  daemon-reload)
    if [ ! -e "$STUB/reload-failed" ]; then
      touch "$STUB/reload-failed"
      exit 1
    fi ;;
esac
`)
	unitPath := filepath.Join(dir, "mintyx.service")
	if err := os.WriteFile(unitPath, []byte(unitFile+"\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	s := Script{Name: "service", Body: serviceBody, Vars: []Var{
		{"DATA", filepath.Join(dir, "data")}, {"UNIT_PATH", unitPath}, {"UNIT", unitFor("/opt/new-geo")},
		{"RESTART", "0"}, {"BIN", bin}, {"LIB", XrayDir}, {"PROC", proc},
	}}
	first := runLocally(t, s, dir)
	if first.code != 1 {
		t.Fatalf("first exit = %d, want 1: %s", first.code, first.stderr)
	}
	retry := runLocally(t, s, dir)
	unchanged := runLocally(t, s, dir)
	calls, err := os.ReadFile(filepath.Join(dir, "calls"))
	if err != nil {
		t.Fatal(err)
	}
	t.Logf("first exit=%d; retry exit=%d service=%s; unchanged exit=%d service=%s; systemctl calls=%v",
		first.code, retry.code, retry.value("service"), unchanged.code, unchanged.value("service"), strings.Fields(string(calls)))
	if retry.code != 0 || unchanged.code != 0 || string(calls) != "daemon-reload\ndaemon-reload\nenable\nshow\nrestart\nenable\nshow\nstart\n" {
		t.Fatal("retry must reload and restart the new unit once")
	}
}

func TestServiceScriptRestartsAfterReplacingUnitDuringAnotherDeploy(t *testing.T) {
	requireSh(t)
	dir := t.TempDir()
	const bin = "/usr/local/bin/mintyx"
	proc := filepath.Join(dir, "proc")
	if err := os.MkdirAll(filepath.Join(proc, "4242"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(bin, filepath.Join(proc, "4242", "exe")); err != nil {
		t.Skip("no symlinks here")
	}
	writeStub(t, dir, "systemctl", `
set -eu
wait_for() {
  tries=0
  while [ ! -f "$STUB/$1" ]; do
    tries=$((tries + 1))
    [ "$tries" -lt 500 ] || exit 1
    sleep 0.01
  done
}
echo "$DEPLOY:$1" >> "$STUB/calls"
case "$1" in
  daemon-reload|enable) cp "$UNIT_FILE" "$STUB/loaded" ;;
  show)
    if [ "$DEPLOY" = second ]; then
      touch "$STUB/second-loaded"
      wait_for first-done
    fi
    echo MainPID=4242 ;;
  restart)
    cp "$STUB/loaded" "$STUB/running"
    if [ "$DEPLOY" = first ]; then
      touch "$STUB/first-restarted"
      wait_for second-loaded
    fi ;;
esac
`)
	unitPath := filepath.Join(dir, "mintyx.service")
	firstUnit, secondUnit := unitFor("/opt/first-geo"), unitFor("/opt/second-geo")
	run := func(name, unit string) localRun {
		s := Script{Name: "service", Body: serviceBody, Vars: []Var{
			{"DATA", filepath.Join(dir, "data")}, {"UNIT_PATH", unitPath}, {"UNIT", unit},
			{"RESTART", "0"}, {"BIN", bin}, {"LIB", XrayDir}, {"PROC", proc},
		}}
		return runLocally(t, s, dir, "DEPLOY="+name, "UNIT_FILE="+unitPath)
	}
	firstResult := make(chan localRun, 1)
	go func() {
		defer close(firstResult)
		firstResult <- run("first", firstUnit)
	}()
	for deadline := time.Now().Add(5 * time.Second); ; time.Sleep(10 * time.Millisecond) {
		if _, err := os.Stat(filepath.Join(dir, "first-restarted")); err == nil {
			break
		}
		if !time.Now().Before(deadline) {
			t.Fatal("first deploy did not reach restart")
		}
	}
	secondResult := make(chan localRun, 1)
	go func() {
		defer close(secondResult)
		secondResult <- run("second", secondUnit)
	}()
	first := <-firstResult
	if err := os.WriteFile(filepath.Join(dir, "first-done"), nil, 0o644); err != nil {
		t.Fatal(err)
	}
	second := <-secondResult
	running, err := os.ReadFile(filepath.Join(dir, "running"))
	if err != nil {
		t.Fatal(err)
	}
	calls, err := os.ReadFile(filepath.Join(dir, "calls"))
	if err != nil {
		t.Fatal(err)
	}
	runningSecond := strings.TrimSuffix(string(running), "\n") == secondUnit
	t.Logf("first exit=%d service=%s; second exit=%d service=%s; running second unit=%t; systemctl calls=%v",
		first.code, first.value("service"), second.code, second.value("service"), runningSecond, strings.Fields(string(calls)))
	if first.code != 0 || second.code != 0 || second.value("service") != "restarted" || !runningSecond ||
		!strings.Contains(string(calls), "second:daemon-reload\n") {
		t.Fatal("the second deploy must reload and restart the unit it replaced")
	}
}

// A server deployed before KillMode=mixed gets it on its next deploy. systemd is reloaded before
// the restart, so that restart's stop already signals the panel alone and Xray's traffic is saved.
func TestServiceScriptGivesAnOlderUnitKillModeMixed(t *testing.T) {
	for _, unit := range []string{unitFile, unitFor("/opt/geo")} {
		if got := unitValues(unit, "Service", "KillMode"); !slices.Equal(got, []string{"mixed"}) {
			t.Fatalf("KillMode in [Service] = %q, want [mixed]:\n%s", got, unit)
		}
	}
	requireSh(t)
	dir := t.TempDir()
	const bin = "/usr/local/bin/mintyx"
	proc := filepath.Join(dir, "proc")
	if err := os.MkdirAll(filepath.Join(proc, "4242"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(bin, filepath.Join(proc, "4242", "exe")); err != nil {
		t.Skip("no symlinks here")
	}
	writeStub(t, dir, "systemctl", `echo "$1" >> "$STUB/calls"; if [ "$1" = show ]; then echo MainPID=4242; fi`+"\n")
	older := strings.Replace(unitFile, "KillMode=mixed\n", "", 1)
	if older == unitFile {
		t.Fatal("unitFile has no KillMode=mixed line to take out")
	}
	unitPath := filepath.Join(dir, "mintyx.service")
	if err := os.WriteFile(unitPath, []byte(older+"\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	s := Script{Name: "service", Body: serviceBody, Vars: []Var{
		{"DATA", filepath.Join(dir, "data")}, {"UNIT_PATH", unitPath}, {"UNIT", unitFile}, {"RESTART", "0"},
		{"BIN", bin}, {"LIB", XrayDir}, {"PROC", proc},
	}}
	r := runLocally(t, s, dir)
	if r.code != 0 || r.value("service") != "restarted" {
		t.Fatalf("exit %d, service=%q, want restarted\n%s", r.code, r.value("service"), r.stderr)
	}
	if written, _ := os.ReadFile(unitPath); string(written) != unitFile+"\n" {
		t.Fatalf("unit file =\n%s\nwant\n%s", written, unitFile)
	}
	if calls, _ := os.ReadFile(filepath.Join(dir, "calls")); string(calls) != "daemon-reload\nenable\nshow\nrestart\n" {
		t.Fatalf("systemctl calls = %q, want the new unit loaded before the restart", calls)
	}
}

// unitValues is every value key has in section of a systemd unit. systemd ignores a key in a
// section it does not belong to, so tests look for it in the right one.
func unitValues(unit, section, key string) []string {
	var values []string
	in := false
	for line := range strings.Lines(unit) {
		line = strings.TrimSpace(line)
		if strings.HasPrefix(line, "[") {
			in = line == "["+section+"]"
			continue
		}
		if k, v, ok := strings.Cut(line, "="); in && ok && strings.TrimSpace(k) == key {
			values = append(values, strings.TrimSpace(v))
		}
	}
	return values
}

func TestResetPasswordChecksOpenStore(t *testing.T) {
	requireSh(t)
	for _, tc := range []struct {
		name, data, pid, wantUser string
		noExe                     bool
	}{
		{"ordinary reset", "old", "", "installed-admin", false},
		{"running store", "current", "987", "running-admin", false},
		{"stale store", "old", "987", "", false},
		{"stopped service", "current", "0", "", false},
		{"no running executable", "current", "987", "", true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			dir := t.TempDir()
			proc := filepath.Join(dir, "proc")
			fdDir := filepath.Join(proc, "987", "fd")
			if err := os.MkdirAll(fdDir, 0o755); err != nil {
				t.Fatal(err)
			}
			for _, name := range []string{"old", "current"} {
				data := filepath.Join(dir, name)
				if err := os.Mkdir(data, 0o700); err != nil {
					t.Fatal(err)
				}
				if err := os.WriteFile(filepath.Join(data, "mintyx.db"), nil, 0o600); err != nil {
					t.Fatal(err)
				}
			}
			if err := os.Symlink(filepath.Join(dir, "current", "mintyx.db"), filepath.Join(fdDir, "10")); err != nil {
				t.Skipf("test requires symlinks: %v", err)
			}
			if tc.pid == "" {
				proc = ""
			}
			writeStub(t, dir, "systemctl", `
[ "$*" = 'show -p MainPID mintyx.service' ] || exit 1
printf 'MainPID=%s\n' "$STUB_PID"
`)
			const resetStub = `
[ "$1" = reset-password ] && [ "$2" = -data ] || exit 1
printf '%%s' "$3" > "$STUB/writes"
printf 'username: %s\npassword: synthetic\n'
`
			writeStub(t, dir, "mintyx", fmt.Sprintf(resetStub, "installed-admin"))
			if !tc.noExe {
				writeStub(t, filepath.Dir(fdDir), "exe", fmt.Sprintf(resetStub, "running-admin"))
			}
			data := filepath.Join(dir, tc.data)
			r := runLocally(t, Script{Name: "reset-password", Body: resetPasswordBody, Vars: []Var{
				{"BIN", filepath.Join(dir, "mintyx")}, {"DATA", data}, {"PROC", proc},
			}}, dir, "STUB_PID="+tc.pid)
			wrote, err := os.ReadFile(filepath.Join(dir, "writes"))
			if r.code != 0 {
				t.Fatalf("reset script exited %d: %s", r.code, r.stderr)
			}
			t.Logf("candidate=%s, invoked reset=%t, user=%q, problem=%q", tc.data, err == nil, r.value("user"), r.value("problem"))
			if tc.wantUser != "" {
				if err != nil || string(wrote) != data || r.value("user") != tc.wantUser {
					t.Fatalf("want stub reset for %q at %q, got %q (%v), stdout %q", tc.wantUser, data, wrote, err, r.stdout)
				}
			} else if !os.IsNotExist(err) || r.value("problem") != "unverified-store" {
				t.Fatalf("want no reset invocation, got %q (%v), stdout %q", wrote, err, r.stdout)
			}
		})
	}
}

func TestPanelInfoScript(t *testing.T) {
	requireSh(t)
	dir := t.TempDir()
	stubs, proc := filepath.Join(dir, "bin"), filepath.Join(dir, "proc")
	os.MkdirAll(stubs, 0o755)
	os.MkdirAll(filepath.Join(proc, "987"), 0o755)
	unitPath := filepath.Join(dir, "mintyx.service")
	// Emulate systemd unit + drop-in override where empty ExecStart= resets the first one.
	unitContent := "[Service]\nExecStart=/usr/local/bin/mintyx -listen 127.0.0.1:8088\nExecStart=\nExecStart=/usr/local/bin/mintyx -data /srv/mintyx -listen 127.0.0.1:9090\n"
	os.WriteFile(unitPath, []byte(unitContent), 0o644)
	os.WriteFile(filepath.Join(proc, "987", "cmdline"), []byte("/usr/local/bin/mintyx\x00-data\x00/srv/live\x00-listen\x00127.0.0.1:9191\x00"), 0o644)
	writeStub(t, stubs, "systemctl", `
if [ "$1" = cat ]; then cat "$STUB_UNIT"
elif [ "$1" = show ]; then echo "MainPID=$STUB_PID"
fi
`)
	s := Script{Name: "panel-info", Body: panelInfoBody, Vars: []Var{
		{"BIN", PanelBinaryPath}, {"DATA", DataDir}, {"UNIT_PATH", unitPath}, {"PROC", proc},
	}}
	r := runLocally(t, s, stubs, "STUB_UNIT="+unitPath, "STUB_PID=987")
	if r.code != 0 {
		t.Fatalf("exit %d, stderr %q", r.code, r.stderr)
	}
	if got := r.value("exec"); got != "/usr/local/bin/mintyx -data /srv/mintyx -listen 127.0.0.1:9090" {
		t.Fatalf("exec = %q", got)
	}
	info, err := parsePanelInfo(r.value("exec"), r.value("cmdline"))
	if err != nil || info.ListenAddr != "127.0.0.1:9191" || info.DataDir != "/srv/live" {
		t.Fatalf("parsed = %+v, err %v", info, err)
	}
}

func TestTokenCreateScript(t *testing.T) {
	requireSh(t)
	run := func(t *testing.T, panelScript string, withDB bool) localRun {
		t.Helper()
		dir := t.TempDir()
		bin := filepath.Join(dir, "mintyx")
		data := filepath.Join(dir, "data")
		if panelScript != "" {
			os.WriteFile(bin, []byte("#!/bin/sh\n"+panelScript), 0o755)
		}
		os.MkdirAll(data, 0o700)
		if withDB {
			os.WriteFile(filepath.Join(data, "mintyx.db"), nil, 0o600)
		}
		return runLocally(t, Script{Name: "token-create", Body: tokenCreateBody, Vars: []Var{
			{"BIN", bin}, {"DATA", data}, {"NAME", "Myntra"}, {"SCOPE", "write"},
		}}, "")
	}

	t.Run("creates token json", func(t *testing.T) {
		r := run(t, `
if [ "$1" = -h ]; then echo "  mintyx token create [-data DIR]" >&2; exit 0; fi
[ "$1" = token ] && [ "$2" = create ] || exit 9
echo '{"id":1,"name":"Myntra","scope":"write","token":"mtx_abc"}'
`, true)
		if r.code != 0 || r.value("token_json") != `{"id":1,"name":"Myntra","scope":"write","token":"mtx_abc"}` {
			t.Fatalf("exit %d, stdout %q, stderr %q", r.code, r.stdout, r.stderr)
		}
	})

	t.Run("detects old panel without launching it", func(t *testing.T) {
		r := run(t, `
if [ "$1" = -h ]; then echo "  mintyx reset-password" >&2; exit 0; fi
echo "SHOULD NOT RUN" >&2
exit 99
`, true)
		if r.code != 0 || r.value("problem") != "too-old" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want problem=too-old", r.code, r.stdout, r.stderr)
		}
	})

	t.Run("passes on an unknown failure", func(t *testing.T) {
		r := run(t, `
if [ "$1" = -h ]; then echo "  mintyx token create [-data DIR]" >&2; exit 0; fi
echo "mintyx: disk I/O error" >&2
exit 3
`, true)
		if r.code != 3 || !strings.Contains(r.stderr, "disk I/O error") || r.value("token_json") != "" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want the panel's exit and error", r.code, r.stdout, r.stderr)
		}
	})

	t.Run("reports missing db or binary", func(t *testing.T) {
		if r := run(t, "", true); r.code != 0 || r.value("problem") != "not-installed" {
			t.Fatalf("no bin: code %d, stdout %q", r.code, r.stdout)
		}
		if r := run(t, "exit 0\n", false); r.code != 0 || r.value("problem") != "not-installed" {
			t.Fatalf("no db: code %d, stdout %q", r.code, r.stdout)
		}
	})
}

func TestTokenRevokeScript(t *testing.T) {
	requireSh(t)
	run := func(t *testing.T, panelScript string) localRun {
		t.Helper()
		dir := t.TempDir()
		bin := filepath.Join(dir, "mintyx")
		os.WriteFile(bin, []byte("#!/bin/sh\n"+panelScript), 0o755)
		return runLocally(t, Script{Name: "token-revoke", Body: tokenRevokeBody, Vars: []Var{
			{"BIN", bin}, {"DATA", filepath.Join(dir, "data")}, {"ID", "7"},
		}}, "")
	}

	t.Run("revokes by id", func(t *testing.T) {
		r := run(t, `
if [ "$1" = -h ]; then echo "  mintyx token revoke [-data DIR] -id ID" >&2; exit 0; fi
[ "$1" = token ] && [ "$2" = revoke ] && [ "$5" = -id ] && [ "$6" = 7 ] || exit 9
echo "revoked: Myntra"
`)
		if r.code != 0 || r.value("revoked") != "yes" {
			t.Fatalf("exit %d, stdout %q, stderr %q", r.code, r.stdout, r.stderr)
		}
	})

	t.Run("leaves an old panel alone without launching it", func(t *testing.T) {
		r := run(t, `
if [ "$1" = -h ]; then echo "  mintyx token create" >&2; exit 0; fi
echo "SHOULD NOT RUN" >&2
exit 99
`)
		if r.code != 0 || r.value("revoked") != "no" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want revoked=no", r.code, r.stdout, r.stderr)
		}
	})
}

func TestTokenRevokeHashScript(t *testing.T) {
	requireSh(t)
	const sum = "4f2a9c0d4f2a9c0d4f2a9c0d4f2a9c0d4f2a9c0d4f2a9c0d4f2a9c0d4f2a9c0d"
	const usage = `if [ "$1" = -h ]; then echo "  mintyx token revoke [-data DIR] (-id ID | -sha256 HEX)" >&2; exit 0; fi
`
	run := func(t *testing.T, panelScript string) localRun {
		t.Helper()
		dir := t.TempDir()
		bin := filepath.Join(dir, "mintyx")
		os.WriteFile(bin, []byte("#!/bin/sh\n"+panelScript), 0o755)
		return runLocally(t, Script{Name: "token-revoke-hash", Body: tokenRevokeHashBody, Vars: []Var{
			{"BIN", bin}, {"DATA", filepath.Join(dir, "data")}, {"SHA256", sum},
		}}, "")
	}

	t.Run("revokes by hash", func(t *testing.T) {
		r := run(t, usage+`
[ "$1" = token ] && [ "$2" = revoke ] && [ "$5" = -sha256 ] && [ "$6" = `+sum+` ] || exit 9
echo "revoked: Myntra"
`)
		if r.code != 0 || r.value("revoked") != "yes" {
			t.Fatalf("exit %d, stdout %q, stderr %q", r.code, r.stdout, r.stderr)
		}
	})

	t.Run("a token revoked already counts as gone", func(t *testing.T) {
		r := run(t, usage+`
echo "mintyx: there is no API token with this SHA-256" >&2
exit 1
`)
		if r.code != 0 || r.value("revoked") != "gone" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want revoked=gone", r.code, r.stdout, r.stderr)
		}
	})

	t.Run("passes on any other failure", func(t *testing.T) {
		r := run(t, usage+`
echo "mintyx: database is locked" >&2
exit 3
`)
		if r.code != 3 || !strings.Contains(r.stderr, "database is locked") || r.value("revoked") != "" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want the panel's exit and error", r.code, r.stdout, r.stderr)
		}
	})

	t.Run("leaves the token to a panel that revokes by id only", func(t *testing.T) {
		r := run(t, `
if [ "$1" = -h ]; then echo "  mintyx token revoke [-data DIR] -id ID" >&2; exit 0; fi
echo "SHOULD NOT RUN" >&2
exit 99
`)
		if r.code != 0 || r.value("revoked") != "unsupported" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want revoked=unsupported", r.code, r.stdout, r.stderr)
		}
	})
}

// writeLinkStubs stubs id, useradd, usermod, getent and chown, so the mintyx-link scripts run
// without root: the account exists once $STUB/user-exists does, with its home at $STUB_HOME.
func writeLinkStubs(t *testing.T, stubs string) {
	t.Helper()
	os.MkdirAll(stubs, 0o755)
	writeStub(t, stubs, "id", `
if [ "$1" = "-u" ]; then echo 999; exit 0; fi
if [ "$1" = "-g" ]; then echo 999; exit 0; fi
[ -f "$STUB/user-exists" ]
`)
	writeStub(t, stubs, "useradd", `echo "$*" >> "$STUB/useradd.log"; touch "$STUB/user-exists"; mkdir -p "$STUB_HOME"`+"\n")
	writeStub(t, stubs, "usermod", `echo "$*" >> "$STUB/usermod.log"`+"\n")
	writeStub(t, stubs, "getent", `echo "mintyx-link:x:999:999::${STUB_HOME}:/usr/sbin/nologin"`+"\n")
	writeStub(t, stubs, "chown", `echo "$*" >> "$STUB/chown.log"`+"\n")
}

// linkTestVars are linkKeyVars with the account's home at homeDir and the lock in dir.
func linkTestVars(dir, homeDir string) func(name, value string) []Var {
	return func(name, value string) []Var {
		return []Var{{"USER", MyntraLinkUser}, {"HOME_DIR", homeDir}, {"LOCK", filepath.Join(dir, "mintyx-link.lock")}, {name, value}}
	}
}

func TestMyntraLinkUserScript(t *testing.T) {
	requireSh(t)
	dir := t.TempDir()
	stubs := filepath.Join(dir, "bin")
	homeDir := filepath.Join(dir, "mintyx-link")
	writeLinkStubs(t, stubs)

	const key1 = `restrict,port-forwarding,permitopen="127.0.0.1:8088" ssh-ed25519 AAAAone myntra Tokyo 2026-12-06`
	const key2 = `restrict,port-forwarding,permitopen="127.0.0.1:8088" ssh-ed25519 AAAAtwo myntra Mac 2026-12-06`
	vars := linkTestVars(dir, homeDir)

	for _, k := range []string{key1, key1, key2} {
		r := runLocally(t, Script{Name: "myntra-link-user", Body: myntraLinkUserBody, Vars: vars("KEY", k)}, stubs, "STUB_HOME="+homeDir)
		if r.code != 0 || r.value("key") != "added" || r.value("home") != homeDir {
			t.Fatalf("add: exit %d, stdout %q, stderr %q", r.code, r.stdout, r.stderr)
		}
	}
	useraddLog, _ := os.ReadFile(filepath.Join(stubs, "useradd.log"))
	if strings.Count(string(useraddLog), "\n") != 1 {
		t.Fatalf("useradd ran %d times, want once:\n%s", strings.Count(string(useraddLog), "\n"), useraddLog)
	}
	ak := filepath.Join(homeDir, ".ssh", "authorized_keys")
	got, _ := os.ReadFile(ak)
	if want := key1 + "\n" + key2 + "\n"; string(got) != want {
		t.Fatalf("authorized_keys =\n%q\nwant\n%q", got, want)
	}
	if fi, _ := os.Stat(filepath.Join(homeDir, ".ssh")); fi.Mode().Perm() != 0o700 {
		t.Fatalf(".ssh mode = %o, want 700", fi.Mode().Perm())
	}
	if fi, _ := os.Stat(ak); fi.Mode().Perm() != 0o600 {
		t.Fatalf("authorized_keys mode = %o, want 600", fi.Mode().Perm())
	}

	// key1 goes by its public key, whatever an administrator has made of its options and comment.
	if err := os.WriteFile(ak, []byte("restrict,port-forwarding ssh-ed25519 AAAAone edited by hand\n"+key2+"\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	remove := func(pub string) localRun {
		return runLocally(t, Script{Name: "myntra-link-remove-key", Body: myntraLinkRemoveKeyBody, Vars: vars("PUBKEY", pub)}, stubs, "STUB_HOME="+homeDir)
	}
	for _, want := range []string{"removed", "absent"} {
		if rm := remove("ssh-ed25519 AAAAone"); rm.code != 0 || rm.value("key") != want {
			t.Fatalf("remove: exit %d, stdout %q, stderr %q; want key=%s", rm.code, rm.stdout, rm.stderr, want)
		}
		if got, _ = os.ReadFile(ak); string(got) != key2+"\n" {
			t.Fatalf("after remove = %q, want only key2", got)
		}
	}
	if fi, _ := os.Stat(ak); fi.Mode().Perm() != 0o600 {
		t.Fatalf("authorized_keys mode after remove = %o, want 600", fi.Mode().Perm())
	}
	// An empty PUBKEY would match every line.
	if rm := remove(""); rm.code == 0 {
		t.Fatalf("remove accepted an empty PUBKEY: stdout %q", rm.stdout)
	}
	if got, _ = os.ReadFile(ak); string(got) != key2+"\n" {
		t.Fatalf("after an empty PUBKEY = %q, want key2 kept", got)
	}

	// An account someone else set up is not trusted: a home other than ours, or a symbolic link
	// under it, would turn the root writes above onto files elsewhere.
	elsewhere := filepath.Join(dir, "elsewhere")
	os.MkdirAll(elsewhere, 0o755)
	if r := runLocally(t, Script{Name: "myntra-link-user", Body: myntraLinkUserBody, Vars: vars("KEY", key1)}, stubs, "STUB_HOME="+elsewhere); r.code == 0 {
		t.Fatalf("accepted an existing account whose home is %s: stdout %q", elsewhere, r.stdout)
	}
	target := filepath.Join(dir, "target")
	os.MkdirAll(target, 0o700)
	os.Remove(ak)
	os.Remove(filepath.Join(homeDir, ".ssh"))
	if err := os.Symlink(target, filepath.Join(homeDir, ".ssh")); err != nil {
		t.Skipf("symlinks unavailable: %v", err)
	}
	for _, s := range []Script{
		{Name: "myntra-link-user", Body: myntraLinkUserBody, Vars: vars("KEY", key1)},
		{Name: "myntra-link-remove-key", Body: myntraLinkRemoveKeyBody, Vars: vars("PUBKEY", "ssh-ed25519 AAAAone")},
	} {
		if r := runLocally(t, s, stubs, "STUB_HOME="+homeDir); r.code == 0 || !strings.Contains(r.stderr, "symbolic link") {
			t.Fatalf("%s followed a symlinked .ssh: exit %d, stderr %q", s.Name, r.code, r.stderr)
		}
	}
	if entries, _ := os.ReadDir(target); len(entries) != 0 {
		t.Fatalf("wrote through the symlink: %v", entries)
	}
}

// While one pairing changes mintyx-link's keys, the others wait: a removal that rewrote the file
// around another computer's append would drop the key that computer just verified.
func TestMyntraLinkScriptsTakeTurns(t *testing.T) {
	requireSh(t)
	if _, err := exec.LookPath("flock"); err != nil {
		t.Skip("no flock(1) on this machine")
	}
	dir := t.TempDir()
	stubs := filepath.Join(dir, "bin")
	homeDir := filepath.Join(dir, "mintyx-link")
	writeLinkStubs(t, stubs)
	if err := os.WriteFile(filepath.Join(stubs, "user-exists"), nil, 0o644); err != nil {
		t.Fatal(err)
	}
	const key1 = `restrict,port-forwarding,permitopen="127.0.0.1:8088" ssh-ed25519 AAAAone myntra Tokyo 2026-12-06`
	const key2 = `restrict,port-forwarding,permitopen="127.0.0.1:8088" ssh-ed25519 AAAAtwo myntra Mac 2026-12-06`
	ak := filepath.Join(homeDir, ".ssh", "authorized_keys")
	if err := os.MkdirAll(filepath.Dir(ak), 0o700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(ak, []byte(key1+"\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	vars := linkTestVars(dir, homeDir)

	lock, err := os.OpenFile(filepath.Join(dir, "mintyx-link.lock"), os.O_RDWR|os.O_CREATE, 0o600)
	if err != nil {
		t.Fatal(err)
	}
	if held, err := tryLockFile(lock); !held {
		t.Fatalf("lock: %v", err)
	}
	release := sync.OnceFunc(func() {
		unlockFile(lock)
		_ = lock.Close()
	})
	t.Cleanup(release)

	start := func(s Script) func() error {
		cmd := exec.Command("sh", "-s")
		cmd.Stdin = strings.NewReader(s.render())
		cmd.Env = append(os.Environ(), "PATH="+stubs+string(os.PathListSeparator)+os.Getenv("PATH"), "STUB="+stubs, "STUB_HOME="+homeDir)
		var out bytes.Buffer
		cmd.Stdout, cmd.Stderr = &out, &out
		if err := cmd.Start(); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _ = cmd.Process.Kill() })
		return func() error {
			if err := cmd.Wait(); err != nil {
				return fmt.Errorf("%s: %w\n%s", s.Name, err, out.String())
			}
			return nil
		}
	}
	removed := start(Script{Name: "myntra-link-remove-key", Body: myntraLinkRemoveKeyBody, Vars: vars("PUBKEY", "ssh-ed25519 AAAAone")})
	added := start(Script{Name: "myntra-link-user", Body: myntraLinkUserBody, Vars: vars("KEY", key2)})
	time.Sleep(300 * time.Millisecond)
	if got, _ := os.ReadFile(ak); string(got) != key1+"\n" {
		t.Fatalf("authorized_keys changed while another script held the lock:\n%s", got)
	}
	release()
	for _, wait := range []func() error{removed, added} {
		if err := wait(); err != nil {
			t.Fatal(err)
		}
	}
	if got, _ := os.ReadFile(ak); string(got) != key2+"\n" {
		t.Fatalf("authorized_keys = %q, want only the key appended meanwhile", got)
	}
}

func TestMyntraLinkSSHDScript(t *testing.T) {
	requireSh(t)
	// Stand-in sshd parses -T -C user=X,... and honours $STUB/global-fwd, $STUB/dropin.conf,
	// $STUB/reject, $STUB/leak-root, $STUB/still-off.
	const sshdStub = `
case "$1" in
-t)
  if [ -f "$STUB/reject" ]; then
    echo "Bad configuration option" >&2
    exit 255
  fi ;;
-T)
  user=""
  if [ "$2" = "-C" ]; then
    user=$(printf '%s' "$3" | sed -n 's/^user=\([^,]*\).*/\1/p')
  fi
  if [ -f "$STUB/dropin.conf" ]; then
    if [ "$user" = "mintyx-link" ] && [ ! -f "$STUB/still-off" ]; then
      echo "allowtcpforwarding local"
      exit 0
    fi
    if [ "$user" = "root" ] && [ -f "$STUB/leak-root" ]; then
      echo "allowtcpforwarding local"
      exit 0
    fi
  fi
  echo "allowtcpforwarding $(cat "$STUB/global-fwd")"
  ;;
esac
`
	tests := []struct {
		name       string
		globalFwd  string
		include    bool
		reject     bool
		leakRoot   bool
		stillOff   bool
		wantResult string
		wantDropIn bool
		wantReload bool
	}{
		{name: "global yes is narrowed to local for mintyx-link", globalFwd: "yes", include: true, wantResult: "applied", wantDropIn: true, wantReload: true},
		{name: "global yes without include is left alone", globalFwd: "yes", include: false, wantResult: "already-allowed"},
		{name: "global yes keeps working when sshd -t rejects the drop-in", globalFwd: "yes", include: true, reject: true, wantResult: "already-allowed"},
		{name: "global yes keeps working when another file wins", globalFwd: "yes", include: true, stillOff: true, wantResult: "already-allowed"},
		{name: "global local already allowed", globalFwd: "local", include: false, wantResult: "already-allowed"},
		{name: "global no with include writes Match User drop-in", globalFwd: "no", include: true, wantResult: "applied", wantDropIn: true, wantReload: true},
		{name: "global remote with include writes Match User drop-in", globalFwd: "remote", include: true, wantResult: "applied", wantDropIn: true, wantReload: true},
		{name: "global no without include refuses without writing", globalFwd: "no", include: false, wantResult: "no-include"},
		{name: "sshd -t rejects drop-in", globalFwd: "no", include: true, reject: true, wantResult: "invalid"},
		{name: "Match leaking to root aborts and removes drop-in", globalFwd: "no", include: true, leakRoot: true, wantResult: "leaked"},
		{name: "another file keeps forwarding off", globalFwd: "no", include: true, stillOff: true, wantResult: "still-off"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			stub := t.TempDir()
			writeStub(t, stub, "sshd", sshdStub)
			writeStub(t, stub, "systemctl", `echo "$*" >> "$STUB/systemctl.log"`+"\n")
			os.WriteFile(filepath.Join(stub, "global-fwd"), []byte(tt.globalFwd), 0o644)
			sshdCfg := filepath.Join(stub, "sshd_config")
			if tt.include {
				os.WriteFile(sshdCfg, []byte("Include /etc/ssh/sshd_config.d/*.conf\nAllowTcpForwarding no\n"), 0o644)
			} else {
				os.WriteFile(sshdCfg, []byte("# Include /etc/ssh/sshd_config.d/*.conf\nAllowTcpForwarding no\n"), 0o644)
			}
			if tt.reject {
				os.WriteFile(filepath.Join(stub, "reject"), nil, 0o644)
			}
			if tt.leakRoot {
				os.WriteFile(filepath.Join(stub, "leak-root"), nil, 0o644)
			}
			if tt.stillOff {
				os.WriteFile(filepath.Join(stub, "still-off"), nil, 0o644)
			}
			dropIn := filepath.Join(stub, "dropin.conf")
			r := runLocally(t, Script{Name: "myntra-link-sshd", Body: myntraLinkSSHDBody, Vars: []Var{
				{"USER", MyntraLinkUser}, {"DROPIN", dropIn}, {"SSHD_CONFIG", sshdCfg},
			}}, stub)
			if r.code != 0 || r.value("result") != tt.wantResult {
				t.Fatalf("exit %d, stdout %q, stderr %q; want result=%s", r.code, r.stdout, r.stderr, tt.wantResult)
			}
			content, err := os.ReadFile(dropIn)
			if !tt.wantDropIn {
				if !os.IsNotExist(err) {
					t.Fatalf("drop-in left behind: %q", content)
				}
			} else if !strings.Contains(string(content), "Match User mintyx-link\n    AllowTcpForwarding local\n") {
				t.Fatalf("drop-in = %q", content)
			}
			log, _ := os.ReadFile(filepath.Join(stub, "systemctl.log"))
			if reloaded := string(log) == "reload ssh.service\n"; reloaded != tt.wantReload {
				t.Fatalf("systemctl log = %q, want reload=%v", log, tt.wantReload)
			}
		})
	}
}
