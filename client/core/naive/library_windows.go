//go:build with_naive && windows

package naive

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"sync"

	cronet "github.com/sagernet/cronet-go"
	"golang.org/x/sys/windows"
)

// The Helper runs the core as SYSTEM after checking only the core's digest; this one vouches for the library.
var libcronetSHA256 string

var (
	libraryOnce sync.Once
	libraryErr  error
)

func loadLibrary() error {
	libraryOnce.Do(func() { libraryErr = loadVerifiedLibrary() })
	return libraryErr
}

func loadVerifiedLibrary() error {
	if libcronetSHA256 == "" {
		return errors.New("naive: this core was built without the libcronet.dll digest")
	}
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	path := filepath.Join(filepath.Dir(exe), "libcronet.dll")
	name, err := windows.UTF16PtrFromString(path)
	if err != nil {
		return err
	}
	// Shared for reading only, so nobody can swap the file between the check and the load.
	handle, err := windows.CreateFile(name, windows.GENERIC_READ, windows.FILE_SHARE_READ, nil, windows.OPEN_EXISTING, windows.FILE_ATTRIBUTE_NORMAL, 0)
	if err != nil {
		return fmt.Errorf("naive: open %s: %w", path, err)
	}
	file := os.NewFile(uintptr(handle), path)
	defer file.Close()
	digest := sha256.New()
	if _, err := io.Copy(digest, file); err != nil {
		return fmt.Errorf("naive: read %s: %w", path, err)
	}
	if got := hex.EncodeToString(digest.Sum(nil)); !strings.EqualFold(got, libcronetSHA256) {
		return fmt.Errorf("naive: %s is not the library this core was built with (sha256 %s)", path, got)
	}
	if _, err := windows.LoadLibraryEx(path, 0, windows.LOAD_LIBRARY_SEARCH_SYSTEM32); err != nil {
		return fmt.Errorf("naive: load %s: %w", path, err)
	}
	return cronet.LoadLibrary(path)
}
