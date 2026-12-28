package naive

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

// ConfigTestError carries Caddy's own output when `caddy validate` rejects a config.
type ConfigTestError struct {
	ExitErr string
	Output  string
}

func (e *ConfigTestError) Error() string {
	return fmt.Sprintf("caddy rejected the config (%s): %s", e.ExitErr, e.Output)
}

// RunArgs are the arguments, before the config path, that run Caddy on a JSON config file.
var RunArgs = []string{"run", "--config"}

// Env is the environment Caddy runs and validates with: the panel's own, with Caddy's
// directories pointed into dir so nothing lands in root's home.
func Env(dir string) []string {
	return append(os.Environ(),
		"XDG_CONFIG_HOME="+filepath.Join(dir, "config"),
		"XDG_DATA_HOME="+filepath.Join(dir, "data"))
}

// Validate runs `caddy validate` on config, which loads the certificates and provisions every
// module without listening, and returns a *ConfigTestError with Caddy's text if it is rejected.
func Validate(ctx context.Context, binPath, stateDir string, config []byte) error {
	dir, err := os.MkdirTemp("", "mintyx-caddy-test-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(dir)
	path := filepath.Join(dir, "caddy.json")
	if err := os.WriteFile(path, config, 0o600); err != nil {
		return err
	}
	cmd := exec.CommandContext(ctx, binPath, "validate", "--config", path)
	cmd.Env = Env(stateDir)
	out, err := cmd.CombinedOutput()
	if err == nil {
		return nil
	}
	var exitErr *exec.ExitError
	if errors.As(err, &exitErr) && ctx.Err() == nil {
		return &ConfigTestError{ExitErr: exitErr.Error(), Output: refusalText(out)}
	}
	return fmt.Errorf("run %s validate: %w", binPath, err)
}

// refusalText picks the reason out of Caddy's output: it logs JSON lines, most of them
// progress at info level, and the refusal at error level. Output that is not Caddy's JSON is
// kept as it is, last lines only.
func refusalText(out []byte) string {
	var reasons, plain []string
	for _, line := range strings.Split(strings.TrimSpace(string(out)), "\n") {
		line = strings.TrimSpace(line)
		var entry struct {
			Level string `json:"level"`
			Msg   string `json:"msg"`
			Error string `json:"error"`
		}
		if json.Unmarshal([]byte(line), &entry) != nil || entry.Level == "" {
			if line != "" {
				plain = append(plain, line)
			}
			continue
		}
		switch entry.Level {
		case "error", "fatal", "panic":
			reason := entry.Msg
			if entry.Error != "" {
				reason += ": " + entry.Error
			}
			reasons = append(reasons, reason)
		}
	}
	if len(reasons) > 0 {
		return strings.Join(reasons, "\n")
	}
	if len(plain) > 8 {
		plain = plain[len(plain)-8:]
	}
	return strings.Join(plain, "\n")
}

// Version runs `caddy version` and returns the version, e.g. "2.11.7".
func Version(ctx context.Context, binPath string) (string, error) {
	out, err := exec.CommandContext(ctx, binPath, "version").Output()
	if err != nil {
		return "", fmt.Errorf("run %s version: %w", binPath, err)
	}
	return ParseVersion(out)
}

// OwnBuild is in the version of a Caddy from build/caddy-naive that tells Xray how far away the
// visitors of Naive lines are, which only the Caddy they connect to can measure.
const OwnBuild = "-mintyx"

// TellsRTT reports whether the Caddy of this version tells Xray that.
func TellsRTT(version string) bool { return strings.Contains(version, OwnBuild) }

// ParseVersion reads the first field of `caddy version`, "v2.11.7 h1:...".
func ParseVersion(out []byte) (string, error) {
	first, _, _ := strings.Cut(strings.TrimSpace(string(out)), "\n")
	fields := strings.Fields(first)
	if len(fields) == 0 || !strings.HasPrefix(fields[0], "v") {
		return "", fmt.Errorf("unrecognised caddy version output %q", first)
	}
	return strings.TrimPrefix(fields[0], "v"), nil
}
