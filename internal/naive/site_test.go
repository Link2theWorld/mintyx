package naive

import (
	"io/fs"
	"math/rand/v2"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
	"time"
)

func siteFiles(t *testing.T, dir string) map[string]string {
	t.Helper()
	files := map[string]string{}
	err := filepath.WalkDir(dir, func(path string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() {
			return err
		}
		b, err := os.ReadFile(path)
		rel, _ := filepath.Rel(dir, path)
		files[filepath.ToSlash(rel)] = string(b)
		return err
	})
	if err != nil {
		t.Fatal(err)
	}
	return files
}

func TestEnsureSiteWritesASiteOnceAndKeepsWhatIsThere(t *testing.T) {
	dir, now := SiteDir(t.TempDir(), 7), time.Date(2026, 12, 29, 12, 0, 0, 0, time.UTC)
	if err := EnsureSite(dir, now); err != nil {
		t.Fatal(err)
	}
	first := siteFiles(t, dir)
	if first["index.html"] == "" {
		t.Fatalf("files = %v, want an index.html", first)
	}
	fi, err := os.Stat(filepath.Join(dir, "index.html"))
	if err != nil || now.Sub(fi.ModTime()) < 4*24*time.Hour {
		t.Fatalf("index.html is dated %v, %v; want days before the line was made", fi.ModTime(), err)
	}
	if left, _ := filepath.Glob(filepath.Join(filepath.Dir(dir), ".new-*")); len(left) != 0 {
		t.Fatalf("left behind %v", left)
	}

	// The admin puts a page of their own there.
	if err := os.WriteFile(filepath.Join(dir, "index.html"), []byte("mine"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := EnsureSite(dir, now); err != nil {
		t.Fatal(err)
	}
	if got := siteFiles(t, dir); got["index.html"] != "mine" || len(got) != len(first) {
		t.Fatal("EnsureSite touched a site that was already there")
	}
}

func TestSitesHoldTogetherAndDiffer(t *testing.T) {
	now := time.Date(2026, 12, 29, 12, 0, 0, 0, time.UTC)
	link := regexp.MustCompile(`(?:href|src)="([^"]*)"`)
	class := regexp.MustCompile(`class="([^"]*)"`)
	indexes, styles := map[string]bool{}, map[string]bool{}
	const sites = 200
	for seed := range uint64(sites) {
		files, changed, err := makeSite(rand.New(rand.NewPCG(seed, 1)), now)
		if err != nil {
			t.Fatal(err)
		}
		if !changed.Before(now) {
			t.Fatalf("site %d was last changed at %v, after now", seed, changed)
		}
		css := ""
		for name, body := range files {
			if strings.HasSuffix(name, ".css") {
				css = string(body)
			}
		}
		for name, body := range files {
			s := string(body)
			if strings.Contains(s, "%!") || strings.Contains(s, "ZgotmplZ") || strings.ContainsAny(s, "{}") && !strings.HasSuffix(name, ".css") {
				t.Fatalf("site %d: %s has a hole in it:\n%s", seed, name, s)
			}
			if !strings.HasSuffix(name, ".html") {
				continue
			}
			if strings.Contains(s, "://") || strings.Contains(strings.ToLower(s), "mintyx") {
				t.Fatalf("site %d: %s names another site or the panel:\n%s", seed, name, s)
			}
			for _, m := range link.FindAllStringSubmatch(s, -1) {
				if _, ok := files[strings.TrimPrefix(m[1], "/")]; !ok && m[1] != "/" {
					t.Fatalf("site %d: %s links to %q, which is not there", seed, name, m[1])
				}
			}
			for _, m := range class.FindAllStringSubmatch(s, -1) {
				if m[1] == "" || !strings.Contains(css, "."+m[1]) {
					t.Fatalf("site %d: %s uses class %q, which the stylesheet lacks", seed, name, m[1])
				}
			}
		}
		indexes[string(files["index.html"])], styles[css] = true, true
	}
	if len(indexes) != sites || len(styles) != sites {
		t.Fatalf("%d sites have %d different front pages and %d stylesheets", sites, len(indexes), len(styles))
	}
}
