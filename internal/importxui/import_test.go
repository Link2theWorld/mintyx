package importxui

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"database/sql"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"math/big"
	"net/netip"
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"sort"
	"strings"
	"testing"
	"time"

	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/panel"
	"github.com/Link2theWorld/mintyx/internal/share"
	"github.com/Link2theWorld/mintyx/internal/store"
)

const (
	uuidA = "b831381d-6324-4d53-ad4f-8cda48b30811"
	uuidB = "2c0d4a2f-7c16-4e41-9a49-8a1b6a0f0b9e"
	uuidC = "e2b7b8f0-0a37-4f8a-9e5b-1d1d4b3a9f00"
	// The public key x-ui.db keeps beside the REALITY private key (RFC 7748's example pair).
	realityPub = "hSDwCYkwp1R0i33ctD73Wg2_Og0mOBr066SpjqqbTmo"
)

var testNow = time.Date(2026, 12, 4, 0, 0, 0, 0, time.UTC)

// engineKeys makes keys as the panel does, so REALITY public keys are the real ones.
type engineKeys struct{}

func (engineKeys) NewUUID() string                            { return engine.NewUUID() }
func (engineKeys) NewRealityKeyPair() (string, string, error) { return engine.NewRealityKeyPair() }
func (engineKeys) RealityPublicKey(p string) (string, error)  { return engine.RealityPublicKey(p) }
func (engineKeys) NewShortID() string                         { return engine.NewShortID() }
func (engineKeys) NewPassword() string                        { return engine.NewPassword() }

func fakeResolve(_ context.Context, host string) ([]netip.Addr, error) {
	if host == "engage.example" {
		return []netip.Addr{netip.MustParseAddr("2001:db8::53"), netip.MustParseAddr("192.0.2.53")}, nil
	}
	return nil, errors.New("no such host")
}

// fixtureDB writes testdata/x-ui.sql into a new x-ui.db and returns its path.
func fixtureDB(t *testing.T) string {
	t.Helper()
	text, err := os.ReadFile(filepath.Join("testdata", "x-ui.sql"))
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(t.TempDir(), "x-ui.db")
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if _, err := db.Exec(string(text)); err != nil {
		t.Fatal(err)
	}
	return path
}

func loadFixture(t *testing.T) *Plan {
	t.Helper()
	p, err := Load(t.Context(), fixtureDB(t), Options{Keys: engineKeys{}, Now: testNow, Resolve: fakeResolve})
	if err != nil {
		t.Fatal(err)
	}
	return p
}

// source reads the fixture's inbounds as x-ui.db has them, to compare against.
func sourceInbound(t *testing.T, port int, protocol string) (settings, stream map[string]any) {
	t.Helper()
	src, err := read(t.Context(), fixtureDB(t))
	if err != nil {
		t.Fatal(err)
	}
	for _, in := range src.inbounds {
		if in.port == port && in.protocol == protocol {
			if json.Unmarshal([]byte(in.settings), &settings) != nil || json.Unmarshal([]byte(in.stream), &stream) != nil {
				t.Fatal("fixture JSON")
			}
			return settings, stream
		}
	}
	t.Fatalf("no %s inbound on %d", protocol, port)
	return nil, nil
}

type obj = map[string]any

func inboundOn(t *testing.T, cfg obj, port int, protocol string) obj {
	t.Helper()
	for _, in := range cfg["inbounds"].([]any) {
		in := in.(obj)
		if in["port"] == float64(port) && in["protocol"] == protocol {
			return in
		}
	}
	t.Fatalf("config has no %s inbound on %d", protocol, port)
	return nil
}

// field collects one field of every entry of a JSON list, sorted; with onlyEnabled, of the
// entries not switched off, the ones Xray runs with.
func field(list any, key string, onlyEnabled bool) []string {
	var out []string
	for _, v := range list.([]any) {
		if on, ok := v.(obj)["enable"].(bool); onlyEnabled && ok && !on {
			continue
		}
		out = append(out, strings.ToLower(fmt.Sprint(v.(obj)[key])))
	}
	sort.Strings(out)
	return out
}

func mustCheck(t *testing.T, r model.Rule) model.Rule {
	t.Helper()
	checked, err := panel.CheckRule(r)
	if err != nil {
		t.Fatal(err)
	}
	checked.ID = r.ID
	return checked
}

// The acceptance test: what Xray runs after the import takes the same credentials and REALITY
// parameters as the 3x-ui inbounds did.
func TestImportedConfigMatchesTheSource(t *testing.T) {
	p := loadFixture(t)
	raw, err := p.Config(10085)
	if err != nil {
		t.Fatalf("config: %v", err)
	}
	var cfg obj
	if err := json.Unmarshal(raw, &cfg); err != nil {
		t.Fatal(err)
	}

	// REALITY: the same UUIDs, private key, server names, short IDs and target.
	srcSet, srcStream := sourceInbound(t, 443, "vless")
	in := inboundOn(t, cfg, 443, "vless")
	if got, want := field(in["settings"].(obj)["clients"], "id", false), field(srcSet["clients"], "id", true); !slices.Equal(got, want) {
		t.Errorf("REALITY ids = %v, want %v", got, want)
	}
	rs := in["streamSettings"].(obj)["realitySettings"].(obj)
	src := srcStream["realitySettings"].(obj)
	for k, want := range map[string]any{"privateKey": src["privateKey"], "serverNames": src["serverNames"], "shortIds": src["shortIds"]} {
		if !reflect.DeepEqual(rs[k], want) {
			t.Errorf("realitySettings.%s = %v, want %v", k, rs[k], want)
		}
	}
	if rs["target"] != src["dest"] && rs["dest"] != src["dest"] {
		t.Errorf("REALITY target = %v / %v, want %v", rs["target"], rs["dest"], src["dest"])
	}

	// Hysteria2: the same passwords, certificate and obfuscation.
	srcSet, srcStream = sourceInbound(t, 443, "hysteria")
	in = inboundOn(t, cfg, 443, "hysteria")
	if got, want := field(in["settings"].(obj)["users"], "auth", false), field(srcSet["clients"], "auth", true); !slices.Equal(got, want) {
		t.Errorf("Hysteria2 passwords = %v, want %v", got, want)
	}
	st := in["streamSettings"].(obj)
	if !reflect.DeepEqual(st["tlsSettings"].(obj)["certificates"], srcStream["tlsSettings"].(obj)["certificates"]) ||
		!reflect.DeepEqual(st["finalmask"], srcStream["finalmask"]) {
		t.Errorf("Hysteria2 stream = %v", st)
	}

	// XHTTP: the same UUID, path and certificate.
	in = inboundOn(t, cfg, 8443, "vless")
	if got := field(in["settings"].(obj)["clients"], "id", false); !slices.Equal(got, []string{uuidA}) {
		t.Errorf("XHTTP ids = %v", got)
	}
	// Listening on one address carries over; 0.0.0.0 is every address, as no listen is.
	if got := inboundOn(t, cfg, 443, "hysteria")["listen"]; got != "192.0.2.10" {
		t.Errorf("Hysteria2 listen = %v", got)
	}
	if got, ok := in["listen"]; ok {
		t.Errorf("XHTTP listen = %v, want none", got)
	}
	st = in["streamSettings"].(obj)
	if st["xhttpSettings"].(obj)["path"] != "/x8k2" || st["tlsSettings"].(obj)["certificates"].([]any)[0].(obj)["keyFile"] != "/etc/ssl/cdn/privkey.pem" {
		t.Errorf("XHTTP stream = %v", st)
	}
	if n := len(cfg["inbounds"].([]any)); n != 4 { // three lines and the stats API
		t.Errorf("inbounds = %d, want 4", n)
	}
}

func TestImportedVisitorsKeepTheirCredentialsAndLinks(t *testing.T) {
	p := loadFixture(t)
	byName := map[string]model.Client{}
	for _, c := range p.Clients {
		byName[c.Name] = c
	}
	if len(p.Clients) != 4 {
		t.Fatalf("visitors = %+v", p.Clients)
	}
	alice := byName["alice"]
	exp := time.UnixMilli(1798761600000).UTC()
	if alice.Secret != uuidA || alice.HY2Secret != "alice-hy-pass" || alice.SubToken != "aliceSub0123456789" ||
		alice.QuotaBytes != 100<<30 || alice.ExpiresAt == nil || !alice.ExpiresAt.Equal(exp) ||
		alice.UsedUp != 157 || alice.UsedDown != 2570 || alice.Disabled != "" {
		t.Errorf("alice = %+v", alice)
	}
	// Bob's Hysteria2 password was his UUID, so he needs none of his own; he was switched off.
	if bob := byName["bob"]; bob.Secret != uuidB || bob.HY2Secret != "" || bob.Disabled != model.DisabledManual {
		t.Errorf("bob = %+v", bob)
	}
	if byName["bob"].SubToken != "bobSub0123456789x" {
		t.Error("Bob's 16-character subscription ID was not kept")
	}
	// Dave only had Hysteria2: a made-up UUID, his own password, and seven days from the import.
	dave := byName["dave"]
	if !uuidPattern.MatchString(dave.Secret) || dave.HY2Secret != "dave-only" || dave.ExpiresAt == nil || !dave.ExpiresAt.Equal(testNow.Add(7*24*time.Hour)) {
		t.Errorf("dave = %+v", dave)
	}
	// Carol's one-character subscription ID gets a fresh token.
	if carol := byName["carol"]; carol.Secret != uuidC || len(carol.SubToken) < 16 {
		t.Error("Carol did not keep her UUID and receive a new subscription token")
	}
	if p.SubTokensKept != 3 {
		t.Errorf("sub tokens kept = %d", p.SubTokensKept)
	}

	var reality, hy model.Line
	for _, l := range p.Lines {
		switch {
		case l.Protocol == model.VLESSReality:
			reality = l
		case l.Protocol == model.Hysteria2:
			hy = l
		}
	}
	if reality.Reality.PublicKey != realityPub {
		t.Fatalf("public key = %q, want the one 3x-ui showed, %q", reality.Reality.PublicKey, realityPub)
	}
	link, err := share.Link(reality, alice, "203.0.113.7")
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{"vless://" + uuidA + "@203.0.113.7:443?", "pbk=" + realityPub, "sid=6ba85179e30d4fc2", "sni=www.example.com", "flow=xtls-rprx-vision"} {
		if !strings.Contains(link, want) {
			t.Errorf("REALITY link %s lacks %s", link, want)
		}
	}
	link, err = share.Link(hy, alice, "203.0.113.7")
	if err != nil || !strings.HasPrefix(link, "hysteria2://alice-hy-pass@203.0.113.7:443/?") || !strings.Contains(link, "obfs-password=obfs-secret") {
		t.Errorf("Hysteria2 link = %s, %v", link, err)
	}

	// Each visitor keeps to the inbounds its clients were on; one on all of them is on every line.
	lines := map[string][]int64{}
	for name, c := range byName {
		lines[name] = c.LineIDs
	}
	cdn := p.Lines[2].ID
	want := map[string][]int64{"alice": nil, "bob": {reality.ID, hy.ID}, "carol": {reality.ID}, "dave": {hy.ID}}
	if !reflect.DeepEqual(lines, want) || cdn == reality.ID || cdn == hy.ID {
		t.Errorf("visitors' lines = %v, want %v", lines, want)
	}
}

func TestImportedExitsAndRules(t *testing.T) {
	p := loadFixture(t)
	exit := map[string]model.Exit{}
	for _, e := range p.Exits {
		exit[e.Name] = e
	}
	if len(p.Exits) != 4 {
		t.Fatalf("exits = %+v", p.Exits)
	}
	warp := exit["warp"]
	if warp.Params.Protocol != model.ExitWireGuard || warp.Params.Host != "192.0.2.53" || warp.Params.WireGuard.EndpointName != "engage.example" ||
		!slices.Equal(warp.Params.WireGuard.Reserved, []int{1, 2, 3}) {
		t.Errorf("warp = %+v %+v", warp.Params, warp.Params.WireGuard)
	}
	// us-land dialled through jp-relay: a chain whose first hop is a copy of jp-relay.
	head, relay, land := exit["jp-relay → us-land"], exit["jp-relay"], exit["us-land"]
	if head.Params.Protocol != model.ExitShadowsocks || head.NextID != land.ID || relay.NextID != 0 || land.NextID != 0 ||
		land.Params.Protocol != model.ExitVLESS || land.Params.Reality == nil {
		t.Errorf("chain = %+v / %+v / %+v", head, relay, land)
	}
	// TCP options come along, the chain's copy of jp-relay included; a congestion control Mintyx
	// does not offer is left to the system.
	tuned := model.ExitSockopt{TCPFastOpen: true, KeepAliveIdle: 45, KeepAliveInterval: 15, Congestion: "bbr"}
	if head.Sockopt != tuned || relay.Sockopt != tuned || land.Sockopt != (model.ExitSockopt{TCPFastOpen: true}) || !warp.Sockopt.IsZero() {
		t.Errorf("sockopt = %+v / %+v / %+v / %+v", head.Sockopt, relay.Sockopt, land.Sockopt, warp.Sockopt)
	}

	line := func(port int, proto model.Protocol) int64 {
		for _, l := range p.Lines {
			if l.Port == port && l.Protocol == proto {
				return l.ID
			}
		}
		return -1
	}
	clientID := func(name string) int64 {
		for _, c := range p.Clients {
			if c.Name == name {
				return c.ID
			}
		}
		return -1
	}
	want := []model.Rule{
		mustCheck(t, model.Rule{ID: 1, Enabled: true, Protocols: []string{"bittorrent"}, Action: model.RuleBlock}),
		mustCheck(t, model.Rule{ID: 2, Enabled: true, Domains: []string{"geosite:openai", "regexp:claude", `regexp:chatgpt\.com`}, Action: model.RuleExit, ExitID: warp.ID}),
		mustCheck(t, model.Rule{ID: 3, Enabled: true, ClientIDs: []int64{clientID("alice")}, Action: model.RuleExit, ExitID: head.ID}),
		mustCheck(t, model.Rule{ID: 4, Enabled: true, LineIDs: []int64{line(8443, model.VLESSXHTTP)}, Action: model.RuleExit, ExitID: relay.ID}),
	}
	if !reflect.DeepEqual(p.Rules, want) {
		t.Errorf("rules =\n%+v\nwant\n%+v", p.Rules, want)
	}
	if p.FallbackExitID != 0 {
		t.Errorf("fallback = %d, want straight out", p.FallbackExitID)
	}

	notes := ""
	for _, n := range p.Notes {
		notes += n.Where + ": " + n.What + "\n"
	}
	for _, want := range []string{
		`inbound 4 "old vmess" (vmess, port 8080): skipped: vmess inbounds are not supported`,
		`inbound 5 "reality xhttp" (vless, port 9443): skipped: VLESS over xhttp with security "reality"`,
		"client carol@srv: it had no xtls-rprx-vision flow",
		"client carol@srv: its limit on device addresses is not carried over",
		"client carol@srv: its traffic reset every 30 days",
		"client carol@srv: its subscription ID is too short to be a Mintyx token; it gets a new subscription link",
		"client dave-hy2@srv: it expired 7 days after first use",
		"routing rule 7: not carried over: Mintyx rules have no port condition",
		"outbound dnsout: not carried over: Mintyx has no DNS outbound",
		"routing rule 9: not carried over: none of its inbounds became lines",
		`inbound 6 "office rdp" (dokodemo-door, port 13389): it forwarded TCP and UDP; a Mintyx forward line carries one, so this one carries TCP`,
		`inbound 7 "local web" (dokodemo-door, port 18080): skipped: forward.host: target must be another machine`,
		"outbound unused-socks: not carried over: no rule sends traffic to it",
		`outbound us-land: its tcpcongestion "hybla" is not carried over; the system's is used`,
	} {
		if !strings.Contains(notes, want) {
			t.Errorf("notes lack %q:\n%s", want, notes)
		}
	}
	if strings.Count(notes, "hybla") != 1 {
		t.Errorf("the congestion note is not made exactly once:\n%s", notes)
	}
	// 3x-ui's default private-address block is Mintyx's own, so it goes without a note.
	if strings.Contains(notes, "routing rule 2") {
		t.Errorf("the private-address rule got a note:\n%s", notes)
	}
}

func TestImportCountsUsageOncePerSourceEmail(t *testing.T) {
	path := fixtureDB(t)
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	_, err = db.Exec(`INSERT INTO inbounds (remark, enable, listen, port, protocol, settings, stream_settings, tag)
		SELECT 'Tokyo duplicate', enable, listen, 1443, protocol, settings, stream_settings, 'inbound-1443'
		FROM inbounds WHERE id = 1;
		INSERT INTO inbounds (remark, enable, listen, port, protocol, settings, stream_settings, tag)
		SELECT 'Tokyo alias', enable, listen, 1444, protocol, replace(settings, 'alice@srv', 'Alice@srv'), stream_settings, 'inbound-1444'
		FROM inbounds WHERE id = 1;
		INSERT INTO client_traffics (inbound_id, email, up, down)
		SELECT id, 'Alice@srv', 3, 20 FROM inbounds WHERE tag = 'inbound-1444'`)
	if err != nil {
		t.Fatal(err)
	}
	p, err := Load(t.Context(), path, Options{Keys: engineKeys{}, Now: testNow, Resolve: fakeResolve})
	if err != nil {
		t.Fatal(err)
	}
	st, err := store.Open(filepath.Join(t.TempDir(), "mintyx.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	for i := range p.Clients {
		if p.Clients[i].Secret == uuidA {
			p.Clients[i].QuotaBytes = 3000
		}
	}
	if err := Apply(t.Context(), st, p, testNow); err != nil {
		t.Fatal(err)
	}
	clients, err := st.ListClients(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	for _, c := range clients {
		if c.Secret == uuidA {
			if c.UsedUp != 160 || c.UsedDown != 2590 || c.Disabled != model.NotDisabled {
				t.Fatalf("imported usage up=%d down=%d disabled=%q; want 160, 2590, enabled", c.UsedUp, c.UsedDown, c.Disabled)
			}
			return
		}
	}
	t.Fatal("alice was not imported")
}

func TestApplyWritesIntoAnEmptyPanelOnly(t *testing.T) {
	p := loadFixture(t)
	st, err := store.Open(filepath.Join(t.TempDir(), "mintyx.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	ctx := t.Context()
	if err := Apply(ctx, st, p, testNow); err != nil {
		t.Fatalf("apply: %v", err)
	}
	lines, _ := st.ListLines(ctx)
	clients, _ := st.ListClients(ctx)
	exits, _ := st.ListExits(ctx)
	rules, _ := st.ListRules(ctx)
	fallback, _ := st.FallbackExit(ctx)
	if len(lines) != 4 || len(clients) != 4 || len(exits) != 4 || len(rules) != 4 || fallback != 0 {
		t.Fatalf("written: %d lines, %d visitors, %d exits, %d rules", len(lines), len(clients), len(exits), len(rules))
	}
	// Usage comes along, but no visitor has been active on this panel yet.
	used := 0
	for _, c := range clients {
		if c.LastActiveAt != nil {
			t.Errorf("visitor %q was imported as last active at %v, want never", c.Name, c.LastActiveAt)
		}
		if c.UsedUp+c.UsedDown > 0 {
			used++
		}
	}
	if used == 0 {
		t.Error("no imported visitor has usage: the fixture no longer shows the difference")
	}
	// What the store now holds builds the same config as the plan.
	opts := engine.Options{APIPort: 10085, Rules: rules}
	fromStore, err := engine.BuildConfig(lines, clients, exits, opts)
	if err != nil {
		t.Fatal(err)
	}
	fromPlan, _ := p.Config(10085)
	if string(fromStore) != string(fromPlan) {
		t.Errorf("config from the store differs from the plan's:\n%s\n---\n%s", fromStore, fromPlan)
	}
	if err := Apply(ctx, st, p, testNow); !errors.Is(err, ErrNotEmpty) {
		t.Errorf("second apply: %v", err)
	}
}

func TestApplyTakesBackAFailedImport(t *testing.T) {
	p := loadFixture(t)
	// Two visitors with one UUID: the store refuses the second, after lines and exits are in.
	p.Clients[1].Secret = p.Clients[0].Secret
	st, err := store.Open(filepath.Join(t.TempDir(), "mintyx.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = st.Close() })
	ctx := t.Context()
	err = Apply(ctx, st, p, testNow)
	var ce *store.ConflictError
	if !errors.As(err, &ce) || ce.Field != "secret" {
		t.Fatalf("apply: %v", err)
	}
	if empty, err := Empty(ctx, st); err != nil || !empty {
		t.Errorf("a failed import left things behind (empty %v, %v)", empty, err)
	}
}

func TestLoadSaysWhatIsWrongWithTheFile(t *testing.T) {
	dir := t.TempDir()
	if _, err := Load(t.Context(), filepath.Join(dir, "missing.db"), Options{Keys: engineKeys{}}); err == nil || !strings.Contains(err.Error(), "pass -db") {
		t.Errorf("missing file: %v", err)
	}
	text := filepath.Join(dir, "notes.txt")
	_ = os.WriteFile(text, []byte(strings.Repeat("not a database\n", 100)), 0o600)
	if _, err := Load(t.Context(), text, Options{Keys: engineKeys{}}); err == nil || !strings.Contains(err.Error(), "not an SQLite database") {
		t.Errorf("text file: %v", err)
	}
	other := filepath.Join(dir, "other.db")
	db, _ := sql.Open("sqlite", other)
	_, _ = db.Exec(`CREATE TABLE things (id integer)`)
	_ = db.Close()
	if _, err := Load(t.Context(), other, Options{Keys: engineKeys{}}); err == nil || !strings.Contains(err.Error(), "no inbounds table") {
		t.Errorf("other database: %v", err)
	}
}

func TestDomainsAndMergeKeys(t *testing.T) {
	for in, want := range map[string]string{
		"chatgpt.com": `regexp:chatgpt\.com`, "keyword:claude": "regexp:claude", "domain:a.example": "domain:a.example",
		"full:b.example": "full:b.example", "geosite:google@cn": "geosite:google@cn", "regexp:^x$": "regexp:^x$",
	} {
		if got, ok := domainMatcher(in); !ok || got != want {
			t.Errorf("domainMatcher(%q) = %q, %v", in, got, ok)
		}
	}
	for _, bad := range []string{"ext:custom.dat:cn", "dotless:"} {
		if _, ok := domainMatcher(bad); ok {
			t.Errorf("domainMatcher(%q) took it", bad)
		}
	}
	if mergeKey(" Alice-HY2@Srv ") != "alice@srv" || mergeKey("bob") != "bob" {
		t.Error("mergeKey")
	}
}

// TestImportedConfigRunsInXray needs a real binary and its geo files:
// XRAY_BIN=/path/to/xray go test ./internal/importxui/
func TestImportedConfigRunsInXray(t *testing.T) {
	bin := os.Getenv("XRAY_BIN")
	if bin == "" {
		t.Skip("XRAY_BIN not set")
	}
	p := loadFixture(t)
	cert, key := writeSelfSignedCert(t)
	for i := range p.Lines {
		l := &p.Lines[i]
		// The fixture's certificate paths are made up; Xray reads the files.
		switch {
		case l.Hysteria2 != nil:
			l.Hysteria2.CertFile, l.Hysteria2.KeyFile = cert, key
		case l.XHTTP != nil:
			l.XHTTP.CertFile, l.XHTTP.KeyFile = cert, key
		}
		l.Port += 24000
	}
	cfg, err := p.Config(24430)
	if err != nil {
		t.Fatal(err)
	}
	if err := engine.Validate(t.Context(), bin, nil, cfg); err != nil {
		t.Fatalf("xray rejected the imported config: %v\n%s", err, cfg)
	}
}

func writeSelfSignedCert(t *testing.T) (certFile, keyFile string) {
	t.Helper()
	k, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	tmpl := &x509.Certificate{SerialNumber: big.NewInt(1), DNSNames: []string{"hy.example.com", "cdn.example.net"},
		NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().Add(time.Hour)}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, tmpl, &k.PublicKey, k)
	if err != nil {
		t.Fatal(err)
	}
	keyDER, err := x509.MarshalPKCS8PrivateKey(k)
	if err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	certFile, keyFile = filepath.Join(dir, "cert.pem"), filepath.Join(dir, "key.pem")
	if err := os.WriteFile(certFile, pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der}), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(keyFile, pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: keyDER}), 0o600); err != nil {
		t.Fatal(err)
	}
	return certFile, keyFile
}

// A dokodemo-door inbound becomes a forward line, off if it was off, and takes no visitors.
func TestImportedForwardLine(t *testing.T) {
	p := loadFixture(t)
	var fwd []model.Line
	for _, l := range p.Lines {
		if l.Protocol == model.Forward {
			fwd = append(fwd, l)
		}
	}
	want := model.ForwardParams{Host: "198.51.100.20", Port: 3389, Network: model.TCP, Sources: []string{}}
	if len(fwd) != 1 || fwd[0].Enabled || fwd[0].Port != 13389 || fwd[0].Name != "office rdp" || !reflect.DeepEqual(*fwd[0].Forward, want) {
		t.Fatalf("forward lines = %+v", fwd)
	}
	for _, c := range p.Clients {
		if slices.Contains(c.LineIDs, fwd[0].ID) {
			t.Errorf("visitor %s is on the forward line", c.Name)
		}
	}
}

// Newer Xray wants freedom's domain strategy in sockopt; it is read there too, ahead of settings.
func TestFreedomDomainStrategyInSockopt(t *testing.T) {
	o := xOutbound{Tag: "v4", Protocol: "freedom", Settings: json.RawMessage(`{"domainStrategy":"UseIPv6"}`),
		StreamSettings: json.RawMessage(`{"sockopt":{"domainStrategy":"UseIPv4","interface":"warp0"}}`)}
	p, err := exitParams(o)
	if err != nil || p.Freedom == nil || p.Freedom.DomainStrategy != "UseIPv4" || p.Freedom.Interface != "warp0" {
		t.Fatalf("exit = %+v, %v", p.Freedom, err)
	}
	for _, tc := range []struct {
		stream string
		plain  bool
	}{
		{`{"sockopt":{"domainStrategy":"AsIs"}}`, true},
		{`{"sockopt":{"domainStrategy":"UseIPv4"}}`, false},
		{`{"sockopt":{"dialerProxy":"warp"}}`, false},
		{`{"network":"raw"}`, false},
	} {
		if got := plainFreedom(xOutbound{Protocol: "freedom", StreamSettings: json.RawMessage(tc.stream)}); got != tc.plain {
			t.Errorf("plainFreedom(%s) = %v, want %v", tc.stream, got, tc.plain)
		}
	}
}
