package pathrtt

import (
	"crypto/tls"
	"encoding/binary"
	"io"
	"net"
	"os/exec"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"

	"golang.org/x/sys/unix"
)

// segment is one the website's own TCP never would send, on the connection last is of.
type segment struct {
	seq, ack uint32
	flags    byte
	options  []byte
	payload  string
}

func onesSum(bs ...[]byte) uint16 {
	s := uint32(0)
	for _, b := range bs {
		for i := 0; i < len(b); i += 2 {
			s += uint32(b[i]) << 8
			if i+1 < len(b) {
				s += uint32(b[i+1])
			}
		}
	}
	for s>>16 != 0 {
		s = s&0xffff + s>>16
	}
	return ^uint16(s)
}

// tcp is what s is without the headers below, for frames to put them on.
func (s segment) tcp(last packet) []byte {
	b := make([]byte, 20, 60+len(s.payload))
	copy(b, last.frame[last.l4:last.l4+4])
	binary.BigEndian.PutUint32(b[4:], s.seq)
	binary.BigEndian.PutUint32(b[8:], s.ack)
	b[12], b[13] = byte((20+len(s.options))/4)<<4, s.flags
	binary.BigEndian.PutUint16(b[14:], uint16(last.window))
	b = append(append(b, s.options...), s.payload...)
	addrs := last.frame[last.l3+12 : last.l3+20]
	if last.frame[12] != 8 {
		addrs = last.frame[last.l3+8 : last.l3+40]
	}
	binary.BigEndian.PutUint16(b[16:], onesSum(addrs, []byte{0, 6, byte(len(b) >> 8), byte(len(b))}, b))
	return b
}

// ip4 and ip6 put b in a packet like last; offset is the flags and offset of a fragment, next what b is.
func ip4(last packet, proto byte, id, offset uint16, b []byte) []byte {
	h := make([]byte, 20)
	h[0], h[8], h[9] = 0x45, 64, proto
	binary.BigEndian.PutUint16(h[2:], uint16(20+len(b)))
	binary.BigEndian.PutUint16(h[4:], id)
	binary.BigEndian.PutUint16(h[6:], offset)
	copy(h[12:], last.frame[last.l3+12:last.l3+20])
	binary.BigEndian.PutUint16(h[10:], onesSum(h))
	return slices.Concat(last.frame[:14], h, b)
}

func ip6(last packet, next byte, b []byte) []byte {
	h := make([]byte, 40)
	h[0], h[6], h[7] = 0x60, next, 64
	binary.BigEndian.PutUint16(h[4:], uint16(len(b)))
	copy(h[8:], last.frame[last.l3+8:last.l3+40])
	return slices.Concat(last.frame[:14], h, b)
}

// The ways to wrap up what the website sends.
var (
	padded = []byte{0, 0, 1, 4, 0, 0, 0, 0} // an IPv6 header with nothing but padding; the first byte is what follows
	whole  = func(last packet, proto byte, b []byte) [][]byte {
		if last.frame[12] == 8 {
			return [][]byte{ip4(last, proto, 77, 0, b)}
		}
		return [][]byte{ip6(last, proto, b)}
	}
	fragments = func(last packet, proto byte, b []byte) [][]byte {
		if last.frame[12] == 8 {
			return [][]byte{ip4(last, proto, 78, 0x2000, b[:8]), ip4(last, proto, 78, 1, b[8:])}
		}
		// The first has to have the whole TCP header in it.
		return [][]byte{ip6(last, 44, append([]byte{proto, 0, 0, 1, 0, 0, 0, 78}, b[:24]...)),
			ip6(last, 44, append([]byte{proto, 0, 0, 24, 0, 0, 0, 78}, b[24:]...))}
	}
	behind = func(headers ...byte) func(packet, byte, []byte) [][]byte {
		return func(last packet, proto byte, b []byte) [][]byte {
			for _, h := range slices.Backward(headers) {
				fill := padded[1:]
				if h == 44 { // which says of itself that it is the only fragment
					fill = make([]byte, 7)
				}
				b, proto = slices.Concat([]byte{proto}, fill, b), h
			}
			return [][]byte{ip6(last, proto, b)}
		}
	}
)

// send has frames leave the website, and says when. mute keeps what its own kernel says from getting out.
func (l *lab) send(frames ...[]byte) time.Duration {
	l.t.Helper()
	at := time.Duration(time.Now().UnixNano())
	for _, f := range frames {
		if err := unix.Sendto(l.dump.tx, f, 0, &unix.SockaddrLinklayer{Ifindex: l.dump.ifindex, Halen: 6}); err != nil && err != unix.ENOBUFS {
			l.t.Fatal(err)
		}
	}
	return at
}

func (l *lab) mute(on bool) {
	l.t.Helper()
	args := []string{"-n", "s" + l.id, "qdisc", "del", "dev", "eth0", "root"}
	if on {
		args = []string{"-n", "s" + l.id, "qdisc", "replace", "dev", "eth0", "root", "netem", "loss", "100%"}
	}
	if out, err := exec.Command("tc", args...).CombinedOutput(); err != nil {
		l.t.Fatalf("%v\n%s", err, out)
	}
	_ = unix.SetsockoptInt(l.dump.tx, unix.SOL_PACKET, unix.PACKET_QDISC_BYPASS, 1)
}

// after is how long after since the first packet came to the website that is as it should be; -1 if none
// did within wait.
func (l *lab) after(since, wait time.Duration, as func(packet) bool) (time.Duration, packet) {
	for end := time.Now().Add(wait); time.Now().Before(end); time.Sleep(3 * time.Millisecond) {
		l.dump.mu.Lock()
		for _, p := range l.dump.packets {
			if p.in && p.at > since && as(p) {
				l.dump.mu.Unlock()
				return p.at - since, p
			}
		}
		l.dump.mu.Unlock()
	}
	return -1, packet{}
}

// pair is a connection from the last server and the website's end of it, after a word or two both ways,
// and the last packet the website sent on it.
func (l *lab) pair(addr string) (c, s net.Conn, last packet) {
	l.t.Helper()
	ln := l.listen(l.site, addr)
	got := make(chan net.Conn, 1)
	go func() { s, _ := ln.Accept(); got <- s }()
	trip := l.trip
	if !l.aligned {
		trip = 0
	}
	c, err := l.dial(l.exit, ln.Addr().String(), trip)
	if err != nil {
		l.t.Fatal(err)
	}
	if s = <-got; s == nil {
		l.t.Fatal("no connection")
	}
	l.t.Cleanup(func() { c.Close(); s.Close() })
	for range 4 {
		_, _ = s.Write([]byte("hello"))
		_, _ = io.ReadFull(c, make([]byte, 5))
		_, _ = c.Write([]byte("hi"))
		_, _ = io.ReadFull(s, make([]byte, 2))
	}
	time.Sleep(trip + 100*time.Millisecond)
	for _, p := range l.dump.of(c.LocalAddr().(*net.TCPAddr).Port) {
		if !p.in && p.flags&(syn|rst) == 0 {
			last = p
		}
	}
	return c, s, last
}

// judgeTrick says what came of one, and how that is wrong.
func (l *lab) judgeTrick(what string, took time.Duration) string {
	l.t.Helper()
	switch {
	case !l.aligned && (took < 0 || took > l.trip/2): // the kernel may keep an ACK for 40 ms
		l.t.Errorf("%s：没开的时候也没有很快回应（%s 毫秒），这一项没测到东西", what, ms(took))
	case l.aligned && took >= 0 && took < l.trip-slack:
		l.t.Errorf("%s：%s 毫秒就回了", what, ms(took))
	}
	return what + "：" + ms(took) + " 毫秒"
}

var tricked = []struct {
	name string
	opt  labOptions
}{{"today", labOptions{plain: true}}, {"aligned", labOptions{}}}

// trickLab has nothing of the program in it where that is not to be, to show that the kernel would answer.
func trickLab(t *testing.T, opt labOptions) *lab {
	l := newLab(t, opt)
	if !l.aligned {
		l.in(l.exit, func() { _ = l.at.Close() })
	}
	return l
}

// TestTricks sends what a website might to have the kernel answer without the program knowing what it
// is that it answers.
func TestTricks(t *testing.T) {
	for _, tc := range tricked {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := trickLab(t, tc.opt)
			rows := []string{}
			for _, addr := range []string{"11.77.1.2:0", "[2a77::2]:0"} {
				c, _, last := l.pair(addr)
				seq, port := last.end(), uint16(c.LocalAddr().(*net.TCPAddr).Port)
				ways := []struct {
					what string
					wrap func(packet, byte, []byte) [][]byte
				}{{"普通的数据", whole}, {"拆成两片的数据", fragments}, {"前面垫了目的选项头的数据", behind(60)}, {"前面垫了逐跳头和目的选项头的数据", behind(0, 60)}}
				if last.frame[12] == 8 {
					ways = ways[:2]
				}
				for _, w := range ways {
					at := l.send(w.wrap(last, 6, segment{seq: seq, ack: last.ack, flags: ack, payload: "12345678"}.tcp(last))...)
					seq += 8
					took, _ := l.after(at, time.Second, func(p packet) bool { return p.port == port && diff(p.ack, seq) >= 0 })
					if took < 0 {
						t.Errorf("%s：一直没有确认", w.what)
					}
					rows = append(rows, l.judgeTrick(addr+" "+w.what, took))
					time.Sleep(200 * time.Millisecond)
				}
				// What is not about the connection is none of the program's business.
				out, _ := exec.Command("ip", "netns", "exec", "s"+l.id, "ping", "-nc1", "-W2", "-s3000", c.LocalAddr().(*net.TCPAddr).IP.String()).CombinedOutput()
				_, after, _ := strings.Cut(string(out), "time=")
				took, _, _ := strings.Cut(after, " ")
				if n, err := strconv.ParseFloat(took, 64); err != nil || n > float64(l.trip/2)/1e6 {
					t.Errorf("拆成几片的大号探测包：%s 毫秒\n%s", took, out)
				}
				rows = append(rows, addr+" 拆成几片的大号探测包："+took+" 毫秒")
			}
			t.Log(table(rows...))
		})
	}
}

// TestSackTricks has the website say that something was lost, in ways that the program might not notice:
// the kernel sends that again as soon as it knows.
func TestSackTricks(t *testing.T) {
	const full = 1448 // bytes to a segment
	for _, tc := range tricked {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := trickLab(t, tc.opt)
			sack := func(una uint32) []byte { // all but the first three have come
				return binary.BigEndian.AppendUint32(binary.BigEndian.AppendUint32([]byte{5, 10}, una+3*full), una+7*full)
			}
			nop := func(n int) []byte { return slices.Repeat([]byte{1}, n) }
			data := func(options func(una uint32) []byte) func(packet, uint32) [][]byte {
				return func(last packet, una uint32) [][]byte {
					return whole(last, 6, segment{last.end(), una, ack, options(una), "x"}.tcp(last))
				}
			}
			usual := func(una uint32) []byte { return append(nop(2), sack(una)...) }
			tooBig := func(last packet, una uint32, header byte, between []byte) (proto byte, b []byte) {
				p, m := last.frame[last.l3:last.l4], []byte{}
				if last.frame[12] == 8 {
					quoted := append(slices.Concat(p[:12], p[16:20], p[12:16]), last.frame[last.l4+2], last.frame[last.l4+3], last.frame[last.l4], last.frame[last.l4+1])
					m = append(m, 3, 4, 0, 0, 0, 0, 1280>>8, 1280&255)
					m = binary.BigEndian.AppendUint32(append(m, quoted...), una)
					binary.BigEndian.PutUint16(m[2:], onesSum(m))
					return 1, m
				}
				quoted := slices.Concat(p[:8], p[24:40], p[8:24])
				if between != nil {
					quoted[6] = header
				}
				quoted = append(append(quoted, between...), last.frame[last.l4+2], last.frame[last.l4+3], last.frame[last.l4], last.frame[last.l4+1])
				m = binary.BigEndian.AppendUint32(append(append(m, 2, 0, 0, 0, 0, 0, 1280>>8, 1280&255), quoted...), una)
				binary.BigEndian.PutUint16(m[2:], onesSum(p[8:40], []byte{0, byte(len(m)), 0, 58}, m))
				return 58, m
			}
			rows := []string{}
			for _, trick := range []struct {
				what, addr string
				frames     func(last packet, una uint32) [][]byte
			}{
				{"放在平常的位置", "11.77.1.2:0", data(usual)},
				{"换了位置", "11.77.1.2:0", data(func(una uint32) []byte { return append(sack(una), nop(2)...) })},
				{"错开一个字节", "11.77.1.2:0", data(func(una uint32) []byte { return slices.Concat(nop(1), sack(una), nop(1)) })},
				{"前面垫 28 个空选项", "11.77.1.2:0", data(func(una uint32) []byte { return append(nop(30), sack(una)...) })},
				{"说了两遍", "11.77.1.2:0", data(func(una uint32) []byte { return slices.Concat(nop(2), sack(una), nop(2), sack(una)) })},
				{"跟着旧的确认号", "11.77.1.2:0", func(last packet, una uint32) [][]byte {
					return whole(last, 6, segment{last.end(), una - 1, ack, usual(una), "x"}.tcp(last))
				}},
				{"拆成两片的确认", "11.77.1.2:0", func(last packet, una uint32) [][]byte {
					return fragments(last, 6, segment{last.end(), una, ack, usual(una), ""}.tcp(last))
				}},
				{"先塞满队列", "11.77.1.2:0", func(last packet, una uint32) [][]byte {
					junk := whole(last, 6, segment{last.end(), una, ack, nil, ""}.tcp(last))[0]
					for range 10200 {
						l.send(junk)
					}
					return data(usual)(last, una)
				}},
				{"拆成两片的“包太大”", "11.77.1.2:0", func(last packet, una uint32) [][]byte {
					proto, b := tooBig(last, una, 0, nil)
					return fragments(last, proto, b)
				}},
				{"IPv6，垫了目的选项头的确认", "[2a77::2]:0", func(last packet, una uint32) [][]byte {
					return behind(60)(last, 6, segment{last.end(), una, ack, usual(una), ""}.tcp(last))
				}},
				{"IPv6，拆成两片的“包太大”", "[2a77::2]:0", func(last packet, una uint32) [][]byte {
					proto, b := tooBig(last, una, 0, nil)
					return fragments(last, proto, b)
				}},
				{"IPv6，只有分片头、没有拆的“包太大”", "[2a77::2]:0", func(last packet, una uint32) [][]byte {
					proto, b := tooBig(last, una, 0, nil)
					return behind(44)(last, proto, b)
				}},
				{"IPv6，垫了目的选项头的“包太大”", "[2a77::2]:0", func(last packet, una uint32) [][]byte {
					proto, b := tooBig(last, una, 0, nil)
					return behind(60)(last, proto, b)
				}},
				{"IPv6，“包太大”引用的包里垫了头", "[2a77::2]:0", func(last packet, una uint32) [][]byte {
					proto, b := tooBig(last, una, 60, append([]byte{6}, padded[1:]...))
					return whole(last, proto, b)
				}},
				{"IPv6，“包太大”引用的包里有认证头", "[2a77::2]:0", func(last packet, una uint32) [][]byte {
					proto, b := tooBig(last, una, 51, append([]byte{6, 1}, make([]byte, 10)...))
					return whole(last, proto, b)
				}},
				{"IPv6，垫了九个头的确认", "[2a77::2]:0", func(last packet, una uint32) [][]byte {
					return behind(slices.Repeat([]byte{60}, 9)...)(last, 6, segment{last.end(), una, ack, usual(una), ""}.tcp(last))
				}},
			} {
				c, _, last := l.pair(trick.addr)
				port := uint16(c.LocalAddr().(*net.TCPAddr).Port)
				l.mute(true)
				began := time.Duration(time.Now().UnixNano())
				_, _ = c.Write(make([]byte, 10*full))
				first, p := l.after(began, time.Second, func(p packet) bool { return p.port == port && p.payload > 0 })
				una := p.seq
				if took, _ := l.after(began, time.Second, func(p packet) bool { return p.port == port && diff(p.end(), una+7*full) >= 0 }); first < 0 || took < 0 {
					t.Fatalf("%s：数据没有到", trick.what)
				}
				frames := trick.frames(last, una)
				at := l.send(frames...)
				took, _ := l.after(at, 700*time.Millisecond, func(p packet) bool {
					return p.port == port && p.payload > 0 && diff(p.seq, una) >= 0 && diff(p.seq, una+3*full) < 0
				})
				rows = append(rows, l.judgeTrick(trick.what, took))
				l.mute(false)
				c.Close()
				l.sh("ip route flush cache; ip -6 route flush cache") // or the next too big is no news
			}
			t.Log(table(rows...))
		})
	}
}

// TestRepeatedAcks has the website repeat itself, on a connection where that is how it says that something
// was lost, with an old sequence number: that has the kernel answer, too.
func TestRepeatedAcks(t *testing.T) {
	for _, tc := range tricked {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := trickLab(t, tc.opt)
			if out, err := exec.Command("ip", "netns", "exec", "s"+l.id, "sysctl", "-qw", "net.ipv4.tcp_sack=0").CombinedOutput(); err != nil {
				t.Fatalf("%v\n%s", err, out)
			}
			c, _, last := l.pair("11.77.1.2:0")
			port := uint16(c.LocalAddr().(*net.TCPAddr).Port)
			l.mute(true)
			began := time.Duration(time.Now().UnixNano())
			_, _ = c.Write(make([]byte, 14480))
			_, p := l.after(began, time.Second, func(p packet) bool { return p.port == port && p.payload > 0 })
			una := p.seq
			time.Sleep(80 * time.Millisecond)
			frames := whole(last, 6, segment{last.end(), una, ack, nil, strings.Repeat("x", 500)}.tcp(last))
			for range 4 {
				frames = append(frames, whole(last, 6, segment{last.end() + 499, una, ack, nil, ""}.tcp(last))...)
			}
			at := l.send(frames...)
			took, _ := l.after(at, 700*time.Millisecond, func(p packet) bool { return p.port == port && p.payload > 0 && p.seq == una })
			t.Log(l.judgeTrick("序号旧的重复确认", took))
		})
	}
}

// spoilt makes the checksum of a frame wrong, as send gets it from whole.
func spoilt(frames [][]byte, last packet) [][]byte {
	for _, f := range frames {
		f[last.l4+16] ^= 0x55
	}
	return frames
}

// TestFalseNews has the website first say something that the kernel does not take, a program that watches
// may believe that it did, and then something real that is less than that.
func TestFalseNews(t *testing.T) {
	const full = 1448
	for _, tc := range tricked {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := trickLab(t, tc.opt)
			rows := []string{}
			for _, trick := range []struct {
				what, addr string
				lie        func(last packet, all uint32) [][]byte
			}{
				{"没有先骗", "11.77.1.2:0", nil},
				{"先发校验和不对的确认", "11.77.1.2:0", func(last packet, all uint32) [][]byte {
					return spoilt(whole(last, 6, segment{last.end(), all, ack, nil, ""}.tcp(last)), last)
				}},
				{"先发校验和不对的数据", "11.77.1.2:0", func(last packet, all uint32) [][]byte {
					return spoilt(whole(last, 6, segment{last.end(), all, ack, nil, "x"}.tcp(last)), last)
				}},
				{"IPv6，先发校验和不对的确认", "[2a77::2]:0", func(last packet, all uint32) [][]byte {
					return spoilt(whole(last, 6, segment{last.end(), all, ack, nil, ""}.tcp(last)), last)
				}},
				{"先发带签名的确认", "11.77.1.2:0", func(last packet, all uint32) [][]byte {
					return whole(last, 6, segment{last.end(), all, ack, append([]byte{1, 1, 19, 18}, make([]byte, 16)...), ""}.tcp(last))
				}},
				{"先发序号离谱的确认", "11.77.1.2:0", func(last packet, all uint32) [][]byte {
					return whole(last, 6, segment{last.end() + 1<<30, all, ack, nil, ""}.tcp(last))
				}},
				{"先发序号离谱的数据", "11.77.1.2:0", func(last packet, all uint32) [][]byte {
					return whole(last, 6, segment{last.end() + 1<<30, all, ack, nil, "x"}.tcp(last))
				}},
			} {
				c, _, last := l.pair(trick.addr)
				port := uint16(c.LocalAddr().(*net.TCPAddr).Port)
				l.mute(true)
				began := time.Duration(time.Now().UnixNano())
				go func() { _, _ = c.Write(make([]byte, 400*full)) }()
				first, p := l.after(began, time.Second, func(p packet) bool { return p.port == port && p.payload > 0 })
				if first < 0 {
					t.Fatalf("%s：数据没有到", trick.what)
				}
				una := p.seq
				time.Sleep(30 * time.Millisecond) // as much as it may send before it hears something
				newest := func() (end uint32) {
					end = una
					for _, p := range l.dump.of(int(port)) {
						if p.in && diff(p.end(), end) > 0 {
							end = p.end()
						}
					}
					return end
				}
				if trick.lie != nil {
					l.send(trick.lie(last, newest())...)
					time.Sleep(l.trip + 20*time.Millisecond)
				}
				all := newest()
				for last := una; last != all; time.Sleep(40 * time.Millisecond) { // it may have taken the lie
					last, all = all, newest()
				}
				if diff(all, una) < 5*full {
					t.Fatalf("%s：只来了 %d 字节", trick.what, diff(all, una))
				}
				at := l.send(whole(last, 6, segment{last.end(), all - full, ack, nil, "x"}.tcp(last))...)
				// One or two more it sends without being told anything, when it has waited for long.
				took, _ := l.after(at, 700*time.Millisecond, func(p packet) bool { return p.port == port && p.payload > 0 && diff(p.seq, all+2*full) >= 0 })
				rows = append(rows, l.judgeTrick(trick.what, took))
				l.mute(false)
				c.Close()
			}
			t.Log(table(rows...))
		})
	}
}

// TestOpeningTricks has the website answer a SYN with something else than it should.
func TestOpeningTricks(t *testing.T) {
	for _, tc := range tricked {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := trickLab(t, tc.opt)
			l.mute(true)
			trip := l.trip
			if !l.aligned {
				trip = 0
			}
			// begin is the SYN of a new connection to port, turned round into something to answer it from.
			begin := func(port string) (first, mine packet, opened chan net.Conn) {
				opened = make(chan net.Conn, 1)
				began := time.Duration(time.Now().UnixNano())
				go func() {
					c, err := l.dial(l.exit, "11.77.1.2:"+port, trip)
					if err != nil {
						c = nil
					}
					opened <- c
				}()
				want, _ := strconv.Atoi(port)
				took, first := l.after(began, time.Second, func(p packet) bool {
					return p.flags&(syn|ack) == syn && len(p.frame) > p.l4+4 && int(binary.BigEndian.Uint16(p.frame[p.l4+2:])) == want
				})
				if took < 0 {
					t.Fatal("没有来连")
				}
				f := first.frame
				f = slices.Concat(f[6:12], f[:6], f[12:26], f[30:34], f[26:30], f[first.l4+2:first.l4+4], f[first.l4:first.l4+2], f[first.l4+4:])
				return first, packet{frame: f, l3: 14, l4: first.l4, window: 60000}, opened
			}
			is := func(first packet, flags byte) func(packet) bool {
				return func(p packet) bool { return p.port == first.port && p.flags&(syn|ack|rst) == flags }
			}

			first, mine, opened := begin("4441")
			at := l.send(whole(mine, 6, segment{1000, 0, syn, []byte{2, 4, 5, 0xb4}, ""}.tcp(mine))...)
			took, answer := l.after(at, time.Second, is(first, syn|ack))
			rows := []string{l.judgeTrick("用打招呼的包回应打招呼", took)}
			// It is a connection all the same.
			at = l.send(whole(mine, 6, segment{1001, answer.seq + 1, ack, nil, ""}.tcp(mine))...)
			select {
			case c := <-opened:
				if c == nil {
					t.Fatal("这样的连接没有打开")
				}
				defer c.Close()
				rows = append(rows, "打开："+ms(time.Duration(time.Now().UnixNano())-at)+" 毫秒")
				at = l.send(whole(mine, 6, segment{1001, answer.seq + 1, ack, nil, "hello"}.tcp(mine))...)
				took, _ = l.after(at, time.Second, func(p packet) bool { return p.port == first.port && p.ack == 1006 })
				rows = append(rows, l.judgeTrick("这样打开的连接上的数据", took))
				_ = c.SetReadDeadline(time.Now().Add(time.Second))
				if b := make([]byte, 5); func() error { _, err := io.ReadFull(c, b); return err }() != nil || string(b) != "hello" {
					t.Error("这样打开的连接上，数据没有到")
				}
				_, _ = c.Write([]byte("world"))
				if took, _ = l.after(at, time.Second, func(p packet) bool { return p.port == first.port && p.payload == 5 }); took < 0 {
					t.Error("这样打开的连接上，数据没有出去")
				}
			case <-time.After(2 * time.Second):
				t.Error("这样的连接没有打开")
			}

			first, mine, _ = begin("4442")
			at = l.send(whole(mine, 6, segment{5000, first.seq + 77777, ack, nil, ""}.tcp(mine))...)
			took, _ = l.after(at, 900*time.Millisecond, is(first, rst))
			rows = append(rows, l.judgeTrick("用编造的确认回应打招呼，重置", took))
			took, _ = l.after(at, 900*time.Millisecond, is(first, syn))
			rows = append(rows, l.judgeTrick("用编造的确认回应打招呼，再打一次", took))

			// The kernel takes no notice of the first answer; the program may.
			for i, lie := range []struct {
				what   string
				answer byte
			}{{"先用校验和不对的包接受，再真的接受，数据", syn | ack}, {"先用校验和不对的包接受，再用打招呼的包回应", syn}} {
				first, mine, opened = begin(strconv.Itoa(4443 + i))
				l.send(spoilt(whole(mine, 6, segment{7000, first.seq + 1, syn | ack, []byte{2, 4, 5, 0xb4}, ""}.tcp(mine)), mine)...)
				go func() {
					if c := <-opened; c != nil {
						_, _ = c.Write([]byte("hello"))
					}
				}()
				time.Sleep(l.trip + 70*time.Millisecond)
				at = l.send(whole(mine, 6, segment{7000, first.seq + 1, lie.answer, []byte{2, 4, 5, 0xb4}, ""}.tcp(mine))...)
				took, _ = l.after(at, 700*time.Millisecond, func(p packet) bool {
					return p.port == first.port && (p.payload == 5 || lie.answer == syn && p.flags&(syn|ack) == syn|ack)
				})
				rows = append(rows, l.judgeTrick(lie.what, took))
			}
			t.Log(table(rows...))
		})
	}
}

// TestUnfinishedChecksums has what comes in be as after a card has joined it, or from the same host, its
// checksums left for later, and the queue on a card that computes none.
func TestUnfinishedChecksums(t *testing.T) {
	for _, tc := range []struct{ name, site, exit string }{{"finished", "off", "off"}, {"the card's", "on", "on"}, {"nobody's", "on", "off"}} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, labOptions{})
			l.sh("ethtool -K eth0 tx " + tc.exit)
			if out, err := exec.Command("ip", "netns", "exec", "s"+l.id, "ethtool", "-K", "eth0", "tx", tc.site).CombinedOutput(); err != nil {
				t.Fatalf("%v %s", err, out)
			}
			const rounds, up, down = 6, 500, 20000 // the website's answer takes its ACK along
			c := l.visit("tcp4", func(c *tls.Conn, _ *timed) {
				for range rounds {
					if _, err := io.ReadFull(c, make([]byte, up)); err != nil {
						return
					}
					_, _ = c.Write(make([]byte, down))
				}
				time.Sleep(l.trip + 300*time.Millisecond)
			}, func(c *tls.Conn) {
				for range rounds {
					_, _ = c.Write(make([]byte, up))
					_, _ = io.ReadFull(c, make([]byte, down))
					time.Sleep(50 * time.Millisecond)
				}
			})
			bad := strings.TrimSpace(l.sh("grep ^Tcp: /proc/net/snmp | tail -1 | awk '{print $NF}'"))
			v := judge(l.dump.of(portOf(c)), l.trip)
			t.Logf("校验和不对的包 %s 个，落地机补发 %d 段；%s", bad, info(l.up).Total_retrans, v)
			if bad != "0" || info(l.up).Total_retrans > 0 {
				t.Error("网站的确认丢了")
			}
			if v.ack < l.trip-slack {
				t.Errorf("确认只用了 %s 毫秒", ms(v.ack))
			}
		})
	}
}
