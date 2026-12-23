package hostapps

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"os/exec"
	"strings"
	"syscall"
	"time"
)

// Run runs one command with stdin as its input and keeps its output apart from its messages.
type Run func(ctx context.Context, stdin io.Reader, name string, args ...string) (stdout, stderr []byte, err error)

const (
	maxToolLines = 20
	maxToolText  = 2000
	// toolStopWait is how long a command that is stopped has to end: runuser takes two seconds.
	toolStopWait = 4 * time.Second
)

// ToolError is a program on this server that ran and failed. Its text is what it printed last.
type ToolError struct {
	Command string
	Output  string
}

func (e *ToolError) Error() string {
	if e.Output == "" {
		return e.Command + " failed"
	}
	return e.Output
}

// toolError keeps the end of what the command printed, where the reason is.
func toolError(command string, stdout, stderr []byte, err error) *ToolError {
	text := strings.TrimSpace(string(stderr))
	if text == "" {
		text = strings.TrimSpace(string(stdout))
	}
	if text == "" {
		text = err.Error()
	}
	lines := strings.Split(text, "\n")
	if len(lines) > maxToolLines {
		lines = lines[len(lines)-maxToolLines:]
	}
	r := []rune(strings.Join(lines, "\n"))
	if len(r) > maxToolText {
		r = r[len(r)-maxToolText:]
	}
	return &ToolError{Command: command, Output: string(r)}
}

// tool runs a command of this package and answers a *ToolError when it fails.
func (m *Manager) tool(ctx context.Context, stdin io.Reader, name string, args ...string) ([]byte, error) {
	stdout, stderr, err := m.runTool(ctx, stdin, name, args...)
	if err != nil {
		return stdout, toolError(commandName(append([]string{name}, args...)), stdout, stderr, err)
	}
	return stdout, nil
}

func runSeparate(ctx context.Context, stdin io.Reader, name string, args ...string) ([]byte, []byte, error) {
	path, err := lookPath(name)
	if err != nil {
		return nil, nil, fmt.Errorf("%s: %w", name, err)
	}
	cmd := command(ctx, path, args...)
	cmd.Stdin = stdin
	var stdout, stderr bytes.Buffer
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	err = ended(cmd.Run())
	return stdout.Bytes(), stderr.Bytes(), err
}

// command is one that ends when ctx does, and whatever it runs with it.
func command(ctx context.Context, path string, args ...string) *exec.Cmd {
	cmd := exec.CommandContext(ctx, path, args...)
	// Asked first, runuser ends the program it runs with it. Killed at once it would leave that one
	// running, and its output open for the panel to wait on.
	cmd.Cancel = func() error { return cmd.Process.Signal(syscall.SIGTERM) }
	cmd.WaitDelay = toolStopWait
	cmd.Env = commandEnv()
	return cmd
}

// ended takes a command that succeeded and left something running, which holds its output open, for
// the success it was.
func ended(err error) error {
	if errors.Is(err, exec.ErrWaitDelay) {
		return nil
	}
	return err
}
