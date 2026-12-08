package deploy

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"net/http"
	"path"
	"strconv"
	"strings"
	"time"
)

// AdminUser is the panel account the deployer creates on a fresh server.
const AdminUser = "admin"

type StepID string

const (
	StepInspect  StepID = "inspect"
	StepPanel    StepID = "panel"
	StepXray     StepID = "xray"
	StepService  StepID = "service"
	StepSetup    StepID = "setup"
	StepLine     StepID = "line"
	StepFirewall StepID = "firewall"
	// StepMyntra is an optional post-deploy step run when pairing with local Myntra.
	StepMyntra StepID = "myntra"
)

// Steps lists every step in the order Deploy runs them.
var Steps = []StepID{StepInspect, StepPanel, StepXray, StepService, StepSetup, StepLine, StepFirewall}

type StepStatus string

const (
	StatusRunning StepStatus = "running"
	StatusDone    StepStatus = "done"
	StatusSkipped StepStatus = "skipped"
	StatusFailed  StepStatus = "failed"
)

// Regions are the codes the panel's draft endpoint understands; "" means "not sure".
var Regions = []string{"jp", "kr", "hk", "tw", "sg", "us", "eu", "other"}

var (
	// ErrNoPayload means this build of the deployer carries no panel binary for the server's CPU.
	ErrNoPayload = errors.New("this build does not include the panel program for the server")
	// ErrNoCoverSite means the panel found no website it could use as the REALITY cover site.
	ErrNoCoverSite = errors.New("the panel found no reachable cover site for REALITY")
	// ErrPanelNotAnswering means the service was started but its API never came up.
	ErrPanelNotAnswering = errors.New("the panel was started but does not answer")
	// ErrPanelTaken means a panel this run installed had an admin before the deployer made one.
	// Setting a new panel up takes the key only root can read, so someone else acts as root on
	// the server.
	ErrPanelTaken = errors.New("someone else set up the panel while it was being installed: it had no database " +
		"when this run started it, yet it already has an admin; doing that takes root on the server")
)

// UnsupportedError means the server is not something the deployer can set up.
type UnsupportedError struct{ Reason string }

func (e *UnsupportedError) Error() string { return "unsupported server: " + e.Reason }

type Request struct {
	// Region is one of Regions or "".
	Region string
	// ClientName names the first client; empty means "Device 1".
	ClientName string
	// PanelBinary returns the Linux panel executable for "amd64" or "arm64", or ErrNoPayload.
	PanelBinary func(arch string) ([]byte, error)
	// Report is called as each step starts and ends; nil is allowed.
	Report func(step StepID, status StepStatus, detail string)
	// PanelWait bounds how long the freshly started panel may take to answer; zero means 45s.
	PanelWait time.Duration
	// AdminPassword is the password an earlier run set for the admin account. With it a retry
	// logs in and finishes the line and firewall steps instead of treating the panel as someone else's.
	AdminPassword string
	// AdminUser is the account a fresh panel gets, and the one AdminPassword signs in as;
	// empty means AdminUser.
	AdminUser string
	// GeoDir is an absolute directory on the server holding the geoip.dat and geosite.dat
	// Xray should read, passed to the panel as -geo-dir; the deployer never writes there.
	// Empty means the files beside Xray. The service unit is rewritten on every deploy, so a
	// later deploy without GeoDir goes back to those.
	GeoDir string
	// UpdateGeo replaces the geo files beside Xray with the release's. Without it, files
	// already there are kept, also when Xray is upgraded.
	UpdateGeo bool
	// SkipFirstLine ends the deploy once the admin is set up: no line, no visitor, no firewall
	// change, and Region and ClientName go unused. It is for a server 3x-ui still runs on, whose
	// data mintyx import-3xui is to move in: the import only fills an empty panel, and the panel
	// would free 443 for the first line by stopping whatever holds it, likely 3x-ui's Xray.
	SkipFirstLine bool
}

// Result is filled in as far as the deploy got, also when Deploy returns an error:
// an admin password that was already set on the server must still reach the user.
type Result struct {
	Arch            string
	AlreadyDeployed bool
	AdminUser       string
	AdminPassword   string
	Link            string
	LineName        string
	Port            int
	// Firewall is "ufw", "firewalld" or "none".
	Firewall string
	// LineSkipped means the run stopped after the admin, as Request.SkipFirstLine asked.
	LineSkipped bool
}

type deployRun struct {
	c   *Client
	req Request
	res *Result
	cur StepID
}

func (d *deployRun) report(step StepID, status StepStatus, detail string) {
	if d.req.Report != nil {
		d.req.Report(step, status, detail)
	}
}

// step runs fn between a "running" and a "done"/"failed" report; fn returns the detail shown when done.
func (d *deployRun) step(id StepID, fn func() (string, error)) error {
	d.cur = id
	d.report(id, StatusRunning, "")
	detail, err := fn()
	if err != nil {
		d.report(id, StatusFailed, err.Error())
		return err
	}
	d.report(id, StatusDone, detail)
	return nil
}

func goArch(uname string) (string, bool) {
	switch uname {
	case "x86_64", "amd64":
		return "amd64", true
	case "aarch64", "arm64":
		return "arm64", true
	}
	return "", false
}

// Inspection is what a look at the server found, before anything on it was changed.
type Inspection struct {
	// OS and Machine are what `uname -s` and `uname -m` printed.
	OS      string
	Machine string
	// Arch is Machine as a Go architecture, "" when the panel is not built for it.
	Arch    string
	Systemd bool
}

// Supported returns *UnsupportedError when the deployer cannot set this server up.
func (in Inspection) Supported() error {
	switch {
	case in.OS != "Linux":
		return &UnsupportedError{Reason: "it runs " + in.OS + ", not Linux"}
	case in.Arch == "":
		return &UnsupportedError{Reason: "its CPU is " + in.Machine + "; only x86_64 and arm64 are supported"}
	case !in.Systemd:
		return &UnsupportedError{Reason: "it does not use systemd"}
	}
	return nil
}

// Inspect reads the server's OS, CPU and init system. It changes nothing on the server.
func (c *Client) Inspect(ctx context.Context) (Inspection, error) {
	out, err := c.RunRoot(ctx, Script{Name: "inspect", Body: inspectBody})
	if err != nil {
		return Inspection{}, err
	}
	v := out.Values()
	arch, _ := goArch(v["arch"])
	return Inspection{OS: v["os"], Machine: v["arch"], Arch: arch, Systemd: v["systemd"] == "1"}, nil
}

// Deploy prepares the server and creates the first line, unless req.SkipFirstLine. Every step is
// safe to repeat.
func (c *Client) Deploy(ctx context.Context, req Request) (*Result, error) {
	if !req.SkipFirstLine && req.Region != "" && !contains(Regions, req.Region) {
		return nil, fmt.Errorf("unknown region %q", req.Region)
	}
	if req.GeoDir != "" && !ValidGeoDir(req.GeoDir) {
		return nil, fmt.Errorf("geo directory %q must be an absolute path of letters, digits and ._-/", req.GeoDir)
	}
	if req.PanelBinary == nil {
		return nil, ErrNoPayload
	}
	d := &deployRun{c: c, req: req, res: &Result{}}
	return d.res, d.run(ctx)
}

// ValidGeoDir says whether dir can be Request.GeoDir: an absolute path free of anything systemd
// would split or expand in ExecStart.
func ValidGeoDir(dir string) bool {
	if len(dir) < 2 || dir[0] != '/' || strings.Contains(dir, "//") || strings.Contains(dir, "/../") || strings.HasSuffix(dir, "/..") {
		return false
	}
	for _, r := range dir {
		if !(r >= 'a' && r <= 'z' || r >= 'A' && r <= 'Z' || r >= '0' && r <= '9' || strings.ContainsRune("._-/", r)) {
			return false
		}
	}
	return true
}

func contains(list []string, v string) bool {
	for _, s := range list {
		if s == v {
			return true
		}
	}
	return false
}

func (d *deployRun) run(ctx context.Context) error {
	var binary []byte
	if err := d.step(StepInspect, func() (string, error) {
		host, err := d.c.Inspect(ctx)
		if err != nil {
			return "", err
		}
		if err := host.Supported(); err != nil {
			return "", err
		}
		d.res.Arch = host.Arch
		// Asked for here so a build without the payload stops before anything is changed.
		if binary, err = d.req.PanelBinary(host.Arch); err != nil {
			return "", err
		}
		return "linux/" + host.Arch, nil
	}); err != nil {
		return err
	}

	restartService := false
	if err := d.step(StepPanel, func() (string, error) {
		sum := sha256.Sum256(binary)
		have, err := d.c.remoteSHA256(ctx, PanelBinaryPath)
		if err != nil {
			return "", err
		}
		if have == hex.EncodeToString(sum[:]) {
			return "unchanged", nil
		}
		restartService = true
		return "uploaded", d.c.Upload(ctx, bytes.NewReader(binary), PanelBinaryPath, "0755")
	}); err != nil {
		return err
	}

	if err := d.step(StepXray, func() (string, error) {
		asset := xrayAssets[d.res.Arch]
		updateGeo := "0"
		if d.req.UpdateGeo {
			updateGeo = "1"
		}
		out, err := d.c.RunRoot(ctx, Script{Name: "xray-install", Body: xrayInstallBody, Vars: []Var{
			{"DIR", XrayDir}, {"VERSION", XrayVersion}, {"BASE", xrayReleaseBase},
			{"ASSET", asset.name}, {"PINNED", asset.sha256}, {"UPDATE_GEO", updateGeo},
		}})
		if err != nil {
			return "", xrayProblem(out, err)
		}
		values := out.Values()
		geo := values["geo"]
		if (d.req.GeoDir == "" || path.Clean(d.req.GeoDir) == XrayDir) && (geo == "updated" || geo == "installed") {
			restartService = true
		}
		caddy, replaced := d.installCaddy(ctx)
		if replaced {
			// The running panel keeps the old Caddy until it restarts.
			restartService = true
		}
		return XrayVersion + " " + values["xray"] + ", geo files " + geo + "; " + caddy, nil
	}); err != nil {
		return err
	}

	p := d.c.panel()
	defer p.close()
	var session struct {
		NeedsSetup bool `json:"needsSetup"`
	}
	newDatabase := false
	if err := d.step(StepService, func() (string, error) {
		restart := "0"
		if restartService {
			restart = "1"
		}
		out, err := d.c.RunRoot(ctx, Script{Name: "service", Body: serviceBody, Vars: []Var{
			{"DATA", DataDir}, {"UNIT_PATH", UnitPath}, {"UNIT", unitFor(d.req.GeoDir)}, {"RESTART", restart},
			{"BIN", PanelBinaryPath}, {"PROC", "/proc"},
		}})
		if err != nil {
			return "", err
		}
		newDatabase = out.Values()["database"] == "new"
		if err := d.waitForPanel(ctx, p, &session); err != nil {
			return "", err
		}
		return out.Values()["service"], nil
	}); err != nil {
		return err
	}

	if !session.NeedsSetup && newDatabase {
		// Nobody but the deployer had any business making this panel's admin.
		return d.step(StepSetup, func() (string, error) { return "", ErrPanelTaken })
	}
	if !session.NeedsSetup && d.req.AdminPassword == "" {
		// Someone already chose this panel's password; the deployer has no business guessing it.
		d.res.AlreadyDeployed = true
		for _, id := range []StepID{StepSetup, StepLine, StepFirewall} {
			d.report(id, StatusSkipped, "")
		}
		return nil
	}

	admin := d.req.AdminUser
	if admin == "" {
		admin = AdminUser
	}
	if err := d.step(StepSetup, func() (string, error) {
		if session.NeedsSetup {
			key, err := d.setupKey(ctx)
			if err != nil {
				return "", err
			}
			password, err := newPassword()
			if err != nil {
				return "", err
			}
			creds := map[string]string{"username": admin, "password": password, "setupKey": key}
			if err := p.do(ctx, http.MethodPost, "/api/setup", creds, nil); err != nil {
				return "", err
			}
			d.res.AdminUser, d.res.AdminPassword = admin, password
			settings := map[string]string{"publicHost": d.c.target.Host, "subscriptionBaseUrl": ""}
			return "", p.do(ctx, http.MethodPut, "/api/settings", settings, nil)
		}
		// An earlier run set the password and stopped later on, or finished and the link is
		// wanted again; pick up where it left off.
		d.res.AdminUser, d.res.AdminPassword = admin, d.req.AdminPassword
		creds := map[string]string{"username": admin, "password": d.req.AdminPassword}
		if err := p.do(ctx, http.MethodPost, "/api/login", creds, nil); err != nil {
			return "", err
		}
		// The panel may have been in use for months: the addresses its owner chose stay, and the
		// server's own address only fills a public host that was never set.
		var current struct {
			PublicHost          string `json:"publicHost"`
			SubscriptionBaseURL string `json:"subscriptionBaseUrl"`
		}
		if err := p.do(ctx, http.MethodGet, "/api/settings", nil, &current); err != nil {
			return "", err
		}
		if current.PublicHost != "" {
			return "resumed", nil
		}
		settings := map[string]string{"publicHost": d.c.target.Host, "subscriptionBaseUrl": current.SubscriptionBaseURL}
		return "resumed", p.do(ctx, http.MethodPut, "/api/settings", settings, nil)
	}); err != nil {
		return err
	}

	if d.req.SkipFirstLine {
		d.res.LineSkipped = true
		for _, id := range []StepID{StepLine, StepFirewall} {
			d.report(id, StatusSkipped, "")
		}
		return nil
	}

	if err := d.step(StepLine, func() (string, error) { return d.createLine(ctx, p) }); err != nil {
		return err
	}

	return d.step(StepFirewall, func() (string, error) {
		out, err := d.c.RunRoot(ctx, Script{Name: "firewall", Body: firewallBody, Vars: []Var{{"PORT", strconv.Itoa(d.res.Port)}}})
		if err != nil {
			return "", err
		}
		d.res.Firewall = out.Values()["firewall"]
		return d.res.Firewall, nil
	})
}

func xrayProblem(out Output, err error) error {
	switch out.Values()["problem"] {
	case "no-downloader":
		return fmt.Errorf("the server has neither curl nor wget and none could be installed: %w", err)
	case "download":
		return fmt.Errorf("the server could not download Xray from GitHub: %w", err)
	case "digest":
		return fmt.Errorf("the Xray download does not match its published checksum, nothing was installed: %w", err)
	case "unpack":
		return fmt.Errorf("the server could not unpack the Xray archive: %w", err)
	case "not-runnable":
		return fmt.Errorf("Xray was installed but does not run on this server: %w", err)
	}
	return err
}

// setupKey reads the key a panel without an admin asks its setup for, from the file only root
// can read.
func (d *deployRun) setupKey(ctx context.Context) (string, error) {
	out, err := d.c.RunRoot(ctx, Script{Name: "setup-key", Body: setupKeyBody, Vars: []Var{{"DATA", DataDir}}})
	if err != nil {
		return "", err
	}
	key := out.Values()["key"]
	if key == "" {
		return "", fmt.Errorf("the panel keeps no setup key in %s/setup-key; restart it with systemctl restart mintyx, then deploy again", DataDir)
	}
	return key, nil
}

func (d *deployRun) waitForPanel(ctx context.Context, p *panelClient, session any) error {
	wait := d.req.PanelWait
	if wait == 0 {
		wait = 45 * time.Second
	}
	deadline := time.Now().Add(wait)
	for {
		err := p.do(ctx, http.MethodGet, "/api/session", nil, session)
		if err == nil {
			return nil
		}
		if ctx.Err() != nil {
			return ctx.Err()
		}
		if time.Now().After(deadline) {
			msg := err.Error()
			if out, logErr := d.c.RunRoot(ctx, Script{Name: "service-log", Body: serviceLogBody}); logErr == nil {
				if tail := lastLines(out.Stdout, 8); tail != "" {
					msg += "\n" + tail
				}
			}
			return fmt.Errorf("%w: %s", ErrPanelNotAnswering, msg)
		}
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(500 * time.Millisecond):
		}
	}
}

type panelLine struct {
	ID       int64  `json:"id"`
	Name     string `json:"name"`
	Port     int    `json:"port"`
	Protocol string `json:"protocol"`
	Enabled  bool   `json:"enabled"`
}

// createLine is safe to repeat: a retry reuses the line and client an earlier run already made.
func (d *deployRun) createLine(ctx context.Context, p *panelClient) (string, error) {
	var lines struct {
		Lines []panelLine `json:"lines"`
	}
	if err := p.do(ctx, http.MethodGet, "/api/lines", nil, &lines); err != nil {
		return "", err
	}
	hasReality := false
	var enabled []panelLine
	for _, l := range lines.Lines {
		if l.Protocol != "vless-reality" {
			continue
		}
		hasReality = true
		if l.Enabled {
			enabled = append(enabled, l)
		}
	}
	if len(enabled) == 0 {
		if hasReality {
			return "", errors.New("all existing REALITY lines are disabled; enable one in the panel before retrying")
		}
		var line panelLine
		if err := d.draftAndCreateLine(ctx, p, &line); err != nil {
			return "", err
		}
		enabled = append(enabled, line)
	}

	var clients struct {
		Clients []struct {
			ID   int64  `json:"id"`
			Name string `json:"name"`
		} `json:"clients"`
	}
	if err := p.do(ctx, http.MethodGet, "/api/clients", nil, &clients); err != nil {
		return "", err
	}
	// A named client is found by its name. With no name, the panel's first client stands for the
	// one an earlier run made, so asking again for the link adds nobody.
	name := d.req.ClientName
	var clientID int64
	for _, c := range clients.Clients {
		if (name == "" || c.Name == name) && (clientID == 0 || c.ID < clientID) {
			clientID = c.ID
			if name != "" {
				break
			}
		}
	}
	if name == "" {
		name = "Device 1"
	}
	if clientID == 0 {
		var client struct {
			ID int64 `json:"id"`
		}
		newClient := map[string]any{"name": name, "quotaBytes": 0, "expiresAt": nil}
		if err := p.do(ctx, http.MethodPost, "/api/clients", newClient, &client); err != nil {
			return "", err
		}
		clientID = client.ID
	}
	var share struct {
		Links []struct {
			LineID int64  `json:"lineId"`
			URI    string `json:"uri"`
		} `json:"links"`
	}
	if err := p.do(ctx, http.MethodGet, "/api/clients/"+strconv.FormatInt(clientID, 10)+"/share", nil, &share); err != nil {
		return "", err
	}
	links := make(map[int64]string, len(share.Links))
	for _, l := range share.Links {
		if strings.HasPrefix(l.URI, "vless://") {
			links[l.LineID] = l.URI
		}
	}
	for _, line := range enabled {
		if link := links[line.ID]; link != "" {
			d.res.LineName, d.res.Port, d.res.Link = line.Name, line.Port, link
			return "port " + strconv.Itoa(line.Port), nil
		}
	}
	return "", errors.New("the selected visitor has no share link for an enabled REALITY line; check the visitor's line access in the panel")
}

func (d *deployRun) draftAndCreateLine(ctx context.Context, p *panelClient, line *panelLine) error {
	draftReq := map[string]string{"protocol": "vless-reality"}
	if d.req.Region != "" {
		draftReq["region"] = d.req.Region
	}
	// The draft is passed back as it came, so fields this program does not know survive.
	var draft map[string]any
	if err := p.do(ctx, http.MethodPost, "/api/lines/draft", draftReq, &draft); err != nil {
		return err
	}
	reality, _ := draft["reality"].(map[string]any)
	if site, _ := reality["serverName"].(string); site == "" {
		return ErrNoCoverSite
	}
	return p.do(ctx, http.MethodPost, "/api/lines", draft, line)
}

// newPassword returns 144 random bits as 24 URL-safe characters.
func newPassword() (string, error) {
	var b [18]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	return base64.RawURLEncoding.EncodeToString(b[:]), nil
}
