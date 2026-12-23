package hostapps

import (
	"bytes"
	"context"
	"fmt"
	"io"
	"os/exec"
	"strings"
)

// Run runs one command with stdin as its input and keeps its output apart from its messages.
type Run func(ctx context.Context, stdin io.Reader, name string, args ...string) (stdout, stderr []byte, err error)

const (
	maxToolLines = 20
	maxToolText  = 2000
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
	cmd := exec.CommandContext(ctx, path, args...)
	cmd.Env = commandEnv()
	cmd.Stdin = stdin
	var stdout, stderr bytes.Buffer
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	err = cmd.Run()
	return stdout.Bytes(), stderr.Bytes(), err
}
