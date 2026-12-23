package hostapps

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"io/fs"
	"os"
	"path"
	"regexp"
	"strings"
	"sync"
	"unicode"
)

// Agent is Claude Code or Codex in root's account. Both are used in a terminal: the panel shows
// whether they are signed in and which model they start with, and changes the model alone.
type Agent struct {
	ID        string
	Installed bool
	Version   string
	// SignedIn is nil when the agent could not say.
	SignedIn *bool
	// Account is the address signed in with, "" when the agent does not tell.
	Account string
	// Plan is what pays for it: the Claude plan ("pro", "max", …), "chatgpt", "api" for an API key,
	// or "".
	Plan string
	// Model is the one its settings name, "" for the agent's own default.
	Model string
	// Models are the ones to offer; settings may name any other as well.
	Models   []string
	Commands AgentCommands
}

// AgentCommands are for the user to run in a terminal; the panel runs none of them.
type AgentCommands struct{ Open, SignIn, SignOut, Update string }

const (
	claudeID = "claude-code"
	codexID  = "codex"
	// maxAgentConfig is the largest settings file the panel reads or changes.
	maxAgentConfig = 1 << 20
)

// agentSpec is what the panel knows of one agent.
type agentSpec struct {
	id string
	// status asks the agent, never its credentials file, whether it is signed in.
	status []string
	parse  func(stdout, stderr []byte, ok bool) (signedIn *bool, account, plan string)
	// dir and file are where root's settings are, below root's home.
	dir, file string
	model     func(config []byte) (string, error)
	setModel  func(config []byte, model string) ([]byte, error)
	models    []string
	commands  AgentCommands
}

var agentSpecs = []agentSpec{
	{
		// https://code.claude.com/docs/en/cli-reference. On a server without a browser `claude auth
		// login` shows an address to open anywhere and takes the code that page ends with.
		id: claudeID,
		// --json is the default; versions before 2.1.41 have no such command and would take the
		// words for a prompt, but refuse the option.
		status: []string{"auth", "status", "--json"}, parse: parseClaudeStatus,
		dir: ".claude", file: "settings.json", model: jsonModel, setModel: setJSONModel,
		// https://code.claude.com/docs/en/model-config: the aliases, which follow the newest
		// version of each model.
		models:   []string{"fable", "opus", "sonnet", "haiku", "opusplan"},
		commands: AgentCommands{Open: "claude", SignIn: "claude auth login", SignOut: "claude auth logout", Update: "claude update"},
	},
	{
		// https://learn.chatgpt.com/docs/auth prefers the device code on a server without a browser.
		id:     codexID,
		status: []string{"login", "status"}, parse: parseCodexStatus,
		dir: ".codex", file: "config.toml", model: tomlModel, setModel: setTOMLModel,
		// https://learn.chatgpt.com/docs/models, December 2026. Codex has no aliases.
		models:   []string{"gpt-6.3-astra", "gpt-6.2-sol", "gpt-6.1-terra", "gpt-6-luna"},
		commands: AgentCommands{Open: "codex", SignIn: "codex login --device-auth", SignOut: "codex logout", Update: "codex update"},
	},
}

// Agents reports Claude Code and Codex, installed or not.
func (m *Manager) Agents(ctx context.Context) ([]Agent, error) {
	if m.Unsupported() != "" {
		return nil, ErrUnsupported
	}
	out := make([]Agent, len(agentSpecs))
	var wg sync.WaitGroup
	for i, spec := range agentSpecs {
		wg.Go(func() { out[i] = m.inspectAgent(ctx, spec) })
	}
	wg.Wait()
	return out, nil
}

func (m *Manager) inspectAgent(ctx context.Context, spec agentSpec) Agent {
	a := Agent{ID: spec.id, Models: spec.models, Commands: spec.commands}
	app, _ := find(spec.id)
	program, version, ok := m.locate(ctx, app.Vendor)
	if !ok {
		return a
	}
	a.Installed, a.Version = true, version
	if dir, err := m.openHome(rootAccount); err == nil {
		if config, err := readLimited(dir, spec.dir+"/"+spec.file, maxAgentConfig); err == nil {
			a.Model, _ = spec.model(config)
		}
		dir.Close()
	}
	ctx, cancel := context.WithTimeout(ctx, versionTimeout)
	defer cancel()
	stdout, stderr, err := m.runTool(ctx, nil, program, spec.status...)
	if ctx.Err() == nil {
		a.SignedIn, a.Account, a.Plan = spec.parse(stdout, stderr, err == nil)
	}
	return a
}

// parseClaudeStatus reads the JSON of `claude auth status`, which exits 1 when not signed in.
func parseClaudeStatus(stdout, _ []byte, _ bool) (signedIn *bool, account, plan string) {
	var s struct {
		LoggedIn         *bool  `json:"loggedIn"`
		AuthMethod       string `json:"authMethod"`
		Email            string `json:"email"`
		SubscriptionType string `json:"subscriptionType"`
	}
	if json.Unmarshal(stdout, &s) != nil || s.LoggedIn == nil {
		return nil, "", ""
	}
	if !*s.LoggedIn {
		return s.LoggedIn, "", ""
	}
	plan = s.SubscriptionType
	if s.AuthMethod == "api_key" || s.AuthMethod == "api_key_helper" {
		plan = "api"
	}
	return s.LoggedIn, s.Email, plan
}

// parseCodexStatus reads the line `codex login status` prints among its messages. After "using an
// API key" comes part of the key, which goes no further.
func parseCodexStatus(stdout, stderr []byte, ok bool) (signedIn *bool, account, plan string) {
	text := string(stdout) + "\n" + string(stderr)
	in := strings.Contains(text, "Logged in using")
	switch {
	case ok && in && strings.Contains(text, "Logged in using ChatGPT"):
		plan = "chatgpt"
	case ok && in && strings.Contains(text, "Logged in using an API key"):
		plan = "api"
	case ok && in:
	case !ok && strings.Contains(text, "Not logged in"):
	default:
		return nil, "", ""
	}
	return &in, "", plan
}

// agentModel is a model's name or alias, "claude-opus-4-8" or "sonnet[1m]". Nothing in it needs
// escaping in JSON or TOML.
var agentModel = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9._:/@+-]*(\[[0-9a-z]+\])?$`)

// SetAgentModel sets the model an agent starts with, or with "" leaves it to the agent. The rest
// of its settings file stays as it is, to the byte.
func (m *Manager) SetAgentModel(ctx context.Context, id, model string) error {
	var spec *agentSpec
	for i := range agentSpecs {
		if agentSpecs[i].id == id {
			spec = &agentSpecs[i]
		}
	}
	if spec == nil {
		return ErrUnknownApp
	}
	if model != "" && (len(model) > maxModel || !agentModel.MatchString(model)) {
		return &InvalidError{"model", "a model name: letters, digits and . _ : / @ + -"}
	}
	if m.Unsupported() != "" {
		return ErrUnsupported
	}
	app, _ := find(id)
	if _, _, ok := m.locate(ctx, app.Vendor); !ok {
		return ErrState
	}
	dir, err := m.openHome(rootAccount)
	if err != nil {
		return err
	}
	defer dir.Close()

	name := spec.dir + "/" + spec.file
	uid, gid, mode := os.Geteuid(), os.Getegid(), fs.FileMode(0o600)
	var config []byte
	switch fi, err := dir.Lstat(name); {
	case err == nil && !fi.Mode().IsRegular():
		// A link into someone's own collection of settings, which a new file would cut.
		return ErrState
	case err == nil:
		mode = fi.Mode().Perm()
		if u, g, ok := fileOwner(fi); ok {
			uid, gid = u, g
		}
		if config, err = readLimited(dir, name, maxAgentConfig); errors.Is(err, errTooLarge) {
			return ErrState
		} else if err != nil {
			return err
		}
	case !errors.Is(err, fs.ErrNotExist):
		return err
	case model == "":
		return nil
	}
	changed, err := spec.setModel(config, model)
	if err != nil {
		return err
	}
	if bytes.Equal(changed, config) {
		return nil
	}
	if err := dir.Mkdir(spec.dir, 0o700); err != nil && !errors.Is(err, fs.ErrExist) {
		return err
	}
	return replaceFile(dir, path.Clean(name), changed, uid, gid, mode)
}

// span is a stretch of a settings file.
type span struct{ from, to int }

// jsonMember is where a settings file says its top-level "model".
type jsonMember struct {
	member span // the key, the colon and the value
	value  span
}

// scanJSON finds the "model" of the object text is, where its first member starts (0 when it has
// none) and where the object opens. Text that is not one JSON object, or names the model twice, is
// ErrState.
func scanJSON(text []byte) (model *jsonMember, open, first int, err error) {
	dec := json.NewDecoder(bytes.NewReader(text))
	if t, err := dec.Token(); err != nil || t != json.Delim('{') {
		return nil, 0, 0, ErrState
	}
	open = int(dec.InputOffset())
	for dec.More() {
		from := int(dec.InputOffset())
		t, err := dec.Token()
		if err != nil {
			return nil, 0, 0, ErrState
		}
		// The offset is where the token before ended: at the comma and the space after it.
		from += bytes.IndexByte(text[from:], '"')
		if first == 0 {
			first = from
		}
		var raw json.RawMessage
		if dec.Decode(&raw) != nil {
			return nil, 0, 0, ErrState
		}
		if to := int(dec.InputOffset()); t == "model" {
			if model != nil {
				return nil, 0, 0, ErrState
			}
			model = &jsonMember{member: span{from, to}, value: span{to - len(raw), to}}
		}
	}
	if _, err := dec.Token(); err != nil {
		return nil, 0, 0, ErrState
	}
	if _, err := dec.Token(); !errors.Is(err, io.EOF) {
		return nil, 0, 0, ErrState
	}
	return model, open, first, nil
}

func jsonModel(config []byte) (string, error) {
	at, _, _, err := scanJSON(config)
	if err != nil || at == nil {
		return "", err
	}
	var s string
	if json.Unmarshal(config[at.value.from:at.value.to], &s) != nil {
		return "", ErrState
	}
	return s, nil
}

func setJSONModel(config []byte, model string) ([]byte, error) {
	if len(bytes.TrimSpace(config)) == 0 {
		if model == "" {
			return config, nil
		}
		return []byte("{\n  \"model\": \"" + model + "\"\n}\n"), nil
	}
	at, open, first, err := scanJSON(config)
	if err != nil {
		return nil, err
	}
	switch {
	case at != nil && model != "":
		return splice(config, at.value, `"`+model+`"`), nil
	case at != nil:
		cut := at.member
		if rest := bytes.TrimLeftFunc(config[cut.to:], unicode.IsSpace); rest[0] == ',' {
			// The comma after it goes too, and the space up to the next member.
			rest = bytes.TrimLeftFunc(rest[1:], unicode.IsSpace)
			cut.to = len(config) - len(rest)
		} else {
			before := bytes.TrimRightFunc(config[:cut.from], unicode.IsSpace)
			cut.from = len(bytes.TrimSuffix(before, []byte(",")))
			if cut.from == open {
				cut.to = len(config) - len(rest)
			}
		}
		return splice(config, cut, ""), nil
	case model == "":
		return config, nil
	case first == 0:
		end := bytes.LastIndexByte(config, '}')
		return splice(config, span{open, end}, "\n  \"model\": \""+model+"\"\n"), nil
	}
	// In front of the first member, spaced like it.
	return splice(config, span{first, first}, `"model": "`+model+`",`+string(config[open:first])), nil
}

func splice(text []byte, at span, with string) []byte {
	return append(append(append([]byte{}, text[:at.from]...), with...), text[at.to:]...)
}

// scanTOML finds the "model" among the settings above the first table of a TOML file: the line it
// is on and its value. It reads just enough of TOML to step over the other values; text it cannot
// follow is ErrState.
func scanTOML(text []byte) (line, value span, found bool, err error) {
	s := tomlScanner{text: text}
	for {
		s.space(true)
		if s.done() || s.text[s.at] == '[' {
			return line, value, found, nil
		}
		from := s.at
		key, ok := s.key()
		if s.space(false); !ok || !s.take('=') {
			return span{}, span{}, false, ErrState
		}
		s.space(false)
		start := s.at
		if !s.value() {
			return span{}, span{}, false, ErrState
		}
		end := s.at
		s.space(false)
		s.comment()
		if s.take('\r'); !s.done() && !s.take('\n') {
			return span{}, span{}, false, ErrState
		}
		if key == "model" {
			if found {
				return span{}, span{}, false, ErrState
			}
			line, value, found = span{from, s.at}, span{start, end}, true
		}
	}
}

type tomlScanner struct {
	text []byte
	at   int
}

func (s *tomlScanner) done() bool { return s.at >= len(s.text) }

func (s *tomlScanner) take(c byte) bool {
	if s.done() || s.text[s.at] != c {
		return false
	}
	s.at++
	return true
}

func (s *tomlScanner) comment() {
	if !s.done() && s.text[s.at] == '#' {
		for !s.done() && s.text[s.at] != '\n' {
			s.at++
		}
	}
}

// space steps over blanks and, with lines set, over line ends and comments too.
func (s *tomlScanner) space(lines bool) {
	for !s.done() {
		switch c := s.text[s.at]; {
		case c == ' ' || c == '\t' || lines && (c == '\n' || c == '\r'):
			s.at++
		case lines && c == '#':
			s.comment()
		default:
			return
		}
	}
}

// key steps over a key and gives its name; a dotted one is given as it is written.
func (s *tomlScanner) key() (string, bool) {
	from := s.at
	for !s.done() {
		switch c := s.text[s.at]; {
		case c == '"' || c == '\'':
			if !s.quoted() {
				return "", false
			}
		case c == '_' || c == '-' || c == '.' || c >= '0' && c <= '9' || c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z':
			s.at++
		default:
			name := string(s.text[from:s.at])
			if name == `"model"` || name == `'model'` {
				name = "model"
			}
			return name, name != ""
		}
	}
	return "", false
}

// quoted steps over a string of any of the four kinds.
func (s *tomlScanner) quoted() bool {
	quote := s.text[s.at]
	long := bytes.Repeat([]byte{quote}, 3)
	if bytes.HasPrefix(s.text[s.at:], long) {
		for s.at += 3; !s.done(); s.at++ {
			switch {
			case quote == '"' && s.text[s.at] == '\\':
				s.at++
			case bytes.HasPrefix(s.text[s.at:], long):
				// Up to two more quotes may belong to the text itself.
				s.at += 3
				for range 2 {
					s.take(quote)
				}
				return true
			}
		}
		return false
	}
	for s.at++; !s.done() && s.text[s.at] != '\n'; s.at++ {
		switch {
		case quote == '"' && s.text[s.at] == '\\':
			s.at++
		case s.text[s.at] == quote:
			s.at++
			return true
		}
	}
	return false
}

// value steps over a value: a string, an array or inline table with whatever is in it, or a word
// such as a number.
func (s *tomlScanner) value() bool {
	depth, from := 0, s.at
	for !s.done() {
		switch c := s.text[s.at]; {
		case c == '"' || c == '\'':
			if !s.quoted() {
				return false
			}
		case c == '[' || c == '{':
			depth++
			s.at++
		case c == ']' || c == '}':
			if depth--; depth < 0 {
				return false
			}
			s.at++
		case depth > 0 && c == '#':
			s.comment()
		case depth == 0 && (c == '\n' || c == '\r' || c == '#' || c == ' ' || c == '\t'):
			return s.at > from
		default:
			s.at++
		}
	}
	return depth == 0 && s.at > from
}

func tomlModel(config []byte) (string, error) {
	_, at, found, err := scanTOML(config)
	if err != nil || !found {
		return "", err
	}
	v := string(config[at.from:at.to])
	if len(v) < 2 || v[0] != '"' && v[0] != '\'' || v[len(v)-1] != v[0] || !agentModel.MatchString(v[1:len(v)-1]) {
		return "", ErrState
	}
	return v[1 : len(v)-1], nil
}

func setTOMLModel(config []byte, model string) ([]byte, error) {
	line, value, found, err := scanTOML(config)
	switch {
	case err != nil:
		return nil, err
	case found && model != "":
		return splice(config, value, `"`+model+`"`), nil
	case found:
		return splice(config, line, ""), nil
	case model == "":
		return config, nil
	}
	// Only above the first table does it count, so it goes to the top.
	return splice(config, span{}, `model = "`+model+"\"\n"), nil
}
