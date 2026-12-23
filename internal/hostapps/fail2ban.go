package hostapps

import (
	"bufio"
	"bytes"
	"compress/gzip"
	"context"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net/netip"
	"os"
	"path"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Fail2ban is fail2ban's sshd jail as it is now, the one jail the panel looks after: SPEC section 7.
type Fail2ban struct {
	Installed bool
	// Running says that fail2ban runs with its sshd jail on. Nothing below is known without.
	Running bool
	// The totals count from when the jail last started.
	BannedNow, BannedTotal int
	FailedNow, FailedTotal int
	Addresses              []BannedAddress
	// Days are the last 14 of the server's days, oldest first, those without a ban included.
	Days     []BanDay
	Settings Fail2banSettings
}

// BannedAddress has no Since when fail2ban does not say, and no Until when the ban never ends.
type BannedAddress struct {
	IP           string
	Since, Until time.Time
}

type BanDay struct {
	Date string // 2006-01-02
	Bans int
}

// Fail2banSettings are the ones in force, wherever they were set.
type Fail2banSettings struct {
	MaxRetry    int
	FindTimeSec int64
	BanTimeSec  int64 // -1 for bans that never end
	Ignore      []string
	Port        string // as iptables' multiport takes it: "22", "22,2222", "2000:2100"
	// Editable says whether the file the panel wrote at the install is still one it can edit.
	Editable bool
}

const (
	fail2banID = "fail2ban"
	jailFile   = "/etc/fail2ban/jail.d/mintyx.local"
	// jailMark opens the file the install writes; without it the file is someone else's.
	jailMark       = "# Written by Mintyx when it installed fail2ban."
	maxJailFile    = 64 << 10
	fail2banPrompt = "fail2ban> "
	fail2banWait   = 30 * time.Second
	banDays        = 14
	maxRetries     = 1000
	maxBanSpan     = 10 * 365 * 24 * 60 * 60
	maxIgnore      = 100
	maxJailPorts   = 15 // iptables' multiport takes no more
)

var (
	bannedCount = regexp.MustCompile(`Currently banned:\s*(\d+)`)
	bannedTotal = regexp.MustCompile(`Total banned:\s*(\d+)`)
	failedCount = regexp.MustCompile(`Currently failed:\s*(\d+)`)
	failedTotal = regexp.MustCompile(`Total failed:\s*(\d+)`)
	bannedList  = regexp.MustCompile(`Banned IP list:[ \t]*(.*)`)
	// "203.0.113.7 \t2026-12-23 07:33:55 + 600 = 2026-12-23 07:43:55"
	bannedLine  = regexp.MustCompile(`^(\S+)\s+(\S+ \S+) \+ (-?\d+) = (\S+ \S+)$`)
	jailAction  = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9._-]*$`)
	jailPorts   = regexp.MustCompile(`^[a-z0-9-]+(?:[:,][a-z0-9-]+)*$`)
	jailSection = regexp.MustCompile(`^\[([^\]]+)\]`)
	jailOption  = regexp.MustCompile(`^([^\s:=][^:=]*?)\s*[:=]\s*`)
	// A value ends at a semicolon with a space before it.
	jailComment = regexp.MustCompile(`\s;.*$`)
	// rotatedLog is what logrotate puts behind a log's name.
	rotatedLog = regexp.MustCompile(`^(?:[.-]\d+)?(?:\.gz)?$`)
)

// fail2banMu keeps two changes of the settings file apart.
var fail2banMu sync.Mutex

// Fail2ban reports the sshd jail.
func (m *Manager) Fail2ban(ctx context.Context) (Fail2ban, error) {
	f, target, err := m.jail(ctx)
	if err == nil && f.Running {
		f.Days = m.bansByDay(ctx, target)
	}
	return f, err
}

// jail is Fail2ban without the days, and where fail2ban logs.
func (m *Manager) jail(ctx context.Context) (f Fail2ban, logTarget string, err error) {
	if m.Unsupported() != "" {
		return f, "", ErrUnsupported
	}
	st, _ := m.Get(ctx, fail2banID)
	f.Installed = st.Installed
	if !st.Installed || st.Service != ServiceRunning {
		return f, "", nil
	}
	a, err := m.askFail2ban(ctx, "status sshd", "get sshd banip --with-time", "get sshd maxretry",
		"get sshd findtime", "get sshd bantime", "get sshd ignoreip", "get sshd actions", "get logtarget")
	if err != nil {
		return f, "", err
	}
	// No status: fail2ban is still starting, or its sshd jail is off.
	if f.Running = strings.HasPrefix(a[0], "Status for the jail"); !f.Running {
		return f, "", nil
	}
	f.BannedNow, f.BannedTotal = countIn(bannedCount, a[0]), countIn(bannedTotal, a[0])
	f.FailedNow, f.FailedTotal = countIn(failedCount, a[0]), countIn(failedTotal, a[0])
	f.Addresses = readBanned(a[1], a[0])

	s := &f.Settings
	var e1, e2, e3 error
	s.MaxRetry, e1 = strconv.Atoi(a[2])
	s.FindTimeSec, e2 = strconv.ParseInt(a[3], 10, 64)
	s.BanTimeSec, e3 = strconv.ParseInt(a[4], 10, 64)
	if err := errors.Join(e1, e2, e3); err != nil {
		return f, "", fmt.Errorf("hostapps: read fail2ban's settings: %w", err)
	}
	s.Ignore = treeItems(a[5])
	if s.Port, err = m.jailPort(ctx, a[6]); err != nil {
		return f, "", err
	}
	if text, _, err := m.readJailFile(); err == nil {
		_, s.Editable = parseJail(text)
	}
	if items := treeItems(a[7]); len(items) > 0 {
		logTarget = items[0]
	}
	return f, logTarget, nil
}

// askFail2ban puts questions to the running fail2ban. One client takes them all: it is a Python
// program, and starting it for each would take a small server seconds. The questions are literals
// and names fail2ban gave; what a question failed with goes to stderr and leaves its answer empty.
func (m *Manager) askFail2ban(ctx context.Context, questions ...string) ([]string, error) {
	ctx, cancel := context.WithTimeout(ctx, fail2banWait)
	defer cancel()
	out, err := m.tool(ctx, strings.NewReader(strings.Join(questions, "\n")+"\nexit\n"), "fail2ban-client", "-i")
	if err != nil {
		return nil, err
	}
	answers := make([]string, len(questions))
	parts := strings.Split(string(out), fail2banPrompt)
	for i := range answers {
		if i+1 < len(parts) {
			answers[i] = strings.TrimSpace(parts[i+1])
		}
	}
	return answers, nil
}

func countIn(re *regexp.Regexp, text string) int {
	if sub := re.FindStringSubmatch(text); sub != nil {
		n, _ := strconv.Atoi(sub[1])
		return n
	}
	return 0
}

// treeItems reads the list fail2ban draws as "|- a" and "`- b".
func treeItems(text string) []string {
	items := []string{}
	for line := range strings.Lines(text) {
		line = strings.TrimSpace(line)
		if item, ok := strings.CutPrefix(line, "|- "); ok {
			items = append(items, item)
		} else if item, ok := strings.CutPrefix(line, "`- "); ok {
			items = append(items, item)
		}
	}
	return items
}

// readBanned reads `banip --with-time`, whose times are in the server's zone, and falls back on
// the list in the jail's status for a fail2ban before 0.11, which does not have it.
func readBanned(withTime, status string) []BannedAddress {
	out := []BannedAddress{}
	for line := range strings.Lines(withTime) {
		sub := bannedLine.FindStringSubmatch(strings.TrimSpace(line))
		if sub == nil {
			continue
		}
		b := BannedAddress{IP: sub[1]}
		b.Since, _ = time.ParseInLocation(time.DateTime, sub[2], time.Local)
		if sub[3] != "-1" {
			b.Until, _ = time.ParseInLocation(time.DateTime, sub[4], time.Local)
		}
		out = append(out, b)
	}
	if len(out) > 0 {
		return out
	}
	if sub := bannedList.FindStringSubmatch(status); sub != nil {
		for _, ip := range strings.Fields(sub[1]) {
			out = append(out, BannedAddress{IP: ip})
		}
	}
	return out
}

// jailPort asks the jail's actions which port they shut; "" when none is about a port.
func (m *Manager) jailPort(ctx context.Context, actions string) (string, error) {
	// "The jail sshd has the following actions:\niptables-multiport, sendmail"
	_, list, _ := strings.Cut(actions, "\n")
	var questions []string
	for name := range strings.SplitSeq(list, ",") {
		if name = strings.TrimSpace(name); jailAction.MatchString(name) {
			questions = append(questions, "get sshd action "+name+" port")
		}
	}
	if len(questions) == 0 {
		return "", nil
	}
	answers, err := m.askFail2ban(ctx, questions...)
	if err != nil {
		return "", err
	}
	for _, a := range answers {
		if p := normalPorts(a); jailPorts.MatchString(p) {
			return p, nil
		}
	}
	return "", nil
}

// normalPorts drops the spaces from a list of ports and writes ssh, fail2ban's default, as 22.
func normalPorts(list string) string {
	ports := strings.Split(list, ",")
	for i, p := range ports {
		if ports[i] = strings.TrimSpace(p); ports[i] == "ssh" {
			ports[i] = "22"
		}
	}
	return strings.Join(ports, ",")
}

// bansByDay counts the bans in fail2ban's log, which logrotate keeps for weeks; its database
// forgets a ban after a day. Bans put back after a restart are "Restore Ban" and not counted.
func (m *Manager) bansByDay(ctx context.Context, target string) []BanDay {
	today := m.now().Local()
	days := make([]BanDay, banDays)
	at := map[string]int{}
	for i := range days {
		days[i].Date = today.AddDate(0, 0, i-banDays+1).Format(time.DateOnly)
		at[days[i].Date] = i
	}
	count := func(r io.Reader) {
		sc := bufio.NewScanner(r)
		sc.Buffer(nil, 1<<20)
		for sc.Scan() {
			line := sc.Bytes()
			if len(line) > len(time.DateOnly) && bytes.Contains(line, []byte("[sshd] Ban ")) {
				if i, ok := at[string(line[:len(time.DateOnly)])]; ok {
					days[i].Bans++
				}
			}
		}
	}
	if !path.IsAbs(target) {
		// SYSTEMD-JOURNAL, SYSLOG or STDOUT: the journal has it. Its short-iso lines start with
		// the date too.
		out, err := m.tool(ctx, nil, "journalctl", "-u", "fail2ban.service", "--since="+days[0].Date, "-n", "50000", "-o", "short-iso", "--no-pager", "-q")
		if err == nil {
			count(bytes.NewReader(out))
		}
		return days
	}
	dir := path.Join(m.fsRoot, path.Dir(target))
	entries, _ := os.ReadDir(dir)
	for _, e := range entries {
		suffix, ok := strings.CutPrefix(e.Name(), path.Base(target))
		if !ok || !rotatedLog.MatchString(suffix) {
			continue
		}
		fi, err := e.Info()
		if err != nil || !fi.Mode().IsRegular() || fi.ModTime().Before(today.AddDate(0, 0, -banDays)) {
			continue
		}
		countLog(path.Join(dir, e.Name()), count)
	}
	return days
}

func countLog(name string, count func(io.Reader)) {
	f, err := os.Open(name)
	if err != nil {
		return
	}
	defer f.Close()
	if !strings.HasSuffix(name, ".gz") {
		count(f)
		return
	}
	if z, err := gzip.NewReader(f); err == nil {
		count(z)
	}
}

// Unban lets ip, or a banned range, in again. One not banned any more is not an error.
func (m *Manager) Unban(ctx context.Context, ip string) error {
	ip, ok := normalAddress(ip)
	if !ok {
		return &InvalidError{"ip", "an IP address"}
	}
	if m.Unsupported() != "" {
		return ErrUnsupported
	}
	if st, _ := m.Get(ctx, fail2banID); !st.Installed || st.Service != ServiceRunning {
		return ErrState
	}
	ctx, cancel := context.WithTimeout(ctx, fail2banWait)
	defer cancel()
	_, err := m.tool(ctx, nil, "fail2ban-client", "set", "sshd", "unbanip", ip)
	return err
}

// normalAddress writes an IP address or CIDR range the way fail2ban lists it.
func normalAddress(s string) (string, bool) {
	s = strings.TrimSpace(s)
	if p, err := netip.ParsePrefix(s); err == nil {
		if !p.IsSingleIP() {
			return p.Masked().String(), true
		}
		return p.Addr().String(), true
	}
	a, err := netip.ParseAddr(s)
	if err != nil || a.Zone() != "" {
		return "", false
	}
	return a.Unmap().String(), true
}

// SetFail2ban puts the settings that differ from those in force into the file the panel wrote at
// the install and starts the jail with them. If fail2ban refuses them, the file goes back and the
// jail starts as it was. It answers with what changed, by the names the API has for them.
func (m *Manager) SetFail2ban(ctx context.Context, want Fail2banSettings) (changed []string, err error) {
	fail2banMu.Lock()
	defer fail2banMu.Unlock()
	now, _, err := m.jail(ctx)
	if err != nil {
		return nil, err
	}
	if !now.Running || !now.Settings.Editable {
		return nil, ErrState
	}
	changed, options, err := jailChanges(now.Settings, want)
	if err != nil || len(options) == 0 {
		return nil, err
	}
	old, fi, err := m.readJailFile()
	if err != nil {
		return nil, err
	}
	j, ok := parseJail(old)
	if !ok {
		return nil, ErrState
	}
	// From here a caller who goes away must not leave the change half made.
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 2*fail2banWait)
	defer cancel()
	if err := m.writeJailFile(j.with(options), fi); err != nil {
		return nil, err
	}
	restarted := m.now()
	if err := m.restartJail(ctx); err != nil {
		if werr := m.writeJailFile(old, fi); werr != nil {
			return nil, errors.Join(err, werr)
		}
		return nil, errors.Join(err, m.restartJail(ctx))
	}
	m.dropRevived(ctx, now.Addresses, restarted)
	return changed, nil
}

// dropRevived lets in again whom the restart of the jail banned anew. fail2ban puts the bans of
// the last day back as if they had been made with the ban time of now: made longer, that revives
// bans that were over, and the admin's own among them would shut the admin out of SSH.
func (m *Manager) dropRevived(ctx context.Context, before []BannedAddress, restarted time.Time) {
	var now []BannedAddress
	// It starts on them a moment after the jail is up, and takes them one by one.
	for polls, same := 0, 0; polls < 50 && same < 4; polls++ {
		time.Sleep(300 * time.Millisecond)
		a, err := m.askFail2ban(ctx, "status sshd", "get sshd banip --with-time")
		if err != nil {
			return
		}
		last := len(now)
		if now = readBanned(a[1], a[0]); len(now) == last {
			same++
		} else {
			same = 0
		}
	}
	args := []string{"set", "sshd", "unbanip"}
	for _, b := range now {
		was := slices.ContainsFunc(before, func(o BannedAddress) bool { return o.IP == b.IP })
		if ip, ok := normalAddress(b.IP); ok && !was && !b.Since.IsZero() && b.Since.Before(restarted) {
			args = append(args, ip)
		}
	}
	if len(args) > 3 {
		// One that stays is on the list the caller gets next.
		_, _ = m.tool(ctx, nil, "fail2ban-client", args...)
	}
}

// restartJail makes fail2ban read the settings again. A plain reload is not enough: it takes a
// new port but leaves the firewall rule on the old one, and an action named anew is dropped,
// which leaves a jail that bans nobody (seen with 1.1.0).
func (m *Manager) restartJail(ctx context.Context) error {
	ctx, cancel := context.WithTimeout(ctx, fail2banWait)
	defer cancel()
	_, err := m.tool(ctx, nil, "fail2ban-client", "reload", "--restart", "sshd")
	return err
}

type jailSetting struct{ key, value string }

// jailChanges is what has to be written for want to be in force. A setting that stays is not
// checked, so one the panel would refuse, set by hand, does not keep the others from changing.
func jailChanges(now, want Fail2banSettings) (names []string, options []jailSetting, err error) {
	set := func(name, key, value string) {
		names = append(names, name)
		options = append(options, jailSetting{key, value})
	}
	if want.MaxRetry != now.MaxRetry {
		if want.MaxRetry < 1 || want.MaxRetry > maxRetries {
			return nil, nil, &InvalidError{"maxRetry", "between 1 and 1000"}
		}
		set("maxRetry", "maxretry", strconv.Itoa(want.MaxRetry))
	}
	if want.FindTimeSec != now.FindTimeSec {
		if want.FindTimeSec < 1 || want.FindTimeSec > maxBanSpan {
			return nil, nil, &InvalidError{"findTimeSec", "between a second and ten years"}
		}
		set("findTimeSec", "findtime", strconv.FormatInt(want.FindTimeSec, 10))
	}
	if want.BanTimeSec != now.BanTimeSec {
		if want.BanTimeSec != -1 && (want.BanTimeSec < 1 || want.BanTimeSec > maxBanSpan) {
			return nil, nil, &InvalidError{"banTimeSec", "between a second and ten years, or -1 for ever"}
		}
		set("banTimeSec", "bantime", strconv.FormatInt(want.BanTimeSec, 10))
	}
	ignore, same := []string{}, len(want.Ignore) == len(now.Ignore)
	for _, s := range want.Ignore {
		a, ok := normalAddress(s)
		switch {
		case slices.Contains(now.Ignore, strings.TrimSpace(s)):
			// fail2ban also takes host names, which someone may have put there.
			a = strings.TrimSpace(s)
		case !ok:
			return nil, nil, &InvalidError{"ignore", "IP addresses or CIDR ranges"}
		}
		same = same && slices.Contains(now.Ignore, a)
		if !slices.Contains(ignore, a) {
			ignore = append(ignore, a)
		}
	}
	if len(ignore) > maxIgnore {
		return nil, nil, &InvalidError{"ignore", "at most 100 addresses"}
	}
	if !same || len(ignore) != len(now.Ignore) {
		set("ignore", "ignoreip", strings.Join(ignore, " "))
	}
	if port := normalPorts(want.Port); port != now.Port {
		if !validPorts(port) {
			return nil, nil, &InvalidError{"port", "ports or ranges such as 22,2222 or 2000:2100, at most 15"}
		}
		set("port", "port", port)
	}
	return names, options, nil
}

// validPorts is strict: fail2ban takes any text, and the first ban would then fail.
func validPorts(list string) bool {
	n := 0
	for item := range strings.SplitSeq(list, ",") {
		last := 0
		ends := strings.Split(item, ":")
		if len(ends) > 2 {
			return false
		}
		for _, end := range ends {
			p, err := strconv.ParseUint(end, 10, 16)
			if err != nil || int(p) <= last {
				return false
			}
			last = int(p)
			n++
		}
	}
	return n <= maxJailPorts
}

func (m *Manager) readJailFile() (string, fs.FileInfo, error) {
	name := path.Join(m.fsRoot, jailFile)
	fi, err := os.Lstat(name)
	if err != nil {
		return "", nil, err
	}
	if !fi.Mode().IsRegular() || fi.Size() > maxJailFile {
		return "", nil, ErrState
	}
	data, err := os.ReadFile(name)
	return string(data), fi, err
}

// writeJailFile replaces the file whole, as fi had it owned and readable.
func (m *Manager) writeJailFile(text string, fi fs.FileInfo) error {
	name := path.Join(m.fsRoot, jailFile)
	f, err := os.CreateTemp(path.Dir(name), "."+path.Base(name)+".*")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	_, err = f.WriteString(text)
	if uid, gid, ok := fileOwner(fi); ok && err == nil {
		err = f.Chown(uid, gid)
	}
	if err == nil {
		err = f.Chmod(fi.Mode().Perm())
	}
	if err == nil {
		err = f.Sync()
	}
	if cerr := f.Close(); err == nil {
		err = cerr
	}
	if err != nil {
		return err
	}
	return os.Rename(f.Name(), name)
}

// jailText is the settings file by lines, and where the options of its [sshd] section are.
type jailText struct {
	lines   []string
	options map[string]jailLines
	end     int // the line after the section's last one that is not blank
}

// jailLines is an option's own line and those that carry its value on.
type jailLines struct {
	first int
	more  []int
}

// parseJail reads the file as fail2ban's parser does. ok is false for one the panel did not
// write, or that has been changed into something it would rather not edit.
func parseJail(text string) (j jailText, ok bool) {
	if !strings.HasPrefix(text, jailMark) || strings.ContainsAny(text, "\r\x00") {
		return j, false
	}
	j.lines = strings.Split(strings.TrimSuffix(text, "\n"), "\n")
	j.options = map[string]jailLines{}
	section, key, found := "", "", false
	for i, line := range j.lines {
		t := strings.TrimSpace(line)
		if t == "" {
			continue
		}
		inside := section == "sshd"
		switch {
		case t[0] == '#' || t[0] == ';':
		case line[0] == ' ' || line[0] == '\t':
			if key == "" {
				return j, false
			}
			if inside {
				o := j.options[key]
				o.more = append(o.more, i)
				j.options[key] = o
			}
		case line[0] == '[':
			sub := jailSection.FindStringSubmatch(line)
			if sub == nil || (sub[1] == "sshd" && found) {
				return j, false
			}
			section, key = sub[1], ""
			inside = section == "sshd"
			found = found || inside
		default:
			sub := jailOption.FindStringSubmatch(line)
			if sub == nil || section == "" {
				return j, false
			}
			key = strings.ToLower(sub[1])
			if inside {
				if _, twice := j.options[key]; twice {
					return j, false
				}
				j.options[key] = jailLines{first: i}
			}
		}
		if inside {
			j.end = i + 1
		}
	}
	return j, found
}

// with is the text with options set in [sshd] and every other line as it was.
func (j jailText) with(options []jailSetting) string {
	lines := slices.Clone(j.lines)
	var drop []int
	var added []string
	for _, o := range options {
		at, ok := j.options[o.key]
		if !ok {
			added = append(added, strings.TrimRight(o.key+" = "+o.value, " "))
			continue
		}
		line := lines[at.first]
		head := jailOption.FindString(line)
		comment := jailComment.FindString(line[len(head):])
		if strings.TrimSpace(head) == head {
			head += " "
		}
		lines[at.first] = strings.TrimRight(head+o.value, " ") + comment
		drop = append(drop, at.more...)
	}
	var out []string
	for i, line := range lines {
		if i == j.end {
			out = append(out, added...)
			added = nil
		}
		if !slices.Contains(drop, i) {
			out = append(out, line)
		}
	}
	return strings.Join(append(out, added...), "\n") + "\n"
}
