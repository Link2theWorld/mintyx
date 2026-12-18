package killswitch

import (
	"errors"
	"net/netip"
	"strings"
	"time"

	"golang.org/x/sys/windows/registry"
)

const (
	strictValue    = "On"
	strictLANValue = "LAN"
	allowanceValue = "AllowDirectAt"
)

// Users may read HKLM\SOFTWARE but not create keys in it, so no account but an
// administrator's or SYSTEM's can plant or lift these values.
var (
	strictRoot = registry.LOCAL_MACHINE
	strictKey  = backupParent + `\Strict`
)

func strict() (bool, []netip.Prefix, error) {
	key, err := registry.OpenKey(strictRoot, strictKey, registry.QUERY_VALUE)
	if errors.Is(err, registry.ErrNotExist) {
		return false, nil, nil
	}
	if err != nil {
		return false, nil, err
	}
	defer key.Close()
	on, _, err := key.GetIntegerValue(strictValue)
	if errors.Is(err, registry.ErrNotExist) {
		return false, nil, nil
	}
	if err != nil || on == 0 {
		return on != 0, nil, err
	}
	lines, _, err := key.GetStringsValue(strictLANValue)
	if errors.Is(err, registry.ErrNotExist) {
		return true, nil, nil
	}
	if err != nil {
		return true, nil, err
	}
	lan, err := parseStrictLAN(lines)
	return true, lan, err
}

func enableStrict(lan []netip.Prefix) error {
	key, _, err := registry.CreateKey(strictRoot, strictKey, registry.SET_VALUE)
	if err != nil {
		return err
	}
	defer key.Close()
	if err := key.SetStringsValue(strictLANValue, strictLANLines(lan)); err != nil {
		return err
	}
	return key.SetDWordValue(strictValue, 1)
}

func disableStrict() error {
	err := registry.DeleteKey(strictRoot, strictKey)
	if err != nil && !errors.Is(err, registry.ErrNotExist) {
		return err
	}
	return deleteIfEmpty(strictRoot, strictKey[:strings.LastIndex(strictKey, `\`)])
}

func writeAllowance(now time.Time) error {
	key, err := registry.OpenKey(strictRoot, strictKey, registry.SET_VALUE)
	if errors.Is(err, registry.ErrNotExist) {
		return ErrStrictOff
	}
	if err != nil {
		return err
	}
	defer key.Close()
	return key.SetQWordValue(allowanceValue, uint64(now.Unix()))
}

func takeAllowance() (time.Time, error) {
	key, err := registry.OpenKey(strictRoot, strictKey, registry.QUERY_VALUE|registry.SET_VALUE)
	if err != nil {
		return time.Time{}, err
	}
	defer key.Close()
	at, _, err := key.GetIntegerValue(allowanceValue)
	if err != nil {
		return time.Time{}, err
	}
	if err := key.DeleteValue(allowanceValue); err != nil {
		return time.Time{}, err
	}
	return time.Unix(int64(at), 0), nil
}
