package hostapps

import (
	"context"
	"encoding/binary"
	"errors"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"
)

const (
	webID     = "a790747522fe540c2e33af42002ae0aa928e01fc3b772979f6656d5d10eab44e"
	ttyID     = "4f1ac91cfafa000000000000000000000000000000000000000000000000aaaa"
	doneID    = "6d0dbe311e3b000000000000000000000000000000000000000000000000bbbb"
	busyboxID = "sha256:b7c873bd97bdc9046fc894e0b216c8aef31e0db4c5b761fb53022e40577ab6c0"
	alpineID  = "sha256:ab3fe4defd29ba6231229a4d41440ac8bde8218e85870e53876277faa24b35c4"
	builtID   = "sha256:5466940128f509575829903372febb4880f5a10e57063f9cd575ba6fadfa3d70"
	oldID     = "sha256:9553217dc6085761589e727eab0b7d234053ad5711386114e67fcd1e16a49089"
)

// What Docker 26.1.5 of Debian 13 answers, shortened to what is read.
var engineAnswers = map[string]string{
	"GET /version": `{"Version":"26.1.5+dfsg1","ApiVersion":"1.45","MinAPIVersion":"1.24"}`,
	"GET /v1.45/containers/json?all=1": `[
		{"Id":"` + doneID + `","Names":["/web/db","/mxd-done"],"Image":"` + alpineID + `","ImageID":"` + alpineID + `","Created":1798040189,"Ports":[],"Labels":{},"State":"exited","Status":"Exited (3) 5 seconds ago"},
		{"Id":"` + ttyID + `","Names":["/mxd-tty"],"Image":"alpine:3.20","ImageID":"` + alpineID + `","Created":1798040189,"Ports":[],"Labels":{},"State":"running","Status":"Up 5 seconds"},
		{"Id":"` + webID + `","Names":["/mxd-web"],"Image":"busybox:1.36","ImageID":"` + busyboxID + `","Created":1798040189,"Ports":[{"IP":"127.0.0.1","PrivatePort":443,"PublicPort":18443,"Type":"udp"},{"IP":"::","PrivatePort":80,"PublicPort":18080,"Type":"tcp"},{"IP":"0.0.0.0","PrivatePort":80,"PublicPort":18080,"Type":"tcp"},{"PrivatePort":9000,"Type":"tcp"}],"Labels":{"com.docker.compose.project":"mxd"},"State":"running","Status":"Up 5 seconds (healthy)"}]`,
	"GET /v1.45/containers/json":   `[{"Id":"` + ttyID + `","State":"running"},{"Id":"` + webID + `","State":"running"}]`,
	"GET /v1.45/images/json":       engineImages,
	"GET /v1.45/images/json?all=1": engineImages,
	"GET /v1.45/system/df": `{"LayersSize":13323097,"Images":[
		{"Id":"` + builtID + `","SharedSize":8817851,"Size":9017851,"Containers":0},
		{"Id":"` + oldID + `","SharedSize":8817851,"Size":9017851,"Containers":0},
		{"Id":"` + alpineID + `","SharedSize":8817851,"Size":8817851,"Containers":2},
		{"Id":"` + busyboxID + `","SharedSize":0,"Size":4105246,"Containers":2}],
		"Containers":[{"Id":"` + doneID + `","SizeRw":5000,"State":"exited"},{"Id":"` + ttyID + `","State":"running"},{"Id":"` + webID + `","SizeRw":3,"State":"running"}],
		"Volumes":[{"Name":"mxd-vol","UsageData":{"RefCount":1,"Size":100000}},{"Name":"left","UsageData":{"RefCount":0,"Size":700}},{"Name":"nfs","UsageData":{"RefCount":0,"Size":-1}}],
		"BuildCache":[{"Size":50,"InUse":true,"Shared":false},{"Size":70,"InUse":false,"Shared":false},{"Size":900,"InUse":false,"Shared":true}]}`,
	"GET /v1.45/containers/" + webID + "/json":  `{"Id":"` + webID + `","Name":"/mxd-web","State":{"Status":"running","Running":true,"Paused":false,"Restarting":false},"Config":{"Tty":false}}`,
	"GET /v1.45/containers/" + ttyID + "/json":  `{"Id":"` + ttyID + `","Name":"/mxd-tty","State":{"Status":"paused","Running":true,"Paused":true,"Restarting":false},"Config":{"Tty":true}}`,
	"GET /v1.45/containers/" + doneID + "/json": `{"Id":"` + doneID + `","Name":"/mxd-done","State":{"Status":"exited","Running":false,"Paused":false,"Restarting":false},"Config":{"Tty":false}}`,
	"GET /v1.45/containers/" + webID + "/stats?stream=false": `{"read":"2026-12-23T15:36:36.128575613Z","cpu_stats":{"cpu_usage":{"total_usage":31432000},"system_cpu_usage":1788333780000000,"online_cpus":10},
		"precpu_stats":{"cpu_usage":{"total_usage":25333000},"system_cpu_usage":1788323750000000,"online_cpus":10},
		"memory_stats":{"usage":892928,"stats":{"anon":135168,"inactive_file":92928},"limit":67108864},"networks":{"eth0":{"rx_bytes":1166,"tx_bytes":7},"eth1":{"rx_bytes":4,"tx_bytes":3}}}`,
	// Stopped between the list and this.
	"GET /v1.45/containers/" + ttyID + "/stats?stream=false": `{"read":"0001-01-01T00:00:00Z","cpu_stats":{"cpu_usage":{"total_usage":0}},"precpu_stats":{"cpu_usage":{"total_usage":0}},"memory_stats":{}}`,
	"POST /v1.45/build/prune?all=1":                          `{"CachesDeleted":null,"SpaceReclaimed":0}`,
}

const engineImages = `[
	{"Id":"` + builtID + `","ParentId":"` + alpineID + `","RepoTags":["mxd/built:1","x.example:5000/b2:1"],"RepoDigests":null,"Created":1798040191,"Size":9017851},
	{"Id":"` + oldID + `","ParentId":"` + alpineID + `","RepoTags":null,"RepoDigests":null,"Created":0,"Size":9017851},
	{"Id":"` + alpineID + `","ParentId":"","RepoTags":[],"RepoDigests":["alpine@sha256:d9e853e87e55526f6b2917df91a2115c36dd7c696a35be12163d44e6e2a4b6bc"],"Created":1776383604,"Size":8817851},
	{"Id":"` + busyboxID + `","ParentId":"","RepoTags":["busybox:1.36"],"RepoDigests":[],"Created":1684449257,"Size":4105246}]`

// fakeEngine answers on a socket where the manager looks for Docker's.
type fakeEngine struct {
	mu      sync.Mutex
	answers map[string]string
	next    map[string][]string // request -> what it is answered first, before its answer
	refuse  map[string]int      // request -> status; the answer is then the message
	asked   []string
	gate    map[string]chan struct{} // request -> closed when it may be answered
	units   string                   // what systemctl is-active prints
	dockerd bool
}

func (e *fakeEngine) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	key := r.Method + " " + r.URL.RequestURI()
	if gate := e.gate[key]; gate != nil {
		<-gate
	}
	e.mu.Lock()
	defer e.mu.Unlock()
	e.asked = append(e.asked, key)
	body, ok := e.answers[key]
	if first := e.next[key]; len(first) > 0 {
		body, ok, e.next[key] = first[0], true, first[1:]
	}
	if status := e.refuse[key]; status != 0 {
		w.WriteHeader(status)
		_, _ = io.WriteString(w, `{"message":"`+body+`"}`)
		return
	}
	switch {
	case ok:
		_, _ = io.WriteString(w, body)
	case r.Method == http.MethodGet:
		w.WriteHeader(http.StatusNotFound)
		_, _ = io.WriteString(w, `{"message":"No such container: `+r.URL.Path+`"}`)
	default:
		w.WriteHeader(http.StatusNoContent)
	}
}

// changes lists what was asked of the engine other than to answer.
func (e *fakeEngine) changes() []string {
	e.mu.Lock()
	defer e.mu.Unlock()
	return slices.DeleteFunc(slices.Clone(e.asked), func(k string) bool { return strings.HasPrefix(k, "GET ") })
}

func (e *fakeEngine) count(key string) int {
	e.mu.Lock()
	defer e.mu.Unlock()
	n := 0
	for _, k := range e.asked {
		if k == key {
			n++
		}
	}
	return n
}

func newFakeEngine(t *testing.T) (*fakeEngine, *Manager) {
	t.Helper()
	// Not t.TempDir: with a test's name in it the path is longer than a socket's may be.
	root, err := os.MkdirTemp("", "mx")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(root) })
	e := &fakeEngine{answers: map[string]string{}, next: map[string][]string{}, refuse: map[string]int{}, units: "active\nactive\n", dockerd: true}
	for k, v := range engineAnswers {
		e.answers[k] = v
	}
	socket := filepath.Join(root, dockerSocket)
	if err := os.MkdirAll(filepath.Dir(socket), 0o755); err != nil {
		t.Fatal(err)
	}
	l, err := net.Listen("unix", socket)
	if err != nil {
		t.Fatal(err)
	}
	srv := &http.Server{Handler: e}
	go func() { _ = srv.Serve(l) }()
	t.Cleanup(func() { _ = srv.Close() })
	return e, New(Options{
		Run: func(_ context.Context, _ io.Reader, name string, args ...string) ([]byte, []byte, error) {
			if name+" "+strings.Join(args, " ") != "systemctl is-active docker.service docker.socket" {
				t.Errorf("ran %s %q", name, args)
			}
			return []byte(e.units), nil, nil
		},
		Exec: func(_ context.Context, name string, args ...string) ([]byte, error) {
			if name != "/usr/sbin/dockerd" || !slices.Equal(args, []string{"--version"}) {
				t.Errorf("ran %s %q", name, args)
			}
			return []byte("Docker version 26.1.5+dfsg1, build 411e817\n"), nil
		},
		FileID:      func(p string) (string, bool) { return p, e.dockerd && p == "/usr/sbin/dockerd" },
		Unsupported: func() string { return "" },
		FSRoot:      root,
	})
}

func TestDockerList(t *testing.T) {
	e, m := newFakeEngine(t)
	d, err := m.Docker(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if !d.Installed || !d.Running || d.Version != "26.1.5" {
		t.Fatalf("docker = %+v", d)
	}
	if len(d.Containers) != 3 || len(d.Images) != 4 {
		t.Fatalf("%d containers, %d images", len(d.Containers), len(d.Images))
	}
	done, web := d.Containers[0], d.Containers[2]
	// Its tag moved on, so Docker names the image by its id; the digest still says it was alpine.
	if done.Name != "mxd-done" || done.Image != "alpine" || done.State != "exited" || done.Status != "Exited (3) 5 seconds ago" || done.Health != "" || len(done.Ports) != 0 {
		t.Errorf("done = %+v", done)
	}
	if web.ID != webID || web.Name != "mxd-web" || web.Image != "busybox:1.36" || web.Health != "healthy" || web.Project != "mxd" || !web.CreatedAt.Equal(time.Unix(1798040189, 0)) {
		t.Errorf("web = %+v", web)
	}
	if want := []DockerPort{{"0.0.0.0", 18080, 80, "tcp"}, {"127.0.0.1", 18443, 443, "udp"}}; !slices.Equal(web.Ports, want) {
		t.Errorf("ports = %+v, want %+v", web.Ports, want)
	}
	for i, want := range []DockerImage{
		{builtID, "mxd/built:1, x.example:5000/b2:1", 9017851, time.Unix(1798040191, 0).UTC(), 0},
		{oldID, "", 9017851, time.Time{}, 0},
		{alpineID, "alpine", 8817851, time.Unix(1776383604, 0).UTC(), 2},
		{busyboxID, "busybox:1.36", 4105246, time.Unix(1684449257, 0).UTC(), 1},
	} {
		if d.Images[i] != want {
			t.Errorf("image %d = %+v, want %+v", i, d.Images[i], want)
		}
	}
	// alpine is in use and shares its layer with the two built on it: only their own go.
	want := []DockerUsage{{"images", 13323097, 400000}, {"containers", 5003, 5000}, {"volumes", 100700, 700}, {"cache", 120, 70}}
	if !slices.Equal(d.Usage, want) {
		t.Errorf("usage = %+v, want %+v", d.Usage, want)
	}

	// The disk is not measured again for the next look, but is once something was removed.
	df := "GET /v1.45/system/df"
	for range 2 {
		if _, err := m.Docker(t.Context()); err != nil {
			t.Fatal(err)
		}
	}
	if n := e.count(df); n != 1 {
		t.Errorf("measured %d times", n)
	}
	if _, err := m.RemoveDockerContainer(t.Context(), doneID); err != nil {
		t.Fatal(err)
	}
	if _, err := m.Docker(t.Context()); err != nil {
		t.Fatal(err)
	}
	if n := e.count(df); n != 2 {
		t.Errorf("measured %d times after a removal", n)
	}
}

// A measurement that takes long does not hold up the list, and one that something was removed
// during is not shown.
func TestDockerSlowMeasurement(t *testing.T) {
	e, m := newFakeEngine(t)
	df := "GET /v1.45/system/df"
	e.gate = map[string]chan struct{}{df: make(chan struct{})}
	c, err := m.docker(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	look := func() []DockerUsage {
		ctx, cancel := context.WithTimeout(t.Context(), 50*time.Millisecond)
		defer cancel()
		return m.dockerDisk.get(ctx, time.Now, c)
	}
	if u := look(); u != nil {
		t.Errorf("before the first is done: %+v", u)
	}
	m.dockerDisk.mu.Lock()
	running := m.dockerDisk.running
	m.dockerDisk.mu.Unlock()
	m.dockerDisk.forget()
	close(e.gate[df])
	<-running
	if m.dockerDisk.usage != nil {
		t.Errorf("kept %+v", m.dockerDisk.usage)
	}
	if u := m.dockerDisk.get(t.Context(), time.Now, c); len(u) != 4 {
		t.Errorf("measured again: %+v", u)
	}
	if n := e.count(df); n != 2 {
		t.Errorf("measured %d times", n)
	}
}

func TestDockerReclaimable(t *testing.T) {
	for _, v := range []struct {
		name   string
		layers int64
		images []engineImage
		want   int64
	}{
		{"nothing there", 0, nil, 0},
		{"none in use", 135, []engineImage{{Size: 110, SharedSize: 100}, {Size: 125, SharedSize: 100}}, 135},
		{"all in use", 135, []engineImage{{Size: 110, SharedSize: 100, Containers: 1}, {Size: 125, SharedSize: 100, Containers: 2}}, 0},
		// The layers of a build's steps are shared with the images Docker keeps for them.
		{"built here", 13323105, []engineImage{{Size: 9017855, SharedSize: 9017851}, {Size: 9017855, SharedSize: 9017851}, {Size: 8817851, SharedSize: 8817851, Containers: 1}, {Size: 4105246, Containers: 6}}, 400008},
		{"in use on one base", 135, []engineImage{{Size: 110, SharedSize: 100, Containers: 1}, {Size: 120, SharedSize: 100, Containers: 1}, {Size: 105, SharedSize: 100}}, 5},
	} {
		if got := (engineDisk{LayersSize: v.layers, Images: v.images}).usage()[0]; got != (DockerUsage{"images", v.layers, v.want}) {
			t.Errorf("%s: %+v, want %d", v.name, got, v.want)
		}
	}
}

func TestDockerNotRunning(t *testing.T) {
	e, m := newFakeEngine(t)
	check := func(what string, installed bool) {
		t.Helper()
		d, err := m.Docker(t.Context())
		if err != nil || d.Running || d.Installed != installed || len(d.Containers) != 0 || installed && d.Version != "26.1.5" {
			t.Errorf("%s: %+v, %v", what, d, err)
		}
		if s, err := m.DockerStats(t.Context()); err != nil || len(s) != 0 {
			t.Errorf("%s: stats %+v, %v", what, s, err)
		}
		if _, err := m.DockerContainerAction(t.Context(), webID, ActionStart); !errors.Is(err, ErrState) {
			t.Errorf("%s: start: %v", what, err)
		}
		if _, err := m.PruneDocker(t.Context()); !errors.Is(err, ErrState) {
			t.Errorf("%s: prune: %v", what, err)
		}
	}
	// Only the socket unit is up: a connection would start Docker.
	e.units = "inactive\nactive\n"
	check("stopped service", true)
	if len(e.asked) != 0 {
		t.Errorf("asked %q", e.asked)
	}
	e.units = "inactive\ninactive\n"
	if err := os.RemoveAll(filepath.Join(m.fsRoot, "var")); err != nil {
		t.Fatal(err)
	}
	check("stopped", true)
	e.dockerd = false
	check("not installed", false)
}

func TestDockerAPIVersion(t *testing.T) {
	for _, v := range []struct{ most, least, want string }{
		{"1.45", "1.24", "/v1.45"},
		{"1.41", "1.12", "/v1.41"}, // Debian 11
		{"1.52", "1.44", "/v1.45"}, // Docker 29
		{"1.60", "1.50", "/v1.50"},
	} {
		e, m := newFakeEngine(t)
		e.answers["GET /version"] = `{"Version":"1","ApiVersion":"` + v.most + `","MinAPIVersion":"` + v.least + `"}`
		c, err := m.docker(t.Context())
		if err != nil || c.api != v.want {
			t.Errorf("%s to %s: %+v, %v", v.least, v.most, c, err)
		}
	}
}

func TestDockerStats(t *testing.T) {
	_, m := newFakeEngine(t)
	got, err := m.DockerStats(t.Context())
	want := []DockerStats{{ID: webID, CPUPercent: 0.61, MemUsed: 800000, MemLimit: 67108864, NetRx: 1170, NetTx: 10}}
	if err != nil || !slices.Equal(got, want) {
		t.Errorf("stats = %+v, %v, want %+v", got, err, want)
	}
}

func TestDockerContainerChanges(t *testing.T) {
	e, m := newFakeEngine(t)
	ctx := t.Context()
	// The list is behind for a moment after a stop.
	stopped := "GET /v1.45/containers/json?filters=%7B%22id%22%3A%5B%22" + webID + "%22%5D%7D"
	e.answers[stopped] = `[]`
	e.next[stopped] = []string{`[{"Id":"` + webID + `","State":"running"}]`}
	for _, v := range []struct{ id, action, name string }{
		{webID, ActionStop, "mxd-web"}, {webID, ActionRestart, "mxd-web"}, {doneID, ActionStart, "mxd-done"}, {ttyID, ActionStart, "mxd-tty"},
	} {
		if name, err := m.DockerContainerAction(ctx, v.id, v.action); err != nil || name != v.name {
			t.Errorf("%s %s: %q, %v", v.action, v.name, name, err)
		}
	}
	if n := e.count(stopped); n != 2 {
		t.Errorf("looked %d times whether it stopped", n)
	}
	if name, err := m.RemoveDockerContainer(ctx, doneID); err != nil || name != "mxd-done" {
		t.Errorf("remove: %q, %v", name, err)
	}
	want := []string{
		"POST /v1.45/containers/" + webID + "/stop",
		"POST /v1.45/containers/" + webID + "/restart",
		"POST /v1.45/containers/" + doneID + "/start",
		"POST /v1.45/containers/" + ttyID + "/unpause",
		"DELETE /v1.45/containers/" + doneID + "?force=0&v=0",
	}
	if got := e.changes(); !slices.Equal(got, want) {
		t.Fatalf("asked %q, want %q", got, want)
	}

	if _, err := m.RemoveDockerContainer(ctx, webID); !errors.Is(err, ErrState) {
		t.Errorf("remove a running one: %v", err)
	}
	if _, err := m.RemoveDockerContainer(ctx, ttyID); !errors.Is(err, ErrState) {
		t.Errorf("remove a paused one: %v", err)
	}
	if _, err := m.DockerContainerAction(ctx, webID, "kill"); !errors.Is(err, ErrUnknownVerb) {
		t.Errorf("kill: %v", err)
	}
	for _, id := range []string{"", "mxd-web", webID[:12], strings.ToUpper(webID), "../images/" + webID, strings.Repeat("0", 64)} {
		if _, err := m.DockerContainerAction(ctx, id, ActionStop); !errors.Is(err, ErrUnknownContainer) {
			t.Errorf("stop %q: %v", id, err)
		}
	}
	if got := e.changes(); len(got) != len(want) {
		t.Errorf("a refused request reached Docker: %q", got[len(want):])
	}

	start := "POST /v1.45/containers/" + doneID + "/start"
	e.refuse[start] = http.StatusInternalServerError
	e.answers[start] = "driver failed programming external connectivity on endpoint mxd-done: Bind for 0.0.0.0:18080 failed: port is already allocated"
	var te *ToolError
	if _, err := m.DockerContainerAction(ctx, doneID, ActionStart); !errors.As(err, &te) || !strings.HasSuffix(te.Output, "port is already allocated") {
		t.Errorf("start on a taken port: %v", err)
	}
}

func frame(stream byte, text string) string {
	h := make([]byte, 8)
	h[0] = stream
	binary.BigEndian.PutUint32(h[4:], uint32(len(text)))
	return string(h) + text
}

func TestDockerLog(t *testing.T) {
	e, m := newFakeEngine(t)
	query := "/logs?stderr=1&stdout=1&tail=200"
	web := "GET /v1.45/containers/" + webID + query
	e.answers[web] = frame(1, "hello\n") + frame(1, "\x1b[32mgreen\x1b[0m\n") + frame(2, "oops\n") + frame(1, " 10%\r100%\n") + frame(1, "half") + frame(1, "-line\n") + frame(1, strings.Repeat("好", 1000)+"\n")
	e.answers["GET /v1.45/containers/"+ttyID+query] = "from tty\r\n"
	got, err := m.DockerLog(t.Context(), webID)
	if want := []string{"hello", "green", "oops", "100%", "half-line", strings.Repeat("好", 666) + "…"}; err != nil || !slices.Equal(got, want) {
		t.Errorf("log = %q, %v", got, err)
	}
	if got, err := m.DockerLog(t.Context(), ttyID); err != nil || !slices.Equal(got, []string{"from tty"}) {
		t.Errorf("tty log = %q, %v", got, err)
	}
	// Cut off in the middle of a frame.
	if got := string(unframe([]byte(frame(1, "a\n") + frame(1, "bcd")[:9]))); got != "a\nb" {
		t.Errorf("unframe = %q", got)
	}
	e.refuse[web], e.answers[web] = http.StatusNotImplemented, "configured logging driver does not support reading"
	var te *ToolError
	if _, err := m.DockerLog(t.Context(), webID); !errors.As(err, &te) || te.Output != e.answers[web] {
		t.Errorf("log that cannot be read: %v", err)
	}
}

func TestRemoveDockerImage(t *testing.T) {
	e, m := newFakeEngine(t)
	ctx := t.Context()
	if name, err := m.RemoveDockerImage(ctx, builtID); err != nil || name != "mxd/built:1, x.example:5000/b2:1" {
		t.Errorf("remove: %q, %v", name, err)
	}
	if name, err := m.RemoveDockerImage(ctx, oldID); err != nil || name != "9553217dc608" {
		t.Errorf("remove one without a name: %q, %v", name, err)
	}
	want := []string{
		"DELETE /v1.45/images/x.example:5000/b2:1",
		"DELETE /v1.45/images/" + builtID,
		"DELETE /v1.45/images/" + oldID,
	}
	if _, err := m.RemoveDockerImage(ctx, busyboxID); !errors.Is(err, ErrState) {
		t.Errorf("in use: %v", err)
	}
	e.answers["GET /v1.45/containers/json?all=1"] = `[]`
	if _, err := m.RemoveDockerImage(ctx, alpineID); !errors.Is(err, ErrState) {
		t.Errorf("others are built on it: %v", err)
	}
	for _, id := range []string{"", "busybox:1.36", strings.TrimPrefix(busyboxID, "sha256:"), "sha256:" + strings.Repeat("0", 64)} {
		if _, err := m.RemoveDockerImage(ctx, id); !errors.Is(err, ErrUnknownImage) {
			t.Errorf("remove %q: %v", id, err)
		}
	}
	if got := e.changes(); !slices.Equal(got, want) {
		t.Errorf("asked %q, want %q", got, want)
	}
}

func TestPruneDocker(t *testing.T) {
	e, m := newFakeEngine(t)
	size := "GET /v1.45/system/df?type=image&type=build-cache"
	cache := "POST /v1.45/build/prune?all=1"
	// The cache holds a layer of an image, so that it is shared as long as the image is there.
	e.next[size] = []string{
		`{"LayersSize":13223101,"BuildCache":[{"Size":77},{"Size":300000,"Shared":true},{"Size":4,"Shared":true}]}`,
		`{"LayersSize":12923097,"BuildCache":[]}`,
	}
	if freed, err := m.PruneDocker(t.Context()); err != nil || freed != 300081 {
		t.Errorf("freed %d, %v", freed, err)
	}
	// Images in use keep all their names, and no container, volume or network is ever cleaned up.
	want := []string{
		"DELETE /v1.45/images/x.example:5000/b2:1",
		"DELETE /v1.45/images/" + builtID,
		"DELETE /v1.45/images/" + oldID,
		cache,
	}
	if got := e.changes(); !slices.Equal(got, want) {
		t.Errorf("asked %q, want %q", got, want)
	}

	e.refuse[cache], e.answers[cache] = http.StatusInternalServerError, "disk is read-only"
	e.next[size] = []string{`{"LayersSize":13323097}`, `{"LayersSize":12923097}`}
	var te *ToolError
	if freed, err := m.PruneDocker(t.Context()); !errors.As(err, &te) || freed != 400000 {
		t.Errorf("failed halfway: %d, %v", freed, err)
	}
}

// Built images go before what they were built on; one that Docker turns out to still need keeps
// the image under it, names and all.
func TestPruneDockerOrder(t *testing.T) {
	e, m := newFakeEngine(t)
	e.answers["GET /v1.45/containers/json?all=1"] = `[]`
	e.answers["GET /v1.45/images/json?all=1"] = `[
		{"Id":"` + alpineID + `","RepoTags":["alpine:3.20","mine:1"]},
		{"Id":"` + builtID + `","ParentId":"` + alpineID + `","RepoTags":["mxd/built:1"]}]`
	e.answers["GET /v1.45/system/df?type=image&type=build-cache"] = `{}`
	built, alpine := "DELETE /v1.45/images/"+builtID, "DELETE /v1.45/images/"+alpineID
	if _, err := m.PruneDocker(t.Context()); err != nil {
		t.Fatal(err)
	}
	want := []string{built, "DELETE /v1.45/images/mine:1", alpine, "POST /v1.45/build/prune?all=1"}
	if got := e.changes(); !slices.Equal(got, want) {
		t.Errorf("asked %q, want %q", got, want)
	}
	e.asked = nil
	e.refuse[built] = http.StatusConflict
	if _, err := m.PruneDocker(t.Context()); err != nil {
		t.Fatal(err)
	}
	if got := e.changes(); !slices.Equal(got, []string{built, want[3]}) {
		t.Errorf("asked %q", got)
	}
}
