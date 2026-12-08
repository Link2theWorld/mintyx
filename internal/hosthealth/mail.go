package hosthealth

import (
	"fmt"
	"math"
	"strconv"
	"strings"
)

// AlertMail writes one message covering the changes of a check, oldest first, as Unsent holds
// them. server names this server in the subject and the first line, since the owner may run
// several. The panel has no server-side language setting, so the mail carries both languages,
// like the reachability alerts.
//
// The subject tells where things stand once every change is in, going by each item's latest
// change: a mail held back by a failure that carries an alert and then its recovery reads as
// recovered. Recoveries name what recovered rather than call the server fine, as an item alerted
// earlier may still be in danger.
func AlertMail(changes []Change, server string) (subject, body string) {
	latest := map[string]Change{}
	for _, c := range changes {
		latest[itemKey(c.Kind, c.Target)] = c
	}
	var diskDanger, memoryDanger, diskBack, memoryBack bool
	for _, c := range latest {
		switch {
		case c.Danger && c.Kind == KindDisk:
			diskDanger = true
		case c.Danger:
			memoryDanger = true
		case c.Kind == KindDisk:
			diskBack = true
		default:
			memoryBack = true
		}
	}
	switch {
	case diskDanger && memoryDanger:
		subject = fmt.Sprintf("Mintyx：%s 的磁盘和内存都快用完了 / %s: disk and memory running out", server, server)
	case diskDanger:
		subject = fmt.Sprintf("Mintyx：%s 的磁盘快满了 / %s: disk almost full", server, server)
	case memoryDanger:
		subject = fmt.Sprintf("Mintyx：%s 的内存快用完了 / %s: memory running out", server, server)
	case diskBack && memoryBack:
		subject = fmt.Sprintf("Mintyx：%s 的磁盘和内存都已恢复 / %s: disk and memory recovered", server, server)
	case diskBack:
		subject = fmt.Sprintf("Mintyx：%s 的磁盘已恢复 / %s: disk recovered", server, server)
	default:
		subject = fmt.Sprintf("Mintyx：%s 的内存已恢复 / %s: memory recovered", server, server)
	}

	var zh, en strings.Builder
	fmt.Fprintf(&zh, "服务器：%s\n", server)
	fmt.Fprintf(&en, "Server: %s\n", server)
	for _, c := range changes {
		free, total, pct := formatBytes(c.Free), formatBytes(c.Total), percent(c.Free, c.Total)
		// A recovery may only be down to a warning, which the overview still flags: say so.
		zhEnd, enEnd := "。", "."
		if !c.Danger && c.level() == Warn {
			zhEnd, enEnd = "，仍然偏少。", ", still low."
		}
		switch {
		case c.Kind == KindDisk && c.Danger:
			fmt.Fprintf(&zh, "- 磁盘 %s：只剩 %s（%s），共 %s。请尽快清理：journalctl --vacuum-size=200M 清理系统日志，apt-get clean 清理软件包缓存。\n", c.Target, free, pct, total)
			fmt.Fprintf(&en, "- Disk %s: only %s (%s) left of %s. Free some space soon: journalctl --vacuum-size=200M trims the system logs, apt-get clean empties the package cache.\n", c.Target, free, pct, total)
		case c.Kind == KindDisk:
			fmt.Fprintf(&zh, "- 磁盘 %s：已恢复，剩余 %s（%s），共 %s%s\n", c.Target, free, pct, total, zhEnd)
			fmt.Fprintf(&en, "- Disk %s: recovered, %s (%s) free of %s%s\n", c.Target, free, pct, total, enEnd)
		case c.Danger:
			fmt.Fprintf(&zh, "- 内存：可用内存只剩 %s（%s），共 %s。在面板的「应用」里装上 htop，看看是哪个进程占用；内存一直不够的话，可以给服务器加上交换分区（swap）。\n", free, pct, total)
			fmt.Fprintf(&en, "- Memory: only %s (%s) available of %s. Install htop under Apps in the panel to see which process uses it; if memory keeps running short, add swap to the server.\n", free, pct, total)
		default:
			fmt.Fprintf(&zh, "- 内存：已恢复，可用 %s（%s），共 %s%s\n", free, pct, total, zhEnd)
			fmt.Fprintf(&en, "- Memory: recovered, %s (%s) available of %s%s\n", free, pct, total, enEnd)
		}
	}
	body = zh.String() + "\n" + en.String() + "\n" +
		"这封邮件由你自己的 Mintyx 面板通过你填写的 SMTP 服务器发出。\n" +
		"Sent by your own Mintyx panel through the SMTP server you configured.\n"
	return subject, body
}

// formatBytes writes a size in binary units the way the panel's pages do: "812 MB", "1.5 GB".
func formatBytes(n uint64) string {
	units := []string{"B", "KB", "MB", "GB", "TB", "PB", "EB"}
	v, i := float64(n), 0
	for v >= 1024 && i < len(units)-1 {
		v /= 1024
		i++
	}
	if i == 0 {
		return strconv.FormatUint(n, 10) + " B"
	}
	digits := 2
	if v >= 100 {
		digits = 0
	} else if v >= 10 {
		digits = 1
	}
	s := strconv.FormatFloat(v, 'f', digits, 64)
	if strings.Contains(s, ".") {
		s = strings.TrimRight(strings.TrimRight(s, "0"), ".")
	}
	return s + " " + units[i]
}

// percent writes part's share of whole rounded down, so it never reads better than it is:
// "4%", or "0.4%" below one per cent.
func percent(part, whole uint64) string {
	if whole == 0 {
		return "0%"
	}
	p := float64(part) * 100 / float64(whole)
	if p < 1 {
		return strconv.FormatFloat(math.Floor(p*10)/10, 'f', -1, 64) + "%"
	}
	return strconv.FormatFloat(math.Floor(p), 'f', 0, 64) + "%"
}
