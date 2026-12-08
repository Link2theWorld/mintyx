package hosthealth

import (
	"fmt"
	"math"
	"strconv"
	"strings"
)

// AlertMail writes one message covering every change of a check. server names this server in the
// subject and the first line, since the owner may run several. The panel has no server-side
// language setting, so the mail carries both languages, like the reachability alerts.
func AlertMail(changes []Change, server string) (subject, body string) {
	var disk, memory bool
	for _, c := range changes {
		if c.Danger {
			disk = disk || c.Kind == KindDisk
			memory = memory || c.Kind == KindMemory
		}
	}
	switch {
	case disk && memory:
		subject = fmt.Sprintf("Mintyx：%s 的磁盘和内存都快用完了 / %s: disk and memory running out", server, server)
	case disk:
		subject = fmt.Sprintf("Mintyx：%s 的磁盘快满了 / %s: disk almost full", server, server)
	case memory:
		subject = fmt.Sprintf("Mintyx：%s 的内存快用完了 / %s: memory running out", server, server)
	default:
		subject = fmt.Sprintf("Mintyx：%s 已恢复正常 / %s: back to normal", server, server)
	}

	var zh, en strings.Builder
	fmt.Fprintf(&zh, "服务器：%s\n", server)
	fmt.Fprintf(&en, "Server: %s\n", server)
	for _, c := range changes {
		free, total, pct := formatBytes(c.Free), formatBytes(c.Total), percent(c.Free, c.Total)
		switch {
		case c.Kind == KindDisk && c.Danger:
			fmt.Fprintf(&zh, "- 磁盘 %s：只剩 %s（%s），共 %s。请尽快清理：journalctl --vacuum-size=200M 清理系统日志，apt-get clean 清理软件包缓存。\n", c.Target, free, pct, total)
			fmt.Fprintf(&en, "- Disk %s: only %s (%s) left of %s. Free some space soon: journalctl --vacuum-size=200M trims the system logs, apt-get clean empties the package cache.\n", c.Target, free, pct, total)
		case c.Kind == KindDisk:
			fmt.Fprintf(&zh, "- 磁盘 %s：已恢复，剩余 %s（%s），共 %s。\n", c.Target, free, pct, total)
			fmt.Fprintf(&en, "- Disk %s: recovered, %s (%s) free of %s.\n", c.Target, free, pct, total)
		case c.Danger:
			fmt.Fprintf(&zh, "- 内存：可用内存只剩 %s（%s），共 %s。在面板的「应用」里装上 htop，看看是哪个进程占用；内存一直不够的话，可以给服务器加上交换分区（swap）。\n", free, pct, total)
			fmt.Fprintf(&en, "- Memory: only %s (%s) available of %s. Install htop under Apps in the panel to see which process uses it; if memory keeps running short, add swap to the server.\n", free, pct, total)
		default:
			fmt.Fprintf(&zh, "- 内存：已恢复，可用 %s（%s），共 %s。\n", free, pct, total)
			fmt.Fprintf(&en, "- Memory: recovered, %s (%s) available of %s.\n", free, pct, total)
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
