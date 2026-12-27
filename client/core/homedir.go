package core

import (
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"

	"github.com/metacubex/mihomo/config"
)

type homeState struct {
	root     *os.Root
	absDir   string
	elevated bool
}

var (
	homeMu    sync.RWMutex
	home      *homeState
	isHomeEnv = isProcessElevated

	errHomeNotInitialized = errors.New("home directory is not initialized")
	errPathOutsideHome    = errors.New("path escapes home directory")
	errSymlinkRejected    = errors.New("symlink is not allowed inside home directory")
	errHardlinkRejected   = errors.New("hard link is not allowed when elevated")
)

var elevatedScrubEnvVars = []string{
	"SKIP_SAFE_PATH_CHECK",
	"SAFE_PATHS",
	"HTTP_PROXY", "http_proxy",
	"HTTPS_PROXY", "https_proxy",
	"ALL_PROXY", "all_proxy",
	"NO_PROXY", "no_proxy",
	"SSL_CERT_FILE",
	"SSL_CERT_DIR",
	"TMPDIR",
	"XDG_CONFIG_HOME",
}

func ScrubElevatedEnv() {
	if !isHomeEnv() {
		return
	}
	for _, key := range elevatedScrubEnvVars {
		_ = os.Unsetenv(key)
	}
}

func initHomeDir(dir string) error {
	if dir == "" || strings.ContainsRune(dir, 0) || !filepath.IsAbs(dir) || filepath.Clean(dir) != dir {
		return fmt.Errorf("invalid home directory %q", dir)
	}
	elevated := isHomeEnv()
	root, err := openValidatedHomeRoot(dir, elevated)
	if err != nil {
		return err
	}
	homeMu.Lock()
	previous := home
	home = &homeState{
		root:     root,
		absDir:   dir,
		elevated: elevated,
	}
	homeMu.Unlock()
	if previous != nil && previous.root != nil {
		_ = previous.root.Close()
	}
	return nil
}

func closeHomeDir() {
	homeMu.Lock()
	previous := home
	home = nil
	homeMu.Unlock()
	if previous != nil && previous.root != nil {
		_ = previous.root.Close()
	}
}

func homeRelPath(homeAbs, target string) (string, error) {
	if target == "" || strings.ContainsRune(target, 0) {
		return "", errPathOutsideHome
	}
	var rel string
	if filepath.IsAbs(target) {
		var err error
		rel, err = filepath.Rel(homeAbs, filepath.Clean(target))
		if err != nil {
			return "", errPathOutsideHome
		}
	} else {
		rel = filepath.Clean(target)
	}
	if rel == "." {
		return ".", nil
	}
	if !filepath.IsLocal(rel) {
		return "", errPathOutsideHome
	}
	return rel, nil
}

func pathComponents(rel string) []string {
	cleaned := filepath.Clean(rel)
	if cleaned == "." || cleaned == "" {
		return nil
	}
	return strings.Split(filepath.ToSlash(cleaned), "/")
}

func checkAncestorsNoSymlink(root *os.Root, rel string, mustExist bool) (bool, error) {
	parts := pathComponents(filepath.Dir(rel))
	cur := ""
	for _, part := range parts {
		if cur == "" {
			cur = part
		} else {
			cur = filepath.Join(cur, part)
		}
		info, err := root.Lstat(cur)
		if errors.Is(err, fs.ErrNotExist) {
			if mustExist {
				return false, err
			}
			return false, nil
		}
		if err != nil {
			return false, err
		}
		if info.Mode()&fs.ModeType != fs.ModeDir {
			return false, errSymlinkRejected
		}
	}
	return true, nil
}

func checkWriteTargetNoSymlink(root *os.Root, rel string) error {
	parentExists, err := checkAncestorsNoSymlink(root, rel, false)
	if err != nil || !parentExists {
		return err
	}
	info, err := root.Lstat(rel)
	if errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	if info.Mode()&fs.ModeSymlink != 0 || info.Mode()&fs.ModeIrregular != 0 {
		return errSymlinkRejected
	}
	if !info.Mode().IsRegular() {
		return fmt.Errorf("target %q is not a regular file", rel)
	}
	return nil
}

func mkdirHomeAllLocked(state *homeState, relDir string, perm os.FileMode) error {
	parts := pathComponents(relDir)
	cur := ""
	for _, part := range parts {
		if cur == "" {
			cur = part
		} else {
			cur = filepath.Join(cur, part)
		}
		info, err := state.root.Lstat(cur)
		if err == nil {
			if info.Mode()&fs.ModeType != fs.ModeDir {
				return errSymlinkRejected
			}
			continue
		}
		if !errors.Is(err, fs.ErrNotExist) {
			return err
		}
		if err := state.root.Mkdir(cur, perm); err != nil {
			if !errors.Is(err, fs.ErrExist) {
				return err
			}
			recheck, statErr := state.root.Lstat(cur)
			if statErr != nil {
				return statErr
			}
			if recheck.Mode()&fs.ModeType != fs.ModeDir {
				return errSymlinkRejected
			}
			continue
		}
		if state.elevated {
			if err := chownHomeDir(state.root, cur); err != nil {
				return err
			}
		}
	}
	return nil
}

func randomHex16() (string, error) {
	var raw [8]byte
	if _, err := rand.Read(raw[:]); err != nil {
		return "", err
	}
	return hex.EncodeToString(raw[:]), nil
}

func writeHomeFile(absPath string, data []byte, perm os.FileMode) error {
	return writeHomeFileStream(absPath, perm, func(w io.Writer) error {
		_, err := w.Write(data)
		return err
	})
}

func writeNewHomeFile(state *homeState, rel string, perm os.FileMode, syncFile bool, writeFn func(io.Writer) error) error {
	file, err := state.root.OpenFile(rel, os.O_WRONLY|os.O_CREATE|os.O_EXCL, perm)
	if err != nil {
		return err
	}
	cleanup := func() {
		_ = state.root.Remove(rel)
	}
	if err := file.Chmod(perm); err != nil {
		_ = file.Close()
		cleanup()
		return err
	}
	if state.elevated {
		if err := chownOpenFile(file); err != nil {
			_ = file.Close()
			cleanup()
			return err
		}
	}
	if err := writeFn(file); err != nil {
		_ = file.Close()
		cleanup()
		return err
	}
	if syncFile {
		if err := file.Sync(); err != nil {
			_ = file.Close()
			cleanup()
			return err
		}
	}
	if err := file.Close(); err != nil {
		cleanup()
		return err
	}
	return nil
}

func writeHomeFileStream(absPath string, perm os.FileMode, writeFn func(io.Writer) error) error {
	homeMu.RLock()
	defer homeMu.RUnlock()
	if home == nil {
		return errHomeNotInitialized
	}
	rel, err := homeRelPath(home.absDir, absPath)
	if err != nil {
		return err
	}
	if rel == "." {
		return errPathOutsideHome
	}
	if err := checkWriteTargetNoSymlink(home.root, rel); err != nil {
		return err
	}
	parentRel := filepath.Dir(rel)
	if err := mkdirHomeAllLocked(home, parentRel, 0o755); err != nil {
		return err
	}
	token, err := randomHex16()
	if err != nil {
		return err
	}
	tmpRel := ".tmp-" + token
	if parentRel != "." {
		tmpRel = filepath.Join(parentRel, tmpRel)
	}
	if err := writeNewHomeFile(home, tmpRel, perm, true, writeFn); err != nil {
		return err
	}
	if err := checkWriteTargetNoSymlink(home.root, rel); err != nil {
		_ = home.root.Remove(tmpRel)
		return err
	}
	if err := home.root.Rename(tmpRel, rel); err != nil {
		_ = home.root.Remove(tmpRel)
		return err
	}
	return nil
}

func createHomeTempFile(relDir, prefix, suffix string, perm os.FileMode, writeFn func(io.Writer) error) (string, error) {
	homeMu.RLock()
	defer homeMu.RUnlock()
	if home == nil {
		return "", errHomeNotInitialized
	}
	cleanDir, err := homeRelPath(home.absDir, relDir)
	if err != nil {
		return "", err
	}
	if cleanDir != "." {
		if err := mkdirHomeAllLocked(home, cleanDir, 0o755); err != nil {
			return "", err
		}
	}
	token, err := randomHex16()
	if err != nil {
		return "", err
	}
	rel := prefix + token + suffix
	if cleanDir != "." {
		rel = filepath.Join(cleanDir, rel)
	}
	if err := writeNewHomeFile(home, rel, perm, false, writeFn); err != nil {
		return "", err
	}
	return filepath.Join(home.absDir, rel), nil
}

func readFileFromRoot(root *os.Root, homeAbs, absPath string, checkNlink bool) ([]byte, error) {
	rel, err := homeRelPath(homeAbs, absPath)
	if err != nil {
		return nil, err
	}
	if rel == "." {
		return nil, errPathOutsideHome
	}
	if _, err := checkAncestorsNoSymlink(root, rel, true); err != nil {
		return nil, err
	}
	info, err := root.Lstat(rel)
	if err != nil {
		return nil, err
	}
	if info.Mode()&fs.ModeSymlink != 0 || info.Mode()&fs.ModeIrregular != 0 {
		return nil, errSymlinkRejected
	}
	if !info.Mode().IsRegular() {
		return nil, fmt.Errorf("path %q is not a regular file", rel)
	}
	file, err := root.Open(rel)
	if err != nil {
		return nil, err
	}
	defer file.Close()
	if checkNlink {
		if err := checkReadFileFd(file); err != nil {
			return nil, err
		}
	}
	return io.ReadAll(file)
}

func readHomeFile(absPath string) ([]byte, error) {
	homeMu.RLock()
	state := home
	elevated := isHomeEnv()
	if state != nil && state.elevated {
		elevated = true
	}
	if elevated {
		defer homeMu.RUnlock()
		if state == nil {
			return nil, errHomeNotInitialized
		}
		return readFileFromRoot(state.root, state.absDir, absPath, true)
	}
	if state != nil {
		if rel, err := homeRelPath(state.absDir, absPath); err == nil && rel != "." {
			defer homeMu.RUnlock()
			return readFileFromRoot(state.root, state.absDir, absPath, false)
		}
	}
	homeMu.RUnlock()
	return os.ReadFile(absPath)
}

func removeHomeAll(path string) error {
	homeMu.RLock()
	defer homeMu.RUnlock()
	if home == nil {
		return errHomeNotInitialized
	}
	rel, err := homeRelPath(home.absDir, path)
	if err != nil {
		return err
	}
	if rel == "." {
		return errPathOutsideHome
	}
	parentExists, err := checkAncestorsNoSymlink(home.root, rel, false)
	if err != nil {
		return err
	}
	if !parentExists {
		return nil
	}
	return home.root.RemoveAll(rel)
}

func removeHomeFile(path string) error {
	homeMu.RLock()
	defer homeMu.RUnlock()
	if home == nil {
		return errHomeNotInitialized
	}
	rel, err := homeRelPath(home.absDir, path)
	if err != nil {
		return err
	}
	if rel == "." {
		return errPathOutsideHome
	}
	parentExists, err := checkAncestorsNoSymlink(home.root, rel, false)
	if err != nil {
		return err
	}
	if !parentExists {
		return nil
	}
	return home.root.Remove(rel)
}

func clearHomeDirEntries(relDir string) error {
	homeMu.RLock()
	defer homeMu.RUnlock()
	if home == nil {
		return errHomeNotInitialized
	}
	cleanDir, err := homeRelPath(home.absDir, relDir)
	if err != nil || cleanDir == "." {
		return errPathOutsideHome
	}
	parentExists, err := checkAncestorsNoSymlink(home.root, cleanDir, false)
	if err != nil || !parentExists {
		return err
	}
	info, err := home.root.Lstat(cleanDir)
	if errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	if info.Mode()&fs.ModeType != fs.ModeDir {
		return errSymlinkRejected
	}
	dir, err := home.root.Open(cleanDir)
	if err != nil {
		return err
	}
	entries, err := dir.ReadDir(-1)
	_ = dir.Close()
	if err != nil {
		return err
	}
	for _, entry := range entries {
		_ = home.root.Remove(filepath.Join(cleanDir, entry.Name()))
	}
	return nil
}

func confineRawProviderPaths(raw *config.RawConfig) error {
	homeMu.RLock()
	state := home
	elevated := isHomeEnv()
	if state != nil && state.elevated {
		elevated = true
	}
	if state == nil {
		homeMu.RUnlock()
		if elevated {
			return errHomeNotInitialized
		}
		return nil
	}
	defer homeMu.RUnlock()
	checkGroup := func(kind string, providers map[string]map[string]any) error {
		for name, mapping := range providers {
			rawPath, _ := mapping["path"].(string)
			if rawPath == "" {
				continue
			}
			rel, err := homeRelPath(state.absDir, rawPath)
			if err != nil || rel == "." {
				return fmt.Errorf("%s provider %q path escapes home directory", kind, name)
			}
			if err := checkWriteTargetNoSymlink(state.root, rel); err != nil {
				return fmt.Errorf("%s provider %q path rejected: %w", kind, name, err)
			}
		}
		return nil
	}
	if err := checkGroup("proxy", raw.ProxyProvider); err != nil {
		return err
	}
	return checkGroup("rule", raw.RuleProvider)
}

func parseWindowsOwnerSID(raw string) (string, error) {
	sid := strings.TrimSpace(raw)
	if sid == "" {
		return "", errors.New("MYNTRA_HOME_OWNER_SID is required when elevated")
	}
	var rest string
	var requireMinRID bool
	switch {
	case strings.HasPrefix(sid, "S-1-5-21-"):
		rest = strings.TrimPrefix(sid, "S-1-5-21-")
		requireMinRID = true
	case strings.HasPrefix(sid, "S-1-12-1-"):
		rest = strings.TrimPrefix(sid, "S-1-12-1-")
	default:
		return "", fmt.Errorf("unsupported owner SID %q", sid)
	}
	parts := strings.Split(rest, "-")
	if len(parts) != 4 {
		return "", fmt.Errorf("malformed owner SID %q", sid)
	}
	var last uint64
	for _, part := range parts {
		if part == "" || part[0] < '0' || part[0] > '9' {
			return "", fmt.Errorf("malformed owner SID %q", sid)
		}
		v, err := strconv.ParseUint(part, 10, 32)
		if err != nil {
			return "", fmt.Errorf("malformed owner SID %q", sid)
		}
		last = v
	}
	if requireMinRID && last < 500 {
		return "", fmt.Errorf("owner SID %q is not an interactive user SID", sid)
	}
	return sid, nil
}

func resolveWindowsOwnerSID(
	envSID string,
	currentIdentity func() (userSID string, isService bool, err error),
) (string, error) {
	if envSID != "" {
		return parseWindowsOwnerSID(envSID)
	}
	if currentIdentity == nil {
		return "", errors.New("MYNTRA_HOME_OWNER_SID is required when running as a service")
	}
	userSID, isService, err := currentIdentity()
	if err != nil {
		return "", fmt.Errorf("resolve process user SID: %w", err)
	}
	if isService {
		return "", errors.New("MYNTRA_HOME_OWNER_SID is required when running as a service")
	}
	return parseWindowsOwnerSID(userSID)
}
