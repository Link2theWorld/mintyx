package killswitch

import (
	"errors"
	"fmt"
	"net/netip"
	"time"
)

const (
	allowanceLifetime = 60 * time.Second
	allowanceSkew     = 5 * time.Second
)

var ErrStrictOff = errors.New("killswitch: strict mode is off")

// A store it cannot read counts as on, with no local network.
func Strict() (bool, []netip.Prefix, error) {
	on, lan, err := strict()
	if err != nil {
		return true, nil, err
	}
	return on, lan, nil
}

// EnableStrict keeps the local networks of the first call, so a later one
// cannot widen them.
func EnableStrict(lan []netip.Prefix) error {
	on, _, err := strict()
	if err != nil || on {
		return err
	}
	return enableStrict(lan)
}

func DisableStrict() error {
	return disableStrict()
}

func AllowDirect(now time.Time) error {
	on, _, err := strict()
	if err != nil {
		return err
	}
	if !on {
		return ErrStrictOff
	}
	return writeAllowance(now)
}

// Spending deletes the allowance, which a Core without privileges cannot do.
func TakeAllowance(now time.Time) bool {
	at, err := takeAllowance()
	return err == nil && allowanceFresh(at, now)
}

func allowanceFresh(at, now time.Time) bool {
	age := now.Sub(at)
	return age >= -allowanceSkew && age <= allowanceLifetime
}

func WithinStrict(entries, allowed []netip.Prefix) (within, beyond []netip.Prefix) {
	for _, entry := range entries {
		if covered(allowed, entry.Masked()) {
			within = append(within, entry)
		} else {
			beyond = append(beyond, entry)
		}
	}
	return within, beyond
}

// One network joining two allowed ones adds no address, so it stays within.
func covered(allowed []netip.Prefix, entry netip.Prefix) bool {
	inside := false
	for _, prefix := range allowed {
		switch {
		case prefix.Addr().Is4() != entry.Addr().Is4():
		case prefix.Bits() <= entry.Bits() && prefix.Contains(entry.Addr()):
			return true
		case prefix.Bits() > entry.Bits() && entry.Contains(prefix.Addr()):
			inside = true
		}
	}
	if !inside {
		return false
	}
	low, high := halves(entry)
	return covered(allowed, low) && covered(allowed, high)
}

func halves(prefix netip.Prefix) (netip.Prefix, netip.Prefix) {
	bits := prefix.Bits()
	raw := prefix.Addr().AsSlice()
	raw[bits/8] |= 0x80 >> (bits % 8)
	high, _ := netip.AddrFromSlice(raw)
	return netip.PrefixFrom(prefix.Addr(), bits+1), netip.PrefixFrom(high, bits+1)
}

func parseStrictLAN(lines []string) ([]netip.Prefix, error) {
	lan := make([]netip.Prefix, 0, len(lines))
	for _, line := range lines {
		prefix, err := netip.ParsePrefix(line)
		if err != nil || !isLocal(prefix) {
			return nil, fmt.Errorf("strict mode's local network %q is unreadable", line)
		}
		lan = append(lan, prefix.Masked())
	}
	return lan, nil
}

func strictLANLines(lan []netip.Prefix) []string {
	lines := make([]string, len(lan))
	for i, prefix := range lan {
		lines[i] = prefix.String()
	}
	return lines
}
