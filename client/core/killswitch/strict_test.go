package killswitch

import (
	"net/netip"
	"slices"
	"testing"
	"time"
)

func TestAnAllowanceOpensOnlyBriefly(t *testing.T) {
	now := time.Unix(1_800_000_000, 0)
	for offset, want := range map[time.Duration]bool{
		0:                                true,
		-allowanceLifetime:               true,
		-allowanceLifetime - time.Second: false,
		allowanceSkew:                    true,
		allowanceSkew + time.Second:      false,
	} {
		if got := allowanceFresh(now.Add(offset), now); got != want {
			t.Errorf("allowance written %v from now: fresh %v, want %v", offset, got, want)
		}
	}
}

func TestStrictModeTakesOnlyLANInsideWhatItWasTurnedOnWith(t *testing.T) {
	allowed := []netip.Prefix{netip.MustParsePrefix("192.168.1.0/24"), netip.MustParsePrefix("fe80::/10")}
	entries := []netip.Prefix{
		netip.MustParsePrefix("192.168.1.10/32"),
		netip.MustParsePrefix("192.168.0.0/16"),
		netip.MustParsePrefix("10.0.0.1/32"),
		netip.MustParsePrefix("fe80::1/128"),
	}
	within, beyond := WithinStrict(entries, allowed)
	if want := []netip.Prefix{entries[0], entries[3]}; !slices.Equal(within, want) {
		t.Fatalf("within %v, want %v", within, want)
	}
	if want := []netip.Prefix{entries[1], entries[2]}; !slices.Equal(beyond, want) {
		t.Fatalf("beyond %v, want %v", beyond, want)
	}
}

func TestStrictModeTakesANetworkTheAllowedOnesCoverTogether(t *testing.T) {
	allowed := []netip.Prefix{
		netip.MustParsePrefix("192.168.1.0/25"),
		netip.MustParsePrefix("192.168.1.128/26"),
		netip.MustParsePrefix("192.168.1.192/26"),
		netip.MustParsePrefix("10.0.0.0/24"),
		netip.MustParsePrefix("10.0.1.0/25"),
		netip.MustParsePrefix("fd00::/9"),
		netip.MustParsePrefix("fd80::/9"),
	}
	for entry, want := range map[string]bool{
		"192.168.1.0/24":      true,
		"192.168.1.64/26":     true,
		"192.168.0.0/23":      false,
		"10.0.0.0/23":         false,
		"10.0.1.0/25":         true,
		"fd00::/8":            true,
		"fc00::/7":            false,
		"192.168.1.7/32":      true,
		"::ffff:10.0.0.1/128": false,
	} {
		_, beyond := WithinStrict([]netip.Prefix{netip.MustParsePrefix(entry)}, allowed)
		if got := len(beyond) == 0; got != want {
			t.Errorf("%s within: %v, want %v", entry, got, want)
		}
	}
}

func TestAStrictLANThatCannotBeReadAllowsNone(t *testing.T) {
	if lan, err := parseStrictLAN([]string{"192.168.1.0/24", "8.8.8.8/32"}); lan != nil || err == nil {
		t.Fatalf("a public address in the record gave %v, %v", lan, err)
	}
	if lan, err := parseStrictLAN([]string{"192.168.1.0/24", "nonsense"}); lan != nil || err == nil {
		t.Fatalf("an unreadable line gave %v, %v", lan, err)
	}
}
