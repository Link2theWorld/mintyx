// Package plan holds what needs no system call, so its tests run on any host.
package plan

import "strings"

type Edition struct {
	Service, App string
}

var (
	Concord  = Edition{Service: "MyntraConcordHelper", App: "Myntra Concord.exe"}
	Standard = Edition{Service: "MyntraHelperService", App: "Myntra.exe"}
)

const (
	RemoveService = "uninstall"
	Release       = "--release-kill-switch"
)

type Helper struct {
	Program  string
	Ours     bool
	Complete bool
}

// A Helper serves only the app beside it.
func (h Helper) Dead() bool {
	return h.Program != "" && !h.Complete
}

func (h Helper) usedElsewhere() bool {
	return h.Complete && !h.Ours
}

func Program(command, service string) string {
	name := service + ".exe"
	for end := len(name); end <= len(command); end++ {
		if strings.EqualFold(command[end-len(name):end], name) {
			return strings.TrimPrefix(strings.TrimSpace(command[:end]), `"`)
		}
	}
	return ""
}

func Uninstall(concord, standard Helper) (commands []string, keeper string) {
	switch {
	case concord.usedElsewhere():
		return nil, concord.Program
	case standard.usedElsewhere():
		return []string{RemoveService}, standard.Program
	}
	return []string{RemoveService, Release}, ""
}
