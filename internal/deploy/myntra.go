package deploy

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"time"
	"unicode"

	"golang.org/x/crypto/ssh"
)

const (
	// DefaultMyntraClientName is the default panel visitor and API token base name used when pairing.
	DefaultMyntraClientName = "Myntra"
	// DefaultPairWaitTimeout is how long the deployer waits for Myntra to write <id>.result.json.
	DefaultPairWaitTimeout = 90 * time.Second

	defaultPairPollInterval = 200 * time.Millisecond
	maxPairingResultBytes   = 64 << 10
)

// myntraEdition is one Myntra app a pairing can go to: the URL scheme it registers and the folder
// its pairing inbox is in. The editions keep their data, keychain items and inboxes apart.
type myntraEdition struct {
	Scheme string
	Folder string
}

func (e myntraEdition) pairURL() string { return e.Scheme + "://pair" }

// recordKey names the server in the pairing records. The standard edition keeps the bare key it
// always had, and Concord's pairings are remembered apart, so pairing a server into one edition
// never takes back the credentials the other still uses.
func (e myntraEdition) recordKey(host string, port int) string {
	if e == standardMyntra {
		return pairingKey(host, port)
	}
	return e.Scheme + " " + pairingKey(host, port)
}

var (
	concordMyntra  = myntraEdition{Scheme: "myntra-concord", Folder: "Myntra Concord"}
	standardMyntra = myntraEdition{Scheme: "myntra", Folder: "Myntra"}
	// myntraEditions are tried in order: Concord, Myntra's current edition, first, so a computer
	// that has both gets the pairing in Concord.
	myntraEditions = []myntraEdition{concordMyntra, standardMyntra}
)

var (
	// ErrMyntraNotInstalled means no handler for myntra:// is registered on this computer.
	ErrMyntraNotInstalled = errors.New("Myntra is not installed on this computer")
	// ErrMyntraNotResponding means Myntra did not write a pairing result within the wait window.
	ErrMyntraNotResponding = errors.New("Myntra did not respond to the pairing request in time")
	// ErrMyntraUnsupportedOS means Myntra desktop pairing is not available on this operating system.
	ErrMyntraUnsupportedOS = errors.New("Myntra desktop pairing is only available on Windows and macOS")
	// ErrPanelTooOld means the server runs a Mintyx build that lacks `mintyx token create`.
	ErrPanelTooOld = errors.New("the panel installed on this server is too old to create API tokens from the command line")
	// ErrTooManyTokens means the panel already holds its maximum of 50 API tokens.
	ErrTooManyTokens = errors.New("the panel already has 50 API tokens; revoke an unused token first")
	// ErrPanelServesTLS means the panel serves HTTPS itself (-tls-cert); the tunnel speaks plain HTTP.
	ErrPanelServesTLS = errors.New("the panel serves HTTPS itself (-tls-cert), which pairing through the SSH tunnel does not support")
	// ErrPairingInProgress means another pairing of the same server is running on this computer.
	ErrPairingInProgress = errors.New("this computer is already pairing this server with Myntra; let that pairing finish, then try again")
)

// MyntraRejectedError means Myntra read the pairing bundle and wrote a failure result.
type MyntraRejectedError struct {
	Code    string
	Message string
}

func (e *MyntraRejectedError) Error() string {
	if e.Message != "" {
		return fmt.Sprintf("Myntra rejected the pairing (%s): %s", e.Code, e.Message)
	}
	return fmt.Sprintf("Myntra rejected the pairing (%s)", e.Code)
}

// SSHDForwardingError means sshd forbids local TCP forwarding for mintyx-link and the deployer
// could not safely enable it via a scoped drop-in without touching other accounts.
type SSHDForwardingError struct {
	Reason string
}

func (e *SSHDForwardingError) Error() string {
	return "cannot enable SSH local forwarding for " + MyntraLinkUser + ": " + e.Reason
}

// LinkVerifyError means end-to-end verification of the restricted mintyx-link tunnel failed.
type LinkVerifyError struct {
	Reason string
	Err    error
}

func (e *LinkVerifyError) Error() string {
	if e.Err != nil {
		return "verification of " + MyntraLinkUser + " failed: " + e.Reason + ": " + e.Err.Error()
	}
	return "verification of " + MyntraLinkUser + " failed: " + e.Reason
}

func (e *LinkVerifyError) Unwrap() error { return e.Err }

// PairingBundle is the v1 pairing request written to <inbox>/<id>.json for Myntra.
// It contains secrets (SSH private key and panel API token) and must never be logged or printed.
type PairingBundle struct {
	Version   int          `json:"version"`
	ID        string       `json:"id"`
	CreatedAt string       `json:"createdAt"`
	Name      string       `json:"name"`
	SSH       PairingSSH   `json:"ssh"`
	Panel     PairingPanel `json:"panel"`
	Links     []string     `json:"links"`
}

type PairingSSH struct {
	Host       string `json:"host"`
	Port       int    `json:"port"`
	User       string `json:"user"`
	HostKey    string `json:"hostKey"`
	PrivateKey string `json:"privateKey"`
}

type PairingPanel struct {
	Address string `json:"address"`
	Token   string `json:"token"`
}

// PairingResult is the non-secret response Myntra writes to <inbox>/<id>.result.json.
type PairingResult struct {
	Version       int                 `json:"version"`
	ID            string              `json:"id"`
	OK            bool                `json:"ok"`
	ServerID      string              `json:"serverId,omitempty"`
	ImportedLinks int                 `json:"importedLinks,omitempty"`
	Error         *PairingResultError `json:"error,omitempty"`
}

type PairingResultError struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

// PairMyntraOptions configures Client.PairMyntra. Zero values use the real platform defaults.
type PairMyntraOptions struct {
	// Name is the display name for this server in Myntra (defaults to the SSH host).
	Name string
	// ClientName is the panel visitor to reuse or create (defaults to "Myntra").
	ClientName string
	// SkipVisitor pairs the server and nothing more: the SSH link and the API token are set up
	// and verified as always, but no visitor is reused or created, no links are fetched, and
	// ClientName goes unused, so Myntra is handed an empty links array and imports nothing. It is
	// for a server whose nodes Myntra already gets from another subscription, such as one paired
	// again: the panel's visitors and Myntra's subscriptions stay as they are.
	SkipVisitor bool
	// InboxDir overrides the platform pairing inbox directory (for tests).
	InboxDir string
	// CheckAvailable overrides the platform availability check (for tests).
	CheckAvailable func() error
	// OpenPair overrides launching myntra://pair (for tests). With InboxDir or OpenPair set, the
	// pairing goes to that one inbox, as the standard edition's.
	OpenPair func(ctx context.Context) error
	// WaitTimeout overrides DefaultPairWaitTimeout (for tests).
	WaitTimeout time.Duration
	// PollInterval overrides the result file poll interval (for tests).
	PollInterval time.Duration
	// Now overrides time.Now (for tests).
	Now func() time.Time
	// Report receives short non-secret progress messages (optional).
	Report func(stage string)
	// RecordsPath overrides where successful pairings are remembered (for tests). When empty,
	// DefaultPairingRecordsPath is used for the real Myntra and nothing is remembered when
	// InboxDir or OpenPair is overridden.
	RecordsPath string
}

// PairMyntraResult describes a completed pairing. It never contains any private key or token.
type PairMyntraResult struct {
	DisplayName   string
	ServerID      string
	ImportedLinks int
	LinksCount    int
	PanelAddress  string
	TokenName     string
	TokenID       int64
	// VisitorName is the visitor whose links Myntra was handed, "" with SkipVisitor.
	VisitorName string
	// Previous is what became of the token and key this computer's last pairing with the same
	// server left there, nil when there was no such pairing.
	Previous *PreviousPairing
}

// PreviousPairing reports the clean-up of an earlier pairing whose credentials Myntra replaced.
type PreviousPairing struct {
	TokenName    string
	TokenRevoked bool
	KeyRemoved   bool
	// Problem says why something was left in place, "" when both are gone.
	Problem string
}

type panelInfo struct {
	Binary     string
	DataDir    string
	ListenAddr string
	HasTLS     bool
}

// CheckMyntraAvailable checks whether this computer can hand off a pairing bundle to Myntra.
func CheckMyntraAvailable() error { return checkMyntraAvailable() }

func (opt PairMyntraOptions) report(stage string) {
	if opt.Report != nil {
		opt.Report(stage)
	}
}

// holdPairing finds where this pairing is remembered and holds the server named key for it until
// unlock. It answers path "" when the pairing goes unremembered, which leaves earlier pairings'
// credentials alone, and fails only with ErrPairingInProgress.
func (opt PairMyntraOptions) holdPairing(key string) (path string, unlock func(), err error) {
	path = opt.RecordsPath
	if path == "" {
		if opt.InboxDir != "" || opt.OpenPair != nil {
			return "", func() {}, nil
		}
		if path, err = DefaultPairingRecordsPath(); err != nil {
			opt.report("could not remember this pairing: " + err.Error())
			return "", func() {}, nil
		}
	}
	unlock, err = lockPairing(path, key)
	switch {
	case errors.Is(err, ErrPairingInProgress):
		return "", nil, err
	case err != nil:
		opt.report("could not remember this pairing: " + err.Error())
		return "", func() {}, nil
	}
	return path, unlock, nil
}

// linkKeyVars are the variables of the scripts that change mintyx-link's authorized_keys.
func linkKeyVars(name, value string) []Var {
	return []Var{{"USER", MyntraLinkUser}, {"HOME_DIR", MyntraLinkHome}, {"LOCK", MyntraLinkLock}, {name, value}}
}

// PairMyntra configures the restricted mintyx-link account on the server, creates a write-scoped
// API token, verifies the restricted SSH tunnel end to end, collects the visitor's share links
// unless opt.SkipVisitor, and hands the v1 pairing bundle to local Myntra via the pairing inbox.
func (c *Client) PairMyntra(ctx context.Context, opt PairMyntraOptions) (*PairMyntraResult, error) {
	if opt.CheckAvailable != nil {
		if err := opt.CheckAvailable(); err != nil {
			return nil, err
		}
	} else if opt.InboxDir == "" && opt.OpenPair == nil {
		if err := checkMyntraAvailable(); err != nil {
			return nil, err
		}
	}

	hostKeyAuth := c.HostKeyAuthorized()
	if c.hostKey == nil || hostKeyAuth == "" {
		return nil, errors.New("deploy: SSH host key is not available for pairing")
	}
	recordsPath, unlock, err := opt.holdPairing(pairingKey(c.target.Host, c.target.Port))
	if err != nil {
		return nil, err
	}
	defer unlock()

	displayName := strings.TrimSpace(opt.Name)
	if displayName == "" {
		displayName = c.target.Host
	}
	// With no visitor named, verifyLinkAndFetchLinks touches none and Myntra is handed no links.
	clientName := strings.TrimSpace(opt.ClientName)
	switch {
	case opt.SkipVisitor:
		clientName = ""
	case clientName == "":
		clientName = DefaultMyntraClientName
	}
	nowFn := opt.Now
	if nowFn == nil {
		nowFn = time.Now
	}

	if err := c.EnsureRoot(ctx); err != nil {
		return nil, err
	}

	opt.report("inspecting panel service")
	info, err := c.discoverPanelInfo(ctx)
	if err != nil {
		return nil, err
	}
	if info.HasTLS {
		return nil, ErrPanelServesTLS
	}
	pub, privPEM, signer, err := generateLinkKeyPair()
	if err != nil {
		return nil, fmt.Errorf("generate SSH key pair: %w", err)
	}
	authLine, err := formatAuthorizedKeyLine(info.ListenAddr, pub, displayName, nowFn())
	if err != nil {
		return nil, err
	}
	pubKey := strings.TrimSpace(string(ssh.MarshalAuthorizedKey(pub)))

	opt.report("creating panel API token")
	tok, err := c.createPanelToken(ctx, info, DefaultMyntraClientName, "write")
	if err != nil {
		return nil, err
	}
	// undo takes back what this attempt gave the server, so failed attempts leave no usable key
	// and do not use up the panel's 50 API token slots.
	undo := func() {
		cleanCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 20*time.Second)
		defer cancel()
		_, _ = c.RunRoot(cleanCtx, Script{
			Name: "myntra-link-remove-key",
			Body: myntraLinkRemoveKeyBody,
			Vars: linkKeyVars("PUBKEY", pubKey),
		})
		_, _ = c.RunRoot(cleanCtx, Script{
			Name: "token-revoke",
			Body: tokenRevokeBody,
			Vars: []Var{{"BIN", info.Binary}, {"DATA", info.DataDir}, {"ID", strconv.FormatInt(tok.ID, 10)}},
		})
	}

	opt.report("configuring restricted SSH account")
	if _, err := c.RunRoot(ctx, Script{
		Name: "myntra-link-user",
		Body: myntraLinkUserBody,
		Vars: linkKeyVars("KEY", authLine),
	}); err != nil {
		undo()
		return nil, err
	}

	sshdReloaded, err := c.ensureLinkSSHDForwarding(ctx)
	if err != nil {
		undo()
		return nil, err
	}

	opt.report("verifying restricted SSH tunnel")
	links, err := c.verifyLinkAndFetchLinks(ctx, info.ListenAddr, tok.Token, clientName, signer, sshdReloaded)
	if err != nil {
		undo()
		return nil, err
	}

	opt.report("handing off to Myntra")
	bundle, err := buildPairingBundle(nowFn(), displayName, c.target.Host, c.target.Port, hostKeyAuth, string(privPEM), info.ListenAddr, tok.Token, links)
	if err != nil {
		undo()
		return nil, err
	}
	pairRes, edition, reqUnconsumed, err := handoffToMyntra(ctx, bundle, opt)
	if err != nil {
		var rejected *MyntraRejectedError
		if reqUnconsumed || errors.Is(err, ErrMyntraNotInstalled) || errors.As(err, &rejected) {
			undo()
		}
		return nil, err
	}

	tokenSum := sha256.Sum256([]byte(tok.Token))
	previous := c.takeBackPrevious(ctx, opt, info, recordsPath, edition.recordKey(c.target.Host, c.target.Port), PairingRecord{
		HostKey:     ssh.FingerprintSHA256(c.hostKey),
		TokenName:   tok.Name,
		TokenSHA256: hex.EncodeToString(tokenSum[:]),
		PublicKey:   pubKey,
		PairedAt:    nowFn().UTC(),
	})
	return &PairMyntraResult{
		DisplayName:   displayName,
		ServerID:      pairRes.ServerID,
		ImportedLinks: pairRes.ImportedLinks,
		LinksCount:    len(links),
		PanelAddress:  info.ListenAddr,
		TokenName:     tok.Name,
		TokenID:       tok.ID,
		VisitorName:   clientName,
		Previous:      previous,
	}, nil
}

// takeBackPrevious remembers this pairing in the records at path and, when this computer paired
// the same server before, revokes that pairing's token and removes its key, which Myntra has just
// replaced. Pairings from other computers are not on record here, so they are never touched.
func (c *Client) takeBackPrevious(ctx context.Context, opt PairMyntraOptions, info panelInfo, path, key string, cur PairingRecord) *PreviousPairing {
	if path == "" {
		return nil
	}
	prev, found, err := OpenPairingRecords(path).Swap(key, cur)
	if err != nil {
		opt.report("could not remember this pairing: " + err.Error())
		return nil
	}
	// Another host key means another machine now answers at this address.
	if !found || prev.HostKey != cur.HostKey {
		return nil
	}

	opt.report("taking back the previous pairing's token and key")
	cleanCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 20*time.Second)
	defer cancel()
	out := &PreviousPairing{TokenName: prev.TokenName}
	var problems []string
	removed, err := c.RunRoot(cleanCtx, Script{
		Name: "myntra-link-remove-key",
		Body: myntraLinkRemoveKeyBody,
		Vars: linkKeyVars("PUBKEY", prev.PublicKey),
	})
	switch answer := removed.Values()["key"]; {
	case err != nil:
		problems = append(problems, "removing its key failed: "+err.Error())
	case answer == "removed" || answer == "absent":
		out.KeyRemoved = true
	default:
		problems = append(problems, fmt.Sprintf("myntra-link-remove-key: unexpected answer %q", strings.TrimSpace(removed.Stdout)))
	}
	revoked, err := c.RunRoot(cleanCtx, Script{
		Name: "token-revoke-hash",
		Body: tokenRevokeHashBody,
		Vars: []Var{{"BIN", info.Binary}, {"DATA", info.DataDir}, {"SHA256", prev.TokenSHA256}},
	})
	switch answer := revoked.Values()["revoked"]; {
	case err != nil:
		problems = append(problems, "revoking its token failed: "+err.Error())
	case answer == "yes" || answer == "gone":
		out.TokenRevoked = true
	case answer == "unsupported":
		problems = append(problems, "the panel program is too old to revoke a token by its hash")
	default:
		problems = append(problems, fmt.Sprintf("token-revoke-hash: unexpected answer %q", strings.TrimSpace(revoked.Stdout)))
	}
	out.Problem = strings.Join(problems, "; ")
	return out
}

// PanelAddress returns the address to dial from the server, using its running panel's settings.
func (c *Client) PanelAddress(ctx context.Context) (string, error) {
	info, err := c.discoverPanelInfo(ctx)
	return info.ListenAddr, err
}

func (c *Client) discoverPanelInfo(ctx context.Context) (panelInfo, error) {
	out, err := c.RunRoot(ctx, Script{
		Name: "panel-info",
		Body: panelInfoBody,
		Vars: []Var{{"BIN", PanelBinaryPath}, {"DATA", DataDir}, {"UNIT_PATH", UnitPath}, {"PROC", "/proc"}},
	})
	if err != nil {
		return panelInfo{}, err
	}
	v := out.Values()
	return parsePanelInfo(v["exec"], v["cmdline"])
}

// parsePanelInfo extracts binary path, data dir and listen address from systemd ExecStart or
// /proc/<pid>/cmdline (cmdline wins when present, as it is what the running process actually has).
func parsePanelInfo(execLine, cmdline string) (panelInfo, error) {
	info := panelInfo{
		Binary:     PanelBinaryPath,
		DataDir:    DataDir,
		ListenAddr: PanelAddr,
	}
	var argv []string
	if raw := strings.TrimSuffix(cmdline, "\x1f"); raw != "" {
		argv = strings.Split(raw, "\x1f")
	} else if strings.TrimSpace(execLine) != "" {
		argv = splitSystemdExec(execLine)
	}
	if len(argv) == 0 {
		return info, nil
	}
	bin := strings.TrimLeft(argv[0], "-@+!:")
	if strings.HasPrefix(bin, "/") {
		info.Binary = bin
	}
	listenRaw := ""
	for i := 1; i < len(argv); i++ {
		arg := argv[i]
		if !strings.HasPrefix(arg, "-") {
			continue
		}
		trimmed := strings.TrimLeft(arg, "-")
		name, val, hasEq := strings.Cut(trimmed, "=")
		nextVal := func() (string, bool) {
			if hasEq {
				return val, true
			}
			if i+1 < len(argv) {
				i++
				return argv[i], true
			}
			return "", false
		}
		switch name {
		case "listen":
			if v, ok := nextVal(); ok {
				listenRaw = v
			}
		case "data":
			if v, ok := nextVal(); ok && v != "" {
				info.DataDir = v
			}
		case "tls-cert":
			if v, ok := nextVal(); ok && v != "" {
				info.HasTLS = true
			}
		}
	}
	if listenRaw != "" {
		norm, err := normalizePanelAddr(listenRaw)
		if err != nil {
			return panelInfo{}, fmt.Errorf("invalid panel listen address %q: %w", listenRaw, err)
		}
		info.ListenAddr = norm
	}
	return info, nil
}

// splitSystemdExec splits a systemd ExecStart value into argv tokens, handling single/double quotes.
func splitSystemdExec(s string) []string {
	var args []string
	var cur strings.Builder
	inToken := false
	quote := byte(0)
	for i := 0; i < len(s); i++ {
		ch := s[i]
		if quote != 0 {
			if ch == '\\' && quote == '"' && i+1 < len(s) {
				i++
				cur.WriteByte(s[i])
				continue
			}
			if ch == quote {
				quote = 0
				continue
			}
			cur.WriteByte(ch)
			continue
		}
		switch ch {
		case ' ', '\t', '\r', '\n':
			if inToken {
				args = append(args, cur.String())
				cur.Reset()
				inToken = false
			}
		case '\'', '"':
			quote = ch
			inToken = true
		case '\\':
			if i+1 < len(s) {
				i++
				cur.WriteByte(s[i])
				inToken = true
			}
		default:
			cur.WriteByte(ch)
			inToken = true
		}
	}
	if inToken {
		args = append(args, cur.String())
	}
	return args
}

// normalizePanelAddr validates a panel -listen address and converts wildcard hosts to loopback
// so it is safe to embed in authorized_keys permitopen="..." and dial over direct-tcpip.
func normalizePanelAddr(raw string) (string, error) {
	host, portStr, err := net.SplitHostPort(strings.TrimSpace(raw))
	if err != nil {
		return "", err
	}
	port, err := strconv.Atoi(portStr)
	if err != nil || port < 1 || port > 65535 {
		return "", fmt.Errorf("port %q out of range", portStr)
	}
	switch host {
	case "", "0.0.0.0":
		host = "127.0.0.1"
	case "::":
		host = "::1"
	}
	if net.ParseIP(host) == nil {
		if host == "" || strings.ContainsAny(host, " \t\r\n\",;'\\") {
			return "", fmt.Errorf("unsafe host %q", host)
		}
		if strings.IndexFunc(host, unicode.IsControl) >= 0 {
			return "", fmt.Errorf("control character in host %q", host)
		}
	}
	return net.JoinHostPort(host, strconv.Itoa(port)), nil
}

type createdToken struct {
	ID    int64  `json:"id"`
	Name  string `json:"name"`
	Scope string `json:"scope"`
	Token string `json:"token"`
}

func (c *Client) createPanelToken(ctx context.Context, info panelInfo, name, scope string) (createdToken, error) {
	out, err := c.RunRoot(ctx, Script{
		Name: "token-create",
		Body: tokenCreateBody,
		Vars: []Var{{"BIN", info.Binary}, {"DATA", info.DataDir}, {"NAME", name}, {"SCOPE", scope}},
	})
	if err != nil {
		return createdToken{}, err
	}
	v := out.Values()
	switch v["problem"] {
	case "not-installed", "not-deployed":
		return createdToken{}, ErrNotDeployed
	case "too-old":
		return createdToken{}, ErrPanelTooOld
	case "too-many-tokens":
		return createdToken{}, ErrTooManyTokens
	}
	raw := v["token_json"]
	if raw == "" {
		return createdToken{}, errors.New("token-create: the panel program did not return a token")
	}
	var tok createdToken
	if err := json.Unmarshal([]byte(raw), &tok); err != nil {
		return createdToken{}, fmt.Errorf("token-create: parse panel output: %w", err)
	}
	if tok.Token == "" || tok.Name == "" {
		return createdToken{}, errors.New("token-create: panel returned an empty token")
	}
	return tok, nil
}

func fetchMyntraLinks(ctx context.Context, p *panelClient, clientName string) ([]string, error) {
	var clients struct {
		Clients []struct {
			ID   int64  `json:"id"`
			Name string `json:"name"`
		} `json:"clients"`
	}
	if err := p.do(ctx, http.MethodGet, "/api/clients", nil, &clients); err != nil {
		return nil, err
	}
	var clientID int64
	for _, cl := range clients.Clients {
		if cl.Name == clientName {
			clientID = cl.ID
			break
		}
	}
	if clientID == 0 {
		var created struct {
			ID int64 `json:"id"`
		}
		req := map[string]any{"name": clientName, "quotaBytes": 0, "expiresAt": nil}
		if err := p.do(ctx, http.MethodPost, "/api/clients", req, &created); err != nil {
			return nil, err
		}
		clientID = created.ID
	}

	var share struct {
		Links []struct {
			URI string `json:"uri"`
		} `json:"links"`
	}
	if err := p.do(ctx, http.MethodGet, "/api/clients/"+strconv.FormatInt(clientID, 10)+"/share", nil, &share); err != nil {
		return nil, err
	}
	links := make([]string, 0, len(share.Links))
	for _, l := range share.Links {
		if u := strings.TrimSpace(l.URI); u != "" {
			links = append(links, u)
		}
	}
	return links, nil
}

func generateLinkKeyPair() (ssh.PublicKey, []byte, ssh.Signer, error) {
	pub, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		return nil, nil, nil, err
	}
	sshPub, err := ssh.NewPublicKey(pub)
	if err != nil {
		return nil, nil, nil, err
	}
	block, err := ssh.MarshalPrivateKey(priv, "")
	if err != nil {
		return nil, nil, nil, err
	}
	privPEM := pem.EncodeToMemory(block)
	signer, err := ssh.NewSignerFromKey(priv)
	if err != nil {
		return nil, nil, nil, err
	}
	return sshPub, privPEM, signer, nil
}

func sanitizeKeyCommentName(name string) string {
	var b strings.Builder
	prevSpace := false
	for _, r := range strings.TrimSpace(name) {
		if unicode.IsControl(r) || unicode.IsSpace(r) {
			if !prevSpace && b.Len() > 0 {
				b.WriteByte(' ')
				prevSpace = true
			}
			continue
		}
		b.WriteRune(r)
		prevSpace = false
	}
	out := strings.TrimSpace(b.String())
	if out == "" {
		return "server"
	}
	return out
}

// formatAuthorizedKeyLine builds the contract-specified authorized_keys line:
// restrict,port-forwarding,permitopen="<panelAddr>" ssh-ed25519 AAAA... myntra <name> <YYYY-MM-DD>
func formatAuthorizedKeyLine(panelAddr string, pub ssh.PublicKey, displayName string, now time.Time) (string, error) {
	addr, err := normalizePanelAddr(panelAddr)
	if err != nil {
		return "", err
	}
	pubStr := strings.TrimSpace(string(ssh.MarshalAuthorizedKey(pub)))
	safeName := sanitizeKeyCommentName(displayName)
	date := now.UTC().Format("2006-01-02")
	return fmt.Sprintf(`restrict,port-forwarding,permitopen="%s" %s myntra %s %s`, addr, pubStr, safeName, date), nil
}

func (c *Client) ensureLinkSSHDForwarding(ctx context.Context) (reloaded bool, err error) {
	out, err := c.RunRoot(ctx, Script{
		Name: "myntra-link-sshd",
		Body: myntraLinkSSHDBody,
		Vars: []Var{
			{"USER", MyntraLinkUser},
			{"DROPIN", MyntraLinkSSHDDropIn},
			{"SSHD_CONFIG", SSHDConfigPath},
		},
	})
	if err != nil {
		return false, err
	}
	switch res := out.Values()["result"]; res {
	case "already-allowed", "unknown":
		return false, nil
	case "applied":
		return true, nil
	case "no-include":
		return false, &SSHDForwardingError{Reason: "global TCP forwarding is off and /etc/ssh/sshd_config does not include /etc/ssh/sshd_config.d/"}
	case "invalid":
		return false, &SSHDForwardingError{Reason: "sshd rejected the Match User drop-in: " + lastLines(out.Stderr, 3)}
	case "leaked":
		return false, &SSHDForwardingError{Reason: "a Match User drop-in would change forwarding settings for other accounts; sshd was left unchanged"}
	case "still-off":
		return false, &SSHDForwardingError{Reason: "another sshd configuration keeps TCP forwarding disabled for " + MyntraLinkUser}
	case "reload-failed":
		return false, &SSHDForwardingError{Reason: "sshd could not be reloaded after adding the drop-in"}
	default:
		return false, fmt.Errorf("myntra-link-sshd: unexpected answer %q", strings.TrimSpace(out.Stdout))
	}
}

// verifyLinkAndFetchLinks connects from this computer as mintyx-link using the newly generated
// key (host key pinned to c.hostKey), verifies GET /api/status through direct-tcpip with the API
// token succeeds, verifies session command execution is refused, and fetches (or creates) the
// visitor's share links over that same tunnel. With clientName "" it verifies just the same but
// leaves the visitors alone and returns no links. Running the panel calls through mintyx-link
// means pairing still works even when global sshd disables forwarding for all other accounts.
func (c *Client) verifyLinkAndFetchLinks(ctx context.Context, panelAddr, token, clientName string, signer ssh.Signer, reloadRetriable bool) ([]string, error) {
	addr := c.target.Addr()
	cfg := &ssh.ClientConfig{
		User:              MyntraLinkUser,
		Auth:              []ssh.AuthMethod{ssh.PublicKeys(signer)},
		HostKeyCallback:   ssh.FixedHostKey(c.hostKey),
		HostKeyAlgorithms: hostKeyAlgorithms(c.hostKey.Type()),
		Timeout:           defaultConnectTimeout,
	}

	dialLink := func(dialCtx context.Context) (*ssh.Client, error) {
		dCtx, cancel := context.WithTimeout(dialCtx, defaultConnectTimeout)
		defer cancel()
		raw, err := (&net.Dialer{}).DialContext(dCtx, "tcp", addr)
		if err != nil {
			return nil, &UnreachableError{Addr: addr, Err: err}
		}
		if deadline, ok := dCtx.Deadline(); ok {
			_ = raw.SetDeadline(deadline)
		}
		sc, chans, reqs, err := ssh.NewClientConn(raw, addr, cfg)
		if err != nil {
			raw.Close()
			if strings.Contains(err.Error(), "unable to authenticate") {
				return nil, ErrAuth
			}
			return nil, &UnreachableError{Addr: addr, Err: err}
		}
		_ = raw.SetDeadline(time.Time{})
		return ssh.NewClient(sc, chans, reqs), nil
	}

	var linkConn *ssh.Client
	if reloadRetriable {
		err := proveAfterReload(ctx, func(pCtx context.Context) error {
			conn, dialErr := dialLink(pCtx)
			if dialErr != nil {
				return dialErr
			}
			linkConn = conn
			return nil
		})
		if err != nil {
			return nil, &LinkVerifyError{Reason: "cannot log in as " + MyntraLinkUser, Err: err}
		}
	} else {
		var err error
		linkConn, err = dialLink(ctx)
		if err != nil {
			return nil, &LinkVerifyError{Reason: "cannot log in as " + MyntraLinkUser, Err: err}
		}
	}
	defer linkConn.Close()

	// 1. Verify direct-tcpip forwarding to the panel and Bearer token authentication.
	httpClient := &http.Client{
		Timeout: 20 * time.Second,
		Transport: &http.Transport{
			DisableKeepAlives: true,
			DialContext: func(dCtx context.Context, _, _ string) (net.Conn, error) {
				return linkConn.DialContext(dCtx, "tcp", panelAddr)
			},
		},
	}
	defer httpClient.CloseIdleConnections()

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, "http://"+panelAddr+"/api/status", nil)
	if err != nil {
		return nil, &LinkVerifyError{Reason: "build status request", Err: err}
	}
	req.Header.Set("Authorization", "Bearer "+token)
	resp, err := httpClient.Do(req)
	if err != nil {
		return nil, &LinkVerifyError{Reason: "cannot reach panel through restricted SSH tunnel", Err: err}
	}
	body, readErr := io.ReadAll(io.LimitReader(resp.Body, 64<<10))
	resp.Body.Close()
	if readErr != nil {
		return nil, &LinkVerifyError{Reason: "read panel status through tunnel", Err: readErr}
	}
	if resp.StatusCode != http.StatusOK {
		return nil, &LinkVerifyError{Reason: fmt.Sprintf("panel /api/status answered HTTP %d", resp.StatusCode)}
	}
	var statusPayload map[string]any
	if err := json.Unmarshal(body, &statusPayload); err != nil {
		return nil, &LinkVerifyError{Reason: "panel /api/status did not return JSON", Err: err}
	}

	// 2. Verify command execution is refused (either session/exec rejected or nologin exits non-zero).
	if sess, err := linkConn.NewSession(); err == nil {
		execErr := sess.Run("true")
		_ = sess.Close()
		if execErr == nil {
			return nil, &LinkVerifyError{Reason: MyntraLinkUser + " was able to execute a shell command; refusing to pair"}
		}
	}

	// 3. Reuse or create the visitor and fetch share links using the verified tunnel and token.
	if clientName == "" {
		// An empty array, never null: Myntra refuses a bundle whose links are not an array.
		return []string{}, nil
	}
	p := newPanelClient(panelAddr, token, func(dCtx context.Context, target string) (net.Conn, error) {
		return linkConn.DialContext(dCtx, "tcp", target)
	})
	defer p.close()
	if _, port, err := net.SplitHostPort(panelAddr); err == nil {
		p.host = net.JoinHostPort(c.target.Host, port)
	}
	return fetchMyntraLinks(ctx, p, clientName)
}

func newPairingID() (string, error) {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	return hex.EncodeToString(b[:]), nil
}

func buildPairingBundle(now time.Time, name, host string, port int, hostKey, privateKey, panelAddr, token string, links []string) (PairingBundle, error) {
	id, err := newPairingID()
	if err != nil {
		return PairingBundle{}, err
	}
	if links == nil {
		links = []string{}
	}
	return PairingBundle{
		Version:   1,
		ID:        id,
		CreatedAt: now.UTC().Format(time.RFC3339),
		Name:      name,
		SSH: PairingSSH{
			Host:       host,
			Port:       port,
			User:       MyntraLinkUser,
			HostKey:    hostKey,
			PrivateKey: privateKey,
		},
		Panel: PairingPanel{
			Address: panelAddr,
			Token:   token,
		},
		Links: links,
	}, nil
}

func encodeBundleJSON(b PairingBundle) ([]byte, error) {
	var buf bytes.Buffer
	enc := json.NewEncoder(&buf)
	enc.SetEscapeHTML(false)
	if err := enc.Encode(b); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

// writePairingBundle writes <id>.json atomically via <id>.json.tmp with user-only permissions.
func writePairingBundle(inboxDir string, bundle PairingBundle) (string, error) {
	if inboxDir == "" {
		return "", errors.New("pairing inbox directory is empty")
	}
	if fi, err := os.Lstat(inboxDir); err == nil {
		if fi.Mode()&os.ModeSymlink != 0 {
			return "", fmt.Errorf("pairing inbox %s is a symbolic link", inboxDir)
		}
		if !fi.IsDir() {
			return "", fmt.Errorf("pairing inbox %s is not a directory", inboxDir)
		}
	} else if !errors.Is(err, fs.ErrNotExist) {
		return "", err
	}
	if err := os.MkdirAll(inboxDir, 0o700); err != nil {
		return "", err
	}
	if runtime.GOOS != "windows" {
		if err := os.Chmod(inboxDir, 0o700); err != nil {
			return "", err
		}
	}

	data, err := encodeBundleJSON(bundle)
	if err != nil {
		return "", err
	}
	finalPath := filepath.Join(inboxDir, bundle.ID+".json")
	tmpPath := finalPath + ".tmp"
	f, err := os.OpenFile(tmpPath, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o600)
	if err != nil {
		return "", err
	}
	cleanTmp := true
	defer func() {
		if cleanTmp {
			_ = os.Remove(tmpPath)
		}
	}()
	if runtime.GOOS != "windows" {
		if err := f.Chmod(0o600); err != nil {
			_ = f.Close()
			return "", err
		}
	}
	if _, err := f.Write(data); err != nil {
		_ = f.Close()
		return "", err
	}
	if err := f.Sync(); err != nil {
		_ = f.Close()
		return "", err
	}
	if err := f.Close(); err != nil {
		return "", err
	}
	if err := os.Rename(tmpPath, finalPath); err != nil {
		return "", err
	}
	cleanTmp = false
	return finalPath, nil
}

// removeIfExists removes path and reports whether this call removed it. A request Myntra still
// holds open (Windows refuses the delete) counts as consumed, so its key is not taken back.
func removeIfExists(path string) bool {
	return os.Remove(path) == nil
}

// pairTarget is an inbox a bundle can be written to and the launch that has its Myntra read it.
type pairTarget struct {
	edition myntraEdition
	inbox   string
	open    func(ctx context.Context) error
}

func (opt PairMyntraOptions) pairTargets() ([]pairTarget, error) {
	if opt.InboxDir != "" || opt.OpenPair != nil {
		t := pairTarget{edition: standardMyntra, inbox: opt.InboxDir, open: opt.OpenPair}
		if t.inbox == "" {
			var err error
			if t.inbox, err = pairingInboxDir(standardMyntra); err != nil {
				return nil, err
			}
		}
		if t.open == nil {
			t.open = func(ctx context.Context) error { return openMyntraPair(ctx, standardMyntra) }
		}
		return []pairTarget{t}, nil
	}
	var targets []pairTarget
	for _, e := range myntraEditions {
		if !myntraMayHandle(e) {
			continue
		}
		inbox, err := pairingInboxDir(e)
		if err != nil {
			return nil, err
		}
		targets = append(targets, pairTarget{
			edition: e,
			inbox:   inbox,
			open:    func(ctx context.Context) error { return openMyntraPair(ctx, e) },
		})
	}
	if len(targets) == 0 {
		return nil, ErrMyntraNotInstalled
	}
	return targets, nil
}

// handoffToMyntra also answers which edition took the bundle.
func handoffToMyntra(ctx context.Context, bundle PairingBundle, opt PairMyntraOptions) (PairingResult, myntraEdition, bool, error) {
	targets, err := opt.pairTargets()
	if err != nil {
		return PairingResult{}, myntraEdition{}, true, err
	}
	waitTimeout := opt.WaitTimeout
	if waitTimeout <= 0 {
		waitTimeout = DefaultPairWaitTimeout
	}
	poll := opt.PollInterval
	if poll <= 0 {
		poll = defaultPairPollInterval
	}
	return handoffTo(ctx, bundle, targets, waitTimeout, poll)
}

// handoffTo writes the bundle to the first target whose Myntra is installed. A target found
// missing only when launched leaves no request behind, nor the folders written for it.
func handoffTo(ctx context.Context, bundle PairingBundle, targets []pairTarget, waitTimeout, poll time.Duration) (PairingResult, myntraEdition, bool, error) {
	for _, t := range targets {
		created := missingDirs(t.inbox)
		reqPath, err := writePairingBundle(t.inbox, bundle)
		if err != nil {
			return PairingResult{}, t.edition, true, fmt.Errorf("write pairing bundle: %w", err)
		}
		if err := t.open(ctx); err != nil {
			_ = os.Remove(reqPath)
			if errors.Is(err, ErrMyntraNotInstalled) {
				for _, dir := range created {
					_ = os.Remove(dir)
				}
				continue
			}
			return PairingResult{}, t.edition, true, err
		}
		res, unconsumed, err := waitForPairingResult(ctx, t.inbox, bundle.ID, waitTimeout, poll)
		return res, t.edition, unconsumed, err
	}
	return PairingResult{}, myntraEdition{}, true, ErrMyntraNotInstalled
}

// missingDirs lists dir and those of its parents that do not exist yet, innermost first.
func missingDirs(dir string) []string {
	var missing []string
	for d := filepath.Clean(dir); ; {
		if _, err := os.Lstat(d); !errors.Is(err, fs.ErrNotExist) {
			return missing
		}
		missing = append(missing, d)
		parent := filepath.Dir(d)
		if parent == d {
			return missing
		}
		d = parent
	}
}

func waitForPairingResult(ctx context.Context, inboxDir, id string, timeout, poll time.Duration) (PairingResult, bool, error) {
	reqPath := filepath.Join(inboxDir, id+".json")
	resPath := filepath.Join(inboxDir, id+".result.json")

	deadline := time.Now().Add(timeout)
	badReads := 0
	for {
		fi, err := os.Lstat(resPath)
		if err == nil {
			if fi.Mode()&os.ModeSymlink != 0 || !fi.Mode().IsRegular() {
				_ = os.Remove(resPath)
				removed := removeIfExists(reqPath)
				return PairingResult{}, removed, errors.New("Myntra pairing result is not a regular file")
			}
			if fi.Size() > maxPairingResultBytes {
				_ = os.Remove(resPath)
				removed := removeIfExists(reqPath)
				return PairingResult{}, removed, errors.New("Myntra pairing result is unexpectedly large")
			}
			data, readErr := os.ReadFile(resPath)
			if readErr == nil {
				var res PairingResult
				if jsonErr := json.Unmarshal(data, &res); jsonErr == nil && res.Version == 1 && res.ID == id {
					_ = os.Remove(resPath)
					_ = os.Remove(reqPath)
					if !res.OK {
						code, msg := "error", ""
						if res.Error != nil {
							if res.Error.Code != "" {
								code = res.Error.Code
							}
							msg = res.Error.Message
						}
						return res, false, &MyntraRejectedError{Code: code, Message: msg}
					}
					return res, false, nil
				}
			}
			badReads++
			if badReads >= 5 {
				_ = os.Remove(resPath)
				removed := removeIfExists(reqPath)
				return PairingResult{}, removed, errors.New("Myntra wrote a malformed pairing result")
			}
		} else if !errors.Is(err, fs.ErrNotExist) {
			removed := removeIfExists(reqPath)
			return PairingResult{}, removed, err
		}

		remaining := time.Until(deadline)
		if remaining <= 0 {
			removed := removeIfExists(reqPath)
			return PairingResult{}, removed, ErrMyntraNotResponding
		}
		sleep := poll
		if remaining < sleep {
			sleep = remaining
		}
		timer := time.NewTimer(sleep)
		select {
		case <-ctx.Done():
			timer.Stop()
			removed := removeIfExists(reqPath)
			return PairingResult{}, removed, ctx.Err()
		case <-timer.C:
		}
	}
}
