package panel

import (
	"context"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostproc"
)

type sentSignal struct {
	pid int
	sig os.Signal
}

type fakeHandle struct {
	pid  int
	sent *[]sentSignal
}

func (h fakeHandle) Signal(s os.Signal) error {
	*h.sent = append(*h.sent, sentSignal{h.pid, s})
	return nil
}
func (fakeHandle) Release() error { return nil }

// processFixture runs, by pid, the programs of exes beside the fake engine's Xray (42).
func processFixture(t *testing.T, exes map[int]string) (*fixture, *http.Cookie, *[]sentSignal) {
	root := t.TempDir()
	for pid, exe := range exes {
		dir := filepath.Join(root, "proc", fmt.Sprint(pid))
		if err := os.MkdirAll(dir, 0o755); err != nil {
			t.Fatal(err)
		}
		name := filepath.Base(exe)
		stat := fmt.Sprintf("%d (%s) S 1 1 1 0 -1 0 0 0 0 0 5 5 0 0 20 0 1 0 %d 4096 10 0\n", pid, name, pid*10)
		for file, text := range map[string]string{"stat": stat, "status": "Uid:\t0\t0\t0\t0\n", "cmdline": exe + "\x00--password=x\x00"} {
			if err := os.WriteFile(filepath.Join(dir, file), []byte(text), 0o644); err != nil {
				t.Fatal(err)
			}
		}
		if err := os.Symlink(exe, filepath.Join(dir, "exe")); err != nil {
			t.Fatal(err)
		}
	}
	sent := &[]sentSignal{}
	f := newFixture(t, func(c *Config) {
		c.Processes = hostproc.New(hostproc.Options{Root: root, Self: 900,
			Sleep: func(context.Context, time.Duration) error { return nil },
			Open:  func(pid int) (hostproc.Handle, error) { return fakeHandle{pid, sent}, nil }})
	})
	f.eng.withCaddy(&NaiveStatus{Running: true, PID: 43})
	return f, f.setup(), sent
}

func TestProcesses(t *testing.T) {
	f, c, sent := processFixture(t, map[int]string{42: "/usr/local/bin/xray", 43: "/usr/local/bin/caddy", 900: "/usr/local/bin/mintyx", 700: "/usr/bin/ffmpeg"})
	w := f.do("GET", "/api/host/processes", nil, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	got := decodeBody[struct {
		Processes []processDTO `json:"processes"`
	}](t, w).Processes
	roles := map[int]string{}
	for _, p := range got {
		roles[p.PID] = p.Role
		if p.PID == 700 && (p.Started != 7000 || p.Name != "ffmpeg" || p.Command != "/usr/bin/ffmpeg --password=x" || p.User != "0" || p.Memory == 0) {
			t.Errorf("process = %+v", p)
		}
	}
	if len(roles) != 4 || roles[42] != "xray" || roles[43] != "caddy" || roles[900] != "panel" || roles[700] != "" {
		t.Fatalf("roles = %v", roles)
	}

	end := func(pid int, body any) (int, string) {
		w := f.do("POST", fmt.Sprintf("/api/host/processes/%d/end", pid), body, withCookie(c))
		if w.Code == http.StatusNoContent {
			return w.Code, ""
		}
		return w.Code, decodeBody[errorBody](t, w).Error.Field
	}
	for _, tc := range []struct {
		pid    int
		body   map[string]any
		status int
		field  string
	}{
		{42, map[string]any{"started": 420}, http.StatusForbidden, "pid"},
		{700, map[string]any{"started": 7001}, http.StatusConflict, "state"},
		{700, map[string]any{"force": true}, http.StatusBadRequest, "started"},
		{701, map[string]any{"started": 1}, http.StatusNotFound, ""},
		{-1, map[string]any{"started": 1}, http.StatusNotFound, ""},
	} {
		if status, field := end(tc.pid, tc.body); status != tc.status || field != tc.field {
			t.Errorf("end %d %v = %d %q", tc.pid, tc.body, status, field)
		}
	}
	if len(*sent) != 0 {
		t.Fatalf("signals = %v", *sent)
	}
	if status, _ := end(700, map[string]any{"started": 7000, "force": true}); status != http.StatusNoContent || len(*sent) != 1 || (*sent)[0] != (sentSignal{700, os.Kill}) {
		t.Fatalf("end = %d, signals %v", status, *sent)
	}
	if a := f.lastAudit(); a.Action != "process.end" || a.Target != "ffmpeg" || a.Detail != "pid 700, SIGKILL" {
		t.Fatalf("audit = %+v", a)
	}
}

func TestProcessesNeedASignInThatMayWrite(t *testing.T) {
	f, c, sent := processFixture(t, map[int]string{700: "/usr/bin/ffmpeg"})
	read := withHeader("Authorization", "Bearer "+writeToken(t, f, c, "read"))
	expectError(t, f.do("GET", "/api/host/processes", nil, read), http.StatusForbidden, codeForbidden, "scope")
	w := f.do("POST", "/api/host/processes/700/end", map[string]any{"started": 7000}, read)
	if w.Code != http.StatusForbidden || len(*sent) != 0 {
		t.Fatalf("%d %s, signals %v", w.Code, w.Body, *sent)
	}
}

func TestProcessesWithoutProc(t *testing.T) {
	f := newFixture(t, func(c *Config) { c.Processes = hostproc.New(hostproc.Options{Root: t.TempDir()}) })
	expectError(t, f.do("GET", "/api/host/processes", nil, withCookie(f.setup())), http.StatusConflict, codeConflict, "host")
}
