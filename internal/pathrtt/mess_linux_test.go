package pathrtt

import (
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"math/rand/v2"
	"net"
	"slices"
	"sync"
	"syscall"
	"testing"
	"time"
)

// talk is what a visitor and a website do on one connection. Both make it from the same seed.
type talk struct {
	seed  uint64
	turns []turn
	end   int // who ends it, and how; see endings
}

type turn struct {
	up, down int           // bytes, both ways at once if neither is 0
	pause    time.Duration // before it
}

const (
	visitorLeaves = iota
	siteLeaves
	bothLeave
	visitorResets
	siteResets
	visitorGivesUp // in the middle of what the website sends last
	endings
)

func newTalk(seed uint64) talk {
	r := rand.New(rand.NewPCG(seed, 1))
	t := talk{seed: seed, end: r.IntN(endings)}
	size := func() int { return 1 + r.IntN(1<<(1+r.IntN(17))) }
	for range 1 + r.IntN(6) {
		n := turn{}
		switch r.IntN(3) {
		case 0:
			n.up = size()
		case 1:
			n.down = size()
		default:
			n.up, n.down = size(), size()
		}
		if r.IntN(3) == 0 {
			n.pause = time.Duration(r.IntN(100)) * time.Millisecond
		}
		t.turns = append(t.turns, n)
	}
	return t
}

// words is what one side says over the whole connection.
func words(seed uint64, up bool) io.Reader {
	var key [32]byte
	binary.BigEndian.PutUint64(key[:], seed)
	if up {
		key[8] = 1
	}
	return rand.NewChaCha8(key)
}

// hold keeps one side's part of the talk; wait is how long the other's words take to get to it.
func (t talk) hold(c *net.TCPConn, visitor bool, wait func() time.Duration) error {
	defer c.Close()
	_ = c.SetDeadline(time.Now().Add(60 * time.Second))
	mine, theirs := words(t.seed, visitor), words(t.seed, !visitor)
	say := func(n int) error {
		_, err := io.CopyN(c, mine, int64(n))
		return err
	}
	hear := func(n int) error {
		got, want := make([]byte, n), make([]byte, n)
		_, _ = io.ReadFull(theirs, want)
		if m, err := io.ReadFull(c, got); err != nil {
			return fmt.Errorf("收到 %d 字节，还差 %d：%w", m, n-m, err)
		}
		if !bytes.Equal(got, want) {
			return errors.New("收到的和发出的不一样")
		}
		return nil
	}
	for i, n := range t.turns {
		out, in := n.up, n.down
		if !visitor {
			out, in = in, out
		}
		time.Sleep(n.pause)
		if i == len(t.turns)-1 && t.end == visitorGivesUp {
			if visitor {
				_ = c.SetLinger(0)
				_ = hear(in / 2)
			} else {
				_ = say(out)
				_, _ = c.Read(make([]byte, 1))
			}
			return nil
		}
		said := make(chan error, 1)
		go func() { said <- say(out) }()
		err := hear(in)
		if err := errors.Join(err, <-said); err != nil {
			if !visitor && t.end == visitorGivesUp && errors.Is(err, syscall.ECONNRESET) {
				return nil // they gave up before all they had said was here
			}
			return fmt.Errorf("第 %d 段（上 %d 下 %d）：%w", i+1, n.up, n.down, err)
		}
		time.Sleep(wait())
	}
	// A byte from the one who ends it, and one back once that has come: then all has. A reset gets there
	// or does not, and nobody sends it again.
	first := visitor == (t.end == visitorLeaves || t.end == visitorResets || t.end == bothLeave)
	resets := t.end == visitorResets || t.end == siteResets
	steps := []func(int) error{hear, say}
	if first {
		steps = []func(int) error{say, hear}
	}
	for _, step := range steps {
		if err := step(1); err != nil {
			return fmt.Errorf("最后：%w", err)
		}
	}
	switch {
	case t.end == bothLeave:
	case first && resets:
		_ = c.SetLinger(0)
	case !first:
		if resets {
			_ = c.SetDeadline(time.Now().Add(2 * time.Second))
		}
		if _, err := c.Read(make([]byte, 1)); err != io.EOF && !resets {
			return fmt.Errorf("等对方关掉：%w", err)
		}
	}
	return nil
}

// TestMess has hundreds of connections do all sorts of things at once, over a line that loses packets,
// doubles them and mixes them up. Everything has to get there, and what leaves the server has to look
// as if it came from the visitor.
func TestMess(t *testing.T) {
	for _, tc := range []struct {
		name string
		opt  labOptions
	}{{"today", labOptions{plain: true}}, {"aligned", labOptions{}}, {"aligned, offloaded", labOptions{offload: true}}, {"aligned without timestamps", labOptions{noStamps: true}}} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, tc.opt)
			count, together := 400, 100
			if testing.Short() {
				count, together = 60, 20
			}
			// Few ports, so that they come around again.
			l.sh(fmt.Sprintf(`sysctl -qw net.ipv4.ip_local_port_range="40000 40399"
for d in wa wb; do tc -n w%s qdisc replace dev $d root netem limit 200000 delay 2ms 1ms loss 2%% duplicate 1%%; done`, l.id))
			ln := l.listen(l.site, "11.77.1.2:0")
			go func() {
				for {
					c, err := ln.Accept()
					if err != nil {
						return
					}
					go func() {
						var seed [8]byte
						_ = c.SetDeadline(time.Now().Add(60 * time.Second))
						if _, err := io.ReadFull(c, seed[:]); err != nil {
							c.Close()
							return
						}
						if err := newTalk(binary.BigEndian.Uint64(seed[:])).hold(c.(*net.TCPConn), false, func() time.Duration { return 0 }); err != nil {
							t.Errorf("网站，第 %d 条：%v", binary.BigEndian.Uint64(seed[:]), err)
						}
					}()
				}
			}()
			trip := l.trip
			if tc.opt.plain {
				trip = 0
			}
			base := rand.Uint64()
			t.Logf("种子从 %d 起", base)
			var mu sync.Mutex
			var took []time.Duration
			var wg sync.WaitGroup
			slots := make(chan struct{}, together)
			start := time.Now()
			for i := range count {
				slots <- struct{}{}
				wg.Go(func() {
					defer func() { <-slots }()
					seed := base + uint64(i)
					began := time.Now()
					var c net.Conn
					err := error(syscall.EADDRNOTAVAIL)
					for ; errors.Is(err, syscall.EADDRNOTAVAIL) && time.Since(began) < 30*time.Second; time.Sleep(10 * time.Millisecond) {
						c, err = l.dial(l.exit, ln.Addr().String(), trip)
					}
					if err != nil {
						t.Errorf("第 %d 条没连上：%v", seed, err)
						return
					}
					began = time.Now()
					_, _ = c.Write(binary.BigEndian.AppendUint64(nil, seed))
					r := rand.New(rand.NewPCG(seed, 2))
					err = newTalk(seed).hold(c.(*net.TCPConn), true, func() time.Duration {
						if r.IntN(4) == 0 { // or it said that before it heard
							return 0
						}
						return l.trip + time.Duration(r.IntN(10))*time.Millisecond
					})
					if err != nil {
						t.Errorf("访客，第 %d 条（%+v）：%v", seed, newTalk(seed), err)
					}
					mu.Lock()
					took = append(took, time.Since(began))
					mu.Unlock()
				})
			}
			wg.Wait()
			slices.Sort(took)
			if len(took) == 0 {
				return
			}
			n, _ := l.at.Counts()
			t.Logf("%d 条连接共用 %.1f 秒：一般 %.1f 秒，百分之九十五在 %.1f 秒以内，最慢 %.1f 秒；内核程序 %+v", len(took), time.Since(start).Seconds(),
				middle(took).Seconds(), took[len(took)*95/100].Seconds(), took[len(took)-1].Seconds(), n)
			if !tc.opt.plain {
				l.tells(trip)
			}
		})
	}
}

// tells looks at everything that left the last server for what would tell it from the visitor.
func (l *lab) tells(trip time.Duration) {
	l.t.Helper()
	time.Sleep(200 * time.Millisecond)
	l.wire.mu.Lock()
	all := slices.Clone(l.wire.packets)
	l.wire.mu.Unlock()
	slices.SortStableFunc(all, func(a, b packet) int { return int(a.at - b.at) })
	type side struct {
		start, left, told, val         uint32
		haveLeft, haveTold, haveVal    bool
		came                           []uint32 // ends of what the website sent, in order
		at                             []time.Duration
		back, stale, old, early, shown int
		sample                         string
		ps                             []packet
	}
	sides := map[uint16]*side{}
	total := side{}
	conns := 0
	close := func(s *side) {
		if s == nil {
			return
		}
		conns++
		total.back += s.back
		total.stale += s.stale
		total.old += s.old
		total.early += s.early
		total.shown += s.shown
		if len(s.sample) > 0 {
			total.sample += s.sample
		}
	}
	for _, p := range all {
		self := binary.BigEndian.Uint16(p.frame[p.l4:])
		if p.in {
			self = binary.BigEndian.Uint16(p.frame[p.l4+2:])
		}
		s := sides[self]
		if !p.in && p.flags&(syn|ack) == syn {
			if s != nil && s.haveLeft && s.start == p.seq {
				continue // once more
			}
			close(s)
			sides[self] = &side{start: p.seq, left: p.end(), haveLeft: true, val: p.val, haveVal: p.stamped}
			continue
		}
		if s == nil {
			continue
		}
		s.ps = append(s.ps, p)
		if p.in {
			if p.end() != p.seq && (len(s.came) == 0 || diff(p.end(), s.came[len(s.came)-1]) > 0) {
				s.came, s.at = append(s.came, p.end()), append(s.at, p.at)
			}
			continue
		}
		if p.flags&rst != 0 {
			continue
		}
		note := func(what string) {
			if s.sample == "" {
				for _, q := range s.ps[max(0, len(s.ps)-14):] {
					s.sample += fmt.Sprintf("\n%8s %v", ms(q.at-p.at), q)
				}
				s.sample += fmt.Sprintf("\n%s：%s（端口 %d，已发到 %d，说过收到 %d，时间戳到过 %d）", what, p, self, s.left, s.told, s.val)
			}
		}
		if s.haveTold && diff(p.ack, s.told) < 0 {
			s.back++
			note("确认号倒退")
		} else {
			s.told, s.haveTold = p.ack, true
		}
		if p.stamped {
			if s.haveVal && diff(p.val, s.val) < 0 {
				s.stale++
				note("时间戳倒退")
			} else {
				s.val, s.haveVal = p.val, true
			}
		}
		if p.end() == p.seq {
			if diff(p.seq, s.left) < 0 && p.seq != s.left-1 { // the one before is a probe's
				s.old++
				note("确认包的序号旧")
			}
		} else if diff(p.end(), s.left) > 0 {
			s.left = p.end()
		}
		if i, _ := slices.BinarySearchFunc(s.came, p.ack, func(a, b uint32) int { return int(diff(a, b)) }); i < len(s.came) {
			s.shown++
			if p.at-s.at[i] < trip-slack {
				s.early++
				note(fmt.Sprintf("%s 毫秒就确认了", ms(p.at-s.at[i])))
			}
		}
	}
	for _, s := range sides {
		close(s)
	}
	l.t.Logf("落地机发出的，%d 条连接里：%d 个包说收到了什么，太早的 %d；确认号倒退 %d，时间戳倒退 %d，确认包序号旧 %d", conns, total.shown, total.early, total.back, total.stale, total.old)
	if total.early+total.back+total.stale+total.old > 0 {
		l.t.Errorf("有破绽，比如%s", total.sample)
	}
}
