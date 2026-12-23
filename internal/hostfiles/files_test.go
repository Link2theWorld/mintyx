//go:build unix

package hostfiles

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"syscall"
	"testing"
	"testing/iotest"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

type host struct {
	*Files
	t *testing.T
}

// newHost is a small server: the panel runs from /usr/local/bin/mintyx and /var/lib/mintyx, and
// /bin and /lib are links as on a current Debian.
func newHost(t *testing.T) *host {
	t.Helper()
	h := &host{t: t, Files: New(Options{FSRoot: t.TempDir(), Keep: []string{"/usr/local/bin/mintyx", "/var/lib/mintyx", ""}})}
	h.put("/etc/passwd", fmt.Sprintf("root:x:0:0:root:/root:/bin/bash\nme:x:%d:%d::/home/me:/bin/bash\ntwin:x:%d:0::/:/bin/sh\n", os.Getuid(), os.Getgid(), os.Getuid()))
	h.put("/usr/local/bin/mintyx", "ELF")
	h.put("/usr/bin/ls", "ELF")
	h.put("/var/lib/mintyx/mintyx.db", "db")
	h.put("/run/live.conf", "a")
	h.put("/proc/meminfo", "MemTotal: 1\n")
	h.link("/bin", "usr/bin")
	h.link("/var/run", "../run")
	h.put("/home/me/a.txt", "one\n")
	return h
}

func (h *host) put(p, text string) {
	h.t.Helper()
	if err := os.MkdirAll(filepath.Dir(h.host(p)), 0o755); err != nil {
		h.t.Fatal(err)
	}
	if err := os.WriteFile(h.host(p), []byte(text), 0o644); err != nil {
		h.t.Fatal(err)
	}
}

func (h *host) link(p, to string) {
	h.t.Helper()
	if strings.HasPrefix(to, "/") {
		to = h.host(to)
	}
	if err := os.MkdirAll(filepath.Dir(h.host(p)), 0o755); err != nil {
		h.t.Fatal(err)
	}
	if err := os.Symlink(to, h.host(p)); err != nil {
		h.t.Fatal(err)
	}
}

func (h *host) text(p string) string {
	h.t.Helper()
	data, err := os.ReadFile(h.host(p))
	if err != nil {
		h.t.Fatal(err)
	}
	return string(data)
}

func (h *host) names(dir string) []string {
	h.t.Helper()
	entries, err := os.ReadDir(h.host(dir))
	if err != nil {
		h.t.Fatal(err)
	}
	out := []string{}
	for _, e := range entries {
		out = append(out, e.Name())
	}
	return out
}

func (h *host) isLink(p string) bool {
	fi, err := os.Lstat(h.host(p))
	return err == nil && fi.Mode()&fs.ModeSymlink != 0
}

func (h *host) want(err, want error) {
	h.t.Helper()
	if !errors.Is(err, want) {
		h.t.Errorf("err = %v, want %v", err, want)
	}
}

func (h *host) wantField(err error, field string) {
	h.t.Helper()
	var inv *hostapps.InvalidError
	if !errors.As(err, &inv) || inv.Field != field {
		h.t.Errorf("err = %v, want one about %s", err, field)
	}
}

func TestList(t *testing.T) {
	h := newHost(t)
	h.put("/srv/.hidden", "")
	h.put("/srv/我的 文件.txt", "12345")
	h.put("/srv/z/x", "")
	h.link("/srv/conf", "../etc")
	h.link("/srv/gone", "/nowhere")
	if err := syscall.Mkfifo(h.host("/srv/pipe"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.Chmod(h.host("/srv/z"), 0o755|fs.ModeSticky|fs.ModeSetgid); err != nil {
		t.Fatal(err)
	}
	at := time.Date(2026, 5, 1, 8, 0, 0, 0, time.UTC)
	if err := os.Chtimes(h.host("/srv/我的 文件.txt"), at, at); err != nil {
		t.Fatal(err)
	}
	entries, more, err := h.List("/srv")
	if err != nil || more {
		t.Fatal(more, err)
	}
	var got []string
	for _, e := range entries {
		got = append(got, strings.Join([]string{e.Name, e.Kind, e.Target, e.TargetKind}, "|"))
	}
	want := []string{"conf|link|../etc|dir", "z|dir||", ".hidden|file||", "gone|link|/nowhere|", "pipe|other||", "我的 文件.txt|file||"}
	if !slices.Equal(got, want) {
		t.Errorf("got  %q\nwant %q", got, want)
	}
	if e := entries[1]; e.Mode != "3755" {
		t.Errorf("mode of z = %s", e.Mode)
	}
	if e := entries[5]; e.Size != 5 || e.Mode != "0644" || !e.ModifiedAt.Equal(at) {
		t.Errorf("file = %+v", e)
	}
	if os.Getuid() != 0 && entries[5].Owner != "me" {
		t.Errorf("owner = %q", entries[5].Owner)
	}

	_, _, err = h.List("/srv/z/x")
	h.want(err, hostapps.ErrState)
	_, _, err = h.List("/srv/z/x/y")
	h.want(err, fs.ErrNotExist)
	_, _, err = h.List("/srv/none")
	h.want(err, fs.ErrNotExist)
}

// Some disks keep times JSON has no way to write, and one such file must not hide its folder.
func TestListGivesTimesJSONCanWrite(t *testing.T) {
	for at, want := range map[time.Time]int{
		time.Unix(999999999999, 0):  9999,
		time.Unix(-999999999999, 0): 0,
		time.Unix(1777622400, 0):    2026,
	} {
		got := jsonTime(at)
		if text, err := json.Marshal(got); err != nil || got.Year() != want {
			t.Errorf("%v -> %v, %s, %v", at, got, text, err)
		}
	}
}

func TestListStopsAtTheLimit(t *testing.T) {
	h := newHost(t)
	for i := range MaxEntries + 1 {
		h.put(fmt.Sprintf("/srv/%d", i), "")
	}
	entries, more, err := h.List("/srv")
	if err != nil || !more || len(entries) != MaxEntries {
		t.Errorf("%d entries, more %v, err %v", len(entries), more, err)
	}
}

func TestEscape(t *testing.T) {
	for _, raw := range []string{"plain", "文件 名", "\xb2\xe2\xca\xd4.txt", "a\xffb", "\uef80", "\uefff\xee", "\ufffd", "😀"} {
		e := Escape(raw)
		if back := unescape(e); back != raw {
			t.Errorf("%q -> %q -> %q", raw, e, back)
		}
		if strings.ToValidUTF8(e, "?") != e {
			t.Errorf("%q is not valid", e)
		}
	}
	if Escape("文件") != "文件" {
		t.Error("a valid name was changed")
	}
	for in, want := range map[string]string{"/a/../b//c/": "/b/c", "/../..": "/", "/\uefff": "/\xff", "/\xff": "/\xff"} {
		if got, err := Clean("path", in); err != nil || got != want {
			t.Errorf("Clean(%q) = %q, %v", in, got, err)
		}
	}
	h := newHost(t)
	for _, in := range []string{"", "etc", "./etc", "/a\x00b", "/" + strings.Repeat("x", maxPath)} {
		_, err := Clean("from", in)
		h.wantField(err, "from")
	}
}

// A name in GBK, as a zip packed on a Chinese Windows leaves behind.
func TestNamesThatAreNotUTF8(t *testing.T) {
	if runtime.GOOS == "darwin" {
		t.Skip("macOS has no such names")
	}
	h := newHost(t)
	h.put("/srv/\xb2\xe2\xca\xd4.txt", "gbk")
	entries, _, err := h.List("/srv")
	if err != nil || len(entries) != 1 {
		t.Fatal(entries, err)
	}
	p, err := Clean("path", "/srv/"+entries[0].Name)
	if err != nil {
		t.Fatal(err)
	}
	if text, _, err := h.Text(p); err != nil || text != "gbk" {
		t.Fatal(text, err)
	}
	if err := h.Move(t.Context(), p, "/srv/测试.txt"); err != nil {
		t.Fatal(err)
	}
	if got := h.names("/srv"); !slices.Equal(got, []string{"测试.txt"}) {
		t.Errorf("names = %q", got)
	}
}

func TestText(t *testing.T) {
	h := newHost(t)
	text, rev, err := h.Text("/home/me/a.txt")
	if err != nil || text != "one\n" || rev == "" {
		t.Fatal(text, rev, err)
	}
	h.put("/srv/bin", "a\x00b")
	h.put("/srv/gbk", "\xb2\xe2")
	h.put("/srv/big", strings.Repeat("x", MaxText+1))
	h.put("/srv/full", strings.Repeat("x", MaxText))
	if err := syscall.Mkfifo(h.host("/srv/pipe"), 0o600); err != nil {
		t.Fatal(err)
	}
	for _, p := range []string{"/srv/bin", "/srv/gbk", "/srv/big", "/srv/pipe", "/srv"} {
		_, _, err := h.Text(p)
		h.want(err, hostapps.ErrState)
	}
	if text, _, err := h.Text("/srv/full"); err != nil || len(text) != MaxText {
		t.Error(len(text), err)
	}
	_, _, err = h.Text("/srv/none")
	h.want(err, fs.ErrNotExist)
	_, err = h.Open("/srv/pipe")
	h.want(err, hostapps.ErrState)
}

// /proc/kmsg is a regular file that has nothing to say until the kernel does.
func TestReadSmallDoesNotWaitForMore(t *testing.T) {
	r, w, err := os.Pipe()
	if err != nil {
		t.Fatal(err)
	}
	defer r.Close()
	defer w.Close()
	done := make(chan error, 1)
	go func() {
		_, err := readSmall(r)
		done <- classify(err)
	}()
	select {
	case err := <-done:
		if !errors.Is(err, hostapps.ErrState) {
			t.Errorf("err = %v", err)
		}
	case <-time.After(3 * smallWait):
		t.Fatal("still waiting")
	}
}

func TestSave(t *testing.T) {
	h := newHost(t)
	const p = "/home/me/a.txt"
	if err := os.Chmod(h.host(p), 0o750); err != nil {
		t.Fatal(err)
	}
	_, rev, err := h.Text(p)
	if err != nil {
		t.Fatal(err)
	}
	next, err := h.Save(p, "二\r\n", rev)
	if err != nil || h.text(p) != "二\r\n" {
		t.Fatal(h.text(p), err)
	}
	if fi, _ := os.Stat(h.host(p)); fi.Mode().Perm() != 0o750 {
		t.Errorf("mode = %v", fi.Mode())
	}
	_, err = h.Save(p, "three", rev)
	h.want(err, ErrRevision)
	_, err = h.Save(p, "three", "")
	h.want(err, ErrRevision)
	if _, again, _ := h.Text(p); again != next {
		t.Errorf("revision %q after a save that answered %q", again, next)
	}
	if got := h.names("/home/me"); !slices.Equal(got, []string{"a.txt"}) {
		t.Errorf("left behind: %q", got)
	}

	_, err = h.Save("/home/me/new", "x", rev)
	h.want(err, fs.ErrNotExist)
	if _, err = h.Save("/home/me/new", "x", ""); err != nil || h.text("/home/me/new") != "x" {
		t.Error(err)
	}
	_, err = h.Save(p, "a\x00", next)
	h.wantField(err, "text")
	_, err = h.Save(p, strings.Repeat("x", MaxText+1), next)
	h.wantField(err, "text")

	// One the editor would not have opened is not to be taken for a new one.
	h.put("/srv/big", strings.Repeat("x", MaxText+1))
	_, err = h.Save("/srv/big", "x", "")
	h.want(err, ErrRevision)
}

func TestSaveKeepsLinks(t *testing.T) {
	h := newHost(t)
	h.put("/srv/real/site.conf", "one")
	h.link("/srv/sites", "real")
	h.link("/srv/enabled", "sites/../real/site.conf")
	h.link("/srv/again", "/srv/enabled")
	_, rev, err := h.Text("/srv/again")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := h.Save("/srv/again", "two", rev); err != nil {
		t.Fatal(err)
	}
	if h.text("/srv/real/site.conf") != "two" || !h.isLink("/srv/again") || !h.isLink("/srv/enabled") {
		t.Error("the link was replaced, or its file was not written")
	}
	if err := h.Upload("/srv/enabled", strings.NewReader("three"), 5, true); err != nil {
		t.Fatal(err)
	}
	if h.text("/srv/real/site.conf") != "three" || !h.isLink("/srv/enabled") {
		t.Error("the upload replaced the link")
	}
	h.link("/srv/loop", "loop")
	h.want(h.Upload("/srv/loop", strings.NewReader(""), 0, true), hostapps.ErrState)
	h.link("/srv/up", "real/..")
	h.want(h.Upload("/srv/up", strings.NewReader(""), 0, true), hostapps.ErrState)
}

// What may not be written stays so under any other name.
func TestWriteProtected(t *testing.T) {
	h := newHost(t)
	h.link("/srv/live", "/run/live.conf")
	h.link("/srv/data", "/var/lib/mintyx")
	h.link("/srv/panel", "../usr/local/bin/mintyx")
	for _, p := range []string{"/run/live.conf", "/srv/live", "/var/run/live.conf", "/proc/meminfo", "/srv/data/mintyx.db", "/srv/panel"} {
		_, rev, err := h.Text(p)
		if err != nil {
			t.Fatal(p, err)
		}
		_, err = h.Save(p, "x", rev)
		h.want(err, ErrProtected)
		h.want(h.Upload(p, strings.NewReader("x"), 1, true), ErrProtected)
	}
	h.want(h.Upload("/var/run/new", strings.NewReader("x"), 1, false), ErrProtected)
	h.want(h.Folder("/srv/data/new"), ErrProtected)
	h.want(h.Move(t.Context(), "/home/me/a.txt", "/var/run/a.txt"), ErrProtected)
	h.want(h.Move(t.Context(), "/var/run/live.conf", "/home/me/live.conf"), ErrProtected)
	if h.text("/run/live.conf") != "a" || h.text("/var/lib/mintyx/mintyx.db") != "db" || h.text("/usr/local/bin/mintyx") != "ELF" {
		t.Error("a protected file was changed")
	}
}

func TestUpload(t *testing.T) {
	h := newHost(t)
	const p = "/home/me/视频 1.mp4"
	if err := h.Upload(p, strings.NewReader("data"), -1, false); err != nil || h.text(p) != "data" {
		t.Fatal(err)
	}
	if fi, _ := os.Stat(h.host(p)); fi.Mode().Perm() != 0o644 {
		t.Errorf("mode = %v", fi.Mode())
	}
	h.want(h.Upload(p, strings.NewReader("no"), 2, false), fs.ErrExist)
	h.want(h.Upload("/home/me", strings.NewReader("no"), 2, true), hostapps.ErrState)
	h.want(h.Upload("/home/none/x", strings.NewReader("no"), 2, false), fs.ErrNotExist)
	h.want(h.Upload("/home/me/a.txt/x", strings.NewReader("no"), 2, false), fs.ErrNotExist)
	h.wantField(h.Upload("/home/me/"+strings.Repeat("x", 300), strings.NewReader("no"), 2, false), "path")

	for _, cause := range []error{io.ErrUnexpectedEOF, syscall.ENOSPC} {
		broken := io.MultiReader(strings.NewReader("half"), iotest.ErrReader(cause))
		err := h.Upload(p, broken, 100, true)
		if want := map[error]error{io.ErrUnexpectedEOF: io.ErrUnexpectedEOF, syscall.ENOSPC: ErrSpace}[cause]; !errors.Is(err, want) {
			t.Errorf("err = %v, want %v", err, want)
		}
	}
	if h.text(p) != "data" || len(h.names("/home/me")) != 2 {
		t.Errorf("after a broken upload: %q %q", h.text(p), h.names("/home/me"))
	}

	// A link to nothing is taken already, and with overwrite it is its file that is made.
	h.link("/srv", "/home/me")
	h.link("/home/me/log", "log.1")
	h.want(h.Upload("/srv/log", strings.NewReader("no"), 2, false), fs.ErrExist)
	if err := h.Upload("/srv/log", strings.NewReader("yes"), 3, true); err != nil || h.text("/home/me/log.1") != "yes" || !h.isLink("/home/me/log") {
		t.Error(err)
	}
}

func TestOpen(t *testing.T) {
	h := newHost(t)
	for p, want := range map[string]string{"/home/me/a.txt": "one\n", "/proc/meminfo": "MemTotal: 1\n"} {
		c, err := h.Open(p)
		if err != nil {
			t.Fatal(err)
		}
		data, _ := io.ReadAll(c)
		size, err := c.Seek(0, io.SeekEnd)
		if string(data) != want || size != int64(len(want)) || err != nil {
			t.Errorf("%s: %q, size %d, %v", p, data, size, err)
		}
		c.Close()
	}
}

func TestFolder(t *testing.T) {
	h := newHost(t)
	if err := h.Folder("/home/me/新 文件夹"); err != nil {
		t.Fatal(err)
	}
	if fi, err := os.Stat(h.host("/home/me/新 文件夹")); err != nil || !fi.IsDir() || fi.Mode().Perm() != 0o755 {
		t.Error(fi, err)
	}
	h.want(h.Folder("/home/me/新 文件夹"), fs.ErrExist)
	h.want(h.Folder("/home/none/x"), fs.ErrNotExist)
	h.want(h.Folder("/"), hostapps.ErrState)
}

func TestRemove(t *testing.T) {
	h := newHost(t)
	h.put("/srv/site/a/b", "")
	h.put("/srv/keep/x", "")
	h.link("/srv/site/out", "/srv/keep")
	h.link("/srv/root", "..")
	h.link("/srv/dir", "keep")
	h.want(h.Remove("/srv/none", true), fs.ErrNotExist)
	h.want(h.Remove("/srv/site", false), ErrNotEmpty)
	for _, p := range []string{"/srv/site", "/srv/dir"} {
		if err := h.Remove(p, true); err != nil {
			t.Error(p, err)
		}
	}
	if h.text("/srv/keep/x") != "" || slices.Contains(h.names("/srv"), "dir") {
		t.Error("removing a link did not remove the link alone")
	}

	for _, p := range []string{
		"/", "/etc", "/bin", "/usr", "/usr/bin", "/usr/local", "/usr/local/bin", "/usr/local/bin/mintyx", "/var",
		"/var/lib", "/var/lib/mintyx", "/var/lib/mintyx/mintyx.db", "/run/live.conf", "/proc", "/home",
		"/srv/root/etc", "/srv/root/usr/bin", "/srv/root/var/lib/mintyx",
	} {
		h.want(h.Remove(p, true), ErrProtected)
		h.want(h.Move(t.Context(), p, "/srv/moved"), ErrProtected)
	}
	if err := h.Remove("/srv/root/home/me/a.txt", false); err != nil {
		t.Error(err)
	}
}

const mounts = `201 86 0:38 /scon/rootfs / rw,noatime shared:85 - btrfs /dev/vdb1 rw
202 201 0:55 / /srv/chroot/dev rw,relatime shared:86 - tmpfs none rw,size=492k,mode=755
203 201 8:17 / /srv/My\040Disk rw,relatime - ext4 /dev/sdb1 rw
`

// A chroot whose /dev is the server's own, and a second disk.
func TestRemoveStopsAtMounts(t *testing.T) {
	h := newHost(t)
	h.put(mountInfo, mounts)
	h.put("/srv/chroot/dev/null", "")
	h.put("/srv/My Disk/x", "")
	h.put("/srv/My Disk2/x", "")
	h.want(h.Remove("/srv/chroot", true), hostapps.ErrState)
	h.want(h.Remove("/srv/My Disk", true), hostapps.ErrState)
	if err := h.Remove("/srv/My Disk2", true); err != nil {
		t.Error(err)
	}
	if err := h.Remove("/srv/My Disk/x", true); err != nil {
		t.Error(err)
	}
	h.text("/srv/chroot/dev/null")
}

func TestMove(t *testing.T) {
	h := newHost(t)
	h.put("/srv/b", "b")
	h.put("/srv/dir/x", "x")
	ctx := t.Context()
	if err := h.Move(ctx, "/home/me/a.txt", "/srv/甲 乙"); err != nil || h.text("/srv/甲 乙") != "one\n" {
		t.Error(err)
	}
	h.want(h.Move(ctx, "/srv/甲 乙", "/srv/b"), fs.ErrExist)
	h.want(h.Move(ctx, "/srv/b", "/srv/b"), fs.ErrExist)
	h.want(h.Move(ctx, "/srv/none", "/srv/c"), fs.ErrNotExist)
	h.want(h.Move(ctx, "/srv/b", "/srv/none/c"), fs.ErrNotExist)
	h.wantField(h.Move(ctx, "/srv/dir", "/srv/dir/sub"), "to")
	if h.text("/srv/b") != "b" || h.text("/srv/dir/x") != "x" {
		t.Error("a refused move changed something")
	}
}

// across moves the way Move does once the system says the two are on different disks.
func (h *host) across(ctx context.Context, from, to string) error {
	h.t.Helper()
	a, err := h.locate(from)
	if err != nil {
		h.t.Fatal(err)
	}
	defer a.close()
	b, err := h.locate(to)
	if err != nil {
		h.t.Fatal(err)
	}
	defer b.close()
	return h.moveAcross(ctx, a, b)
}

func TestMoveAcrossDisks(t *testing.T) {
	h := newHost(t)
	h.put("/srv/-dir/x", "x")
	h.link("/srv/-dir/l", "x")
	if err := os.Chmod(h.host("/srv/-dir/x"), 0o640); err != nil {
		t.Fatal(err)
	}
	if err := h.across(t.Context(), "/srv/-dir", "/home/me/dir"); err != nil {
		t.Fatal(err)
	}
	if fi, err := os.Stat(h.host("/home/me/dir/x")); err != nil || fi.Mode().Perm() != 0o640 || !h.isLink("/home/me/dir/l") {
		t.Error(fi, err)
	}
	if got := h.names("/srv"); len(got) != 0 {
		t.Errorf("left at the source: %q", got)
	}

	ctx, cancel := context.WithCancel(t.Context())
	cancel()
	if err := h.across(ctx, "/home/me/dir", "/srv/dir"); err == nil {
		t.Error("a stopped copy went through")
	}
	h.copy = func(_ context.Context, _, to string) error {
		_ = os.Mkdir(to, 0o755)
		return ErrSpace
	}
	h.want(h.across(t.Context(), "/home/me/dir", "/srv/dir"), ErrSpace)
	if h.text("/home/me/dir/x") != "x" || len(h.names("/srv")) != 0 {
		t.Errorf("after a failed copy: %q", h.names("/srv"))
	}
	h.put(mountInfo, "202 201 0:55 / /home/me/dir/disk rw - ext4 /dev/sdb1 rw\n")
	h.want(h.across(t.Context(), "/home/me/dir", "/srv/dir"), hostapps.ErrState)
}

func TestCopyFailure(t *testing.T) {
	h := newHost(t)
	var te *hostapps.ToolError
	if err := runCopy(t.Context(), h.host("/srv/none"), h.host("/home/me/x")); !errors.As(err, &te) || !strings.Contains(te.Output, "No such file") {
		t.Errorf("err = %v", err)
	}
}

func TestClassify(t *testing.T) {
	for errno, want := range map[syscall.Errno]error{
		syscall.EDQUOT: ErrSpace, syscall.ENOTEMPTY: ErrNotEmpty, syscall.EROFS: ErrDenied, syscall.EPERM: ErrDenied,
		syscall.ENOTDIR: fs.ErrNotExist, syscall.EEXIST: fs.ErrExist, syscall.EBUSY: hostapps.ErrState,
	} {
		if err := classify(&fs.PathError{Op: "x", Path: "/x", Err: errno}); !errors.Is(err, want) {
			t.Errorf("%v: %v", errno, err)
		}
	}
	if errors.Is(ErrNotEmpty, fs.ErrExist) {
		t.Error("a full directory reads as a name taken")
	}
}
