package hostfiles

import (
	"bytes"
	"context"
	"os/exec"
	"strings"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

const maxCopyText = 2000

// runCopy leaves copying to cp, which also takes along links, holes, access lists and the rest.
func runCopy(ctx context.Context, from, to string) error {
	cmd := exec.CommandContext(ctx, "cp", "-a", "--", from, to)
	cmd.Env = []string{"PATH=/usr/sbin:/usr/bin:/sbin:/bin", "LC_ALL=C"}
	var out bytes.Buffer
	cmd.Stdout, cmd.Stderr = &out, &out
	err := cmd.Run()
	if err == nil {
		return nil
	}
	text := strings.TrimSpace(out.String())
	if strings.Contains(text, "No space left on device") || strings.Contains(text, "Disk quota exceeded") {
		return ErrSpace
	}
	if text == "" {
		text = err.Error()
	}
	if len(text) > maxCopyText {
		text = text[len(text)-maxCopyText:]
	}
	return &hostapps.ToolError{Command: "cp", Output: strings.ToValidUTF8(text, "")}
}
