package killswitch

import (
	"errors"
	"fmt"
	"net/netip"
	"os"
	"slices"
	"testing"
	"time"

	"golang.org/x/sys/windows/registry"
)

func fakeStrictStore(t *testing.T) string {
	t.Helper()
	root, key := strictRoot, strictKey
	parent := fmt.Sprintf(`SOFTWARE\MyntraTest-%d-%d`, os.Getpid(), time.Now().UnixNano())
	strictRoot, strictKey = registry.CURRENT_USER, parent+`\Strict`
	t.Cleanup(func() {
		_ = registry.DeleteKey(strictRoot, strictKey)
		_ = registry.DeleteKey(strictRoot, parent)
		strictRoot, strictKey = root, key
	})
	return parent
}

func TestStrictModeLivesInItsOwnKey(t *testing.T) {
	parent := fakeStrictStore(t)
	if on, _, err := Strict(); on || err != nil {
		t.Fatalf("before any write: strict %v, err %v", on, err)
	}
	if err := EnableStrict(nil); err != nil {
		t.Fatal(err)
	}
	if on, lan, err := Strict(); !on || len(lan) != 0 || err != nil {
		t.Fatalf("after turning it on: strict %v, lan %v, err %v", on, lan, err)
	}
	if err := DisableStrict(); err != nil {
		t.Fatal(err)
	}
	if on, _, err := Strict(); on || err != nil {
		t.Fatalf("after turning it off: strict %v, err %v", on, err)
	}
	if _, err := registry.OpenKey(strictRoot, parent, registry.QUERY_VALUE); !errors.Is(err, registry.ErrNotExist) {
		t.Fatalf("the emptied parent key was left behind: %v", err)
	}
}

func TestStrictModeKeepsTheLANItWasTurnedOnWith(t *testing.T) {
	fakeStrictStore(t)
	first := []netip.Prefix{netip.MustParsePrefix("192.168.1.10/32")}
	if err := EnableStrict(first); err != nil {
		t.Fatal(err)
	}
	if err := EnableStrict([]netip.Prefix{netip.MustParsePrefix("192.168.0.0/16")}); err != nil {
		t.Fatal(err)
	}
	if _, lan, _ := Strict(); !slices.Equal(lan, first) {
		t.Fatalf("lan %v, want the first call's %v", lan, first)
	}
}

func TestAStrictValueThatCannotBeReadCountsAsOn(t *testing.T) {
	fakeStrictStore(t)
	key, _, err := registry.CreateKey(strictRoot, strictKey, registry.SET_VALUE)
	if err != nil {
		t.Fatal(err)
	}
	defer key.Close()
	if err := key.SetStringValue(strictValue, "0"); err != nil {
		t.Fatal(err)
	}
	if on, _, err := Strict(); !on || err == nil {
		t.Fatalf("a string where a DWORD belongs: strict %v, err %v", on, err)
	}
}

func TestAnAllowanceIsSpentOnce(t *testing.T) {
	fakeStrictStore(t)
	now := time.Now()
	if err := AllowDirect(now); !errors.Is(err, ErrStrictOff) {
		t.Fatalf("an allowance with strict mode off: %v", err)
	}
	if err := EnableStrict(nil); err != nil {
		t.Fatal(err)
	}
	if TakeAllowance(now) {
		t.Fatal("an allowance nobody wrote was taken")
	}
	if err := AllowDirect(now); err != nil {
		t.Fatal(err)
	}
	if !TakeAllowance(now) {
		t.Fatal("a fresh allowance was refused")
	}
	if TakeAllowance(now) {
		t.Fatal("an allowance was spent twice")
	}
	if err := AllowDirect(now.Add(-2 * allowanceLifetime)); err != nil {
		t.Fatal(err)
	}
	if TakeAllowance(now) {
		t.Fatal("a stale allowance was taken")
	}
	if TakeAllowance(now.Add(-2 * allowanceLifetime)) {
		t.Fatal("a stale allowance outlived the try that refused it")
	}
}
