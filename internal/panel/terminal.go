package panel

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"os"
	"os/exec"
	"os/user"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/coder/websocket"
	"github.com/creack/pty"

	"github.com/Link2theWorld/mintyx/internal/model"
)

const (
	terminalMinDimension = 8
	terminalMaxDimension = 500
	terminalWriteTimeout = 10 * time.Second
	// terminalReadLimit bounds one frame of input; a large paste arrives as one frame, and the
	// library's own default of 32 KiB would end the shell instead.
	terminalReadLimit = 4 << 20
)

type terminalControl struct {
	Type string `json:"type"`
	Cols int    `json:"cols"`
	Rows int    `json:"rows"`
}

func terminalDimension(r *http.Request, name string, fallback int) int {
	n, err := strconv.Atoi(r.URL.Query().Get(name))
	if err != nil {
		return fallback
	}
	return min(max(n, terminalMinDimension), terminalMaxDimension)
}

// serviceOnlyEnv names what systemd tells the panel's service about itself, which means
// nothing to a shell someone opens.
var serviceOnlyEnv = []string{
	"INVOCATION_ID", "JOURNAL_STREAM", "SYSTEMD_EXEC_PID", "NOTIFY_SOCKET",
	"MEMORY_PRESSURE_WATCH", "MEMORY_PRESSURE_WRITE", "WATCHDOG_PID", "WATCHDOG_USEC",
	"LISTEN_PID", "LISTEN_FDS", "LISTEN_FDNAMES", "MAINPID", "MANAGERPID",
}

// terminalEnv makes the panel's environment fit for an interactive shell. A service starts
// without TERM, HOME or SHELL and in /, and full-screen programs such as htop refuse to run
// without TERM. The returned directory is the shell's home when it has one.
func terminalEnv(base []string, u *user.User, shell string) (env []string, dir string) {
	vars := map[string]string{}
	for _, kv := range base {
		k, v, ok := strings.Cut(kv, "=")
		if ok && k != "" && !slices.Contains(serviceOnlyEnv, k) {
			vars[k] = v
		}
	}
	fill := func(k, v string) {
		if vars[k] == "" && v != "" {
			vars[k] = v
		}
	}
	vars["TERM"] = "xterm-256color"
	vars["COLORTERM"] = "truecolor"
	if u != nil {
		fill("HOME", u.HomeDir)
		fill("USER", u.Username)
		fill("LOGNAME", u.Username)
	}
	fill("SHELL", shell)
	fill("LANG", "C.UTF-8")
	for k, v := range vars {
		env = append(env, k+"="+v)
	}
	slices.Sort(env)
	dir = "/"
	if info, err := os.Stat(vars["HOME"]); err == nil && info.IsDir() {
		dir = vars["HOME"]
	}
	return env, dir
}

func terminalCommand(command string) (string, []string) {
	shell := "/bin/bash"
	if _, err := exec.LookPath(shell); err != nil {
		shell = "/bin/sh"
	}
	if command == "" {
		return shell, []string{"-l"}
	}
	return shell, []string{"-lc", command}
}

// mayWrite answers 403 unless the caller may change things. The terminal and the app tunnel
// are reached with a GET, so the method alone would let a read-only sign-in through.
func (s *Server) mayWrite(w http.ResponseWriter, r *http.Request) bool {
	c := callerOf(r.Context())
	write := c != nil && c.scope != model.TokenRead
	if c != nil && c.token != nil {
		write = c.token.Scope == model.TokenWrite
	}
	if !write {
		if c != nil && c.token != nil {
			s.auditRefused(r, c.token, "read-only token")
		}
		writeErr(w, http.StatusForbidden, codeForbidden, "this sign-in may only read; sign in with a key that may write", "scope")
	}
	return write
}

// terminal opens a shell in a PTY and carries it over one WebSocket. Binary
// frames are terminal bytes in both directions; a text frame of
// {"type":"resize","cols":N,"rows":N} resizes the PTY, and one of
// {"type":"exit","code":N} is the last frame before the process ends.
func (s *Server) terminal(w http.ResponseWriter, r *http.Request) {
	if !s.mayWrite(w, r) {
		return
	}
	conn, err := websocket.Accept(w, r, nil)
	if err != nil {
		return
	}
	defer conn.CloseNow()
	conn.SetReadLimit(terminalReadLimit)

	commandLine := r.URL.Query().Get("command")
	name, args := terminalCommand(commandLine)
	cmd := exec.Command(name, args...)
	u, _ := user.Current()
	cmd.Env, cmd.Dir = terminalEnv(os.Environ(), u, name)
	ptyFile, err := pty.StartWithSize(cmd, &pty.Winsize{
		Cols: uint16(terminalDimension(r, "cols", 80)),
		Rows: uint16(terminalDimension(r, "rows", 24)),
	})
	if err != nil {
		_ = conn.Close(websocket.StatusInternalError, "terminal failed to start")
		return
	}
	defer ptyFile.Close()

	target := "shell"
	if commandLine != "" {
		target = "command"
	}
	s.audit(r, "terminal.open", target, "")

	ctx, cancel := context.WithCancel(r.Context())
	defer cancel()
	type message struct {
		typ websocket.MessageType
		buf []byte
		err error
	}
	input := make(chan message)
	output := make(chan message)
	exited := make(chan error, 1)
	stop := make(chan struct{})
	defer close(stop)

	go func() {
		for {
			typ, buf, err := conn.Read(ctx)
			select {
			case input <- message{typ: typ, buf: buf, err: err}:
			case <-stop:
				return
			}
			if err != nil {
				return
			}
		}
	}()
	go func() {
		buf := make([]byte, 32*1024)
		for {
			n, err := ptyFile.Read(buf)
			if n > 0 {
				chunk := append([]byte(nil), buf[:n]...)
				select {
				case output <- message{typ: websocket.MessageBinary, buf: chunk}:
				case <-stop:
					return
				}
			}
			if err != nil {
				select {
				case output <- message{err: err}:
				case <-stop:
				}
				return
			}
		}
	}()
	go func() { exited <- cmd.Wait() }()

	var exitErr error
	processDone := false
	outputDone := false
	var flush <-chan time.Time
	connectionOpen := true
	for connectionOpen && !(processDone && (outputDone || flush == nil)) {
		select {
		case <-ctx.Done():
			connectionOpen = false
		case msg := <-input:
			if msg.err != nil {
				connectionOpen = false
				break
			}
			if msg.typ == websocket.MessageBinary {
				if _, err := ptyFile.Write(msg.buf); err != nil {
					connectionOpen = false
				}
				continue
			}
			var control terminalControl
			if json.Unmarshal(msg.buf, &control) == nil && control.Type == "resize" {
				_ = pty.Setsize(ptyFile, &pty.Winsize{
					Cols: uint16(min(max(control.Cols, terminalMinDimension), terminalMaxDimension)),
					Rows: uint16(min(max(control.Rows, terminalMinDimension), terminalMaxDimension)),
				})
			}
		case msg := <-output:
			if msg.err != nil {
				outputDone = true
				output = nil
				continue
			}
			writeCtx, writeCancel := context.WithTimeout(context.Background(), terminalWriteTimeout)
			err := conn.Write(writeCtx, msg.typ, msg.buf)
			writeCancel()
			if err != nil {
				connectionOpen = false
			}
		case exitErr = <-exited:
			processDone = true
			exited = nil
			timer := time.NewTimer(200 * time.Millisecond)
			defer timer.Stop()
			flush = timer.C
		case <-flush:
			flush = nil
		}
	}
	if !processDone {
		_ = cmd.Process.Kill()
		select {
		case <-exited:
		case <-time.After(2 * time.Second):
		}
	}
	if connectionOpen && processDone {
		payload, _ := json.Marshal(map[string]any{"type": "exit", "code": exitCode(exitErr)})
		writeCtx, writeCancel := context.WithTimeout(context.Background(), terminalWriteTimeout)
		_ = conn.Write(writeCtx, websocket.MessageText, payload)
		writeCancel()
	}
	_ = conn.Close(websocket.StatusNormalClosure, "")
}

func exitCode(err error) int {
	if err == nil {
		return 0
	}
	var exit *exec.ExitError
	if errors.As(err, &exit) {
		return exit.ExitCode()
	}
	return -1
}
