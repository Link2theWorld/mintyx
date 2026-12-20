package core

import (
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strings"
	"unicode/utf16"
	"unsafe"

	"golang.org/x/sys/windows"
)

const hostName = "Myntra.exe"

var compareStringOrdinal = windows.NewLazySystemDLL("kernel32.dll").NewProc("CompareStringOrdinal")

func verifyHost(conn net.Conn) error {
	pipe, ok := conn.(interface{ Fd() uintptr })
	if !ok {
		return fmt.Errorf("host connection %T has no handle", conn)
	}
	var pid uint32
	if err := windows.GetNamedPipeServerProcessId(windows.Handle(pipe.Fd()), &pid); err != nil {
		return fmt.Errorf("pipe server process: %w", err)
	}
	path, err := processPath(pid)
	if err != nil {
		return err
	}
	return matchHost(path)
}

func processPath(pid uint32) (string, error) {
	process, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return "", fmt.Errorf("open process %d: %w", pid, err)
	}
	defer windows.CloseHandle(process)
	buf := make([]uint16, windows.MAX_LONG_PATH)
	size := uint32(len(buf))
	if err := windows.QueryFullProcessImageName(process, 0, &buf[0], &size); err != nil {
		return "", fmt.Errorf("image of process %d: %w", pid, err)
	}
	return windows.UTF16ToString(buf[:size]), nil
}

func coreDir() (string, error) {
	exe, err := os.Executable()
	if err != nil {
		return "", err
	}
	return filepath.Dir(exe), nil
}

// A match skips matchHostIn's file check, so it folds only what Windows folds;
// strings.EqualFold also matches letters Windows keeps apart, like K and the Kelvin sign.
func sameHostPath(path, want string) bool {
	const ignoreCase, cstrEqual = 1, 2
	a := utf16.Encode([]rune(filepath.Clean(path)))
	b := utf16.Encode([]rune(filepath.Clean(want)))
	ret, _, _ := compareStringOrdinal.Call(
		uintptr(unsafe.Pointer(&a[0])), uintptr(len(a)),
		uintptr(unsafe.Pointer(&b[0])), uintptr(len(b)),
		ignoreCase,
	)
	return ret == cstrEqual
}

func localHostPath(path string) (string, bool) {
	path = strings.TrimPrefix(path, `\\?\`)
	if len(path) < 3 || path[1] != ':' || path[2] != '\\' {
		return "", false
	}
	if letter := path[0] | 0x20; letter < 'a' || letter > 'z' {
		return "", false
	}
	return path, true
}
