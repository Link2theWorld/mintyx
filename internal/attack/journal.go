package attack

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"runtime"
	"strconv"
	"strings"
	"time"
)

// ErrNoJournal means this host has no systemd journal to read sshd's messages from.
var ErrNoJournal = errors.New("attack: no systemd journal on this host")

// ErrJournalCursor means journalctl rejected the requested cursor.
var ErrJournalCursor = errors.New("attack: invalid journal cursor")

const (
	journalTimeout = 30 * time.Second
	maxJournalLine = 1 << 20
)

type journalRecord struct {
	Cursor string `json:"__CURSOR"`
	Micros string `json:"__REALTIME_TIMESTAMP"`
	// MESSAGE is a string, or an array of bytes when it is not valid UTF-8; those are skipped.
	Message json.RawMessage `json:"MESSAGE"`
}

// parseJournal reads `journalctl -o json` output, calling fn per message, and returns the last cursor seen.
// A line longer than maxJournalLine is skipped whole and reading goes on, so one oversized entry
// (any local process can log one under sshd's name) cannot keep the cursor from moving past it.
func parseJournal(r io.Reader, fn func(at time.Time, msg string)) (cursor string, err error) {
	br := bufio.NewReaderSize(r, 64<<10)
	var line []byte
	oversized := false
	for {
		chunk, rerr := br.ReadSlice('\n')
		if !oversized && len(line)+len(chunk) > maxJournalLine {
			oversized, line = true, line[:0]
		}
		if !oversized {
			line = append(line, chunk...)
		}
		if rerr == bufio.ErrBufferFull {
			continue
		}
		if !oversized {
			if c := parseJournalLine(line, fn); c != "" {
				cursor = c
			}
		}
		line, oversized = line[:0], false
		if rerr == io.EOF {
			return cursor, nil
		}
		if rerr != nil {
			return cursor, rerr
		}
	}
}

// parseJournalLine calls fn with the line's message, if it has one, and returns its cursor.
func parseJournalLine(line []byte, fn func(at time.Time, msg string)) (cursor string) {
	var rec journalRecord
	if len(line) == 0 || json.Unmarshal(line, &rec) != nil {
		return ""
	}
	var msg string
	if micros, err := strconv.ParseInt(rec.Micros, 10, 64); err == nil && json.Unmarshal(rec.Message, &msg) == nil {
		fn(time.UnixMicro(micros).UTC(), msg)
	}
	return rec.Cursor
}

// ReadSSHJournal feeds fn every sshd message logged after cursor, or within the last backlog when
// cursor is empty, and returns the cursor to continue from (the one given when nothing was new).
func ReadSSHJournal(ctx context.Context, cursor string, backlog time.Duration, fn func(at time.Time, msg string)) (string, error) {
	if runtime.GOOS != "linux" {
		return cursor, ErrNoJournal
	}
	bin, err := exec.LookPath("journalctl")
	if err != nil {
		return cursor, ErrNoJournal
	}
	// OpenSSH 9.8 moved the per-connection messages from sshd to sshd-session.
	args := []string{"--no-pager", "--quiet", "-o", "json", "--output-fields=MESSAGE", "-t", "sshd", "-t", "sshd-session"}
	if cursor != "" {
		args = append(args, "--after-cursor="+cursor)
	} else {
		args = append(args, fmt.Sprintf("--since=-%ds", int(backlog.Seconds())))
	}
	ctx, cancel := context.WithTimeout(ctx, journalTimeout)
	defer cancel()
	cmd := exec.CommandContext(ctx, bin, args...)
	cmd.Env = append(os.Environ(), "LC_ALL=C")
	var stderr strings.Builder
	cmd.Stderr = &stderr
	out, err := cmd.StdoutPipe()
	if err != nil {
		return cursor, err
	}
	if err := cmd.Start(); err != nil {
		return cursor, err
	}
	next, parseErr := parseJournal(out, fn)
	if next == "" {
		next = cursor
	}
	if err := cmd.Wait(); err != nil {
		detail := strings.TrimSpace(stderr.String())
		if cursor != "" && ctx.Err() == nil && rejectedCursor(detail) {
			err = errors.Join(err, ErrJournalCursor)
			next = cursor
		}
		return next, fmt.Errorf("attack: journalctl: %w: %s", err, detail)
	}
	return next, parseErr
}

func rejectedCursor(stderr string) bool {
	for _, line := range strings.Split(stderr, "\n") {
		reason, ok := strings.CutPrefix(line, "Failed to seek to cursor: ")
		if !ok {
			continue
		}
		switch reason {
		case "Invalid argument", "No such file or directory", "Stale file handle":
			return true
		}
	}
	return false
}
