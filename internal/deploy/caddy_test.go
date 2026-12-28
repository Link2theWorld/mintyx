package deploy

import (
	"bufio"
	"crypto/sha256"
	"encoding/hex"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/deploy/deploytest"
)

// details records each step's last detail.
type details map[StepID]string

func (d details) report(step StepID, _ StepStatus, detail string) { d[step] = detail }

func TestDeployInstallsCaddyForNaive(t *testing.T) {
	v := deploytest.New(t)
	c := dialVPS(t, v, testKnownHosts(t))
	got := details{}
	if _, err := c.Deploy(testContext(t), Request{Region: "jp", PanelBinary: fakePayload, Report: got.report}); err != nil {
		t.Fatal(err)
	}
	if v.Caddy() != caddyAssets["amd64"].sha256 {
		t.Fatalf("installed Caddy %q, want the pinned amd64 build", v.Caddy())
	}
	if want := XrayVersion + " installed, geo files installed; Caddy " + CaddyNaiveVersion + " installed"; got[StepXray] != want {
		t.Fatalf("xray step detail = %q, want %q", got[StepXray], want)
	}
	for _, r := range v.Ran() {
		if r.Name == "caddy-install" && (!r.AsRoot || r.Vars["DIR"] != XrayDir || r.Vars["TAG"] != CaddyNaiveTag) {
			t.Fatalf("caddy-install ran as %+v, want root installing beside Xray", r)
		}
	}

	t.Run("a new build restarts the panel, which runs Caddy", func(t *testing.T) {
		v.Set(func(v *deploytest.VPS) { v.CaddyInstalled = "an older build" })
		got := details{}
		if _, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, Report: got.report}); err != nil {
			t.Fatal(err)
		}
		if !strings.HasSuffix(got[StepXray], "Caddy "+CaddyNaiveVersion+" updated") || got[StepService] != "restarted" {
			t.Fatalf("details = %v, want Caddy updated and the panel restarted", got)
		}
	})

	// Another build of the same Xray version says the same number, as the official one does.
	t.Run("another build of Xray restarts the panel, which runs it", func(t *testing.T) {
		v.Set(func(v *deploytest.VPS) { v.XrayInstalled = "the official build" })
		got := details{}
		if _, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, Report: got.report}); err != nil {
			t.Fatal(err)
		}
		if v.Xray() != xrayAssets["amd64"].sha256 || !strings.HasPrefix(got[StepXray], XrayVersion+" updated, ") || got[StepService] != "restarted" {
			t.Fatalf("Xray %q, details = %v; want Xray updated and the panel restarted", v.Xray(), got)
		}
	})

	t.Run("the same builds change nothing", func(t *testing.T) {
		got := details{}
		if _, err := c.Deploy(testContext(t), Request{PanelBinary: fakePayload, Report: got.report}); err != nil {
			t.Fatal(err)
		}
		if want := XrayVersion + " present, geo files kept; Caddy " + CaddyNaiveVersion + " present"; got[StepXray] != want || got[StepService] == "restarted" {
			t.Fatalf("details = %v, want Xray and Caddy present and the panel left running", got)
		}
	})
}

// Only Naive lines need Caddy, so a server that cannot fetch it still gets a working panel.
func TestDeployGoesOnWithoutCaddy(t *testing.T) {
	v := deploytest.New(t)
	v.CaddyUnreachable = true
	c := dialVPS(t, v, testKnownHosts(t))
	got := details{}
	res, err := c.Deploy(testContext(t), Request{Region: "jp", PanelBinary: fakePayload, Report: got.report})
	if err != nil {
		t.Fatalf("Deploy without Caddy: %v", err)
	}
	if res.Link == "" || v.Caddy() != "" {
		t.Fatalf("result %+v, Caddy %q; want a line and no Caddy", res, v.Caddy())
	}
	if !strings.Contains(got[StepXray], "Naive lines unavailable: the server could not download Caddy from GitHub") {
		t.Fatalf("xray step detail = %q, want the reason Naive lines are unavailable", got[StepXray])
	}
}

// The deployer pins what the build.sh of build/xray and build/caddy-naive produce, so a rebuild
// anyone can run checks the binaries the deployer installs.
func TestPinsMatchTheReproducibleBuilds(t *testing.T) {
	for _, tc := range []struct {
		dir             string
		assets          map[string]asset
		tag, version    string
		versionInScript string
		// build has the number of the release in what the binary calls itself.
		build string
	}{
		{"xray", xrayAssets, XrayTag, XrayVersion, `(?m)^version=(\S+)`, `(?m)^build=\S+-mintyx(\d+)$`},
		{"caddy-naive", caddyAssets, CaddyNaiveTag, CaddyNaiveVersion, `(?m)^caddy_version=v(\S+)`, `(?m)^build=\S+-mintyx(\d+)$`},
	} {
		t.Run(tc.dir, func(t *testing.T) {
			dir := filepath.Join("..", "..", "build", tc.dir)
			f, err := os.Open(filepath.Join(dir, "SHA256SUMS"))
			if err != nil {
				t.Fatal(err)
			}
			defer f.Close()
			sums := map[string]string{}
			sc := bufio.NewScanner(f)
			for sc.Scan() {
				if sum, name, ok := strings.Cut(strings.TrimSpace(sc.Text()), "  "); ok {
					sums[name] = sum
				}
			}
			if len(sums) != len(tc.assets) {
				t.Fatalf("SHA256SUMS lists %v, want one line per pinned asset", sums)
			}
			for arch, a := range tc.assets {
				if sums[a.name] != a.sha256 {
					t.Errorf("%s: pinned %s, SHA256SUMS says %s", arch, a.sha256, sums[a.name])
				}
			}

			script, err := os.ReadFile(filepath.Join(dir, "build.sh"))
			if err != nil {
				t.Fatal(err)
			}
			first := func(re string) string {
				if m := regexp.MustCompile(re).FindSubmatch(script); m != nil {
					return string(m[1])
				}
				return ""
			}
			version, build := first(tc.versionInScript), first(tc.build)
			if version != tc.version || tc.tag != tc.dir+"-v"+version+"-"+build {
				t.Fatalf("build.sh makes build %q of version %q; deployer says %s, tag %s", build, version, tc.version, tc.tag)
			}
		})
	}
}

func TestCaddyInstallScript(t *testing.T) {
	requireSh(t)
	const asset = "caddy-naive-linux-amd64"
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
	release := func(t *testing.T, stub, body string) string {
		t.Helper()
		data := []byte("#!/bin/sh\n" + body)
		if err := os.WriteFile(filepath.Join(stub, "release", asset), data, 0o644); err != nil {
			t.Fatal(err)
		}
		sum := sha256.Sum256(data)
		return hex.EncodeToString(sum[:])
	}
	setup := func(t *testing.T) (stub, dir string) {
		stub, dir = t.TempDir(), filepath.Join(t.TempDir(), "lib", "mintyx")
		writeStub(t, stub, "curl", curlStub)
		if err := os.Mkdir(filepath.Join(stub, "release"), 0o755); err != nil {
			t.Fatal(err)
		}
		return stub, dir
	}
	script := func(dir, pinned string) Script {
		return Script{Name: "caddy-install", Body: caddyInstallBody, Vars: []Var{
			{"DIR", dir}, {"BASE", caddyReleaseBase}, {"TAG", CaddyNaiveTag}, {"ASSET", asset}, {"PINNED", pinned},
		}}
	}
	left := func(t *testing.T, dir string) []string {
		t.Helper()
		entries, _ := os.ReadDir(dir)
		var names []string
		for _, e := range entries {
			names = append(names, e.Name())
		}
		return names
	}

	t.Run("installs a verified download, leaves it alone, and replaces another build", func(t *testing.T) {
		stub, dir := setup(t)
		sha := release(t, stub, "echo v2.11.7\n")
		r := runLocally(t, script(dir, sha), stub)
		if r.code != 0 || r.value("caddy") != "installed" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want caddy=installed", r.code, r.stdout, r.stderr)
		}
		fi, err := os.Stat(filepath.Join(dir, "caddy-naive"))
		if err != nil || fi.Mode().Perm() != 0o755 {
			t.Fatalf("installed binary: %v, %v; want mode 755", err, fi)
		}
		requests, _ := os.ReadFile(filepath.Join(stub, "requests"))
		if want := caddyReleaseBase + "/" + CaddyNaiveTag + "/" + asset + "\n"; string(requests) != want {
			t.Fatalf("downloaded %q, want %q", requests, want)
		}

		if again := runLocally(t, script(dir, sha), stub); again.code != 0 || again.value("caddy") != "present" {
			t.Fatalf("second run: exit %d, stdout %q; want caddy=present", again.code, again.stdout)
		}
		if after, _ := os.ReadFile(filepath.Join(stub, "requests")); string(after) != string(requests) {
			t.Fatal("the second run downloaded again")
		}

		newer := release(t, stub, "echo v2.11.8\n")
		if r := runLocally(t, script(dir, newer), stub); r.code != 0 || r.value("caddy") != "updated" {
			t.Fatalf("new build: exit %d, stdout %q, stderr %q; want caddy=updated", r.code, r.stdout, r.stderr)
		}
		if names := left(t, dir); len(names) != 1 || names[0] != "caddy-naive" {
			t.Fatalf("install dir holds %v, want only caddy-naive", names)
		}
	})

	t.Run("refuses a download that differs from the pinned digest", func(t *testing.T) {
		stub, dir := setup(t)
		release(t, stub, "echo v2.11.7\n")
		r := runLocally(t, script(dir, strings.Repeat("0", 64)), stub)
		if r.code != 12 || r.value("problem") != "digest" {
			t.Fatalf("exit %d, stdout %q; want exit 12 with problem=digest", r.code, r.stdout)
		}
		if names := left(t, dir); len(names) != 0 {
			t.Fatalf("install dir holds %v after a refused download", names)
		}
	})

	t.Run("keeps the old build when the new one does not run", func(t *testing.T) {
		stub, dir := setup(t)
		os.MkdirAll(dir, 0o755)
		os.WriteFile(filepath.Join(dir, "caddy-naive"), []byte("old"), 0o755)
		sha := release(t, stub, "exit 1\n")
		r := runLocally(t, script(dir, sha), stub)
		if r.code != 14 || r.value("problem") != "not-runnable" {
			t.Fatalf("exit %d, stdout %q; want exit 14 with problem=not-runnable", r.code, r.stdout)
		}
		if old, _ := os.ReadFile(filepath.Join(dir, "caddy-naive")); string(old) != "old" {
			t.Fatalf("caddy-naive = %q, want the old build kept", old)
		}
		if names := left(t, dir); len(names) != 1 {
			t.Fatalf("install dir holds %v, want only the old caddy-naive", names)
		}
	})
}
