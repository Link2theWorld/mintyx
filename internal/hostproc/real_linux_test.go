package hostproc

import (
	"errors"
	"os/exec"
	"syscall"
	"testing"
)

// TestRealProc runs a process of its own through the real /proc.
func TestRealProc(t *testing.T) {
	cmd := exec.Command("sleep", "60")
	if err := cmd.Start(); err != nil {
		t.Skip(err)
	}
	defer cmd.Process.Kill()
	r := New(Options{})
	ps, err := r.List(t.Context(), Own{})
	if err != nil {
		t.Fatal(err)
	}
	p := byPID(ps, cmd.Process.Pid)
	if p == nil || p.Name != "sleep" || p.Command != "sleep 60" || p.Memory == 0 || p.Role != RoleNone {
		t.Fatalf("sleep = %+v", p)
	}
	if _, err := r.End(p.PID, p.Started+1, false, Own{}); !errors.Is(err, ErrOther) {
		t.Fatalf("another start = %v", err)
	}
	if _, err := r.End(p.PID, p.Started, false, Own{}); err != nil {
		t.Fatal(err)
	}
	var ee *exec.ExitError
	if err := cmd.Wait(); !errors.As(err, &ee) || ee.Sys().(syscall.WaitStatus).Signal() != syscall.SIGTERM {
		t.Fatalf("sleep ended with %v", err)
	}
	if _, err := r.End(p.PID, p.Started, false, Own{}); !errors.Is(err, ErrNotFound) {
		t.Fatalf("ended twice = %v", err)
	}
}
