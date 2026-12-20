package deploy

import (
	"context"
	"errors"
	"net/http"
	"path"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostcheck"
)

// ErrNotDeployed means there is no Mintyx panel on the server to act on.
var ErrNotDeployed = errors.New("this server has no Mintyx panel installed")

// ErrPanelStoreUnverified means the deployer could not identify the running panel's database.
var ErrPanelStoreUnverified = errors.New("could not verify the running panel's database; the password was not reset")

// ResetAdminPassword gives the panel's admin account a new password, through the panel program
// on the server, and returns the account name and that password. The server must run a panel
// build that has the reset-password command, which every deploy from this program puts there.
func (c *Client) ResetAdminPassword(ctx context.Context) (user, password string, err error) {
	return c.resetAdminPassword(ctx, DataDir, "")
}

// ResetRunningPanelAdminPassword resets only the database in use by the running service.
func (c *Client) ResetRunningPanelAdminPassword(ctx context.Context) (user, password string, err error) {
	info, err := c.discoverPanelInfo(ctx)
	if err != nil || !path.IsAbs(info.DataDir) {
		return "", "", ErrPanelStoreUnverified
	}
	// Match the path cleaning done by the panel's reset command.
	return c.resetAdminPassword(ctx, path.Clean(info.DataDir), "/proc")
}

func (c *Client) resetAdminPassword(ctx context.Context, dataDir, proc string) (user, password string, err error) {
	out, err := c.RunRoot(ctx, Script{Name: "reset-password", Body: resetPasswordBody, Vars: []Var{
		{"BIN", PanelBinaryPath}, {"DATA", dataDir}, {"PROC", proc},
	}})
	if err != nil {
		return "", "", err
	}
	v := out.Values()
	if v["problem"] == "not-installed" {
		return "", "", ErrNotDeployed
	}
	if v["problem"] == "unverified-store" {
		return "", "", ErrPanelStoreUnverified
	}
	if v["user"] == "" || v["password"] == "" {
		return "", "", errors.New("reset-password: the panel program did not print the new password")
	}
	return v["user"], v["password"], nil
}

// Deployed reports whether the panel on the server answers and already has its admin, which is
// when Deploy, given no admin password, leaves accounts and lines alone and reports
// AlreadyDeployed. A panel that does not answer, such as one whose service is stopped, counts as
// not deployed.
func (c *Client) Deployed(ctx context.Context) bool {
	ctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	addr, err := c.PanelAddress(ctx)
	if err != nil {
		return false
	}
	p := newPanelClient(addr, "", c.DialRemote)
	defer p.close()
	var session struct {
		NeedsSetup *bool `json:"needsSetup"`
	}
	return p.do(ctx, http.MethodGet, "/api/session", nil, &session) == nil && session.NeedsSetup != nil && !*session.NeedsSetup
}

// PasswordLogin reports whether the server's sshd accepts passwords, from `sshd -T` run as
// root. Anything that keeps sshd from answering yields hostcheck.Unknown.
func (c *Client) PasswordLogin(ctx context.Context) hostcheck.PasswordLogin {
	out, err := c.RunRoot(ctx, Script{Name: "sshd-settings", Body: sshdSettingsBody})
	if err != nil {
		return hostcheck.Unknown
	}
	return hostcheck.ParseSSHD(out.Stdout)
}
