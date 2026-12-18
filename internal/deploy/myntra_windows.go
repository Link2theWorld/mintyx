//go:build windows

package deploy

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"
)

var (
	shell32           = windows.NewLazySystemDLL("shell32.dll")
	procShellExecuteW = shell32.NewProc("ShellExecuteW")
)

const (
	seErrFileNotFound = 2
	seErrNoAssoc      = 31
)

// localAppDataDir is %LOCALAPPDATA%, the part of a Windows profile that stays on this computer
// when %APPDATA% roams or is redirected to a share other computers use as well.
func localAppDataDir() (string, error) {
	if base := os.Getenv("LOCALAPPDATA"); base != "" {
		return base, nil
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return "", fmt.Errorf("find LOCALAPPDATA: %w", err)
	}
	return filepath.Join(home, "AppData", "Local"), nil
}

func pairingInboxDir(e myntraEdition) (string, error) {
	base, err := localAppDataDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(base, e.Folder, "pairing"), nil
}

func pairingRecordsDir() (string, error) { return localAppDataDir() }

func checkMyntraAvailable() error {
	for _, e := range myntraEditions {
		if myntraMayHandle(e) {
			return nil
		}
	}
	return ErrMyntraNotInstalled
}

func myntraMayHandle(e myntraEdition) bool { return hasWindowsURLHandler(e.Scheme) }

// hasWindowsURLHandler reports whether Windows has a registered URL protocol handler for scheme
// under HKCU\Software\Classes\<scheme> or HKCR\<scheme>.
func hasWindowsURLHandler(scheme string) bool {
	roots := []struct {
		key  registry.Key
		path string
	}{
		{registry.CURRENT_USER, `Software\Classes\` + scheme},
		{registry.CLASSES_ROOT, scheme},
	}
	for _, root := range roots {
		k, err := registry.OpenKey(root.key, root.path, registry.QUERY_VALUE)
		if err != nil {
			continue
		}
		_, _, protoErr := k.GetStringValue("URL Protocol")
		_ = k.Close()
		if protoErr != nil {
			continue
		}
		cmdKey, err := registry.OpenKey(root.key, root.path+`\shell\open\command`, registry.QUERY_VALUE)
		if err != nil {
			continue
		}
		val, _, valErr := cmdKey.GetStringValue("")
		_ = cmdKey.Close()
		if valErr == nil && strings.TrimSpace(val) != "" {
			return true
		}
	}
	return false
}

func openMyntraPair(ctx context.Context, e myntraEdition) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	if !myntraMayHandle(e) {
		return ErrMyntraNotInstalled
	}
	url := e.pairURL()
	verb, err := windows.UTF16PtrFromString("open")
	if err != nil {
		return err
	}
	target, err := windows.UTF16PtrFromString(url)
	if err != nil {
		return err
	}
	r, _, callErr := procShellExecuteW.Call(
		0,
		uintptr(unsafe.Pointer(verb)),
		uintptr(unsafe.Pointer(target)),
		0,
		0,
		windows.SW_SHOWNORMAL,
	)
	if r <= 32 {
		if r == seErrNoAssoc || r == seErrFileNotFound {
			return ErrMyntraNotInstalled
		}
		return fmt.Errorf("launch %s failed (ShellExecute code %d: %v)", url, r, callErr)
	}
	return nil
}
