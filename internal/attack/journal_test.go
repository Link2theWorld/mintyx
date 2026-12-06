package attack

import (
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"testing"
	"time"
)

func TestReadSSHJournalDistinguishesRejectedCursor(t *testing.T) {
	if runtime.GOOS != "linux" {
		t.Skip("journalctl is used on Linux only")
	}
	for _, tc := range []struct {
		name, cursor, stderr string
		rejected             bool
	}{
		{"invalid cursor", "cursor", "Failed to seek to cursor: Invalid argument", true},
		{"expired cursor", "cursor", "Failed to seek to cursor: Stale file handle", true},
		{"seek I/O failure", "cursor", "Failed to seek to cursor: Input/output error", false},
		{"unrelated failure", "cursor", "Failed to open journal: No such file or directory", false},
		{"no cursor requested", "", "Failed to seek to cursor: Invalid argument", false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			dir := t.TempDir()
			t.Setenv("PATH", dir)
			t.Setenv("MINTYX_TEST_JOURNAL_ERROR", tc.stderr)
			script := "#!/bin/sh\nprintf '%s\\n' \"$MINTYX_TEST_JOURNAL_ERROR\" >&2\nexit 1\n"
			if err := os.WriteFile(filepath.Join(dir, "journalctl"), []byte(script), 0700); err != nil {
				t.Fatal(err)
			}
			next, err := ReadSSHJournal(t.Context(), tc.cursor, time.Minute, func(time.Time, string) {
				t.Error("failed command emitted a message")
			})
			if err == nil || errors.Is(err, ErrJournalCursor) != tc.rejected || next != tc.cursor {
				t.Fatalf("next = %q, error = %v, want cursor %q and rejected=%t", next, err, tc.cursor, tc.rejected)
			}
		})
	}
}
