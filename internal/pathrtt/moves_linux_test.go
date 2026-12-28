package pathrtt

import (
	"bufio"
	"crypto/tls"
	"fmt"
	"io"
	"net"
	"os/exec"
	"sync/atomic"
	"testing"
	"time"
)

// move makes the visitor's own line as long as this from now on.
func (l *lab) move(trip time.Duration) {
	l.t.Helper()
	for _, end := range [][2]string{{"v", "vis0"}, {"r", "rel0"}} {
		out, err := exec.Command("tc", "-n", end[0]+l.id, "qdisc", "change", "dev", end[1], "root", "netem", "limit", "200000",
			"delay", fmt.Sprintf("%dus", trip.Microseconds()/2)).CombinedOutput()
		if err != nil {
			l.t.Fatalf("%v\n%s", err, out)
		}
	}
}

// exchange is something the website said: when, how long until that was acknowledged, and how long
// until the visitor said something back.
type exchange struct{ at, acked, answered time.Duration }

func exchanges(ps []packet) []exchange {
	var out []exchange
	for i, p := range ps {
		if p.in || p.payload == 0 {
			continue
		}
		e := exchange{at: p.at, acked: -1, answered: -1}
		for _, q := range ps[i+1:] {
			if !q.in {
				continue
			}
			if e.acked < 0 && diff(q.ack, p.end()) >= 0 {
				e.acked = q.at - p.at
			}
			if e.answered < 0 && q.payload > 0 {
				e.answered = q.at - p.at
			}
			if e.acked >= 0 && e.answered >= 0 {
				break
			}
		}
		out = append(out, e)
	}
	return out
}

func between(es []exchange, from, to time.Time) []exchange {
	var out []exchange
	for _, e := range es {
		if e.at >= time.Duration(from.UnixNano()) && e.at < time.Duration(to.UnixNano()) {
			out = append(out, e)
		}
	}
	return out
}

// TestMoves has the visitor's own line get much shorter while a connection is open, and be as it was
// in the end: what is measured on the others they open meanwhile has to show on it too. One that gets
// longer is not told from a busy one for a minute or two, which is too long to wait for here.
func TestMoves(t *testing.T) {
	for _, line := range []string{"reality", "naive"} {
		t.Run(line, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, labOptions{line: line})
			others := l.listen(l.site, "11.77.1.2:0")
			go func() {
				for {
					c, err := others.Accept()
					if err != nil {
						return
					}
					go func() { _, _ = io.Copy(c, c); c.Close() }()
				}
			}()
			// Another connection of the visitor's, with a word each way.
			another := func() {
				c, err := l.open(others.Addr().String())
				if err != nil {
					t.Error(err)
					return
				}
				defer c.Close()
				b := []byte("hello")
				for range 3 {
					_, _ = c.Write(b)
					if _, err := io.ReadFull(c, b); err != nil {
						t.Error(err)
						return
					}
				}
			}
			type phase struct {
				trip     time.Duration
				from, to time.Time
			}
			var phases []phase
			var over atomic.Bool
			c := l.visit("tcp4", func(c *tls.Conn, _ *timed) {
				r := bufio.NewReader(c)
				for !over.Load() {
					if _, err := io.WriteString(c, "hello\n"); err != nil {
						return
					}
					if _, err := r.ReadString('\n'); err != nil {
						return
					}
					time.Sleep(20 * time.Millisecond)
				}
				_ = c.CloseWrite()
			}, func(c *tls.Conn) {
				go func() {
					r := bufio.NewReader(c)
					for {
						if _, err := r.ReadString('\n'); err != nil {
							return
						}
						_, _ = io.WriteString(c, "hi\n")
					}
				}()
				for _, trip := range []time.Duration{visitorTrip, 90 * time.Millisecond, visitorTrip} {
					l.move(trip)
					for range 5 {
						another()
					}
					p := phase{trip: trip + exitTrip + siteTrip, from: time.Now()}
					time.Sleep(1200 * time.Millisecond)
					p.to = time.Now().Add(-300 * time.Millisecond) // the last ones are answered by then
					phases = append(phases, p)
				}
				over.Store(true)
			})
			es := exchanges(l.dump.of(portOf(c)))
			var rows []string
			for _, p := range phases {
				var acked, answered []time.Duration
				for _, e := range between(es, p.from, p.to) {
					acked, answered = append(acked, e.acked), append(answered, e.answered)
				}
				if len(acked) == 0 {
					t.Fatal("没有量到东西")
				}
				rows = append(rows, fmt.Sprintf("真实 %s 毫秒：确认 %s～%s，应答 %s～%s（%d 次）", ms(p.trip), ms(least(acked)), ms(maxOf(acked)),
					ms(least(answered)), ms(maxOf(answered)), len(acked)))
				// A busy lab takes longer over everything: what comes no later than the answer is not too late.
				if off := least(acked) - p.trip; off < -8*time.Millisecond || off > 15*time.Millisecond && least(acked) > least(answered)+time.Millisecond {
					t.Errorf("真实延迟 %s 毫秒时，确认用了 %s 毫秒", ms(p.trip), ms(least(acked)))
				}
				for i := range acked {
					if answered[i] < acked[i]-time.Millisecond {
						t.Errorf("应答 %s 毫秒就到了，确认却要 %s 毫秒", ms(answered[i]), ms(acked[i]))
						break
					}
				}
			}
			t.Log(table(rows...))
		})
	}
}

// TestFartherAtOnce has a connection's visitor be much farther away from one moment to the next, while
// much comes from the website and a little goes back. Nothing may be acknowledged sooner than the
// distance of the moment it was sent in.
func TestFartherAtOnce(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	const near, far = 30 * time.Millisecond, 400 * time.Millisecond
	ln := l.listen(l.site, "11.77.1.2:0")
	stop := make(chan struct{})
	served := make(chan net.Conn, 1)
	go func() {
		c, err := ln.Accept()
		if err != nil {
			return
		}
		served <- c
		go func() { _, _ = io.Copy(io.Discard, c) }()
		for {
			select {
			case <-stop:
				_ = c.(*net.TCPConn).CloseWrite()
				return
			case <-time.After(time.Millisecond):
				_, _ = c.Write(make([]byte, 8<<10))
			}
		}
	}()
	c, err := l.dial(l.exit, ln.Addr().String(), near)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	go func() {
		for {
			if _, err := c.Write([]byte("ok")); err != nil {
				return
			}
			time.Sleep(3 * time.Millisecond)
		}
	}()
	go func() { _, _ = io.Copy(io.Discard, c) }()
	time.Sleep(700 * time.Millisecond)
	raw, err := c.(*net.TCPConn).SyscallConn()
	if err != nil {
		t.Fatal(err)
	}
	moved := time.Now()
	_ = raw.Control(func(fd uintptr) { err = setTrip(int(fd), far) })
	if err != nil {
		t.Fatal(err)
	}
	time.Sleep(time.Second)
	close(stop)
	end := time.Now().Add(-far) // what came later may not be acknowledged yet
	time.Sleep(300 * time.Millisecond)
	es := exchanges(l.dump.of(portOf(<-served)))
	soonest := func(es []exchange) time.Duration {
		var ds []time.Duration
		for _, e := range es {
			if e.acked >= 0 {
				ds = append(ds, e.acked)
			}
		}
		return least(ds)
	}
	before, after := soonest(between(es, moved.Add(-400*time.Millisecond), moved.Add(-near))), soonest(between(es, moved, end))
	t.Log(table("变远以前最快 "+ms(before)+" 毫秒确认，应有 "+ms(near+siteTrip), "变远以后最快 "+ms(after)+" 毫秒确认，应有 "+ms(far+siteTrip)))
	if before < near+siteTrip-slack || after < far+siteTrip-slack {
		t.Error("确认得太早了")
	}
}
