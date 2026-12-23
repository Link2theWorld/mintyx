package panel

import (
	"context"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

const (
	dockerWeb   = "a790747522fe540c2e33af42002ae0aa928e01fc3b772979f6656d5d10eab44e"
	dockerDone  = "6d0dbe311e3b000000000000000000000000000000000000000000000000bbbb"
	dockerUsed  = "sha256:b7c873bd97bdc9046fc894e0b216c8aef31e0db4c5b761fb53022e40577ab6c0"
	dockerSpare = "sha256:ab3fe4defd29ba6231229a4d41440ac8bde8218e85870e53876277faa24b35c4"
)

// dockerFixture is a server whose Docker answers from answers, by method and path; anything else
// that changes something succeeds. A status in front of an answer refuses the request. Removing an
// image makes the images smaller.
func dockerFixture(t *testing.T, answers map[string]string) (*fixture, *http.Cookie) {
	t.Helper()
	// Not t.TempDir: with a test's name in it the path is longer than a socket's may be.
	root, err := os.MkdirTemp("", "mx")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(root) })
	if err := os.MkdirAll(filepath.Join(root, "var/run"), 0o755); err != nil {
		t.Fatal(err)
	}
	units := "inactive\ninactive\n"
	if answers != nil {
		units = "active\nactive\n"
		l, err := net.Listen("unix", filepath.Join(root, "var/run/docker.sock"))
		if err != nil {
			t.Fatal(err)
		}
		var mu sync.Mutex
		srv := &http.Server{Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			mu.Lock()
			defer mu.Unlock()
			if r.Method == http.MethodDelete && strings.Contains(r.URL.Path, "/images/") {
				answers["GET /system/df"] = `{"LayersSize":4105246}`
			}
			body, ok := answers[r.Method+" "+strings.TrimPrefix(r.URL.Path, "/v1.45")]
			if r.URL.Query().Has("filters") {
				body = "[]" // whether the container that was stopped still runs
			}
			switch {
			case strings.HasPrefix(body, "500 "):
				w.WriteHeader(http.StatusInternalServerError)
				_, _ = io.WriteString(w, `{"message":"`+body[4:]+`"}`)
			case ok:
				_, _ = io.WriteString(w, body)
			case r.Method == http.MethodGet:
				w.WriteHeader(http.StatusNotFound)
			default:
				w.WriteHeader(http.StatusNoContent)
			}
		})}
		go func() { _ = srv.Serve(l) }()
		t.Cleanup(func() { _ = srv.Close() })
	}
	m := hostapps.New(hostapps.Options{
		Run: func(context.Context, io.Reader, string, ...string) ([]byte, []byte, error) {
			return []byte(units), nil, nil
		},
		FileID:      func(string) (string, bool) { return "", false },
		Unsupported: func() string { return "" },
		FSRoot:      root,
	})
	f := newFixture(t, func(c *Config) { c.Apps = m })
	return f, f.setup()
}

func dockerAnswers() map[string]string {
	return map[string]string{
		"GET /version": `{"Version":"26.1.5+dfsg1","ApiVersion":"1.45","MinAPIVersion":"1.24"}`,
		"GET /containers/json": `[{"Id":"` + dockerWeb + `","Names":["/blog"],"Image":"busybox:1.36","ImageID":"` + dockerUsed + `","Created":1798040189,"Ports":[{"IP":"0.0.0.0","PrivatePort":80,"PublicPort":8080,"Type":"tcp"}],"Labels":{"com.docker.compose.project":"blog"},"State":"running","Status":"Up 3 hours (healthy)"},
			{"Id":"` + dockerDone + `","Names":["/job"],"Image":"busybox:1.36","ImageID":"` + dockerUsed + `","Created":1798040189,"Ports":[],"Labels":{},"State":"exited","Status":"Exited (3) 5 seconds ago"}]`,
		"GET /images/json":                        `[{"Id":"` + dockerUsed + `","RepoTags":["busybox:1.36"],"Created":1684449257,"Size":4105246},{"Id":"` + dockerSpare + `","RepoTags":["alpine:3.20"],"Created":0,"Size":8817851}]`,
		"GET /system/df":                          `{"LayersSize":12923097,"Images":[{"Size":4105246,"SharedSize":0,"Containers":2},{"Size":8817851,"SharedSize":0,"Containers":0}],"Containers":[],"Volumes":[],"BuildCache":[]}`,
		"GET /containers/" + dockerWeb + "/json":  `{"Name":"/blog","State":{"Running":true},"Config":{"Tty":true}}`,
		"GET /containers/" + dockerDone + "/json": `{"Name":"/job","State":{"Running":false},"Config":{"Tty":false}}`,
		"GET /containers/" + dockerWeb + "/logs":  "hello\r\nworld\r\n",
		"GET /containers/" + dockerWeb + "/stats": `{"read":"2026-12-23T15:36:36Z","cpu_stats":{"cpu_usage":{"total_usage":31432000},"system_cpu_usage":1788333780000000,"online_cpus":10},"precpu_stats":{"cpu_usage":{"total_usage":25333000},"system_cpu_usage":1788323750000000},"memory_stats":{"usage":892928,"limit":67108864},"networks":{"eth0":{"rx_bytes":1166,"tx_bytes":7}}}`,
		"POST /build/prune":                       `{"SpaceReclaimed":0}`,
	}
}

func dockerAudit(t *testing.T, f *fixture) []string {
	t.Helper()
	entries, err := f.st.ListAudit(context.Background(), 50, 0)
	if err != nil {
		t.Fatal(err)
	}
	var out []string
	for _, e := range entries {
		if strings.HasPrefix(e.Action, "docker.") {
			out = append(out, e.Action+" "+e.Target+" "+e.Detail)
		}
	}
	slices.Reverse(out)
	return out
}

func TestDockerWindow(t *testing.T) {
	answers := dockerAnswers()
	f, c := dockerFixture(t, answers)

	got := strings.TrimSpace(f.do("GET", "/api/docker", nil, withCookie(c)).Body.String())
	want := `{"supported":true,"reason":"","installed":true,"running":true,"version":"26.1.5","containers":[` +
		`{"id":"` + dockerWeb + `","name":"blog","image":"busybox:1.36","state":"running","status":"Up 3 hours (healthy)","health":"healthy","ports":[{"address":"0.0.0.0","host":8080,"container":80,"proto":"tcp"}],"project":"blog","createdAt":"2026-12-23T15:36:29Z"},` +
		`{"id":"` + dockerDone + `","name":"job","image":"busybox:1.36","state":"exited","status":"Exited (3) 5 seconds ago","health":"","ports":[],"project":"","createdAt":"2026-12-23T15:36:29Z"}],` +
		`"images":[{"id":"` + dockerUsed + `","name":"busybox:1.36","size":4105246,"createdAt":"2023-05-18T22:34:17Z","containers":2},{"id":"` + dockerSpare + `","name":"alpine:3.20","size":8817851,"createdAt":null,"containers":0}],` +
		`"usage":[{"kind":"images","size":12923097,"reclaimable":8817851},{"kind":"containers","size":0,"reclaimable":0},{"kind":"volumes","size":0,"reclaimable":0},{"kind":"cache","size":0,"reclaimable":0}]}`
	if got != want {
		t.Errorf("docker = %s\nwant %s", got, want)
	}
	got = strings.TrimSpace(f.do("GET", "/api/docker/stats", nil, withCookie(c)).Body.String())
	if want := `{"containers":[{"id":"` + dockerWeb + `","cpuPercent":0.61,"memUsed":892928,"memLimit":67108864,"netRx":1166,"netTx":7}]}`; got != want {
		t.Errorf("stats = %s\nwant %s", got, want)
	}
	log := decodeBody[map[string][]string](t, f.do("GET", "/api/docker/containers/"+dockerWeb+"/log", nil, withCookie(c)))
	if !slices.Equal(log["lines"], []string{"hello", "world"}) {
		t.Errorf("log = %v", log)
	}

	for _, action := range []string{"start", "stop", "restart"} {
		expectStatus(t, f.do("POST", "/api/docker/containers/"+dockerWeb+"/"+action, nil, withCookie(c)), http.StatusNoContent)
	}
	expectError(t, f.do("DELETE", "/api/docker/containers/"+dockerWeb, nil, withCookie(c)), http.StatusConflict, codeConflict, "state")
	expectStatus(t, f.do("DELETE", "/api/docker/containers/"+dockerDone, nil, withCookie(c)), http.StatusNoContent)
	expectError(t, f.do("DELETE", "/api/docker/images/"+dockerUsed, nil, withCookie(c)), http.StatusConflict, codeConflict, "state")
	expectStatus(t, f.do("DELETE", "/api/docker/images/"+dockerSpare, nil, withCookie(c)), http.StatusNoContent)
	disk := dockerAnswers()["GET /system/df"]
	answers["GET /system/df"] = disk
	if got := decodeBody[map[string]int64](t, f.do("POST", "/api/docker/prune", nil, withCookie(c))); got["freed"] != 8817851 {
		t.Errorf("prune = %v", got)
	}

	expectError(t, f.do("POST", "/api/docker/containers/"+dockerWeb+"/kill", nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")
	expectError(t, f.do("POST", "/api/docker/containers/blog/stop", nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")
	expectError(t, f.do("DELETE", "/api/docker/containers/"+strings.Repeat("0", 64), nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")
	expectError(t, f.do("DELETE", "/api/docker/images/busybox:1.36", nil, withCookie(c)), http.StatusNotFound, codeNotFound, "")

	answers["POST /containers/"+dockerDone+"/start"] = "500 Bind for 0.0.0.0:8080 failed: port is already allocated"
	w := f.do("POST", "/api/docker/containers/"+dockerDone+"/start", nil, withCookie(c))
	expectError(t, w, http.StatusBadGateway, codeTool, "")
	if !strings.Contains(w.Body.String(), "port is already allocated") {
		t.Errorf("body = %s", w.Body)
	}
	// The images are gone even though the cache could not be cleaned.
	answers["GET /system/df"] = strings.Replace(disk, "12923097", "12923100", 1)
	answers["POST /build/prune"] = "500 read-only file system"
	expectError(t, f.do("POST", "/api/docker/prune", nil, withCookie(c)), http.StatusBadGateway, codeTool, "")

	wantAudit := []string{
		"docker.start blog ", "docker.stop blog ", "docker.restart blog ", "docker.remove job ", "docker.image.remove alpine:3.20 ",
		"docker.prune docker freed 8817851 bytes",
		"docker.prune docker freed 8817854 bytes", // the one that failed halfway
	}
	if got := dockerAudit(t, f); !slices.Equal(got, wantAudit) {
		t.Errorf("audit = %q, want %q", got, wantAudit)
	}
}

func TestDockerReadOnly(t *testing.T) {
	f, c := dockerFixture(t, dockerAnswers())
	read := withHeader("Authorization", "Bearer "+writeToken(t, f, c, "read"))
	expectStatus(t, f.do("GET", "/api/docker", nil, read), http.StatusOK)
	expectStatus(t, f.do("GET", "/api/docker/stats", nil, read), http.StatusOK)
	expectError(t, f.do("GET", "/api/docker/containers/"+dockerWeb+"/log", nil, read), http.StatusForbidden, codeForbidden, "scope")
	for _, v := range [][2]string{
		{"POST", "/api/docker/containers/" + dockerWeb + "/stop"}, {"DELETE", "/api/docker/containers/" + dockerDone},
		{"DELETE", "/api/docker/images/" + dockerSpare}, {"POST", "/api/docker/prune"},
	} {
		expectStatus(t, f.do(v[0], v[1], nil, read), http.StatusForbidden)
		expectStatus(t, f.do(v[0], v[1], nil), http.StatusUnauthorized)
	}
	if got := dockerAudit(t, f); len(got) != 0 {
		t.Errorf("audit = %q", got)
	}
}

func TestDockerAbsent(t *testing.T) {
	const empty = `"installed":false,"running":false,"version":"","containers":[],"images":[],"usage":[]}`
	f, c := dockerFixture(t, nil)
	if got := strings.TrimSpace(f.do("GET", "/api/docker", nil, withCookie(c)).Body.String()); got != `{"supported":true,"reason":"",`+empty {
		t.Errorf("not installed: %s", got)
	}
	if got := strings.TrimSpace(f.do("GET", "/api/docker/stats", nil, withCookie(c)).Body.String()); got != `{"containers":[]}` {
		t.Errorf("stats: %s", got)
	}
	expectError(t, f.do("POST", "/api/docker/prune", nil, withCookie(c)), http.StatusConflict, codeConflict, "state")
	expectError(t, f.do("POST", "/api/docker/containers/"+dockerWeb+"/start", nil, withCookie(c)), http.StatusConflict, codeConflict, "state")

	// newFixture's host cannot be managed at all.
	f = newFixture(t, nil)
	c = f.setup()
	if got := strings.TrimSpace(f.do("GET", "/api/docker", nil, withCookie(c)).Body.String()); got != `{"supported":false,"reason":"os",`+empty {
		t.Errorf("unsupported: %s", got)
	}
	expectError(t, f.do("GET", "/api/docker/stats", nil, withCookie(c)), http.StatusConflict, codeConflict, "host")
	expectError(t, f.do("POST", "/api/docker/prune", nil, withCookie(c)), http.StatusConflict, codeConflict, "host")
}
