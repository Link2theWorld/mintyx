package deploy

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/deploy/deploytest"
)

func sha256Hex(data []byte) string {
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])
}

func TestPanelReleaseValidationAndParseSHA256(t *testing.T) {
	goodSum := strings.Repeat("a1", 32)
	otherSum := strings.Repeat("b2", 32)

	for _, tag := range []string{"v2.0.0", "v2.0.0-pre.1+2", "mintyx-v0.10.0", "server-v1.2.3_rc1"} {
		if !ValidReleaseTag(tag) {
			t.Errorf("ValidReleaseTag(%q) = false, want true", tag)
		}
	}
	for _, bad := range []string{"", "-v1.0.0", ".hidden", "v1..0", "v1/../../etc", "v1 0", "v1?x=1"} {
		if ValidReleaseTag(bad) {
			t.Errorf("ValidReleaseTag(%q) = true, want false", bad)
		}
	}
	for _, base := range []string{DefaultPanelReleaseBase, "http://127.0.0.1:8080/releases"} {
		if !ValidReleaseBase(base) {
			t.Errorf("ValidReleaseBase(%q) = false, want true", base)
		}
	}
	for _, bad := range []string{"", "ftp://example.com/r", "https://user:pass@example.com/r", "https://example.com/r?x=1", "https://example.com/r#f"} {
		if ValidReleaseBase(bad) {
			t.Errorf("ValidReleaseBase(%q) = true, want false", bad)
		}
	}

	single, perArch, err := ParseReleaseSHA256("  " + strings.ToUpper(goodSum) + " ")
	if err != nil || single != goodSum || perArch != nil {
		t.Fatalf("ParseReleaseSHA256 single = %q, %v, %v", single, perArch, err)
	}
	single, perArch, err = ParseReleaseSHA256("amd64=" + goodSum + ", arm64=" + otherSum)
	if err != nil || single != "" || perArch["amd64"] != goodSum || perArch["arm64"] != otherSum {
		t.Fatalf("ParseReleaseSHA256 perArch = %q, %v, %v", single, perArch, err)
	}
	for _, bad := range []string{"not-a-sha", "386=" + goodSum, "amd64=" + goodSum + ",amd64=" + otherSum, "amd64=short"} {
		if _, _, err := ParseReleaseSHA256(bad); err == nil {
			t.Errorf("ParseReleaseSHA256(%q) succeeded, want error", bad)
		}
	}

	both := &PanelRelease{Tag: "v2.0.0", SHA256: goodSum, PerArchSHA256: map[string]string{"amd64": goodSum}}
	if err := both.Validate(); err == nil {
		t.Fatal("Validate accepted both SHA256 and PerArchSHA256")
	}
}

func TestPanelReleaseInstallScript(t *testing.T) {
	requireSh(t)
	const (
		tag   = "v2.0.0"
		asset = "mintyx-linux-amd64"
	)
	const curlStub = `
while [ $# -gt 0 ]; do
  case "$1" in
    -o) dest=$2; shift ;;
    http*) url=$1 ;;
  esac
  shift
done
echo "$url" >> "$STUB/requests"
src="$STUB/release/${url##*/}"
[ -f "$src" ] || exit 22
cp "$src" "$dest"
`
	setup := func(t *testing.T, panelBody string, withSums bool) (stub, dest, sha string) {
		t.Helper()
		stub = t.TempDir()
		dest = filepath.Join(t.TempDir(), "bin", "mintyx")
		writeStub(t, stub, "curl", curlStub)
		relDir := filepath.Join(stub, "release")
		if err := os.Mkdir(relDir, 0o755); err != nil {
			t.Fatal(err)
		}
		data := []byte(panelBody)
		sha = sha256Hex(data)
		if err := os.WriteFile(filepath.Join(relDir, asset), data, 0o644); err != nil {
			t.Fatal(err)
		}
		if withSums {
			sums := strings.Repeat("0", 64) + "  mintyx-deploy-linux.tar.gz\n" + sha + "  " + asset + "\n"
			if err := os.WriteFile(filepath.Join(relDir, "SHA256SUMS.txt"), []byte(sums), 0o644); err != nil {
				t.Fatal(err)
			}
		}
		return stub, dest, sha
	}
	script := func(dest, pinned string) Script {
		return Script{Name: "panel-release-install", Body: panelReleaseInstallBody, Vars: []Var{
			{"DEST", dest}, {"BASE", DefaultPanelReleaseBase}, {"TAG", tag}, {"ASSET", asset}, {"PINNED", pinned},
		}}
	}

	t.Run("pinned SHA-256 installs once and skips re-download when unchanged", func(t *testing.T) {
		stub, dest, sha := setup(t, "panel-v2.0.0", false)
		r := runLocally(t, script(dest, sha), stub)
		if r.code != 0 || r.value("panel") != "installed" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want panel=installed", r.code, r.stdout, r.stderr)
		}
		fi, err := os.Stat(dest)
		if err != nil || fi.Mode().Perm() != 0o755 {
			t.Fatalf("installed binary: %v, %v; want 0755", err, fi)
		}
		requests, _ := os.ReadFile(filepath.Join(stub, "requests"))
		wantReq := DefaultPanelReleaseBase + "/" + tag + "/" + asset + "\n"
		if string(requests) != wantReq {
			t.Fatalf("requests = %q, want %q", requests, wantReq)
		}

		again := runLocally(t, script(dest, sha), stub)
		if again.code != 0 || again.value("panel") != "unchanged" {
			t.Fatalf("second run: exit %d, stdout %q; want panel=unchanged", again.code, again.stdout)
		}
		if after, _ := os.ReadFile(filepath.Join(stub, "requests")); string(after) != wantReq {
			t.Fatal("second run with matching pinned SHA-256 contacted the network")
		}
	})

	t.Run("verifies against SHA256SUMS.txt when no digest is pinned, and upgrades cleanly", func(t *testing.T) {
		stub, dest, _ := setup(t, "panel-v2.0.0", true)
		r := runLocally(t, script(dest, ""), stub)
		if r.code != 0 || r.value("panel") != "installed" {
			t.Fatalf("exit %d, stdout %q, stderr %q; want panel=installed", r.code, r.stdout, r.stderr)
		}

		// Re-running fetches only SHA256SUMS.txt and skips downloading the panel binary again.
		_ = os.Remove(filepath.Join(stub, "requests"))
		again := runLocally(t, script(dest, ""), stub)
		if again.code != 0 || again.value("panel") != "unchanged" {
			t.Fatalf("second run: exit %d, stdout %q; want panel=unchanged", again.code, again.stdout)
		}
		reqs, _ := os.ReadFile(filepath.Join(stub, "requests"))
		if want := DefaultPanelReleaseBase + "/" + tag + "/SHA256SUMS.txt\n"; string(reqs) != want {
			t.Fatalf("second run fetched %q, want only %q", reqs, want)
		}

		// Publishing a new binary + SHA256SUMS.txt updates the installed binary in place.
		next := []byte("panel-v2.1.0")
		nextSHA := sha256Hex(next)
		_ = os.WriteFile(filepath.Join(stub, "release", asset), next, 0o644)
		_ = os.WriteFile(filepath.Join(stub, "release", "SHA256SUMS.txt"), []byte(nextSHA+"  *"+asset+"\n"), 0o644)
		up := runLocally(t, script(dest, ""), stub)
		if up.code != 0 || up.value("panel") != "updated" {
			t.Fatalf("upgrade: exit %d, stdout %q, stderr %q; want panel=updated", up.code, up.stdout, up.stderr)
		}
		if got, _ := os.ReadFile(dest); !bytes.Equal(got, next) {
			t.Fatalf("installed binary = %q, want %q", got, next)
		}
	})

	t.Run("refuses a corrupted binary and keeps an existing install intact", func(t *testing.T) {
		stub, dest, _ := setup(t, "tampered-panel", true)
		_ = os.MkdirAll(filepath.Dir(dest), 0o755)
		_ = os.WriteFile(dest, []byte("trusted-existing"), 0o755)
		// Overwrite SHA256SUMS.txt with a different digest.
		_ = os.WriteFile(filepath.Join(stub, "release", "SHA256SUMS.txt"), []byte(strings.Repeat("f", 64)+"  "+asset+"\n"), 0o644)

		r := runLocally(t, script(dest, ""), stub)
		if r.code != 12 || r.value("problem") != "digest" {
			t.Fatalf("exit %d, stdout %q; want exit 12 problem=digest", r.code, r.stdout)
		}
		if got, _ := os.ReadFile(dest); string(got) != "trusted-existing" {
			t.Fatalf("existing binary overwritten after failed digest check: %q", got)
		}
	})

	t.Run("refuses SHA256SUMS.txt missing the server architecture", func(t *testing.T) {
		stub, dest, sha := setup(t, "panel-v2.0.0", false)
		_ = os.WriteFile(filepath.Join(stub, "release", "SHA256SUMS.txt"), []byte(sha+"  mintyx-linux-arm64\n"), 0o644)
		r := runLocally(t, script(dest, ""), stub)
		if r.code != 15 || r.value("problem") != "checksums" {
			t.Fatalf("exit %d, stdout %q; want exit 15 problem=checksums", r.code, r.stdout)
		}
		if _, err := os.Stat(dest); !os.IsNotExist(err) {
			t.Fatalf("dest exists after missing checksum entry: %v", err)
		}
	})
}

func TestDeployInstallsFromReleaseWhenNoEmbeddedPayload(t *testing.T) {
	releaseBinary := []byte("\x7fELF release panel v2.0.0")
	releaseSHA := sha256Hex(releaseBinary)

	t.Run("embedded payload remains default when available", func(t *testing.T) {
		v := deploytest.New(t)
		v.ReleasePanels = map[string][]byte{"v2.0.0/mintyx-linux-amd64": releaseBinary}
		c := dialVPS(t, v, testKnownHosts(t))
		_, err := c.Deploy(testContext(t), Request{
			PanelBinary:  fakePayload,
			PanelRelease: &PanelRelease{Tag: "v2.0.0"},
		})
		if err != nil {
			t.Fatalf("Deploy: %v", err)
		}
		if got, _ := v.File(PanelBinaryPath); !bytes.Equal(got, fakePanelBinary) {
			t.Fatalf("installed binary = %q, want embedded payload %q", got, fakePanelBinary)
		}
		if slices.Contains(v.RanNames(), "panel-release-install") {
			t.Fatalf("ran panel-release-install even though embedded payload was present: %v", v.RanNames())
		}
	})

	t.Run("falls back to release download with SHA-256 verification when payload is empty", func(t *testing.T) {
		v := deploytest.New(t)
		v.ReleasePanels = map[string][]byte{"v2.0.0/mintyx-linux-amd64": releaseBinary}
		c := dialVPS(t, v, testKnownHosts(t))
		noEmbedded := func(arch string) ([]byte, error) {
			return nil, ErrNoPayload
		}
		got := details{}
		res, err := c.Deploy(testContext(t), Request{
			Region:       "jp",
			PanelBinary:  noEmbedded,
			PanelRelease: &PanelRelease{Tag: "v2.0.0", SHA256: releaseSHA},
			Report:       got.report,
		})
		if err != nil {
			t.Fatalf("Deploy from release: %v", err)
		}
		if res.AdminPassword == "" || !strings.HasPrefix(res.Link, "vless://") {
			t.Fatalf("result = %+v, want admin password and share link", res)
		}
		if installed, _ := v.File(PanelBinaryPath); !bytes.Equal(installed, releaseBinary) {
			t.Fatalf("installed binary = %q, want release binary", installed)
		}
		if got[StepPanel] != "v2.0.0 installed" || v.Uploads() != 0 {
			t.Fatalf("panel step = %q, uploads = %d; want 'v2.0.0 installed' and 0 SSH uploads", got[StepPanel], v.Uploads())
		}

		// Repeat run keeps the binary without restarting the service.
		got = details{}
		again, err := c.Deploy(testContext(t), Request{
			PanelRelease: &PanelRelease{Tag: "v2.0.0"},
			Report:       got.report,
		})
		if err != nil || !again.AlreadyDeployed || got[StepPanel] != "unchanged" || got[StepService] == "restarted" {
			t.Fatalf("second run: again=%+v, err=%v, details=%v", again, err, got)
		}

		// Next release updates the panel and restarts the running service.
		nextBinary := []byte("\x7fELF release panel v2.1.0")
		v.Set(func(v *deploytest.VPS) {
			v.ReleasePanels["v2.1.0/mintyx-linux-amd64"] = nextBinary
		})
		got = details{}
		if _, err := c.Deploy(testContext(t), Request{
			PanelRelease: &PanelRelease{Tag: "v2.1.0"},
			Report:       got.report,
		}); err != nil {
			t.Fatalf("upgrade from release: %v", err)
		}
		if got[StepPanel] != "v2.1.0 updated" || got[StepService] != "restarted" || !bytes.Equal(v.RunningPanel(), nextBinary) {
			t.Fatalf("upgrade details=%v, running=%q", got, v.RunningPanel())
		}
	})

	t.Run("stops before changing server when per-arch SHA-256 lacks server CPU or digest mismatches", func(t *testing.T) {
		v := deploytest.New(t)
		v.Machine = "aarch64"
		v.ReleasePanels = map[string][]byte{"v2.0.0/mintyx-linux-arm64": releaseBinary}
		c := dialVPS(t, v, testKnownHosts(t))
		_, err := c.Deploy(testContext(t), Request{
			PanelRelease: &PanelRelease{
				Tag:           "v2.0.0",
				PerArchSHA256: map[string]string{"amd64": releaseSHA},
			},
		})
		if !errors.Is(err, ErrNoPayload) || !slices.Equal(v.RanNames(), []string{"inspect"}) {
			t.Fatalf("err = %v, ran = %v; want ErrNoPayload after inspect only", err, v.RanNames())
		}

		_, err = c.Deploy(testContext(t), Request{
			PanelRelease: &PanelRelease{
				Tag:    "v2.0.0",
				SHA256: strings.Repeat("0", 64),
			},
		})
		if err == nil || !strings.Contains(err.Error(), "does not match its expected SHA-256 checksum") {
			t.Fatalf("err = %v, want SHA-256 mismatch error", err)
		}
		if _, exists := v.File(PanelBinaryPath); exists {
			t.Fatal("mismatched release binary was installed")
		}
	})
}
