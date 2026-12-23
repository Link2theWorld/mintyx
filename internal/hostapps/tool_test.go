//go:build unix

package hostapps

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// runuser passes SIGTERM on to the program it runs, while SIGKILL would leave that one behind,
// holding the output the panel waits for. Whatever still holds it must not keep the panel waiting.
func TestStoppedToolLeavesNothingToWaitFor(t *testing.T) {
	for name, c := range map[string]struct {
		script string
		within time.Duration
		asked  bool
	}{
		"passes the signal on": {`trap 'echo asked > "$0"; kill $!; exit 1' TERM; sleep 30 & wait`, toolStopWait, true},
		"leaves a child":       {`sleep 30 & wait`, 2 * toolStopWait, false},
		"does not listen":      {`trap '' TERM; echo > "$0.up"; while :; do sleep 1; done`, 2 * toolStopWait, false},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			note := filepath.Join(t.TempDir(), "note")
			ctx, cancel := context.WithTimeout(context.Background(), 300*time.Millisecond)
			defer cancel()
			done := make(chan error, 1)
			go func() {
				_, _, err := runSeparate(ctx, nil, "sh", "-c", c.script, note)
				done <- err
			}()
			select {
			case err := <-done:
				if err == nil {
					t.Error("a stopped command counts as done")
				}
			case <-time.After(c.within + 300*time.Millisecond):
				t.Fatal("still waiting")
			}
			if text, _ := os.ReadFile(note); c.asked != (strings.TrimSpace(string(text)) == "asked") {
				t.Errorf("note = %q", text)
			}
		})
	}
}

// An installer may start a program that keeps its output: the command itself has succeeded.
func TestCommandThatLeavesAProgramRunningSucceeds(t *testing.T) {
	start := time.Now()
	out, err := runCommand(context.Background(), "sh", "-c", "echo ready; sleep 20 &")
	if err != nil || strings.TrimSpace(string(out)) != "ready" {
		t.Fatalf("out = %q, err = %v", out, err)
	}
	if took := time.Since(start); took > 3*toolStopWait {
		t.Errorf("waited %v for what it left running", took)
	}
}

func TestStoppedCommandDoesNotWaitForItsChild(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 300*time.Millisecond)
	defer cancel()
	start := time.Now()
	if _, err := runCommand(ctx, "sh", "-c", "sleep 20 & wait"); err == nil {
		t.Error("a stopped command counts as done")
	}
	if took := time.Since(start); took > 3*toolStopWait {
		t.Errorf("waited %v", took)
	}
}
