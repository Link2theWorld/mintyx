package hostapps

import (
	"os"
	"path"
	"strconv"
	"strings"
)

// Account is a login of this host other than root, which may hold an AI agent of its own.
type Account struct {
	Name string
	UID  int
	GID  int
	Home string
}

// Regular accounts get uids from 1000 up, as Debian's and Ubuntu's adduser hands them out; 65534
// is nobody, whose home is a directory that must not exist.
const (
	firstUID  = 1000
	nobodyUID = 65534
)

var rootAccount = Account{Name: "root", Home: rootHome}

// readAccounts lists the regular accounts of /etc/passwd under root. Accounts served by NSS
// alone (LDAP, systemd-homed) are not listed: the agents' makers install into a local home.
func readAccounts(root string) []Account {
	data, err := os.ReadFile(path.Join(root, "/etc/passwd"))
	if err != nil {
		return nil
	}
	return parsePasswd(string(data))
}

func parsePasswd(text string) []Account {
	var out []Account
	for line := range strings.Lines(text) {
		f := strings.Split(strings.TrimRight(line, "\r\n"), ":")
		if len(f) < 7 {
			continue
		}
		uid, err1 := strconv.Atoi(f[2])
		gid, err2 := strconv.Atoi(f[3])
		home := path.Clean(f[5])
		if err1 != nil || err2 != nil || uid < firstUID || uid >= nobodyUID || !path.IsAbs(home) || home == "/" || !validAccountName(f[0]) {
			continue
		}
		out = append(out, Account{Name: f[0], UID: uid, GID: gid, Home: home})
	}
	return out
}

// validAccountName is what useradd accepts by default, which keeps names that runuser could
// take for an option, or that cannot sit in a URL path, out.
func validAccountName(name string) bool {
	if name == "" || len(name) > 32 || name[0] == '-' {
		return false
	}
	for _, c := range name {
		if !(c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '_' || c == '-' || c == '.') {
			return false
		}
	}
	return true
}

// asAccount is argv run as acct with an environment of its own. An account's program never runs
// as root: whoever can log in as that account can change it, and root running it would hand
// them root. Nor does it see root's HOME or the panel's environment.
func asAccount(acct Account, env []string, argv ...string) []string {
	cmd := []string{
		"runuser", "-u", acct.Name, "--", "env", "-i",
		"HOME=" + acct.Home, "USER=" + acct.Name, "LOGNAME=" + acct.Name,
		"PATH=" + acct.Home + "/.local/bin:" + commandPath,
		"LANG=C.UTF-8", "NO_COLOR=1",
	}
	cmd = append(cmd, env...)
	return append(cmd, argv...)
}
