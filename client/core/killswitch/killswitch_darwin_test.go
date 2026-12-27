//go:build !ios

package killswitch

import (
	"encoding/xml"
	"errors"
	"net"
	"net/netip"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

func TestLaunchDaemonCarriesTheScriptVerbatim(t *testing.T) {
	script := "[ -e '/Applications/My & <App>.app/core' ] || exit 0\n/sbin/pfctl -E -f /etc/pf.conf\n"
	var plist struct {
		Strings []string `xml:"dict>array>string"`
	}
	if err := xml.Unmarshal([]byte(launchDaemon(script)), &plist); err != nil {
		t.Fatal(err)
	}
	want := []string{"/bin/sh", "-c", script}
	if strings.Join(plist.Strings, "|") != strings.Join(want, "|") {
		t.Fatalf("arguments %q, want %q", plist.Strings, want)
	}
}

func TestBootCoreNamesTheEditionThatWroteIt(t *testing.T) {
	own := "/Applications/R&D/Myntra.app/Contents/MacOS/MyntraCore"
	if core := bootCore(launchDaemon(bootScript(own))); core != own {
		t.Fatalf("core %q, want %q", core, own)
	}
	concord := "<string>[ -e &apos;/Applications/Myntra Concord.app/Contents/MacOS/concord&apos; ] || [ -e &apos;/strict&apos; ] || exit 0"
	if core := bootCore(concord); filepath.Base(core) != concordCore {
		t.Fatalf("core %q", core)
	}
	if core := bootCore("<plist/>"); core != "" {
		t.Fatalf("core %q", core)
	}
}

func TestShellQuoteSurvivesTheShell(t *testing.T) {
	for _, path := range []string{"/Applications/Myntra.app", "/Users/a b/it's here", "$(touch x)`id`"} {
		out, err := exec.Command("/bin/sh", "-c", "printf %s "+shellQuote(path)).Output()
		if err != nil {
			t.Fatal(err)
		}
		if string(out) != path {
			t.Fatalf("got %q, want %q", out, path)
		}
	}
}

const testGroup = 1_950_000_016

// As running_rules_match_the_macos_exceptions_in_order in services/helper.
func TestRunningRulesPassTheCoresGroupAlone(t *testing.T) {
	want := `pass quick on lo0 all no state
pass out quick on utun7 all
pass in quick on utun7 all
pass out quick proto { tcp udp } user root group 1950000016
pass out quick inet proto udp from any port 68 to 255.255.255.255/32 port 67
pass out quick inet proto udp from any port 68 to 10.0.0.0/8 port 67
pass out quick inet proto udp from any port 68 to 172.16.0.0/12 port 67
pass out quick inet proto udp from any port 68 to 192.168.0.0/16 port 67
pass in quick inet proto udp from any port 67 to any port 68 no state
pass out quick inet6 proto udp from any port 546 to ff02::1:2/128 port 547
pass out quick inet6 proto udp from any port 546 to fe80::/10 port 547
pass in quick inet6 proto udp from fe80::/10 port 547 to any port 546 no state
pass out quick inet6 proto icmp6 icmp6-type { 133, 135, 136 }
pass in quick inet6 proto icmp6 icmp6-type { 134, 135, 136 } no state
block return out quick proto { tcp udp } to any port 53
block drop in quick proto { tcp udp } to any port 53
block drop in quick proto { tcp udp } from any port 53
block return out quick all
block drop in quick all
`
	if block := rules(&net.Interface{Name: "utun7"}, nil, testGroup); block != want {
		t.Fatalf("got\n%s\nwant\n%s", block, want)
	}
}

func TestBootRulesAreTheHoldAndLetNoCoreOut(t *testing.T) {
	lan := []netip.Prefix{netip.MustParsePrefix("192.168.1.10/32")}
	boot := rules(nil, lan, 0)
	if strings.Contains(boot, "user root") || strings.Contains(boot, "pass out quick on ") || strings.Contains(boot, "pass in quick on ") {
		t.Fatalf("boot rules let out more than the hold:\n%s", boot)
	}
	core := "pass out quick proto { tcp udp } user root group 1950000016\n"
	if running := rules(nil, lan, testGroup); strings.Replace(running, core, "", 1) != boot {
		t.Fatalf("boot rules differ from a run's by more than its permit:\n%s\nrunning\n%s", boot, running)
	}
	if !blocks(boot) || blocks("") ||
		blocks("block return out quick all\n") ||
		blocks("block drop in quick all\n") ||
		blocks("block return out quick all\nblock return in quick all\n") {
		t.Fatal("the block is not told apart from an opened or partial anchor")
	}
	if !blocksOut("block return out quick all\n") || blocksOut("pass out all\n") {
		t.Fatal("a block from an earlier release is not recognized")
	}
}

// pf refuses a whole ruleset over one line it cannot parse. With -n pfctl only
// parses, and this account could not open /dev/pf anyway.
func TestPfctlParsesTheRules(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root could load the rules")
	}
	lan := []netip.Prefix{netip.MustParsePrefix("192.168.1.0/24"), netip.MustParsePrefix("fd00::1/128")}
	for name, ruleset := range map[string]string{
		"running": rules(&net.Interface{Name: "utun7"}, lan, coreGroupBase+coreGroupSpan-1),
		"boot":    rules(nil, lan, 0),
	} {
		if out, err := pfctl(ruleset, "-n", "-f", "-"); err != nil {
			t.Errorf("%s: %v\n%s", name, err, out)
		}
	}
}

func TestOnlyARootCoreTakesAGroup(t *testing.T) {
	if os.Geteuid() == 0 {
		t.Skip("root would take one")
	}
	before := os.Getegid()
	if err := joinCoreGroup(); err != nil || coreGroup != 0 || os.Getegid() != before {
		t.Fatalf("joinCoreGroup: %v, group %d, effective group %d", err, coreGroup, os.Getegid())
	}
}

func TestBootGuardCountsOnlyWhileItsScriptWouldBlock(t *testing.T) {
	dir := t.TempDir()
	previous := strictFlag
	t.Cleanup(func() { strictFlag = previous })
	strictFlag = filepath.Join(dir, "strict")
	core := filepath.Join(dir, "My & <App>.app", "MyntraCore")
	daemon, ruleset := filepath.Join(dir, "guard.plist"), filepath.Join(dir, "guard.conf")
	write := func(path, content string) {
		t.Helper()
		if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	for _, step := range []struct {
		name string
		do   func()
		want bool
	}{
		{"never installed", func() {}, false},
		{"no rules to load", func() { write(core, ""); write(daemon, launchDaemon(bootScript(core))) }, false},
		{"installed", func() { write(ruleset, rules(nil, nil, 0)) }, true},
		{"app gone", func() { _ = os.Remove(core) }, false},
		{"app gone in strict mode", func() { write(strictFlag, "") }, true},
	} {
		step.do()
		if got := blocksAtBoot(daemon, ruleset); got != step.want {
			t.Errorf("%s: blocks at boot %v, want %v", step.name, got, step.want)
		}
	}
}

func TestRulesKeepLoopbackConnectionsOlderThanTheBlock(t *testing.T) {
	if block := rules(nil, nil, testGroup); !strings.HasPrefix(block, "pass quick on lo0 all no state\n") {
		t.Fatalf("loopback does not pass first and without state:\n%s", block)
	}
}

func TestRulesPassDHCPOnlyToLocalServers(t *testing.T) {
	block := rules(nil, nil, testGroup)
	if strings.Contains(block, "to any port 67") || strings.Contains(block, "to any port 547") ||
		strings.Contains(block, "from any port 547") || strings.Contains(block, "from 255.255.255.255/32") || strings.Contains(block, "from ff02::1:2/128") {
		t.Fatalf("DHCP passes to or from an unrestricted address:\n%s", block)
	}
	if !strings.Contains(block, "from any port 68 to 255.255.255.255/32 port 67\n") {
		t.Fatalf("DHCP broadcast missing:\n%s", block)
	}
	if !strings.Contains(block, "pass in quick inet proto udp from any port 67 to any port 68 no state\n") ||
		!strings.Contains(block, "pass in quick inet6 proto udp from fe80::/10 port 547 to any port 546 no state\n") {
		t.Fatalf("inbound DHCP no state rule missing:\n%s", block)
	}
}

func TestRulesServeGuestsOnTheAllowedLAN(t *testing.T) {
	block := rules(nil, []netip.Prefix{netip.MustParsePrefix("192.168.64.0/24")}, testGroup)
	lease := strings.Index(block, "pass in quick inet proto udp from any port 68 to any port 67 no state\n")
	names := strings.Index(block, "pass in quick proto { tcp udp } from 192.168.64.0/24 to any port 53\n")
	drop := strings.Index(block, "block drop in quick proto { tcp udp } to any port 53\n")
	if lease < 0 || names < 0 || drop < names {
		t.Fatalf("a virtual machine gets no lease or no names:\n%s", block)
	}
	if block := rules(nil, nil, testGroup); strings.Contains(block, "to any port 67") {
		t.Fatalf("DHCP requests pass without an allowed LAN:\n%s", block)
	}
}

func TestRulesPassOnlyTheAllowedLAN(t *testing.T) {
	block := rules(nil, []netip.Prefix{netip.MustParsePrefix("192.168.1.10/32")}, testGroup)
	if !strings.Contains(block, "pass out quick to 192.168.1.10/32\n") ||
		!strings.Contains(block, "pass in quick from 192.168.1.10/32\n") {
		t.Fatalf("allowed LAN host missing:\n%s", block)
	}
	for _, prefix := range LocalPrefixes {
		if strings.Contains(block, "pass out quick to "+prefix.String()+"\n") ||
			strings.Contains(block, "pass in quick from "+prefix.String()+"\n") {
			t.Fatalf("%s passes without being allowed:\n%s", prefix, block)
		}
	}
}

// Strict mode and the boot guard keep their files under these directories.
func TestApplicationSupportIsRootOnly(t *testing.T) {
	if err := rootOnly("/Library/Application Support"); err != nil {
		t.Fatal(err)
	}
}

func TestBundledCoreOfACoreInsideTheAppIsItself(t *testing.T) {
	exe := "/Applications/Myntra.app/Contents/MacOS/MyntraCore"
	if core, err := BundledCore(exe); err != nil || core != exe {
		t.Fatalf("BundledCore(%q) = %q, %v", exe, core, err)
	}
}

func TestInstalledCoreTrustsOnlyAnAbsoluteBundledSource(t *testing.T) {
	source := "/Applications/My App.app/Contents/MacOS/MyntraCore"
	if core, err := bundledSource(source); err != nil || core != source {
		t.Fatalf("bundledSource(%q) = %q, %v", source, core, err)
	}
	for _, bad := range []string{
		"", "MyntraCore", "/Applications/../tmp/MyntraCore", installedCore, installedSource,
		"/Volumes/Myntra/Myntra.app/Contents/MacOS/MyntraCore",
		"/private/var/folders/x/T/AppTranslocation/0A/d/Myntra.app/Contents/MacOS/MyntraCore",
	} {
		if _, err := bundledSource(bad); err == nil {
			t.Errorf("bundledSource(%q) accepted", bad)
		}
	}
}

func TestInstalledCoreKeepsTheBundledCoreItFirstRead(t *testing.T) {
	read, kept := readSource, bundled
	t.Cleanup(func() { readSource, bundled = read, kept })
	bundled = ""
	readSource = func() (string, error) { return "", errors.New("not yet") }
	if _, err := BundledCore(installedCore); err == nil {
		t.Fatal("BundledCore accepted an unreadable record")
	}
	first := "/Applications/Myntra.app/Contents/MacOS/MyntraCore"
	readSource = func() (string, error) { return first, nil }
	if core, err := BundledCore(installedCore); err != nil || core != first {
		t.Fatalf("BundledCore = %q, %v", core, err)
	}
	readSource = func() (string, error) { return "/Users/a/Debug/Myntra.app/Contents/MacOS/MyntraCore", nil }
	if core, err := BundledCore(installedCore); err != nil || core != first {
		t.Fatalf("a rewritten record moved a running core to %q, %v", core, err)
	}
}

func TestBootScriptSkipsTheAppOnceItsCoreIsGone(t *testing.T) {
	script := bootScript("/Applications/Myntra.app/Contents/MacOS/MyntraCore")
	if !strings.HasPrefix(script, "[ -e '/Applications/Myntra.app/Contents/MacOS/MyntraCore' ] || ") {
		t.Fatalf("boot script does not test the bundled core first:\n%s", script)
	}
}
