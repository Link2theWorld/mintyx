package panel

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"os/exec"
	"strconv"
	"time"

	"github.com/coder/websocket"
	"github.com/creack/pty"

	"github.com/Link2theWorld/mintyx/internal/model"
)

const (
	terminalMinDimension = 8
	terminalMaxDimension = 500
	terminalWriteTimeout = 10 * time.Second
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

// terminal opens a shell in a PTY and carries it over one WebSocket. Binary
// frames are terminal bytes in both directions; a text frame of
// {"type":"resize","cols":N,"rows":N} resizes the PTY, and one of
// {"type":"exit","code":N} is the last frame before the process ends.
func (s *Server) terminal(w http.ResponseWriter, r *http.Request) {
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
		return
	}
	conn, err := websocket.Accept(w, r, nil)
	if err != nil {
		return
	}
	defer conn.CloseNow()

	commandLine := r.URL.Query().Get("command")
	name, args := terminalCommand(commandLine)
	cmd := exec.Command(name, args...)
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
