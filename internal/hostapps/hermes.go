package hostapps

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"gopkg.in/yaml.v3"
)

// HermesID is Hermes Agent's catalog id. Of the AI agents it is the one whose gateways, pause,
// model and persona the panel looks after: SPEC section 7.
const HermesID = "hermes-agent"

// Hermes is a Hermes Agent found on this host: root's, which the panel may have installed, or one
// another account installed into its own home.
type Hermes struct {
	Account string
	// Home is the agent's HERMES_HOME, the .hermes directory of the account's home.
	Home        string
	Version     string
	Model       string
	Provider    string
	Paused      bool
	PauseReason string
	PausedAt    time.Time
	// Soul says whether the persona file, SOUL.md, is there.
	Soul     bool
	Gateways []Gateway
}

// Gateway is a system service that runs a Hermes Agent's messaging gateway.
type Gateway struct {
	Unit        string
	Description string
	Status      string // ServiceRunning, ServiceStopped or ServiceFailed
	Enabled     bool
	// Since is when it last started, zero unless it runs or systemd cannot say.
	Since time.Time
}

var (
	ErrUnknownAgent   = errors.New("hostapps: no such Hermes Agent")
	ErrUnknownGateway = errors.New("hostapps: no such gateway")
	errTooLarge       = errors.New("hostapps: file too large")
)

// InvalidError is a request value the panel refuses before running anything.
type InvalidError struct{ Field, Msg string }

func (e *InvalidError) Error() string { return "hostapps: " + e.Field + ": " + e.Msg }

// AgentError is a Hermes Agent command that failed. Output is the end of what it printed, which
// says why in Hermes' own words.
type AgentError struct {
	Command string
	Output  string
	Err     error
}

func (e *AgentError) Error() string {
	if e.Output == "" {
		return "hermes " + e.Command + ": " + e.Err.Error()
	}
	return "hermes " + e.Command + ": " + e.Output
}

func (e *AgentError) Unwrap() error { return e.Err }

const (
	// hermesTimeout bounds one Hermes command; `hermes status` alone takes seconds.
	hermesTimeout = 60 * time.Second
	// The config file runs to a few hundred KiB; a bigger one is not read for the model.
	maxHermesConfig = 4 << 20
	// MaxSoul is the largest persona the panel reads or writes: with JSON's escapes it still fits in
	// the panel's 64 KiB request body.
	MaxSoul      = 48 << 10
	maxPause     = 200
	maxModel     = 128
	maxUnitFile  = 64 << 10
	gatewayLines = 200
	soulFile     = "SOUL.md"
	estopFile    = "ESTOP"
	hermesConfig = "config.yaml"
)

var (
	modelPattern = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9._:/@+-]*$`)
	unitPattern  = regexp.MustCompile(`^[A-Za-z0-9_.:\\][A-Za-z0-9_.:\\-]*\.service$`)
)

// hermesAgent is a found agent and what it takes to run its command.
type hermesAgent struct {
	acct    Account
	program string
	version string
}

func (a hermesAgent) home() string { return a.acct.Home + "/.hermes" }

// agents finds root's Hermes Agent first, then the other accounts'.
func (m *Manager) agents(ctx context.Context) ([]hermesAgent, error) {
	if m.Unsupported() != "" {
		return nil, ErrUnsupported
	}
	app, _ := find(HermesID)
	var out []hermesAgent
	if p, version, ok := m.locate(ctx, app.Vendor); ok {
		out = append(out, hermesAgent{acct: rootAccount, program: p, version: version})
	}
	accounts := m.accounts()
	for _, c := range m.copies(ctx, app.Vendor) {
		i := slices.IndexFunc(accounts, func(a Account) bool { return a.Name == c.Account })
		if i >= 0 {
			out = append(out, hermesAgent{acct: accounts[i], program: c.Path, version: c.Version})
		}
	}
	return out, nil
}

func (m *Manager) agent(ctx context.Context, account string) (hermesAgent, error) {
	agents, err := m.agents(ctx)
	if err != nil {
		return hermesAgent{}, err
	}
	for _, a := range agents {
		if a.acct.Name == account {
			return a, nil
		}
	}
	return hermesAgent{}, ErrUnknownAgent
}

// HermesAgents reports every Hermes Agent on this host with its gateways.
func (m *Manager) HermesAgents(ctx context.Context) ([]Hermes, error) {
	agents, err := m.agents(ctx)
	if err != nil {
		return nil, err
	}
	return m.describe(ctx, agents), nil
}

// HermesAgent reports the one of account.
func (m *Manager) HermesAgent(ctx context.Context, account string) (Hermes, error) {
	a, err := m.agent(ctx, account)
	if err != nil {
		return Hermes{}, err
	}
	return m.describe(ctx, []hermesAgent{a})[0], nil
}

func (m *Manager) describe(ctx context.Context, agents []hermesAgent) []Hermes {
	units := m.unitFiles()
	owned := make([][]string, len(agents))
	var all []string
	for i, a := range agents {
		for _, u := range units {
			if u.gatewayOf(a) {
				owned[i] = append(owned[i], u.name)
				all = append(all, u.name)
			}
		}
	}
	status := m.unitStatus(ctx, all)
	out := make([]Hermes, len(agents))
	for i, a := range agents {
		h := Hermes{Account: a.acct.Name, Home: a.home(), Version: a.version, Gateways: []Gateway{}}
		if dir, err := m.openHome(a.acct); err == nil {
			h.Model, h.Provider = readModel(dir)
			h.Paused, h.PauseReason, h.PausedAt = readPause(dir)
			fi, err := dir.Lstat(".hermes/" + soulFile)
			h.Soul = err == nil && fi.Mode().IsRegular()
			dir.Close()
		}
		for _, name := range owned[i] {
			g, ok := status[name]
			if !ok {
				g = Gateway{Unit: name, Status: ServiceStopped}
			}
			h.Gateways = append(h.Gateways, g)
		}
		out[i] = h
	}
	return out
}

// openHome confines what the panel reads and writes for an account to its home. The account
// owns everything in there and can plant links in it; os.Root refuses one that leads out.
func (m *Manager) openHome(acct Account) (*os.Root, error) {
	return os.OpenRoot(path.Join(m.fsRoot, acct.Home))
}

// readModel takes the default model and its provider from config.yaml, which writes them as
// `model: {default, provider}`, or as a bare `model: <name>` in older versions.
func readModel(dir *os.Root) (model, provider string) {
	data, err := readLimited(dir, ".hermes/"+hermesConfig, maxHermesConfig)
	if err != nil {
		return "", ""
	}
	var doc struct {
		Model yaml.Node `yaml:"model"`
	}
	if yaml.Unmarshal(data, &doc) != nil {
		return "", ""
	}
	switch doc.Model.Kind {
	case yaml.ScalarNode:
		return doc.Model.Value, ""
	case yaml.MappingNode:
		var v struct {
			Default  string `yaml:"default"`
			Provider string `yaml:"provider"`
		}
		if doc.Model.Decode(&v) == nil {
			return v.Default, v.Provider
		}
	}
	return "", ""
}

// readPause reads the ESTOP file `hermes pause` writes. Hermes counts one it cannot read, or an
// empty one, as paused all the same.
func readPause(dir *os.Root) (paused bool, reason string, at time.Time) {
	if _, err := dir.Lstat(".hermes/" + estopFile); err != nil {
		return false, "", time.Time{}
	}
	data, _ := readLimited(dir, ".hermes/"+estopFile, 4<<10)
	var body struct {
		Reason    *string `json:"reason"`
		EngagedAt *string `json:"engaged_at"`
	}
	if json.Unmarshal(data, &body) == nil {
		if body.Reason != nil {
			reason = *body.Reason
		}
		if body.EngagedAt != nil {
			at, _ = time.Parse(time.RFC3339Nano, *body.EngagedAt)
		}
	}
	return true, reason, at
}

func readLimited(dir *os.Root, name string, limit int64) ([]byte, error) {
	f, err := dir.Open(name)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	fi, err := f.Stat()
	if err != nil {
		return nil, err
	}
	if !fi.Mode().IsRegular() {
		return nil, fs.ErrInvalid
	}
	data, err := io.ReadAll(io.LimitReader(f, limit+1))
	if err == nil && int64(len(data)) > limit {
		return nil, errTooLarge
	}
	return data, err
}

// unitFile is what the panel reads of a service in /etc/systemd/system, where `hermes gateway
// install` and the administrator put system services. Services in other directories, and the
// per-account ones of `systemctl --user`, are not looked at.
type unitFile struct {
	name string
	user string
	argv []string
}

func (m *Manager) unitFiles() []unitFile {
	dir := path.Join(m.fsRoot, "/etc/systemd/system")
	entries, err := os.ReadDir(dir)
	if err != nil {
		return nil
	}
	var out []unitFile
	for _, e := range entries {
		name := e.Name()
		// A template (name@.service) only runs as one of its instances.
		if !unitPattern.MatchString(name) || strings.Contains(name, "@") {
			continue
		}
		// A link is followed; a masked unit leads to /dev/null and is not a regular file.
		fi, err := os.Stat(path.Join(dir, name))
		if err != nil || !fi.Mode().IsRegular() || fi.Size() > maxUnitFile {
			continue
		}
		data, err := os.ReadFile(path.Join(dir, name))
		if err != nil {
			continue
		}
		u := parseUnit(string(data))
		u.name = name
		out = append(out, u)
	}
	return out
}

// parseUnit takes User= and the first command of ExecStart= from the [Service] section.
func parseUnit(text string) unitFile {
	var u unitFile
	var execs []string
	section, pending := "", ""
	for line := range strings.Lines(text) {
		line = strings.TrimRight(line, "\r\n")
		t := strings.TrimSpace(line)
		if pending == "" && (t == "" || t[0] == '#' || t[0] == ';') {
			continue
		}
		if cont, ok := strings.CutSuffix(t, `\`); ok {
			pending += cont + " "
			continue
		}
		t, pending = strings.TrimSpace(pending+t), ""
		if strings.HasPrefix(t, "[") {
			section = t
			continue
		}
		if section != "[Service]" {
			continue
		}
		k, v, ok := strings.Cut(t, "=")
		if !ok {
			continue
		}
		switch strings.TrimSpace(k) {
		case "User":
			u.user = strings.TrimSpace(v)
		case "ExecStart":
			if v = strings.TrimSpace(v); v == "" {
				execs = nil
			} else {
				execs = append(execs, v)
			}
		}
	}
	if len(execs) > 0 {
		u.argv = splitExec(execs[0])
	}
	return u
}

// splitExec splits a command line as systemd does: its prefixes first, then words that double
// or single quotes may hold together, with backslash escapes.
func splitExec(v string) []string {
	at := false
	for v != "" && strings.ContainsRune("@-:+!|", rune(v[0])) {
		at = at || v[0] == '@'
		v = v[1:]
	}
	var words []string
	var cur strings.Builder
	inWord := false
	var quote rune
	escaped := false
	for _, c := range v {
		switch {
		case escaped:
			cur.WriteRune(c)
			escaped = false
		case c == '\\':
			escaped, inWord = true, true
		case quote != 0:
			if c == quote {
				quote = 0
			} else {
				cur.WriteRune(c)
			}
		case c == '"' || c == '\'':
			quote, inWord = c, true
		case unicode.IsSpace(c):
			if inWord {
				words = append(words, cur.String())
				cur.Reset()
				inWord = false
			}
		default:
			cur.WriteRune(c)
			inWord = true
		}
	}
	if inWord {
		words = append(words, cur.String())
	}
	// With @ the second word is the name the program is started under, not an argument.
	if at && len(words) > 1 {
		words = append(words[:1], words[2:]...)
	}
	return words
}

// gatewayOf says whether the service runs a's gateway: it runs as a's account, starts a's
// program or one inside a's HERMES_HOME, and is given "gateway".
func (u unitFile) gatewayOf(a hermesAgent) bool {
	user := u.user
	if user == "" {
		user = rootAccount.Name
	}
	if user != a.acct.Name && user != strconv.Itoa(a.acct.UID) || len(u.argv) == 0 {
		return false
	}
	prog := u.argv[0]
	ours := prog == a.program || strings.HasPrefix(prog, a.home()+"/") || prog == a.acct.Home+"/.local/bin/hermes"
	if a.acct.Name == rootAccount.Name && prog == linkDir+"/hermes" {
		ours = true
	}
	return ours && slices.Contains(u.argv[1:], "gateway")
}

var unitProps = []string{"-p", "Id", "-p", "Description", "-p", "ActiveState", "-p", "UnitFileState", "-p", "ActiveEnterTimestamp"}

// unitStatus asks systemd about units in one call. --timestamp=unix is from systemd 251; an
// older one refuses it, and is asked again without, so that only Since is missing.
func (m *Manager) unitStatus(ctx context.Context, units []string) map[string]Gateway {
	out := map[string]Gateway{}
	if len(units) == 0 {
		return out
	}
	args := append(append([]string{"show"}, unitProps...), "--timestamp=unix")
	text, err := m.exec(ctx, "systemctl", append(args, units...)...)
	if err != nil {
		args = append([]string{"show"}, unitProps...)
		if text, err = m.exec(ctx, "systemctl", append(args, units...)...); err != nil {
			return out
		}
	}
	for block := range strings.SplitSeq(strings.TrimSpace(string(text)), "\n\n") {
		props := map[string]string{}
		for line := range strings.Lines(block) {
			if k, v, ok := strings.Cut(strings.TrimSpace(line), "="); ok {
				props[k] = v
			}
		}
		g := Gateway{Unit: props["Id"], Description: props["Description"], Status: ServiceStopped}
		switch props["ActiveState"] {
		case "active", "activating", "reloading", "deactivating":
			g.Status = ServiceRunning
		case "failed":
			g.Status = ServiceFailed
		}
		switch props["UnitFileState"] {
		case "enabled", "enabled-runtime":
			g.Enabled = true
		}
		if g.Status == ServiceRunning {
			if s, ok := strings.CutPrefix(props["ActiveEnterTimestamp"], "@"); ok {
				if sec, err := strconv.ParseInt(s, 10, 64); err == nil && sec > 0 {
					g.Since = time.Unix(sec, 0).UTC()
				}
			}
		}
		if g.Unit != "" {
			out[g.Unit] = g
		}
	}
	return out
}

func (m *Manager) gateway(ctx context.Context, account, unit string) (hermesAgent, error) {
	a, err := m.agent(ctx, account)
	if err != nil {
		return hermesAgent{}, err
	}
	for _, u := range m.unitFiles() {
		if u.name == unit && u.gatewayOf(a) {
			return a, nil
		}
	}
	return hermesAgent{}, ErrUnknownGateway
}

// BeginGateway starts, stops or restarts a gateway as a job of the app, like the app's own
// actions: stop also keeps it from starting at boot, start makes it start at boot again.
func (m *Manager) BeginGateway(ctx context.Context, account, unit, action string, accepted func(), done func(Job)) error {
	var argv []string
	switch action {
	case ActionStart:
		argv = []string{"systemctl", "enable", "--now", unit}
	case ActionStop:
		argv = []string{"systemctl", "disable", "--now", unit}
	case ActionRestart:
		argv = []string{"systemctl", "restart", unit}
	default:
		return ErrUnknownVerb
	}
	if _, err := m.gateway(ctx, account, unit); err != nil {
		return err
	}
	m.mu.Lock()
	if m.job != nil && m.job.State == JobRunning {
		m.mu.Unlock()
		return ErrBusy
	}
	job := &Job{App: HermesID, Action: action, Target: unit, State: JobRunning, StartedAt: m.now()}
	idle := make(chan struct{})
	m.job, m.idle = job, idle
	m.mu.Unlock()
	if accepted != nil {
		accepted()
	}
	go m.run(job, App{ID: HermesID}, []step{{argv: argv}}, idle, done)
	return nil
}

// GatewayLog is the end of a gateway's journal.
func (m *Manager) GatewayLog(ctx context.Context, account, unit string) ([]string, error) {
	if _, err := m.gateway(ctx, account, unit); err != nil {
		return nil, err
	}
	out, err := m.exec(ctx, "journalctl", "-u", unit, "-n", strconv.Itoa(gatewayLines), "--no-pager", "-q", "-o", "short-iso")
	if err != nil {
		return nil, fmt.Errorf("journalctl: %w", err)
	}
	lines := []string{}
	for line := range strings.Lines(string(out)) {
		line = strings.TrimRight(line, "\r\n")
		if len(line) > maxLineLen {
			line = line[:maxLineLen] + "…"
		}
		lines = append(lines, line)
	}
	return lines, nil
}

// hermes runs the agent's own command as its account. The panel changes Hermes only through its
// commands, which keep its config file, its comments and its locks as Hermes means them.
func (m *Manager) hermes(ctx context.Context, a hermesAgent, args ...string) error {
	ctx, cancel := context.WithTimeout(ctx, hermesTimeout)
	defer cancel()
	argv := asAccount(a.acct, []string{"HERMES_HOME=" + a.home()}, append([]string{a.program}, args...)...)
	out, err := m.exec(ctx, argv[0], argv[1:]...)
	if err != nil {
		return &AgentError{Command: args[0], Output: tail(out, 600), Err: err}
	}
	return nil
}

// tail keeps the last n bytes of out, from a line start where it can.
func tail(out []byte, n int) string {
	out = bytes.TrimSpace(out)
	if len(out) > n {
		out = out[len(out)-n:]
		if i := bytes.IndexByte(out, '\n'); i >= 0 {
			out = out[i+1:]
		}
		for len(out) > 0 && !utf8.FullRune(out) {
			out = out[1:]
		}
	}
	return string(out)
}

// PauseHermes is `hermes pause`: cron, kanban and new gateway turns hold until resumed; a turn
// already running finishes.
func (m *Manager) PauseHermes(ctx context.Context, account, reason string) error {
	reason = strings.TrimSpace(reason)
	if utf8.RuneCountInString(reason) > maxPause || strings.ContainsFunc(reason, unicode.IsControl) {
		return &InvalidError{"reason", "at most 200 characters on one line"}
	}
	a, err := m.agent(ctx, account)
	if err != nil {
		return err
	}
	if reason == "" {
		return m.hermes(ctx, a, "pause")
	}
	return m.hermes(ctx, a, "pause", "--reason", reason)
}

// ResumeHermes is `hermes resume`.
func (m *Manager) ResumeHermes(ctx context.Context, account string) error {
	a, err := m.agent(ctx, account)
	if err != nil {
		return err
	}
	return m.hermes(ctx, a, "resume")
}

// SetHermesModel is `hermes config set model.default`. The provider stays: choosing one means
// signing in to it, which is done over SSH.
func (m *Manager) SetHermesModel(ctx context.Context, account, model string) error {
	model = strings.TrimSpace(model)
	if len(model) > maxModel || !modelPattern.MatchString(model) {
		return &InvalidError{"model", "a model name: letters, digits and . _ : / @ + -"}
	}
	a, err := m.agent(ctx, account)
	if err != nil {
		return err
	}
	return m.hermes(ctx, a, "config", "set", "model.default", model)
}

// HermesSoul reads the persona, SOUL.md in HERMES_HOME.
func (m *Manager) HermesSoul(ctx context.Context, account string) (text string, exists bool, err error) {
	a, err := m.agent(ctx, account)
	if err != nil {
		return "", false, err
	}
	dir, err := m.openHome(a.acct)
	if err != nil {
		return "", false, err
	}
	defer dir.Close()
	data, err := readLimited(dir, ".hermes/"+soulFile, MaxSoul)
	switch {
	case errors.Is(err, fs.ErrNotExist):
		return "", false, nil
	case errors.Is(err, fs.ErrInvalid), errors.Is(err, errTooLarge):
		return "", false, ErrState
	case err != nil:
		return "", false, err
	}
	return string(data), true, nil
}

// SetHermesSoul replaces SOUL.md whole. The new file keeps the old one's owner and mode; someone
// may have handed it to root so that the agent cannot rewrite its own persona. A new one is the
// account's, readable by it alone.
func (m *Manager) SetHermesSoul(ctx context.Context, account, text string) error {
	if len(text) > MaxSoul || !utf8.ValidString(text) || strings.ContainsRune(text, 0) {
		return &InvalidError{"text", "UTF-8 text of at most 48 KiB"}
	}
	a, err := m.agent(ctx, account)
	if err != nil {
		return err
	}
	dir, err := m.openHome(a.acct)
	if err != nil {
		return err
	}
	defer dir.Close()
	if fi, err := dir.Stat(".hermes"); err != nil || !fi.IsDir() {
		return ErrState
	}
	name := ".hermes/" + soulFile
	uid, gid, mode := a.acct.UID, a.acct.GID, fs.FileMode(0o600)
	switch fi, err := dir.Lstat(name); {
	case err == nil && !fi.Mode().IsRegular():
		return ErrState
	case err == nil:
		mode = fi.Mode().Perm()
		if u, g, ok := fileOwner(fi); ok {
			uid, gid = u, g
		}
	case !errors.Is(err, fs.ErrNotExist):
		return err
	}
	return replaceFile(dir, name, []byte(text), uid, gid, mode)
}

// replaceFile puts data at name in dir whole, by way of a new file beside it.
func replaceFile(dir *os.Root, name string, data []byte, uid, gid int, mode fs.FileMode) error {
	var suffix [6]byte
	_, _ = rand.Read(suffix[:])
	tmp := path.Join(path.Dir(name), "."+path.Base(name)+".mintyx-"+hex.EncodeToString(suffix[:]))
	f, err := dir.OpenFile(tmp, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o600)
	if err != nil {
		return err
	}
	defer dir.Remove(tmp)
	_, err = f.Write(data)
	if err == nil {
		err = f.Chown(uid, gid)
	}
	if err == nil {
		err = f.Chmod(mode)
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
	return dir.Rename(tmp, name)
}
