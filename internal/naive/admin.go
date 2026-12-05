package naive

import (
	"bytes"
	"context"
	"fmt"
	"io"
	"net"
	"net/http"
	"strings"
	"time"
)

// reloadTimeout bounds one Reload: Caddy loads the certificates and provisions every module
// before it answers.
const reloadTimeout = 30 * time.Second

// Reload hands a running Caddy config over its admin socket. Caddy starts the new servers next
// to the old ones and only then stops those, so the ports never go unanswered: a REALITY line
// whose target is a Naive line keeps working through it. Certificate files are read again even
// when config is what Caddy already runs. If Caddy refuses config, it keeps the old one.
func Reload(ctx context.Context, socket string, config []byte) error {
	ctx, cancel := context.WithTimeout(ctx, reloadTimeout)
	defer cancel()
	client := &http.Client{Transport: &http.Transport{
		DialContext: func(ctx context.Context, _, _ string) (net.Conn, error) {
			return (&net.Dialer{}).DialContext(ctx, "unix", socket)
		},
		DisableKeepAlives: true,
	}}
	// The host is never dialled; Caddy's admin API checks it against its own list, which for a
	// unix socket is empty, and so takes any.
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, "http://caddy-admin/load", bytes.NewReader(config))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	// Without it Caddy skips a config equal to the running one, and with it the certificates
	// that were replaced on disk.
	req.Header.Set("Cache-Control", "must-revalidate")
	resp, err := client.Do(req)
	if err != nil {
		return fmt.Errorf("caddy admin: %w", err)
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 64<<10))
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("caddy admin: %s: %s", resp.Status, strings.TrimSpace(string(body)))
	}
	return nil
}
