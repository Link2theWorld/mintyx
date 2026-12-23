package hostapps

import (
	"cmp"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"net"
	"net/http"
	"net/url"
	"path"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Docker is asked over the engine's own socket, not through the docker command: the command rounds
// sizes to three digits and says why it failed in prose, where the engine gives bytes and a status.

// Docker is the engine on this host with what it holds.
type Docker struct {
	Installed  bool
	Running    bool
	Version    string
	Containers []DockerContainer
	Images     []DockerImage
	// Usage is empty while the first measurement, or the first after a removal, takes longer than a
	// request waits for it.
	Usage []DockerUsage
}

type DockerContainer struct {
	ID        string
	Name      string
	Image     string
	State     string // created, running, paused, restarting, removing, exited or dead
	Status    string // Docker's own words, e.g. "Exited (3) 5 seconds ago"
	Health    string // healthy, unhealthy, starting, or "" without a health check
	Ports     []DockerPort
	Project   string // the compose project
	CreatedAt time.Time
}

// DockerPort is a container's port published on this host.
type DockerPort struct {
	Address   string
	Host      int
	Container int
	Proto     string
}

type DockerImage struct {
	ID         string
	Name       string // its tags; without any, the repository it came from, or ""
	Size       int64
	CreatedAt  time.Time
	Containers int // made from it, stopped ones too
}

// DockerUsage is what one kind of thing takes on disk. Reclaimable is the part nothing uses.
type DockerUsage struct {
	Kind        string // images, containers, volumes or cache
	Size        int64
	Reclaimable int64
}

// DockerStats is what a running container uses now. CPUPercent is 100 for one core fully used.
type DockerStats struct {
	ID         string
	CPUPercent float64
	MemUsed    uint64
	MemLimit   uint64
	NetRx      uint64
	NetTx      uint64
}

var (
	ErrUnknownContainer = errors.New("hostapps: no such container")
	ErrUnknownImage     = errors.New("hostapps: no such image")
)

const (
	dockerSocket = "/var/run/docker.sock"
	// dockerAPIMinor is the 1.x version of the engine's API this file is written for, Debian 13's.
	// 1.52 lays /system/df out anew.
	dockerAPIMinor  = 45
	dockerRead      = 20 * time.Second
	dockerChange    = 2 * time.Minute
	dockerPrune     = 10 * time.Minute
	dockerMeasure   = 5 * time.Minute
	dockerSettle    = 2 * time.Second
	dockerUsageKeep = time.Minute
	dockerUsageWait = 3 * time.Second
	dockerLogLines  = 200
	// Longer than maxLineLen: a program that logs JSON puts the reason near the end of the line.
	maxDockerLine = 2000
	maxDockerLog  = 8 << 20
	maxDockerJSON = 64 << 20
)

var (
	containerID = regexp.MustCompile(`^[0-9a-f]{64}$`)
	imageID     = regexp.MustCompile(`^sha256:[0-9a-f]{64}$`)
	// ansiCodes are the colours and cursor moves programs print for a terminal.
	ansiCodes = regexp.MustCompile(`\x1b(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1b]*(?:\x07|\x1b\\)|[@-Z\\-_])`)
)

// dockerError is a request the engine refused. A caller that has no better name for the status
// passes it on as the *ToolError it wraps.
type dockerError struct {
	status int
	tool   *ToolError
}

func (e *dockerError) Error() string { return e.tool.Error() }
func (e *dockerError) Unwrap() error { return e.tool }

// dockerFail names the statuses that say what is wrong with the request.
func dockerFail(err, unknown error) error {
	var de *dockerError
	if errors.As(err, &de) {
		switch de.status {
		case http.StatusNotFound:
			return unknown
		case http.StatusConflict:
			return ErrState
		}
	}
	return err
}

type dockerClient struct {
	http    *http.Client
	api     string // the path every request starts with
	version string
}

// docker connects to the engine, or answers ErrState when it is not running.
func (m *Manager) docker(ctx context.Context) (*dockerClient, error) {
	if m.Unsupported() != "" {
		return nil, ErrUnsupported
	}
	ctx, cancel := context.WithTimeout(ctx, versionTimeout)
	defer cancel()
	// Where only the service was stopped, systemd still holds the socket and connecting to it would
	// start Docker again; looking at the window must not.
	out, _ := m.tool(ctx, nil, "systemctl", "is-active", "docker.service", "docker.socket")
	if st := strings.Fields(string(out)); len(st) == 2 && st[1] == "active" && st[0] != "active" && st[0] != "reloading" {
		return nil, ErrState
	}
	socket := path.Join(m.fsRoot, dockerSocket)
	c := &dockerClient{http: &http.Client{Transport: &http.Transport{
		DialContext: func(ctx context.Context, _, _ string) (net.Conn, error) {
			var d net.Dialer
			return d.DialContext(ctx, "unix", socket)
		},
		DisableKeepAlives: true,
	}}}
	var v struct {
		Version string
		API     string `json:"ApiVersion"`
		MinAPI  string `json:"MinAPIVersion"`
	}
	if err := c.get(ctx, "/version", nil, &v); err != nil {
		return nil, err
	}
	c.version, _, _ = strings.Cut(v.Version, "+")
	c.api = "/v1." + strconv.Itoa(max(min(dockerAPIMinor, apiMinor(v.API)), apiMinor(v.MinAPI)))
	return c, nil
}

func apiMinor(v string) int {
	_, minor, _ := strings.Cut(v, ".")
	n, _ := strconv.Atoi(minor)
	return n
}

// do sends one request. The caller closes the body.
func (c *dockerClient) do(ctx context.Context, method, path string, query url.Values) (*http.Response, error) {
	u := url.URL{Scheme: "http", Host: "docker", Path: c.api + path, RawQuery: query.Encode()}
	req, err := http.NewRequestWithContext(ctx, method, u.String(), nil)
	if err != nil {
		return nil, err
	}
	resp, err := c.http.Do(req)
	if err != nil {
		var oe *net.OpError
		switch {
		case errors.Is(err, context.Canceled):
			return nil, err
		case errors.Is(err, context.DeadlineExceeded):
			return nil, &ToolError{Command: "docker", Output: "Docker did not finish in time"}
		case errors.As(err, &oe) && oe.Op == "dial":
			return nil, ErrState
		}
		return nil, toolError("docker", nil, nil, err)
	}
	if resp.StatusCode < 400 {
		return resp, nil
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 64<<10))
	var e struct {
		Message string `json:"message"`
	}
	if json.Unmarshal(body, &e) == nil && e.Message != "" {
		body = []byte(e.Message)
	}
	return nil, &dockerError{status: resp.StatusCode, tool: toolError("docker", nil, body, errors.New(resp.Status))}
}

// call sends one request and decodes the answer into out, unless that is nil.
func (c *dockerClient) call(ctx context.Context, method, path string, query url.Values, out any) error {
	resp, err := c.do(ctx, method, path, query)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if out == nil {
		return nil
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, maxDockerJSON)).Decode(out); err != nil {
		return fmt.Errorf("docker: %s: %w", path, err)
	}
	return nil
}

func (c *dockerClient) get(ctx context.Context, path string, query url.Values, out any) error {
	return c.call(ctx, http.MethodGet, path, query, out)
}

// What the engine answers, as far as it is read here.
type (
	engineContainer struct {
		ID      string `json:"Id"`
		Names   []string
		Image   string
		ImageID string
		Created int64
		Ports   []enginePort
		Labels  map[string]string
		State   string
		Status  string
		SizeRw  int64 // only in /system/df
	}
	enginePort struct {
		IP                      string
		PrivatePort, PublicPort int
		Type                    string
	}
	engineImage struct {
		ID          string `json:"Id"`
		ParentID    string `json:"ParentId"`
		RepoTags    []string
		RepoDigests []string
		Created     int64
		Size        int64
		// Only /system/df fills these in.
		SharedSize int64
		Containers int64
	}
	engineDisk struct {
		LayersSize int64
		Images     []engineImage
		Containers []engineContainer
		Volumes    []struct {
			UsageData struct{ RefCount, Size int64 }
		}
		BuildCache []struct {
			Size          int64
			InUse, Shared bool
		}
	}
	engineStats struct {
		Read     time.Time   `json:"read"` // zero for one that is not running
		CPU      engineCPU   `json:"cpu_stats"`
		PreCPU   engineCPU   `json:"precpu_stats"`
		Memory   engineMem   `json:"memory_stats"`
		Networks engineLinks `json:"networks"`
	}
	engineCPU struct {
		Usage struct {
			Total  uint64   `json:"total_usage"`
			PerCPU []uint64 `json:"percpu_usage"`
		} `json:"cpu_usage"`
		System uint64 `json:"system_cpu_usage"`
		Online int    `json:"online_cpus"`
	}
	engineMem struct {
		Usage uint64            `json:"usage"`
		Limit uint64            `json:"limit"`
		Stats map[string]uint64 `json:"stats"`
	}
	engineLinks map[string]struct {
		Rx uint64 `json:"rx_bytes"`
		Tx uint64 `json:"tx_bytes"`
	}
)

// listAll asks for the stopped containers, or the images under others, as well.
var listAll = url.Values{"all": {"1"}}

// Docker reports the engine with its containers and images. One that is installed but not running
// has neither; only its version is known.
func (m *Manager) Docker(ctx context.Context) (Docker, error) {
	c, err := m.docker(ctx)
	if errors.Is(err, ErrState) {
		var d Docker
		d.Version, d.Installed = m.dockerInstalled(ctx)
		return d, nil
	}
	if err != nil {
		return Docker{}, err
	}
	ctx, cancel := context.WithTimeout(ctx, dockerRead)
	defer cancel()
	var containers []engineContainer
	if err := c.get(ctx, "/containers/json", listAll, &containers); err != nil {
		return Docker{}, err
	}
	var images []engineImage
	if err := c.get(ctx, "/images/json", nil, &images); err != nil {
		return Docker{}, err
	}
	d := Docker{Installed: true, Running: true, Version: c.version}
	made := map[string]int{}
	for _, v := range containers {
		made[v.ImageID]++
	}
	names := map[string]string{}
	for _, v := range images {
		img := DockerImage{ID: v.ID, Name: imageName(v), Size: v.Size, CreatedAt: unixTime(v.Created), Containers: made[v.ID]}
		names[v.ID] = img.Name
		d.Images = append(d.Images, img)
	}
	for _, v := range containers {
		d.Containers = append(d.Containers, DockerContainer{
			ID: v.ID, Name: containerName(v), Image: madeFrom(v, names), State: v.State, Status: v.Status, Health: healthOf(v.Status),
			Ports: published(v.Ports), Project: v.Labels["com.docker.compose.project"], CreatedAt: unixTime(v.Created),
		})
	}
	d.Usage = m.dockerDisk.get(ctx, m.now, c)
	return d, nil
}

// dockerInstalled looks for the engine's program, so that one from Docker's own packages, which
// the catalog does not install, counts as well.
func (m *Manager) dockerInstalled(ctx context.Context) (version string, ok bool) {
	for dir := range strings.SplitSeq(commandPath, ":") {
		p := dir + "/dockerd"
		if file, ok := m.fileID(p); ok {
			version, ok := m.versionOf(ctx, p, file, []string{p, "--version"})
			version, _, _ = strings.Cut(version, "+")
			return version, ok
		}
	}
	return "", false
}

func unixTime(sec int64) time.Time {
	if sec <= 0 {
		return time.Time{}
	}
	return time.Unix(sec, 0).UTC()
}

// containerName is the container's own name; the others are what linked containers call it, such
// as /web/db.
func containerName(c engineContainer) string {
	for _, n := range c.Names {
		if n = strings.TrimPrefix(n, "/"); n != "" && !strings.Contains(n, "/") {
			return n
		}
	}
	return shortID(c.ID)
}

func shortID(id string) string {
	id = strings.TrimPrefix(id, "sha256:")
	return id[:min(len(id), 12)]
}

func imageName(img engineImage) string {
	tags := slices.DeleteFunc(slices.Clone(img.RepoTags), func(t string) bool { return t == "<none>:<none>" })
	if len(tags) > 0 {
		return strings.Join(tags, ", ")
	}
	// Its tag has moved on to a newer image; the digest still names the repository.
	if len(img.RepoDigests) > 0 {
		if repo, _, _ := strings.Cut(img.RepoDigests[0], "@"); repo != "<none>" {
			return repo
		}
	}
	return ""
}

// madeFrom names the container's image. Docker gives an id once the tag it was made from has moved
// on to a newer image.
func madeFrom(c engineContainer, names map[string]string) string {
	if strings.HasPrefix(c.Image, "sha256:") {
		return cmp.Or(names[c.ImageID], shortID(c.Image))
	}
	name, _, _ := strings.Cut(c.Image, "@")
	return name
}

// healthOf reads what Docker adds to the status of a container with a health check.
func healthOf(status string) string {
	switch {
	case strings.HasSuffix(status, "(healthy)"):
		return "healthy"
	case strings.HasSuffix(status, "(unhealthy)"):
		return "unhealthy"
	case strings.HasSuffix(status, "(health: starting)"):
		return "starting"
	}
	return ""
}

// published leaves out the ports only other containers reach. Docker publishes a port on every
// IPv4 and every IPv6 address at once, which is one port to whoever reads it.
func published(ports []enginePort) []DockerPort {
	var out []DockerPort
	for _, p := range ports {
		if p.PublicPort == 0 {
			continue
		}
		everyIPv4 := enginePort{IP: "0.0.0.0", PrivatePort: p.PrivatePort, PublicPort: p.PublicPort, Type: p.Type}
		if p.IP == "::" && slices.Contains(ports, everyIPv4) {
			continue
		}
		out = append(out, DockerPort{Address: p.IP, Host: p.PublicPort, Container: p.PrivatePort, Proto: p.Type})
	}
	// The engine gives them in no order.
	slices.SortFunc(out, func(a, b DockerPort) int {
		return cmp.Or(cmp.Compare(a.Host, b.Host), cmp.Compare(a.Proto, b.Proto), cmp.Compare(a.Address, b.Address))
	})
	return out
}

// dockerDisk keeps the last measurement of Docker's disk use. Each one walks every volume, which on
// a server with a large database takes a while, and an open window asks again every few seconds.
type dockerDisk struct {
	mu      sync.Mutex
	usage   []DockerUsage
	at      time.Time     // zero when there is none
	removed int           // counts removals, so one during a measurement is noticed
	running chan struct{} // closed when the measurement under way ends
}

// get answers the last measurement, and starts another when that one is old. It waits for it only
// so long; the measurement goes on without the request.
func (d *dockerDisk) get(ctx context.Context, now func() time.Time, c *dockerClient) []DockerUsage {
	d.mu.Lock()
	if d.running == nil && (d.at.IsZero() || now().Sub(d.at) >= dockerUsageKeep) {
		running, removed := make(chan struct{}), d.removed
		d.running = running
		go func() {
			ctx, cancel := context.WithTimeout(context.Background(), dockerMeasure)
			defer cancel()
			var disk engineDisk
			err := c.get(ctx, "/system/df", nil, &disk)
			d.mu.Lock()
			if err == nil && d.removed == removed {
				d.usage, d.at = disk.usage(), now()
			}
			d.running = nil
			d.mu.Unlock()
			close(running)
		}()
	}
	running := d.running
	d.mu.Unlock()
	if running != nil {
		wait := time.NewTimer(dockerUsageWait)
		defer wait.Stop()
		select {
		case <-running:
		case <-wait.C:
		case <-ctx.Done():
		}
	}
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.usage
}

// forget is for when something was removed: the old figures would still offer what is gone.
func (d *dockerDisk) forget() {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.usage, d.at = nil, time.Time{}
	d.removed++
}

func (e engineDisk) usage() []DockerUsage {
	// Docker does not say which images share a layer, and its own figure counts every shared one as
	// reclaimable. These are two figures that never promise too much: what the unused images have to
	// themselves, and what is left when each image in use is taken at its full size.
	images := DockerUsage{Kind: "images", Size: e.LayersSize}
	left := e.LayersSize
	for _, v := range e.Images {
		if v.Containers != 0 {
			left -= v.Size
		} else {
			images.Reclaimable += max(v.Size-max(v.SharedSize, 0), 0)
		}
	}
	images.Reclaimable = max(images.Reclaimable, left)
	containers := DockerUsage{Kind: "containers"}
	for _, v := range e.Containers {
		containers.Size += v.SizeRw
		switch v.State {
		case "running", "paused", "restarting":
		default:
			containers.Reclaimable += v.SizeRw
		}
	}
	volumes := DockerUsage{Kind: "volumes"}
	for _, v := range e.Volumes {
		size := max(v.UsageData.Size, 0) // -1 when it cannot be told
		volumes.Size += size
		if v.UsageData.RefCount == 0 {
			volumes.Reclaimable += size
		}
	}
	cache := DockerUsage{Kind: "cache"}
	for _, v := range e.BuildCache {
		if v.Shared { // counted with the images
			continue
		}
		cache.Size += v.Size
		if !v.InUse {
			cache.Reclaimable += v.Size
		}
	}
	return []DockerUsage{images, containers, volumes, cache}
}

// DockerStats asks for every running container at once: the engine takes a second or two over
// each, to see how much CPU it uses. It is empty when Docker is not running.
func (m *Manager) DockerStats(ctx context.Context) ([]DockerStats, error) {
	c, err := m.docker(ctx)
	if errors.Is(err, ErrState) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, dockerRead)
	defer cancel()
	var running []engineContainer
	if err := c.get(ctx, "/containers/json", nil, &running); err != nil {
		return nil, err
	}
	found := make([]*DockerStats, len(running))
	var wg sync.WaitGroup
	for i, v := range running {
		wg.Go(func() {
			var s engineStats
			err := c.get(ctx, "/containers/"+v.ID+"/stats", url.Values{"stream": {"false"}}, &s)
			// One that stopped meanwhile is gone or was never read; the others still count.
			if err == nil && !s.Read.IsZero() {
				found[i] = s.stats(v.ID)
			}
		})
	}
	wg.Wait()
	var out []DockerStats
	for _, s := range found {
		if s != nil {
			out = append(out, *s)
		}
	}
	return out, nil
}

func (s engineStats) stats(id string) *DockerStats {
	out := &DockerStats{ID: id, MemUsed: s.Memory.Usage, MemLimit: s.Memory.Limit}
	cpus := s.CPU.Online
	if cpus == 0 {
		cpus = len(s.CPU.Usage.PerCPU)
	}
	if s.PreCPU.System > 0 && s.CPU.System > s.PreCPU.System && s.CPU.Usage.Total > s.PreCPU.Usage.Total {
		share := float64(s.CPU.Usage.Total-s.PreCPU.Usage.Total) / float64(s.CPU.System-s.PreCPU.System)
		out.CPUPercent = math.Round(share*float64(cpus)*1e4) / 100
	}
	// File cache the kernel can drop at once is not the container's, as in `docker stats`. The
	// first name is cgroup v1's, where the second leaves out the container's children.
	cache, ok := s.Memory.Stats["total_inactive_file"]
	if !ok {
		cache = s.Memory.Stats["inactive_file"]
	}
	if cache < out.MemUsed {
		out.MemUsed -= cache
	}
	for _, n := range s.Networks {
		out.NetRx += n.Rx
		out.NetTx += n.Tx
	}
	return out
}

type containerInfo struct {
	Name   string
	State  struct{ Running, Paused, Restarting bool }
	Config struct{ Tty bool }
}

// container connects and looks one container up.
func (m *Manager) container(ctx context.Context, id string) (*dockerClient, containerInfo, error) {
	var info containerInfo
	c, err := m.docker(ctx)
	if err != nil {
		return nil, info, err
	}
	if !containerID.MatchString(id) {
		return nil, info, ErrUnknownContainer
	}
	ctx, cancel := context.WithTimeout(ctx, dockerRead)
	defer cancel()
	if err := c.get(ctx, "/containers/"+id+"/json", nil, &info); err != nil {
		return nil, info, dockerFail(err, ErrUnknownContainer)
	}
	info.Name = strings.TrimPrefix(info.Name, "/")
	return c, info, nil
}

// changing is for what has to be finished even if the window that asked for it is closed.
func changing(ctx context.Context, limit time.Duration) (context.Context, context.CancelFunc) {
	return context.WithTimeout(context.WithoutCancel(ctx), limit)
}

// DockerContainerAction starts, stops or restarts a container and answers its name. Starting a
// paused one lets it go on.
func (m *Manager) DockerContainerAction(ctx context.Context, id, action string) (string, error) {
	switch action {
	case ActionStart, ActionStop, ActionRestart:
	default:
		return "", ErrUnknownVerb
	}
	c, info, err := m.container(ctx, id)
	if err != nil {
		return "", err
	}
	if action == ActionStart && info.State.Paused {
		action = "unpause"
	}
	ctx, cancel := changing(ctx, dockerChange)
	defer cancel()
	if err := c.call(ctx, http.MethodPost, "/containers/"+id+"/"+action, nil, nil); err != nil {
		return "", dockerFail(err, ErrUnknownContainer)
	}
	if action == ActionStop {
		c.waitStopped(ctx, id)
	}
	return info.Name, nil
}

// waitStopped waits for the list of containers to say so too. The engine answers a stop some
// milliseconds before that, and a window that asks again at once would show it still running.
func (c *dockerClient) waitStopped(ctx context.Context, id string) {
	ctx, cancel := context.WithTimeout(ctx, dockerSettle)
	defer cancel()
	for {
		var running []engineContainer
		err := c.get(ctx, "/containers/json", url.Values{"filters": {`{"id":["` + id + `"]}`}}, &running)
		if err != nil || len(running) == 0 {
			return
		}
		select {
		case <-time.After(20 * time.Millisecond):
		case <-ctx.Done():
			return
		}
	}
}

// RemoveDockerContainer removes a stopped container and answers its name. Its volumes stay, those
// without a name too.
func (m *Manager) RemoveDockerContainer(ctx context.Context, id string) (string, error) {
	c, info, err := m.container(ctx, id)
	if err != nil {
		return "", err
	}
	if info.State.Running || info.State.Paused || info.State.Restarting {
		return "", ErrState
	}
	ctx, cancel := changing(ctx, dockerChange)
	defer cancel()
	defer m.dockerDisk.forget()
	return info.Name, dockerFail(c.call(ctx, http.MethodDelete, "/containers/"+id, url.Values{"v": {"0"}, "force": {"0"}}, nil), ErrUnknownContainer)
}

// DockerLog is the end of what a container printed.
func (m *Manager) DockerLog(ctx context.Context, id string) ([]string, error) {
	c, info, err := m.container(ctx, id)
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, dockerRead)
	defer cancel()
	resp, err := c.do(ctx, http.MethodGet, "/containers/"+id+"/logs", url.Values{"stdout": {"1"}, "stderr": {"1"}, "tail": {strconv.Itoa(dockerLogLines)}})
	if err != nil {
		return nil, dockerFail(err, ErrUnknownContainer)
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, maxDockerLog))
	if err != nil {
		return nil, fmt.Errorf("docker: log: %w", err)
	}
	// With a terminal there is one stream, sent as it is.
	if !info.Config.Tty {
		data = unframe(data)
	}
	lines := []string{}
	for line := range strings.Lines(string(data)) {
		line = ansiCodes.ReplaceAllString(strings.TrimRight(line, "\r\n"), "")
		if i := strings.LastIndexByte(line, '\r'); i >= 0 {
			line = line[i+1:]
		}
		if len(line) > maxDockerLine {
			line = strings.ToValidUTF8(line[:maxDockerLine], "") + "…"
		}
		lines = append(lines, line)
	}
	return lines[max(len(lines)-dockerLogLines, 0):], nil
}

// unframe takes the text out of Docker's frames: a byte for the stream, three zeros, the length of
// the text in four bytes, and the text.
func unframe(data []byte) []byte {
	var out []byte
	for len(data) >= 8 {
		n := min(int64(binary.BigEndian.Uint32(data[4:8])), int64(len(data)-8))
		out = append(out, data[8:8+n]...)
		data = data[8+n:]
	}
	return out
}

// imagesInUse lists the images, those Docker keeps under others too, and the ids of the ones
// containers were made from.
func (c *dockerClient) imagesInUse(ctx context.Context) (images []engineImage, used map[string]bool, err error) {
	if err := c.get(ctx, "/images/json", listAll, &images); err != nil {
		return nil, nil, err
	}
	var containers []engineContainer
	if err := c.get(ctx, "/containers/json", listAll, &containers); err != nil {
		return nil, nil, err
	}
	used = map[string]bool{}
	for _, v := range containers {
		used[v.ImageID] = true
	}
	return images, used, nil
}

// hasChild says whether another image was built on id, which Docker then does not remove.
func hasChild(images []engineImage, id string) bool {
	return slices.ContainsFunc(images, func(v engineImage) bool { return v.ParentID == id })
}

// removeImage removes an image under all its names. The caller has made sure that nothing stops
// Docker: the names go one by one, and failing at the last would leave the image without the others.
func (c *dockerClient) removeImage(ctx context.Context, img engineImage) error {
	// By its id, Docker removes an image only when it has one name left.
	refs := []string{img.ID}
	if len(img.RepoTags) > 1 {
		refs = append(slices.Clone(img.RepoTags[1:]), img.ID)
	}
	for _, ref := range refs {
		if err := c.call(ctx, http.MethodDelete, "/images/"+ref, nil, nil); err != nil {
			return dockerFail(err, ErrUnknownImage)
		}
	}
	return nil
}

// RemoveDockerImage removes an image under all its names and answers what it was called.
func (m *Manager) RemoveDockerImage(ctx context.Context, id string) (string, error) {
	c, err := m.docker(ctx)
	if err != nil {
		return "", err
	}
	if !imageID.MatchString(id) {
		return "", ErrUnknownImage
	}
	ctx, cancel := changing(ctx, dockerChange)
	defer cancel()
	images, used, err := c.imagesInUse(ctx)
	if err != nil {
		return "", err
	}
	i := slices.IndexFunc(images, func(v engineImage) bool { return v.ID == id })
	if i < 0 {
		return "", ErrUnknownImage
	}
	if used[id] || hasChild(images, id) {
		return "", ErrState
	}
	defer m.dockerDisk.forget()
	return cmp.Or(imageName(images[i]), shortID(id)), c.removeImage(ctx, images[i])
}

// PruneDocker removes the images no container was made from and the build cache, and answers the
// bytes that freed. Containers and volumes are never touched. freed counts even when err is set.
//
// Docker's own cleanup of images is not used: it takes the names off an image in use down to the
// last one, and leaves its container with an id for an image.
func (m *Manager) PruneDocker(ctx context.Context) (freed int64, err error) {
	c, err := m.docker(ctx)
	if err != nil {
		return 0, err
	}
	ctx, cancel := changing(ctx, dockerPrune)
	defer cancel()
	defer m.dockerDisk.forget()
	images, keep, err := c.imagesInUse(ctx)
	if err != nil {
		return 0, err
	}
	before, err := c.prunable(ctx)
	if err != nil {
		return 0, err
	}
	// Those built on others go first.
	for {
		i := slices.IndexFunc(images, func(v engineImage) bool { return !keep[v.ID] && !hasChild(images, v.ID) })
		if i < 0 {
			break
		}
		switch rerr := c.removeImage(ctx, images[i]); {
		case rerr == nil, errors.Is(rerr, ErrUnknownImage):
			images = slices.Delete(images, i, i+1)
		case errors.Is(rerr, ErrState):
			keep[images[i].ID] = true // a container was made from it just now
		default:
			err = rerr
		}
		if err != nil {
			break
		}
	}
	if err == nil {
		err = c.call(ctx, http.MethodPost, "/build/prune", url.Values{"all": {"1"}}, nil)
	}
	if after, merr := c.prunable(ctx); merr == nil {
		freed = max(before-after, 0)
	}
	return freed, err
}

// prunable is what the images and the build cache take together. It is measured before and after,
// because a layer that both hold is only freed once both let go of it.
func (c *dockerClient) prunable(ctx context.Context) (int64, error) {
	var disk engineDisk
	// Before API 1.42 the engine ignores the types and measures everything.
	if err := c.get(ctx, "/system/df", url.Values{"type": {"image", "build-cache"}}, &disk); err != nil {
		return 0, err
	}
	var size int64
	for _, u := range disk.usage() {
		if u.Kind == "images" || u.Kind == "cache" {
			size += u.Size
		}
	}
	return size, nil
}
