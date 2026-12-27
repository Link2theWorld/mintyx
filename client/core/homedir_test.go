package core

import (
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"testing"

	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	"go.yaml.in/yaml/v3"
)

func saveHomeState(t *testing.T) {
	t.Helper()
	previousDir := constant.Path.HomeDir()
	previousEnv := isHomeEnv
	previousInit := isInit.Load()
	homeMu.Lock()
	previousHome := home
	home = nil
	homeMu.Unlock()
	t.Cleanup(func() {
		homeMu.Lock()
		current := home
		home = previousHome
		homeMu.Unlock()
		if current != nil && current != previousHome && current.root != nil {
			_ = current.root.Close()
		}
		constant.SetHomeDir(previousDir)
		isHomeEnv = previousEnv
		isInit.Store(previousInit)
	})
}

func withPinnedHome(t *testing.T, elevated bool) string {
	t.Helper()
	saveHomeState(t)
	dir := t.TempDir()
	isHomeEnv = func() bool { return elevated }
	if err := handleInit(&InitParams{HomeDir: dir}); err != nil {
		t.Fatalf("handleInit(%q): %v", dir, err)
	}
	return dir
}

func TestWriteHomeFileRejectsSymlinkParentEscape(t *testing.T) {
	homeDir := withPinnedHome(t, false)
	outside := t.TempDir()

	if err := os.Symlink(outside, filepath.Join(homeDir, "escape")); err != nil {
		t.Skipf("symlink: %v", err)
	}
	err := writeHomeFile(filepath.Join(homeDir, "escape", "pwn.yaml"), []byte("bad"), 0o600)
	if !errors.Is(err, errSymlinkRejected) {
		t.Fatalf("writeHomeFile through outside symlink = %v, want %v", err, errSymlinkRejected)
	}
	if _, statErr := os.Stat(filepath.Join(outside, "pwn.yaml")); !os.IsNotExist(statErr) {
		t.Fatalf("outside target was created: %v", statErr)
	}

	realSub := filepath.Join(homeDir, "real")
	if err := os.Mkdir(realSub, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(realSub, filepath.Join(homeDir, "alias")); err != nil {
		t.Skipf("symlink: %v", err)
	}
	err = writeHomeFile(filepath.Join(homeDir, "alias", "inner.yaml"), []byte("bad"), 0o600)
	if !errors.Is(err, errSymlinkRejected) {
		t.Fatalf("writeHomeFile through intra-home symlink = %v, want %v", err, errSymlinkRejected)
	}
}

func TestWriteHomeFileRejectsSymlinkLeaf(t *testing.T) {
	homeDir := withPinnedHome(t, false)
	outside := filepath.Join(t.TempDir(), "target.yaml")
	if err := os.WriteFile(outside, []byte("kept"), 0o600); err != nil {
		t.Fatal(err)
	}
	link := filepath.Join(homeDir, "config.yaml")
	if err := os.Symlink(outside, link); err != nil {
		t.Skipf("symlink: %v", err)
	}

	err := writeHomeFile(link, []byte("overwritten"), 0o600)
	if !errors.Is(err, errSymlinkRejected) {
		t.Fatalf("writeHomeFile to symlink leaf = %v, want %v", err, errSymlinkRejected)
	}
	got, err := os.ReadFile(outside)
	if err != nil || string(got) != "kept" {
		t.Fatalf("outside target = %q, %v; want kept", got, err)
	}
}

func TestWriteHomeFileRejectsTraversalAndSetsMode(t *testing.T) {
	homeDir := withPinnedHome(t, false)
	outside := t.TempDir()

	for _, bad := range []string{
		filepath.Join(homeDir, "..", "escaped.yaml"),
		"../escaped.yaml",
		filepath.Join(outside, "escaped.yaml"),
		homeDir,
	} {
		if err := writeHomeFile(bad, []byte("x"), 0o600); !errors.Is(err, errPathOutsideHome) {
			t.Errorf("writeHomeFile(%q) = %v, want %v", bad, err, errPathOutsideHome)
		}
	}

	target := filepath.Join(homeDir, "sub", "nested", "data.yaml")
	if err := writeHomeFile(target, []byte("first"), 0o600); err != nil {
		t.Fatalf("first write: %v", err)
	}
	if err := writeHomeFile(target, []byte("second"), 0o600); err != nil {
		t.Fatalf("second write: %v", err)
	}
	got, err := os.ReadFile(target)
	if err != nil || string(got) != "second" {
		t.Fatalf("read back = %q, %v", got, err)
	}
	if runtime.GOOS != "windows" {
		info, err := os.Lstat(target)
		if err != nil || info.Mode().Perm() != 0o600 {
			t.Fatalf("mode = %v, %v; want 0600", info, err)
		}
	}
}

func TestReadHomeFileElevatedRejectsHardlinkOutsideAndSymlinks(t *testing.T) {
	homeDir := withPinnedHome(t, true)
	outsideDir := t.TempDir()
	outsideFile := filepath.Join(outsideDir, "secret")
	if err := os.WriteFile(outsideFile, []byte("secret"), 0o600); err != nil {
		t.Fatal(err)
	}

	if _, err := readHomeFile(outsideFile); !errors.Is(err, errPathOutsideHome) {
		t.Errorf("elevated outside read = %v, want %v", err, errPathOutsideHome)
	}
	if _, err := readHomeFile(filepath.Join(homeDir, "..", "secret")); !errors.Is(err, errPathOutsideHome) {
		t.Errorf("elevated traversal read = %v, want %v", err, errPathOutsideHome)
	}

	hardlink := filepath.Join(homeDir, "smuggled")
	if err := os.Link(outsideFile, hardlink); err != nil {
		t.Skipf("hardlink: %v", err)
	}
	if _, err := readHomeFile(hardlink); !errors.Is(err, errHardlinkRejected) {
		t.Errorf("elevated hardlink read = %v, want %v", err, errHardlinkRejected)
	}

	symlink := filepath.Join(homeDir, "sym")
	if err := os.Symlink(outsideFile, symlink); err != nil {
		t.Skipf("symlink: %v", err)
	}
	if _, err := readHomeFile(symlink); !errors.Is(err, errSymlinkRejected) {
		t.Errorf("elevated symlink read = %v, want %v", err, errSymlinkRejected)
	}

	plain := filepath.Join(homeDir, "ok.yaml")
	if err := writeHomeFile(plain, []byte("ok"), 0o600); err != nil {
		t.Fatal(err)
	}
	got, err := readHomeFile(plain)
	if err != nil || string(got) != "ok" {
		t.Fatalf("elevated normal read = %q, %v; want ok", got, err)
	}
}

func TestReadHomeFileUnprivilegedAllowsExternalFiles(t *testing.T) {
	homeDir := withPinnedHome(t, false)
	external := filepath.Join(t.TempDir(), "import.yaml")
	if err := os.WriteFile(external, []byte("mode: rule\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	got, err := readHomeFile(external)
	if err != nil || string(got) != "mode: rule\n" {
		t.Fatalf("unprivileged external read = %q, %v", got, err)
	}

	link := filepath.Join(homeDir, "sym.yaml")
	if err := os.Symlink(external, link); err != nil {
		t.Skipf("symlink: %v", err)
	}
	if _, err := readHomeFile(link); !errors.Is(err, errSymlinkRejected) {
		t.Errorf("symlink inside home read = %v, want %v", err, errSymlinkRejected)
	}
}

func TestHandleClearEffectDoesNotFollowSymlinks(t *testing.T) {
	t.Run("symlinked profiles parent", func(t *testing.T) {
		homeDir := withPinnedHome(t, false)
		outside := t.TempDir()
		victim := filepath.Join(outside, "providers", "42", "keep")
		if err := os.MkdirAll(filepath.Dir(victim), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(victim, []byte("stay"), 0o600); err != nil {
			t.Fatal(err)
		}
		if err := os.Symlink(outside, filepath.Join(homeDir, "profiles")); err != nil {
			t.Skipf("symlink: %v", err)
		}

		if err := handleClearEffect(ClearEffectParams{ProfileID: 42}); !errors.Is(err, errSymlinkRejected) {
			t.Fatalf("handleClearEffect = %v, want %v", err, errSymlinkRejected)
		}
		if _, err := os.Stat(victim); err != nil {
			t.Fatalf("victim outside home was deleted: %v", err)
		}
	})

	t.Run("symlinked providers parent", func(t *testing.T) {
		homeDir := withPinnedHome(t, false)
		outside := t.TempDir()
		victim := filepath.Join(outside, "42", "keep")
		if err := os.MkdirAll(filepath.Dir(victim), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(victim, []byte("stay"), 0o600); err != nil {
			t.Fatal(err)
		}
		if err := os.MkdirAll(filepath.Join(homeDir, "profiles"), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.Symlink(outside, filepath.Join(homeDir, "profiles", "providers")); err != nil {
			t.Skipf("symlink: %v", err)
		}

		if err := handleClearEffect(ClearEffectParams{ProfileID: 42}); !errors.Is(err, errSymlinkRejected) {
			t.Fatalf("handleClearEffect = %v, want %v", err, errSymlinkRejected)
		}
		if _, err := os.Stat(victim); err != nil {
			t.Fatalf("victim outside home was deleted: %v", err)
		}
	})

	t.Run("symlinked profile target and child", func(t *testing.T) {
		homeDir := withPinnedHome(t, false)
		outside := t.TempDir()
		victim := filepath.Join(outside, "keep")
		if err := os.WriteFile(victim, []byte("stay"), 0o600); err != nil {
			t.Fatal(err)
		}
		providersDir := filepath.Join(homeDir, "profiles", "providers")
		if err := os.MkdirAll(providersDir, 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.Symlink(outside, filepath.Join(providersDir, "7")); err != nil {
			t.Skipf("symlink: %v", err)
		}

		if err := handleClearEffect(ClearEffectParams{ProfileID: 7}); err != nil {
			t.Fatalf("handleClearEffect on symlink leaf: %v", err)
		}
		if _, err := os.Stat(victim); err != nil {
			t.Fatalf("symlink target outside home was deleted: %v", err)
		}

		childDir := filepath.Join(providersDir, "8")
		if err := os.MkdirAll(childDir, 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.Symlink(outside, filepath.Join(childDir, "escape")); err != nil {
			t.Skipf("symlink: %v", err)
		}
		if err := handleClearEffect(ClearEffectParams{ProfileID: 8}); err != nil {
			t.Fatalf("handleClearEffect with nested symlink: %v", err)
		}
		if _, err := os.Stat(victim); err != nil {
			t.Fatalf("nested symlink target outside home was deleted: %v", err)
		}
	})

	t.Run("removes real provider cache", func(t *testing.T) {
		homeDir := withPinnedHome(t, false)
		cached := filepath.Join(homeDir, "profiles", "providers", "9", "proxies", "sub")
		if err := os.MkdirAll(filepath.Dir(cached), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(cached, []byte("proxies: []\n"), 0o600); err != nil {
			t.Fatal(err)
		}
		if err := handleClearEffect(ClearEffectParams{ProfileID: 9}); err != nil {
			t.Fatalf("handleClearEffect: %v", err)
		}
		if _, err := os.Stat(filepath.Join(homeDir, "profiles", "providers", "9")); !os.IsNotExist(err) {
			t.Fatalf("provider cache still present: %v", err)
		}
	})
}

func TestHandleInitRejectsInvalidHomeDirs(t *testing.T) {
	saveHomeState(t)
	isHomeEnv = func() bool { return false }

	realDir := t.TempDir()
	filePath := filepath.Join(realDir, "not-a-dir")
	if err := os.WriteFile(filePath, []byte("x"), 0o600); err != nil {
		t.Fatal(err)
	}
	for _, bad := range []string{"", "relative/path", realDir + string(filepath.Separator) + ".", filePath} {
		if err := handleInit(&InitParams{HomeDir: bad}); err == nil {
			t.Errorf("handleInit(%q) succeeded, want error", bad)
		}
	}

	linkDir := filepath.Join(t.TempDir(), "home-link")
	if err := os.Symlink(realDir, linkDir); err == nil {
		if err := handleInit(&InitParams{HomeDir: linkDir}); !errors.Is(err, errSymlinkRejected) {
			t.Errorf("handleInit(symlink) = %v, want %v", err, errSymlinkRejected)
		}
	}
}

func TestParseWindowsOwnerSID(t *testing.T) {
	for _, good := range []string{
		"S-1-5-21-3623811015-3361044348-30300820-1001",
		"S-1-5-21-1-2-3-500",
		"S-1-12-1-100-200-300-400",
	} {
		if got, err := parseWindowsOwnerSID(good); err != nil || got != good {
			t.Errorf("parseWindowsOwnerSID(%q) = (%q, %v), want valid", good, got, err)
		}
	}
	for _, bad := range []string{
		"",
		"S-1-5-18",
		"S-1-5-19",
		"S-1-5-20",
		"S-1-5-32-544",
		"S-1-1-0",
		"S-1-5-21-1-2-3-499",
		"S-1-5-21-1-2-3",
		"S-1-5-21-1-2-3-abc",
		"not-a-sid",
	} {
		if _, err := parseWindowsOwnerSID(bad); err == nil {
			t.Errorf("parseWindowsOwnerSID(%q) succeeded, want rejection", bad)
		}
	}
}

func TestResolveWindowsOwnerSID(t *testing.T) {
	const (
		userSID  = "S-1-5-21-3623811015-3361044348-30300820-1001"
		adminSID = "S-1-5-21-3623811015-3361044348-30300820-500"
		entraSID = "S-1-12-1-100-200-300-400"
		otherSID = "S-1-5-21-3623811015-3361044348-30300820-1002"
	)

	t.Run("service account without env fails closed", func(t *testing.T) {
		_, err := resolveWindowsOwnerSID("", func() (string, bool, error) {
			return "S-1-5-18", true, nil
		})
		if err == nil || err.Error() != "MYNTRA_HOME_OWNER_SID is required when running as a service" {
			t.Fatalf("resolveWindowsOwnerSID() err = %v, want required-when-service error", err)
		}
	})

	t.Run("service account with valid env succeeds", func(t *testing.T) {
		called := false
		got, err := resolveWindowsOwnerSID(userSID, func() (string, bool, error) {
			called = true
			return "S-1-5-18", true, nil
		})
		if err != nil || got != userSID {
			t.Fatalf("resolveWindowsOwnerSID() = (%q, %v), want (%q, nil)", got, err, userSID)
		}
		if called {
			t.Fatal("currentIdentity should not be called when env SID is set")
		}
	})

	t.Run("interactive elevated user without env falls back to own user SID", func(t *testing.T) {
		for _, own := range []string{userSID, adminSID, entraSID} {
			got, err := resolveWindowsOwnerSID("", func() (string, bool, error) {
				return own, false, nil
			})
			if err != nil || got != own {
				t.Errorf("resolveWindowsOwnerSID(own=%q) = (%q, %v), want (%q, nil)", own, got, err, own)
			}
		}
	})

	t.Run("explicit env SID is strictly validated even for interactive users", func(t *testing.T) {
		got, err := resolveWindowsOwnerSID(otherSID, func() (string, bool, error) {
			return userSID, false, nil
		})
		if err != nil || got != otherSID {
			t.Fatalf("resolveWindowsOwnerSID(explicit) = (%q, %v), want (%q, nil)", got, err, otherSID)
		}
		for _, bad := range []string{"   ", "S-1-5-18", "S-1-5-32-544", "not-a-sid"} {
			if _, err := resolveWindowsOwnerSID(bad, func() (string, bool, error) {
				return userSID, false, nil
			}); err == nil {
				t.Errorf("resolveWindowsOwnerSID(%q) succeeded, want rejection", bad)
			}
		}
	})

	t.Run("non-interactive token SID and token errors fail closed", func(t *testing.T) {
		if _, err := resolveWindowsOwnerSID("", func() (string, bool, error) {
			return "S-1-5-80-1-2-3-4", false, nil
		}); err == nil {
			t.Error("virtual service account SID accepted without env")
		}
		tokenErr := errors.New("token query failed")
		if _, err := resolveWindowsOwnerSID("", func() (string, bool, error) {
			return "", false, tokenErr
		}); !errors.Is(err, tokenErr) {
			t.Errorf("token error = %v, want wrapped %v", err, tokenErr)
		}
		if _, err := resolveWindowsOwnerSID("", nil); err == nil {
			t.Error("nil identity callback accepted without env")
		}
	})
}

func TestScrubElevatedEnv(t *testing.T) {
	saveHomeState(t)
	for _, key := range elevatedScrubEnvVars {
		t.Setenv(key, "poison")
	}

	isHomeEnv = func() bool { return false }
	ScrubElevatedEnv()
	if got := os.Getenv("SKIP_SAFE_PATH_CHECK"); got != "poison" {
		t.Fatalf("unprivileged scrub cleared SKIP_SAFE_PATH_CHECK: %q", got)
	}

	isHomeEnv = func() bool { return true }
	ScrubElevatedEnv()
	for _, key := range elevatedScrubEnvVars {
		if _, present := os.LookupEnv(key); present {
			t.Errorf("elevated scrub left %s set", key)
		}
	}
}

func TestConfineRawProviderPathsRejectsEscapeAndSymlinks(t *testing.T) {
	homeDir := withPinnedHome(t, false)
	outside := t.TempDir()
	if err := os.Symlink(outside, filepath.Join(homeDir, "linked")); err != nil {
		t.Skipf("symlink: %v", err)
	}

	raw := config.DefaultRawConfig()
	raw.ProxyProvider = map[string]map[string]any{
		"ok": {"type": "file", "path": "./providers/sub.yaml"},
	}
	if err := confineRawProviderPaths(raw); err != nil {
		t.Fatalf("valid provider path rejected: %v", err)
	}

	for name, badPath := range map[string]string{
		"absolute outside": filepath.Join(outside, "pwn.yaml"),
		"traversal":        "../../outside.yaml",
		"symlink parent":   "./linked/pwn.yaml",
	} {
		bad := config.DefaultRawConfig()
		bad.RuleProvider = map[string]map[string]any{
			"evil": {"type": "http", "path": badPath},
		}
		if err := confineRawProviderPaths(bad); err == nil {
			t.Errorf("%s (%q) was accepted", name, badPath)
		}
	}
}

func TestWriteConfigDocumentEnforcesOwnerOnlyMode(t *testing.T) {
	homeDir := withPinnedHome(t, false)
	var doc yaml.Node
	if err := yaml.Unmarshal([]byte("mixed-port: 0\n"), &doc); err != nil {
		t.Fatal(err)
	}
	target := filepath.Join(homeDir, "config.yaml")
	if err := writeConfigDocument(target, &doc); err != nil {
		t.Fatalf("writeConfigDocument: %v", err)
	}
	if runtime.GOOS != "windows" {
		info, err := os.Lstat(target)
		if err != nil || info.Mode().Perm() != 0o600 {
			t.Fatalf("config.yaml mode = %v, %v; want 0600", info, err)
		}
	}
}
