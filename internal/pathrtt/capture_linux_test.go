package pathrtt

import (
	"encoding/binary"
	"fmt"
	"math"
	"net"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"golang.org/x/sys/unix"
)

// packet is one TCP segment as the website's network card saw it.
type packet struct {
	at           time.Duration // since the epoch
	in           bool          // from the visitor's side to the website
	port         uint16        // the other side's port
	seq, ack     uint32
	flags        byte
	payload      int
	window       int
	stamped      bool
	val, echo    uint32
	sack         [][2]uint32
	frame        []byte // the headers, for one the website sent
	l3, l4, doff int
}

const (
	fin = 0x01
	syn = 0x02
	rst = 0x04
	ack = 0x10
)

func (p packet) end() uint32 {
	e := p.seq + uint32(p.payload)
	if p.flags&(syn|fin) != 0 {
		e++
	}
	return e
}

func (p packet) String() string {
	dir := "网站发出"
	if p.in {
		dir = "网站收到"
	}
	return fmt.Sprintf("%s seq=%d+%d ack=%d flags=%#x ts=%d/%d sack=%d", dir, p.seq, p.payload, p.ack, p.flags, p.val, p.echo, len(p.sack))
}

type capture struct {
	fd, tx  int // a socket is not shown what it sent itself, so probes have their own
	ifindex int
	mu      sync.Mutex
	packets []packet
}

func newCapture(t *testing.T, dev string) *capture {
	ifi, err := net.InterfaceByName(dev)
	if err != nil {
		t.Error(err)
		return nil
	}
	proto := int(uint16(unix.ETH_P_ALL)<<8 | uint16(unix.ETH_P_ALL)>>8)
	fd, err := unix.Socket(unix.AF_PACKET, unix.SOCK_RAW, proto)
	if err != nil {
		t.Error(err)
		return nil
	}
	_ = unix.SetsockoptInt(fd, unix.SOL_SOCKET, unix.SO_RCVBUFFORCE, 256<<20)
	_ = unix.SetsockoptInt(fd, unix.SOL_SOCKET, unix.SO_TIMESTAMPNS, 1)
	_ = unix.SetsockoptTimeval(fd, unix.SOL_SOCKET, unix.SO_RCVTIMEO, &unix.Timeval{Usec: 100000})
	if err := unix.Bind(fd, &unix.SockaddrLinklayer{Protocol: uint16(proto), Ifindex: ifi.Index}); err != nil {
		t.Error(err)
	}
	tx, err := unix.Socket(unix.AF_PACKET, unix.SOCK_RAW, 0)
	if err != nil {
		t.Error(err)
	}
	c := &capture{fd: fd, tx: tx, ifindex: ifi.Index}
	stop, done := make(chan struct{}), make(chan struct{})
	go func() { c.run(stop); close(done) }()
	t.Cleanup(func() { close(stop); <-done; unix.Close(fd); unix.Close(tx) })
	return c
}

func (c *capture) run(stop chan struct{}) {
	buf, oob := make([]byte, 256), make([]byte, 128)
	for {
		select {
		case <-stop:
			return
		default:
		}
		n, on, _, from, err := unix.Recvmsg(c.fd, buf, oob, unix.MSG_TRUNC)
		if err != nil {
			continue
		}
		at := time.Duration(time.Now().UnixNano())
		if msgs, err := unix.ParseSocketControlMessage(oob[:on]); err == nil {
			for _, m := range msgs {
				if m.Header.Level == unix.SOL_SOCKET && m.Header.Type == unix.SO_TIMESTAMPNS && len(m.Data) >= 16 {
					at = time.Duration(binary.NativeEndian.Uint64(m.Data))*time.Second + time.Duration(binary.NativeEndian.Uint64(m.Data[8:]))
				}
			}
		}
		ll, ok := from.(*unix.SockaddrLinklayer)
		if !ok {
			continue
		}
		if p, ok := decode(buf[:min(n, len(buf))], n); ok {
			p.at, p.in = at, ll.Pkttype != unix.PACKET_OUTGOING
			if !p.in {
				p.port = binary.BigEndian.Uint16(p.frame[p.l4+2:])
			}
			c.mu.Lock()
			c.packets = append(c.packets, p)
			c.mu.Unlock()
		}
	}
}

func decode(b []byte, wire int) (packet, bool) {
	p := packet{l3: 14}
	if len(b) < 54 {
		return p, false
	}
	switch binary.BigEndian.Uint16(b[12:]) {
	case 0x0800:
		if b[23] != 6 || binary.BigEndian.Uint16(b[20:])&0x3fff != 0 { // nor a fragment
			return p, false
		}
		p.l4 = 14 + int(b[14]&15)*4
	case 0x86dd:
		if b[20] != 6 {
			return p, false
		}
		p.l4 = 54
	default:
		return p, false
	}
	if len(b) < p.l4+20 {
		return p, false
	}
	h := b[p.l4:]
	p.port = binary.BigEndian.Uint16(h)
	p.seq, p.ack = binary.BigEndian.Uint32(h[4:]), binary.BigEndian.Uint32(h[8:])
	p.doff, p.flags = int(h[12]>>4)*4, h[13]
	p.payload = wire - p.l4 - p.doff
	p.window = int(binary.BigEndian.Uint16(h[14:]))
	if len(b) < p.l4+p.doff {
		return p, false
	}
	p.frame = slices.Clone(b[:p.l4+p.doff])
	for o := h[20:p.doff]; len(o) > 0; {
		if o[0] == 0 {
			break
		}
		if o[0] == 1 {
			o = o[1:]
			continue
		}
		if len(o) < 2 || int(o[1]) < 2 || int(o[1]) > len(o) {
			break
		}
		switch o[0] {
		case 8:
			p.stamped, p.val, p.echo = true, binary.BigEndian.Uint32(o[2:]), binary.BigEndian.Uint32(o[6:])
		case 5:
			for s := o[2:o[1]]; len(s) >= 8; s = s[8:] {
				p.sack = append(p.sack, [2]uint32{binary.BigEndian.Uint32(s), binary.BigEndian.Uint32(s[4:])})
			}
		}
		o = o[o[1]:]
	}
	return p, true
}

// of returns the packets of the connection whose other side has this port, oldest first.
func (c *capture) of(port int) []packet {
	time.Sleep(20 * time.Millisecond) // let the reader catch up
	c.mu.Lock()
	defer c.mu.Unlock()
	var out []packet
	for _, p := range c.packets {
		if int(p.port) == port {
			out = append(out, p)
		}
	}
	slices.SortStableFunc(out, func(a, b packet) int { return int(a.at - b.at) })
	return out
}

func portOf(c net.Conn) int { return c.RemoteAddr().(*net.TCPAddr).Port }

// verdict is what a website that looks at every packet can hold against a connection.
type verdict struct {
	handshake time.Duration   // SYN-ACK to its ACK
	ack       time.Duration   // the soonest any byte was acknowledged
	sack      time.Duration   // the soonest any byte was reported received out of order
	echo      time.Duration   // the soonest any timestamp came back
	repeat    time.Duration   // the soonest a segment came again after the website said it was missing
	repeats   int             // segments that came out of turn: lost and sent again
	sooner    []time.Duration // of those, how long after it the ones came that did before a round trip was over
	twice     int             // segments that came though the website had them
	back      int             // acknowledgments that went back
	old       int             // ACKs by themselves with a number from before data that had come already
	shut      int             // segments that said there is no room
	clock     time.Duration   // how far our timestamp clock strays from the website's
	reordered int             // new data that arrived behind newer data
	stale     time.Duration   // how much older, by its timestamp, a segment was than one before it
	packets   int
	soonest   string // the segment that repeat is of
	again     string // those that came twice
}

func diff(a, b uint32) int32 { return int32(a - b) }

// judge is the verdict on the packets of a connection whose visitor is trip away.
func judge(ps []packet, trip time.Duration) verdict {
	v := verdict{handshake: -1, ack: math.MaxInt64, sack: math.MaxInt64, echo: math.MaxInt64, repeat: math.MaxInt64}
	type sent struct {
		end uint32
		at  time.Duration
	}
	var data []sent // ends of what the website sent for the first time
	stamps := map[uint32]time.Duration{}
	var got [][2]uint32 // what the website has of the other side's data, in order
	type gap struct {
		from, to uint32
		told     time.Duration
	}
	var gaps []gap // what the website said it was missing, oldest first
	missing := func(seq uint32) (time.Duration, bool) {
		for _, g := range gaps {
			if diff(g.from, seq) <= 0 && diff(seq, g.to) < 0 {
				return g.told, true
			}
		}
		return 0, false
	}
	var newest, acked, lastStamp uint32
	var haveNewest, haveAcked, haveStamp bool
	lo, hi := math.Inf(1), math.Inf(-1)
	// when the website first sent the byte before end
	when := func(end uint32) (time.Duration, bool) {
		i, ok := slices.BinarySearchFunc(data, end, func(s sent, e uint32) int { return int(diff(s.end, e)) })
		if !ok && i == len(data) {
			return 0, false
		}
		return data[i].at, true
	}
	for _, p := range ps {
		v.packets++
		if !p.in {
			if p.end() != p.seq && (len(data) == 0 || diff(p.end(), data[len(data)-1].end) > 0) {
				data = append(data, sent{p.end(), p.at})
			}
			// A burst is stamped once, when it begins, which is what the website's own TCP goes by.
			if _, ok := stamps[p.val]; p.stamped && !ok {
				stamps[p.val] = p.at
			}
			if len(p.sack) > 0 {
				for i := 1; i < len(got); i++ {
					from, to := got[i-1][1], got[i][0]
					_, a := missing(from)
					if _, b := missing(to - 1); !a || !b {
						gaps = append(gaps, gap{from, to, p.at})
					}
				}
			}
			continue
		}
		if p.flags&ack != 0 && len(data) > 0 {
			if at, ok := when(p.ack); ok && p.ack != data[0].end-1 {
				if p.flags&rst == 0 {
					v.ack = min(v.ack, p.at-at)
				}
				if v.handshake < 0 {
					v.handshake = p.at - at
				}
			}
			for _, s := range p.sack {
				if at, ok := when(s[1]); ok {
					v.sack = min(v.sack, p.at-at)
				}
			}
		}
		if p.end() == p.seq && p.flags&rst == 0 && haveNewest && diff(p.seq, newest) < 0 {
			v.old++
		}
		if p.flags&rst == 0 && p.flags&ack != 0 {
			if haveAcked && diff(p.ack, acked) < 0 {
				v.back++
			} else {
				acked, haveAcked = p.ack, true
			}
		}
		if p.window == 0 && p.flags&rst == 0 {
			v.shut++
		}
		if p.stamped {
			if at, ok := stamps[p.echo]; ok {
				v.echo = min(v.echo, p.at-at)
			}
			off := float64(p.val) - float64(p.at)/1e6
			if p.flags&rst == 0 {
				lo, hi = min(lo, off), max(hi, off)
			}
			if haveStamp && diff(p.val, lastStamp) < 0 {
				v.stale = max(v.stale, time.Duration(diff(lastStamp, p.val))*time.Millisecond)
			} else {
				lastStamp, haveStamp = p.val, true
			}
		}
		if p.end() == p.seq {
			continue
		}
		if haveNewest && diff(p.end(), newest) <= 0 {
			if slices.ContainsFunc(got, func(g [2]uint32) bool { return diff(p.seq, g[0]) >= 0 && diff(p.end(), g[1]) <= 0 }) {
				v.twice++
				at, _ := missing(p.seq)
				v.again += around(ps, p, at)
			} else {
				v.repeats++
				if at, ok := missing(p.seq); ok {
					if p.at-at < trip-slack {
						v.sooner = append(v.sooner, p.at-at)
					}
					if p.at-at < v.repeat {
						v.repeat, v.soonest = p.at-at, around(ps, p, at)
					}
				} else {
					v.reordered++
				}
			}
		} else {
			newest, haveNewest = p.end(), true
		}
		got = merge(got, [2]uint32{p.seq, p.end()})
	}
	if hi > lo {
		v.clock = time.Duration((hi - lo) * 1e6)
	}
	return v
}

// allowed is how soon data came after the website first let it, the soonest of all: by its window, and
// by having acknowledged enough for one who starts slowly, with ten segments and one more for each that
// has arrived, however short. -1 if nothing had to wait for that.
type allowed struct{ window, start time.Duration }

func let(ps []packet) allowed {
	v := allowed{-1, -1}
	type word struct {
		at          time.Duration
		acked, edge uint32
		segments    int
	}
	var words []word
	var ends []uint32 // of the segments that have come
	var first, newest uint32
	begun, scale := false, 0
	for _, p := range ps {
		if p.in {
			if p.flags&syn != 0 {
				first, newest, begun = p.end(), p.end(), true
				continue
			}
			if !begun || p.payload == 0 || diff(p.end(), newest) <= 0 {
				continue
			}
			// The first segment of these beyond what was allowed before.
			newest = p.end()
			for from := p.seq; diff(from, p.end()) < 0; {
				from += uint32(min(1448, int(diff(p.end(), from))))
				ends = append(ends, from)
			}
			soonest := func(of *time.Duration, ok func(w word) bool) {
				for i, w := range words {
					if ok(w) {
						if i > 0 && (*of < 0 || p.at-w.at < *of) {
							*of = p.at - w.at
						}
						return
					}
				}
			}
			soonest(&v.window, func(w word) bool { return diff(w.edge, p.end()) >= 0 })
			soonest(&v.start, func(w word) bool { return diff(w.acked, first)+int32(10+w.segments)*1460 >= diff(p.end(), first) })
			continue
		}
		if p.flags&syn != 0 {
			for o := p.frame[p.l4+20:]; len(o) > 2 && o[0] != 0; {
				if o[0] == 1 {
					o = o[1:]
					continue
				}
				if o[0] == 3 {
					scale = int(o[2])
				}
				o = o[min(len(o), max(2, int(o[1]))):]
			}
			words = append(words, word{p.at, p.ack, p.ack + uint32(p.window), 0})
		} else if p.flags&ack != 0 {
			n := 0
			for n < len(ends) && diff(ends[n], p.ack) <= 0 {
				n++
			}
			words = append(words, word{p.at, p.ack, p.ack + uint32(p.window)<<scale, n})
		}
	}
	return v
}

// around tells what passed between the website and the other side about the segment p, which came
// again after the website had shown at told that it was missing.
func around(ps []packet, p packet, told time.Duration) string {
	out := fmt.Sprintf("\n    这一段 %s", p)
	for _, q := range ps {
		near := q.at > p.at-600*time.Millisecond && q.at <= p.at
		if !near {
			continue
		}
		note := ""
		switch {
		case q.at == told && !q.in:
			note = "  ← 第一次说缺这段"
		case q.in && q.end() != q.seq && diff(q.seq, p.end()) < 0 && diff(q.end(), p.seq) > 0:
			note = "  ← 送到"
		case !q.in && len(q.sack) > 0 && len(out) < 900:
			note = fmt.Sprintf("  乱序收到 %v", q.sack)
		}
		if note != "" {
			out += fmt.Sprintf("\n      %8.1f %s%s", float64(q.at-p.at)/1e6, q, note)
		}
	}
	return out
}

// drift compares the timestamps the last server sent on a connection to the website c with when
// they left it, by the first, which left at once: how far any is ahead, and how far the middle one
// is behind. A single one far behind only left late, as some do from a busy lab.
func (l *lab) drift(c net.Conn) (ahead, behind time.Duration) {
	var offs []float64
	for _, p := range l.wire.of(c.LocalAddr().(*net.TCPAddr).Port) {
		if !p.in && p.stamped && p.flags&rst == 0 {
			offs = append(offs, float64(p.val)-float64(p.at)/1e6)
		}
	}
	if len(offs) == 0 {
		return 0, 0
	}
	first := offs[0]
	slices.Sort(offs)
	return time.Duration((offs[len(offs)-1] - first) * 1e6), time.Duration((first - offs[len(offs)/2]) * 1e6)
}

// overtaken counts the segments of new data that left the last server after newer data, on a
// connection to the website c, and tells what the first few of them were like.
func (l *lab) overtaken(c net.Conn) (n int, how string) {
	var newest uint32
	var before packet
	have := false
	for _, p := range l.wire.of(c.LocalAddr().(*net.TCPAddr).Port) {
		if p.in || p.end() == p.seq {
			continue
		}
		if have && diff(p.end(), newest) <= 0 {
			if n++; n <= 3 {
				how += fmt.Sprintf("\n      %s 之后 %.3f 毫秒是 %s", before, float64(p.at-before.at)/1e6, p)
			}
		} else {
			newest, have = p.end(), true
		}
		before = p
	}
	return n, how
}

// misnumbered counts the packets the last server sent on a connection to the website c whose IPv4
// number does not follow that of the one before.
func (l *lab) misnumbered(c net.Conn) (n int) {
	last, sent := -1, l.wire.of(c.LocalAddr().(*net.TCPAddr).Port)
	if l.offload { // they get their numbers further on
		sent = l.dump.of(portOf(c))
	}
	for _, p := range sent {
		if p.in != l.offload || p.frame[12] != 8 { // the website's, or IPv6
			continue
		}
		id := int(binary.BigEndian.Uint16(p.frame[p.l3+4:]))
		if id == 0 && last != 0xffff { // sent without a socket
			continue
		}
		if last >= 0 && id != (last+1)&0xffff {
			n++
		}
		last = id
	}
	return n
}

// sent is the packet that opened the connection c from the last server, less what no two share.
func (l *lab) sent(c net.Conn) []byte {
	from := c.LocalAddr().(*net.TCPAddr).Port
	for _, p := range l.wire.of(c.RemoteAddr().(*net.TCPAddr).Port) {
		if !p.in && p.flags&(syn|ack) == syn && int(binary.BigEndian.Uint16(p.frame[p.l4:])) == from {
			f := slices.Clone(p.frame[p.l3:])
			tcp := f[p.l4-p.l3:]
			clear(f[4:6])   // the packet's number
			clear(f[10:12]) // the checksums
			clear(tcp[16:18])
			clear(tcp[:8]) // the ports and the sequence number
			for o := 20; o+10 <= len(tcp); o++ {
				if tcp[o] == 8 && tcp[o+1] == 10 {
					clear(tcp[o+2 : o+6]) // the timestamp
				}
			}
			return f
		}
	}
	return nil
}

// merge adds the range r to the ranges in got, which are in order and do not touch.
func merge(got [][2]uint32, r [2]uint32) [][2]uint32 {
	i := 0
	for i < len(got) && diff(got[i][1], r[0]) < 0 {
		i++
	}
	j := i
	for j < len(got) && diff(got[j][0], r[1]) <= 0 {
		if diff(got[j][0], r[0]) < 0 {
			r[0] = got[j][0]
		}
		if diff(got[j][1], r[1]) > 0 {
			r[1] = got[j][1]
		}
		j++
	}
	return slices.Replace(got, i, j, r)
}

func ms(d time.Duration) string {
	if d == math.MaxInt64 || d < 0 {
		return "没有"
	}
	return fmt.Sprintf("%.1f", float64(d)/1e6)
}

func (v verdict) String() string {
	return fmt.Sprintf("握手 %s，最快确认 %s，最快乱序确认 %s，最快时间戳回显 %s，最快补发 %s 毫秒；补发 %d 段，多余 %d 段，乱序 %d；确认号倒退 %d 次，确认包序号旧 %d 次，时间戳最多倒退 %s 毫秒，时钟偏差 %s 毫秒；共 %d 个包",
		ms(v.handshake), ms(v.ack), ms(v.sack), ms(v.echo), ms(v.repeat), v.repeats, v.twice, v.reordered, v.back, v.old, ms(v.stale), ms(v.clock), v.packets)
}

func least(ds []time.Duration) time.Duration {
	if len(ds) == 0 {
		return -1
	}
	return slices.Min(ds)
}

func middle(ds []time.Duration) time.Duration {
	if len(ds) == 0 {
		return -1
	}
	s := slices.Sorted(slices.Values(ds))
	return s[len(s)/2]
}

// probe sends a segment the website's own TCP never would, made from the last one it sent on the
// connection, and returns how long the other side took to answer; -1 if it did not within wait.
func (l *lab) probe(port int, wait time.Duration, change func(tcp []byte), payload string) time.Duration {
	l.t.Helper()
	var last *packet
	for _, p := range l.dump.of(port) {
		if !p.in && p.flags&(syn|rst) == 0 {
			last = &p
		}
	}
	if last == nil {
		l.t.Fatal("nothing to make a probe from")
	}
	before := len(l.dump.of(port))
	l.forge(*last, change, payload)
	for end := time.Now().Add(wait); time.Now().Before(end); time.Sleep(5 * time.Millisecond) {
		var at time.Duration
		for _, p := range l.dump.of(port)[before:] {
			if !p.in && at == 0 {
				at = p.at
			} else if p.in && at != 0 {
				return p.at - at
			}
		}
	}
	return -1
}

// forge sends in the website's name an ACK made from last, a packet it sent.
func (l *lab) forge(last packet, change func(tcp []byte), payload string) {
	l.t.Helper()
	f := append(slices.Clone(last.frame), payload...)
	tcp := f[last.l4:]
	binary.BigEndian.PutUint32(tcp[4:], last.end())
	tcp[13] = ack
	change(tcp)
	sum := func(b []byte, s uint32) uint32 {
		for i := 0; i+1 < len(b); i += 2 {
			s += uint32(binary.BigEndian.Uint16(b[i:]))
		}
		if len(b)%2 == 1 {
			s += uint32(b[len(b)-1]) << 8
		}
		return s
	}
	fold := func(s uint32) uint16 {
		for s>>16 != 0 {
			s = s&0xffff + s>>16
		}
		return ^uint16(s)
	}
	ip := f[last.l3:last.l4]
	binary.BigEndian.PutUint16(ip[2:], uint16(len(f)-last.l3))
	binary.BigEndian.PutUint16(ip[10:], 0)
	binary.BigEndian.PutUint16(ip[10:], fold(sum(ip, 0)))
	binary.BigEndian.PutUint16(tcp[16:], 0)
	binary.BigEndian.PutUint16(tcp[16:], fold(sum(tcp, sum(ip[12:20], uint32(6+len(tcp))))))
	if err := unix.Sendto(l.dump.tx, f, 0, &unix.SockaddrLinklayer{Ifindex: l.dump.ifindex, Halen: 6}); err != nil {
		l.t.Fatal(err)
	}
}

func table(rows ...string) string { return "\n  " + strings.Join(rows, "\n  ") }
