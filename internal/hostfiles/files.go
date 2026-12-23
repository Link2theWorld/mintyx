// Package hostfiles is the file window of the server desktop: it lists, reads and changes this
// host's files for the panel, which runs as root.
package hostfiles

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
	"unicode/utf8"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

const (
	// MaxText is the largest file the editor opens or saves.
	MaxText = 1 << 20
	// MaxUpload is the largest file one upload brings.
	MaxUpload = 2 << 30
	// MaxEntries is how many entries of a directory are listed.
	MaxEntries = 5000

	maxLinks  = 40 // as Linux follows
	maxPath   = 4096
	tmpPrefix = ".mintyx-"
	mountInfo = "/proc/self/mountinfo"
	// smallWait is how long a read waits for a file that has nothing to say yet, such as /proc/kmsg.
	smallWait = 2 * time.Second
)

// Kinds of an entry.
const (
	KindDir   = "dir"
	KindFile  = "file"
	KindLink  = "link"
	KindOther = "other"
)

var (
	// ErrProtected is a path the desktop leaves alone: the kernel's file systems, the system's own
	// directories and what the panel itself runs from.
	ErrProtected = errors.New("hostfiles: a path the system or the panel needs")
	// ErrDenied is the system refusing: a read-only disk, or a file marked immutable.
	ErrDenied   = errors.New("hostfiles: the system refuses this")
	ErrRevision = errors.New("hostfiles: the file changed since it was read")
	ErrNotEmpty = errors.New("hostfiles: the directory is not empty")
	ErrSpace    = errors.New("hostfiles: no space left on the disk")
	// ErrPartial comes with the reason a removal stopped after it may have removed something.
	ErrPartial = errors.New("hostfiles: stopped part way")
)

type Options struct {
	// FSRoot is where the host's file system is found; "" is /. Tests point it at a directory.
	FSRoot string
	// Keep are the panel's program and data directory, free of links, which stay as they are.
	Keep []string
	// Copy copies from to to, which does not exist yet; nil runs cp.
	Copy func(ctx context.Context, from, to string) error
}

type Files struct {
	root string
	keep []string
	copy func(ctx context.Context, from, to string) error
	// saving keeps the check of a revision and the save it allows together.
	saving sync.Mutex
}

func New(opt Options) *Files {
	f := &Files{root: strings.TrimSuffix(opt.FSRoot, "/"), copy: opt.Copy}
	if f.root != "" {
		if p, err := filepath.EvalSymlinks(f.root); err == nil {
			f.root = p
		}
	}
	for _, p := range opt.Keep {
		if path.IsAbs(p) && path.Clean(p) != "/" {
			f.keep = append(f.keep, path.Clean(p))
		}
	}
	if f.copy == nil {
		f.copy = runCopy
	}
	return f
}

func (f *Files) host(p string) string { return f.root + p }

// inside is the reverse of host.
func (f *Files) inside(p string) string {
	if rest, ok := strings.CutPrefix(p, f.root); ok && f.root != "" {
		if rest == "" {
			return "/"
		}
		if rest[0] == '/' {
			return rest
		}
	}
	return p
}

// Entry is one name in a directory. Name and Target are escaped, see Escape.
type Entry struct {
	Name       string
	Kind       string
	Size       int64
	Mode       string
	Owner      string
	ModifiedAt time.Time
	// Target is where a link leads, and TargetKind what is there: "" when nothing is.
	Target     string
	TargetKind string
}

// List reads a directory, folders first; more says there are entries past MaxEntries.
func (f *Files) List(p string) (entries []Entry, more bool, err error) {
	dir, _, err := f.open(p, fs.FileMode.IsDir)
	if err != nil {
		return nil, false, classify(err)
	}
	defer dir.Close()
	found, err := dir.ReadDir(MaxEntries + 1)
	if err != nil && err != io.EOF {
		return nil, false, classify(err)
	}
	if more = len(found) > MaxEntries; more {
		found = found[:MaxEntries]
	}
	owners := f.owners()
	entries = make([]Entry, 0, len(found))
	for _, d := range found {
		fi, err := d.Info()
		if err != nil {
			continue // gone since the directory was read
		}
		e := Entry{Name: Escape(d.Name()), Kind: kindOf(fi.Mode()), Mode: modeText(fi.Mode()), ModifiedAt: jsonTime(fi.ModTime())}
		if uid, _, ok := fileOwner(fi); ok {
			if e.Owner = owners[uid]; e.Owner == "" {
				e.Owner = strconv.Itoa(uid)
			}
		}
		switch e.Kind {
		case KindFile:
			e.Size = fi.Size()
		case KindLink:
			at := f.host(path.Join(p, d.Name()))
			if to, err := os.Readlink(at); err == nil {
				e.Target = Escape(f.inside(to))
			}
			if to, err := os.Stat(at); err == nil {
				e.TargetKind = kindOf(to.Mode())
			}
		}
		entries = append(entries, e)
	}
	slices.SortFunc(entries, func(a, b Entry) int {
		if ad, bd := a.folder(), b.folder(); ad != bd {
			if ad {
				return -1
			}
			return 1
		}
		return strings.Compare(a.Name, b.Name)
	})
	return entries, more, nil
}

// jsonTime keeps a file's time within the years JSON can write; tmpfs and btrfs keep any.
func jsonTime(t time.Time) time.Time {
	switch t = t.UTC(); {
	case t.Year() > 9999:
		return time.Date(9999, 12, 31, 23, 59, 59, 0, time.UTC)
	case t.Year() < 0:
		return time.Date(0, 1, 1, 0, 0, 0, 0, time.UTC)
	}
	return t
}

// Free is how many more bytes fit on the disk the directory p is on; ok is false when the system
// does not say.
func (f *Files) Free(p string) (bytes uint64, ok bool) {
	dir, _, err := f.open(p, fs.FileMode.IsDir)
	if err != nil {
		return 0, false
	}
	defer dir.Close()
	return freeSpace(dir)
}

func (e Entry) folder() bool { return e.Kind == KindDir || e.TargetKind == KindDir }

func kindOf(m fs.FileMode) string {
	switch {
	case m.IsRegular():
		return KindFile
	case m.IsDir():
		return KindDir
	case m&fs.ModeSymlink != 0:
		return KindLink
	}
	return KindOther
}

// modeText is the mode as chmod takes it.
func modeText(m fs.FileMode) string {
	n := uint32(m.Perm())
	for bit, v := range map[fs.FileMode]uint32{fs.ModeSetuid: 0o4000, fs.ModeSetgid: 0o2000, fs.ModeSticky: 0o1000} {
		if m&bit != 0 {
			n |= v
		}
	}
	return fmt.Sprintf("%04o", n)
}

func (f *Files) owners() map[int]string {
	out := map[int]string{}
	data, err := os.ReadFile(f.host("/etc/passwd"))
	if err != nil {
		return out
	}
	for line := range strings.Lines(string(data)) {
		v := strings.SplitN(line, ":", 4)
		if len(v) < 4 {
			continue
		}
		if uid, err := strconv.Atoi(v[2]); err == nil && out[uid] == "" {
			out[uid] = v[0]
		}
	}
	return out
}

// open opens a file for reading, which must be of the wanted kind. The kind is asked before the
// file is opened as well: opening alone waits on a pipe and sets some devices off.
func (f *Files) open(p string, want func(fs.FileMode) bool) (*os.File, fs.FileInfo, error) {
	fi, err := os.Stat(f.host(p))
	if err != nil {
		return nil, nil, err
	}
	if !want(fi.Mode()) {
		return nil, nil, hostapps.ErrState
	}
	file, err := os.OpenFile(f.host(p), os.O_RDONLY|syscall.O_NONBLOCK, 0)
	if err != nil {
		return nil, nil, err
	}
	if fi, err = file.Stat(); err == nil && !want(fi.Mode()) {
		err = hostapps.ErrState
	}
	if err != nil {
		file.Close()
		return nil, nil, err
	}
	return file, fi, nil
}

// Text reads a text file for the editor. revision stands for its content.
func (f *Files) Text(p string) (text, revision string, err error) {
	file, _, err := f.open(p, fs.FileMode.IsRegular)
	if err != nil {
		return "", "", classify(err)
	}
	defer file.Close()
	data, err := readSmall(file)
	if err != nil {
		return "", "", classify(err)
	}
	if !validText(string(data)) {
		return "", "", hostapps.ErrState
	}
	return string(data), revisionOf(data), nil
}

// readSmall reads a file of at most MaxText. The size the file reports is no guide: the kernel's
// files say 0.
func readSmall(file *os.File) ([]byte, error) {
	// A file that has a size is there to be read, however slow its disk.
	if fi, err := file.Stat(); err == nil && fi.Size() == 0 {
		_ = file.SetReadDeadline(time.Now().Add(smallWait)) // refused by files that never keep a reader waiting
	}
	data, err := io.ReadAll(io.LimitReader(file, MaxText+1))
	if err == nil && len(data) > MaxText {
		err = hostapps.ErrState
	}
	return data, err
}

func validText(s string) bool { return utf8.ValidString(s) && !strings.ContainsRune(s, 0) }

func revisionOf(data []byte) string {
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])
}

// Content is a file being downloaded.
type Content struct {
	io.ReadSeeker
	ModifiedAt time.Time
	file       *os.File
}

func (c *Content) Close() error { return c.file.Close() }

// Open opens a file for a download.
func (f *Files) Open(p string) (*Content, error) {
	file, fi, err := f.open(p, fs.FileMode.IsRegular)
	if err != nil {
		return nil, classify(err)
	}
	c := &Content{ReadSeeker: file, ModifiedAt: fi.ModTime(), file: file}
	// The kernel's files hold something else than the size they report.
	if fi.Size() == 0 || within(p, "/proc") || within(p, "/sys") {
		data, err := readSmall(file)
		if err != nil {
			file.Close()
			return nil, classify(err)
		}
		c.ReadSeeker = bytes.NewReader(data)
	}
	return c, nil
}

// spot is a name in a directory that is held open, so that nobody can lead the change elsewhere
// by swapping a directory for a link once the path was judged.
type spot struct {
	root *os.Root
	dir  *os.File // the same directory
	real string   // its path, free of links
	name string
}

func (s *spot) path() string { return path.Join(s.real, s.name) }

func (s *spot) close() {
	s.dir.Close()
	s.root.Close()
}

// locate opens the directory p is in. The last name is not followed when it is a link.
func (f *Files) locate(p string) (*spot, error) {
	i := strings.LastIndexByte(p, '/')
	parent, name := p[:i+1], p[i+1:]
	if name == "" || name == "." || name == ".." {
		return nil, hostapps.ErrState
	}
	if fi, err := os.Stat(f.host(parent)); err != nil {
		return nil, err
	} else if !fi.IsDir() {
		return nil, fs.ErrNotExist
	}
	root, err := os.OpenRoot(f.host(parent))
	if err != nil {
		return nil, err
	}
	dir, err := root.Open(".")
	if err != nil {
		root.Close()
		return nil, err
	}
	s := &spot{root: root, dir: dir, name: name}
	real, err := realPath(dir, f.host(parent))
	if err != nil {
		s.close()
		return nil, err
	}
	s.real = f.inside(real)
	return s, nil
}

// follow locates the file a write to p goes to: the one at the end of p's links, so that a link
// stays a link. info is nil when there is none yet.
func (f *Files) follow(p string) (s *spot, info fs.FileInfo, err error) {
	for range maxLinks {
		if s, err = f.locate(p); err != nil {
			return nil, nil, err
		}
		fi, err := s.root.Lstat(s.name)
		if errors.Is(err, fs.ErrNotExist) {
			return s, nil, nil
		}
		if err == nil && fi.Mode()&fs.ModeSymlink == 0 {
			return s, fi, nil
		}
		var to string
		if err == nil {
			to, err = s.root.Readlink(s.name)
		}
		s.close()
		if err != nil {
			return nil, nil, err
		}
		// Not cleaned: ".." after a link means the parent of where that link leads.
		if to = f.inside(to); !path.IsAbs(to) {
			to = strings.TrimSuffix(s.real, "/") + "/" + to
		}
		p = to
	}
	return nil, nil, syscall.ELOOP
}

// within says whether p is dir or in it.
func within(p, dir string) bool {
	return p == dir || strings.HasPrefix(p, strings.TrimSuffix(dir, "/")+"/")
}

// kernelDirs can be looked at only.
var kernelDirs = []string{"/proc", "/sys", "/dev", "/run"}

// systemDirs can be worked in, but not be removed or renamed themselves. Everything directly in
// /usr is one too: /bin, /lib and /sbin are links to there on a current system.
var systemDirs = []string{
	"/", "/bin", "/boot", "/etc", "/home", "/lost+found", "/media", "/mnt", "/opt", "/root", "/sbin", "/snap",
	"/srv", "/tmp", "/usr", "/var", "/var/cache", "/var/lib", "/var/log", "/var/spool",
}

// mayWrite judges writing at a path free of links.
func (f *Files) mayWrite(real string) error {
	for _, d := range slices.Concat(kernelDirs, f.keep) {
		if within(real, d) {
			return ErrProtected
		}
	}
	return nil
}

// mayRemove judges removing or renaming what is at a path free of links.
func (f *Files) mayRemove(real string) error {
	if err := f.mayWrite(real); err != nil {
		return err
	}
	if slices.Contains(systemDirs, real) || path.Dir(real) == "/usr" || path.Dir(real) == "/" && strings.HasPrefix(real, "/lib") {
		return ErrProtected
	}
	for _, k := range f.keep {
		if within(k, real) {
			return ErrProtected
		}
	}
	return nil
}

// Save replaces the text of a file whose content is still the one revision stands for, and returns
// the new revision. An empty revision makes a new file.
func (f *Files) Save(p, text, revision string) (string, error) {
	if len(text) > MaxText || !validText(text) {
		return "", &hostapps.InvalidError{Field: "text", Msg: "UTF-8 text of at most 1 MiB"}
	}
	f.saving.Lock()
	defer f.saving.Unlock()
	s, old, err := f.follow(p)
	if err != nil {
		return "", classify(err)
	}
	defer s.close()
	if err := f.mayWrite(s.path()); err != nil {
		return "", err
	}
	switch {
	case old == nil && revision != "":
		return "", fs.ErrNotExist
	case old != nil && !old.Mode().IsRegular():
		return "", hostapps.ErrState
	case old != nil:
		now, err := s.revision()
		if err != nil {
			return "", classify(err)
		}
		if now != revision {
			return "", ErrRevision
		}
	}
	if err := f.write(s, old, strings.NewReader(text)); err != nil {
		if old == nil && errors.Is(err, fs.ErrExist) {
			err = ErrRevision
		}
		return "", err
	}
	return revisionOf([]byte(text)), nil
}

// revision is that of the file as it is now.
func (s *spot) revision() (string, error) {
	file, err := s.root.OpenFile(s.name, os.O_RDONLY|syscall.O_NONBLOCK, 0)
	if err != nil {
		return "", err
	}
	defer file.Close()
	data, err := readSmall(file)
	if errors.Is(err, hostapps.ErrState) {
		return "", ErrRevision // it has grown past what the editor reads
	}
	return revisionOf(data), err
}

// Upload writes body to p; size is how much is coming, or negative when unknown. A file already
// there is replaced only with overwrite.
func (f *Files) Upload(p string, body io.Reader, size int64, overwrite bool) error {
	var s *spot
	var old fs.FileInfo
	var err error
	if overwrite {
		s, old, err = f.follow(p)
	} else if s, err = f.locate(p); err == nil {
		if _, err := s.root.Lstat(s.name); err == nil {
			s.close()
			return fs.ErrExist
		}
	}
	if err != nil {
		return classify(err)
	}
	defer s.close()
	if err := f.mayWrite(s.path()); err != nil {
		return err
	}
	if old != nil && !old.Mode().IsRegular() {
		return hostapps.ErrState
	}
	if free, ok := freeSpace(s.dir); ok && size > 0 && uint64(size) > free {
		return ErrSpace
	}
	return f.write(s, old, body)
}

// write puts the content at s in one step. The new file has the owner, mode and attributes of old,
// the one it takes the place of; without one it belongs to whom the directory belongs to.
func (f *Files) write(s *spot, old fs.FileInfo, body io.Reader) error {
	tmp := tmpName()
	out, err := s.root.OpenFile(tmp, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o600)
	if err != nil {
		return classify(err)
	}
	defer s.root.Remove(tmp)
	_, err = io.Copy(out, body)
	if err == nil {
		err = s.dress(out, old)
	}
	if err == nil {
		err = out.Sync()
	}
	if cerr := out.Close(); err == nil {
		err = cerr
	}
	if err != nil {
		return classify(err)
	}
	if old == nil {
		err = renameNew(f, s, tmp, s, s.name)
	} else {
		err = s.root.Rename(tmp, s.name)
	}
	if err != nil {
		return classify(err)
	}
	_ = s.dir.Sync() // not every file system can
	return nil
}

func (s *spot) dress(out *os.File, old fs.FileInfo) error {
	if old == nil {
		// A disk without owners and modes, such as a USB stick's, refuses them; the file is fine.
		s.adopt(out, 0o644)
		return nil
	}
	now, err := out.Stat()
	if err != nil {
		return err
	}
	uid, gid, ok := fileOwner(old)
	if u, g, _ := fileOwner(now); ok && (u != uid || g != gid) {
		if err := out.Chown(uid, gid); err != nil {
			return err
		}
	}
	if from, err := s.root.OpenFile(s.name, os.O_RDONLY|syscall.O_NONBLOCK, 0); err == nil {
		copyAttrs(from, out)
		from.Close()
	}
	// Last: the attributes can hold an access list, whose limit is the group's part of the mode.
	if now, err = out.Stat(); err != nil || now.Mode().Perm() == old.Mode().Perm() {
		return err
	}
	return out.Chmod(old.Mode().Perm())
}

// adopt gives something new to the owner of the directory it is in, who could not change it
// otherwise.
func (s *spot) adopt(f *os.File, mode fs.FileMode) {
	dir, err := s.dir.Stat()
	if err != nil {
		return
	}
	if uid, gid, ok := fileOwner(dir); ok {
		_ = f.Chown(uid, gid)
	}
	if fi, err := f.Stat(); err == nil {
		// What the directory passed on, such as its setgid bit, stays.
		_ = f.Chmod(fi.Mode()&^fs.ModePerm | mode)
	}
}

func tmpName() string {
	var b [8]byte
	_, _ = rand.Read(b[:])
	return tmpPrefix + hex.EncodeToString(b[:])
}

// Folder makes a directory.
func (f *Files) Folder(p string) error {
	s, err := f.locate(p)
	if err != nil {
		return classify(err)
	}
	defer s.close()
	if err := f.mayWrite(s.path()); err != nil {
		return err
	}
	if err := s.root.Mkdir(s.name, 0o755); err != nil {
		return classify(err)
	}
	if d, err := s.root.Open(s.name); err == nil {
		if fi, err := d.Stat(); err == nil && fi.IsDir() {
			s.adopt(d, 0o755)
		}
		d.Close()
	}
	return nil
}

// Remove removes a file, a link itself, or a directory; one that is not empty only when recursive.
func (f *Files) Remove(p string, recursive bool) error {
	if p == "/" {
		return ErrProtected
	}
	s, err := f.locate(p)
	if err != nil {
		return classify(err)
	}
	defer s.close()
	fi, err := s.root.Lstat(s.name)
	if err != nil {
		return classify(err)
	}
	if err := f.mayRemove(s.path()); err != nil {
		return err
	}
	if !fi.IsDir() || !recursive {
		return classify(s.root.Remove(s.name))
	}
	if f.holdsMount(s.path()) {
		return hostapps.ErrState
	}
	if err := s.root.RemoveAll(s.name); err != nil {
		return fmt.Errorf("%w: %w", ErrPartial, classify(err))
	}
	return nil
}

// Move renames from to to, where nothing may be yet. Between disks it copies and then removes.
func (f *Files) Move(ctx context.Context, from, to string) error {
	if from == "/" {
		return ErrProtected
	}
	a, err := f.locate(from)
	if err != nil {
		return classify(err)
	}
	defer a.close()
	if _, err := a.root.Lstat(a.name); err != nil {
		return classify(err)
	}
	if err := f.mayRemove(a.path()); err != nil {
		return err
	}
	b, err := f.locate(to)
	if err != nil {
		return classify(err)
	}
	defer b.close()
	if err := f.mayWrite(b.path()); err != nil {
		return err
	}
	if _, err := b.root.Lstat(b.name); err == nil {
		return fs.ErrExist
	}
	if b.path() != a.path() && within(b.path(), a.path()) {
		return &hostapps.InvalidError{Field: "to", Msg: "a folder cannot go into itself"}
	}
	err = renameNew(f, a, a.name, b, b.name)
	if errors.Is(err, syscall.EXDEV) {
		return f.moveAcross(ctx, a, b)
	}
	return classify(err)
}

func (f *Files) moveAcross(ctx context.Context, a, b *spot) error {
	if f.holdsMount(a.path()) {
		return hostapps.ErrState
	}
	tmp := tmpName()
	defer b.root.RemoveAll(tmp)
	if err := f.copy(ctx, f.host(a.path()), f.host(path.Join(b.real, tmp))); err != nil {
		return classify(err)
	}
	// The original goes next, so the copy has to be on the disk.
	if err := syncDisk(b.dir); err != nil {
		return classify(err)
	}
	if err := renameNew(f, b, tmp, b, b.name); err != nil {
		return classify(err)
	}
	if err := a.root.RemoveAll(a.name); err != nil {
		return fmt.Errorf("%w: %w", ErrPartial, classify(err))
	}
	return nil
}

// holdsMount says whether a file system is mounted at p or below. Removing p would empty that one
// too: a second disk, or the /dev of a chroot.
func (f *Files) holdsMount(p string) bool {
	data, err := os.ReadFile(f.host(mountInfo))
	if err != nil {
		return false
	}
	for line := range strings.Lines(string(data)) {
		if v := strings.Fields(line); len(v) > 4 && within(unescapeMount(v[4]), p) {
			return true
		}
	}
	return false
}

// unescapeMount undoes the kernel's \040 for a space and the like.
func unescapeMount(s string) string {
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		if s[i] == '\\' && i+3 < len(s) {
			if n, err := strconv.ParseUint(s[i+1:i+4], 8, 8); err == nil {
				b.WriteByte(byte(n))
				i += 3
				continue
			}
		}
		b.WriteByte(s[i])
	}
	return b.String()
}

// classify turns the system's reasons into this package's.
func classify(err error) error {
	is := func(all ...syscall.Errno) bool {
		return slices.ContainsFunc(all, func(e syscall.Errno) bool { return errors.Is(err, e) })
	}
	switch {
	case err == nil:
		return nil
	case is(syscall.ENOSPC, syscall.EDQUOT, syscall.EFBIG):
		return ErrSpace
	case is(syscall.ENOTEMPTY):
		return ErrNotEmpty
	case is(syscall.ENOTDIR):
		return fs.ErrNotExist
	case is(syscall.ENAMETOOLONG):
		return &hostapps.InvalidError{Field: "path", Msg: "the name is too long"}
	case is(syscall.EPERM, syscall.EACCES, syscall.EROFS):
		return ErrDenied
	// The last ones are what the kernel's files answer to a plain read.
	case errors.Is(err, os.ErrDeadlineExceeded),
		is(syscall.ELOOP, syscall.EBUSY, syscall.EINVAL, syscall.EIO, syscall.EAGAIN, syscall.ENXIO, syscall.ENODEV):
		return hostapps.ErrState
	}
	return err
}
