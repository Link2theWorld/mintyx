package attack

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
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

func TestParseJournalSkipsOversizedLines(t *testing.T) {
	rec := func(cursor, msg string) string {
		return fmt.Sprintf(`{"__CURSOR":%q,"__REALTIME_TIMESTAMP":"1700000000000000","MESSAGE":%q}`, cursor, msg) + "\n"
	}
	long := strings.Repeat("y", maxJournalLine-200)
	huge := rec("huge", strings.Repeat("x", maxJournalLine))
	for _, tc := range []struct {
		name, in, cursor string
		msgs             []string
	}{
		{"oversized line in the middle", rec("a", "one") + huge + rec("b", "two"), "b", []string{"one", "two"}},
		{"oversized line last", rec("a", "one") + huge, "a", []string{"one"}},
		{"oversized line unterminated", rec("a", "one") + strings.TrimSuffix(huge, "\n"), "a", []string{"one"}},
		{"long line within the limit", rec("a", long) + rec("b", "two"), "b", []string{long, "two"}},
		{"last line unterminated", rec("a", "one") + strings.TrimSuffix(rec("b", "two"), "\n"), "b", []string{"one", "two"}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			var got []string
			cursor, err := parseJournal(strings.NewReader(tc.in), func(_ time.Time, msg string) { got = append(got, msg) })
			if err != nil || cursor != tc.cursor || !slices.Equal(got, tc.msgs) {
				t.Fatalf("cursor = %q, error = %v, %d messages; want cursor %q and %d messages", cursor, err, len(got), tc.cursor, len(tc.msgs))
			}
		})
	}
}
