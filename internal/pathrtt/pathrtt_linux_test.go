package pathrtt

import (
	"bufio"
	"bytes"
	"crypto/rand"
	"crypto/tls"
	"encoding/binary"
	"fmt"
	"io"
	"net"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

// slack is what the lab's own clocks and queues may take off.
const slack = 1500 * time.Microsecond

// chat has the website say hello n times, every gap, and the visitor answer each at once.
func chat(n int, gap time.Duration) (func(*tls.Conn, *timed), func(*tls.Conn)) {
	return func(c *tls.Conn, _ *timed) {
			r := bufio.NewReader(c)
			for range n {
				if _, err := io.WriteString(c, "hello\n"); err != nil {
					return
				}
				if _, err := r.ReadString('\n'); err != nil {
					return
				}
				time.Sleep(gap)
			}
		}, func(c *tls.Conn) {
			r := bufio.NewReader(c)
			for range n {
				if _, err := r.ReadString('\n'); err != nil {
					return
				}
				_, _ = io.WriteString(c, "hi\n")
			}
		}
}

// check fails the test when the website could tell the server from the visitor.
func check(t *testing.T, l *lab, c net.Conn, v verdict) {
	t.Helper()
	for what, d := range map[string]time.Duration{"握手": v.handshake, "确认": v.ack, "乱序确认": v.sack, "时间戳回显": v.echo, "补发": v.repeat} {
		if d >= 0 && d < l.trip-slack {
			t.Errorf("%s只用了 %s 毫秒，访客至少要 %s 毫秒", what, ms(d), ms(l.trip))
		}
	}
	if v.reordered > 0 {
		t.Errorf("%d 段新数据乱了次序", v.reordered)
	}
	if v.back > 0 {
		t.Errorf("%d 个包的确认号比前面的小", v.back)
	}
	if v.old > 0 {
		t.Errorf("%d 个确认包的序号比已经送到的数据旧，网站不理这样的", v.old)
	}
	// A website drops data stamped more than one tick earlier than what it has seen.
	if v.stale > time.Millisecond {
		t.Errorf("有个包的时间戳比前面的旧 %s 毫秒", ms(v.stale))
	}
	ahead, behind := l.drift(c)
	t.Logf("时间戳的时钟：最多快 %s 毫秒，一般慢 %.1f 毫秒", ms(ahead), float64(behind)/1e6)
	late := 2 * time.Millisecond // the first may leave, which the others are compared with
	if testing.Short() {         // an emulated machine, which stands still now and then
		late = 5 * time.Millisecond
	}
	if ahead > late || behind > 2*time.Millisecond {
		t.Errorf("时间戳的时钟不稳")
	}
	if n := l.misnumbered(c); n > 0 && !(l.offload && v.repeats > 0) { // what is lost takes its number with it
		t.Errorf("%d 个包的编号没有接着前一个", n)
	}
	if v.repeat < l.trip-slack {
		n, how := l.overtaken(c)
		t.Logf("离开时就在更新的数据后面的有 %d 段：%s", n, how)
		t.Log(v.soonest)
	}
}

func TestHello(t *testing.T) {
	for _, tc := range []struct {
		name, network string
		opt           labOptions
	}{
		{"today", "tcp4", labOptions{plain: true}},
		{"aligned", "tcp4", labOptions{}},
		{"aligned over IPv6", "tcp6", labOptions{}},
		{"aligned without timestamps", "tcp4", labOptions{noStamps: true}},
		{"aligned, far", "tcp4", labOptions{away: 330 * time.Millisecond}},
		{"reality today", "tcp4", labOptions{plain: true, line: "reality"}},
		{"reality", "tcp4", labOptions{line: "reality"}},
		{"naive today", "tcp4", labOptions{plain: true, line: "naive"}},
		{"naive", "tcp4", labOptions{line: "naive"}},
		{"naive behind reality", "tcp4", labOptions{line: "naive behind reality"}},
		{"naive behind reality and a proxy", "tcp4", labOptions{line: "naive behind reality and a proxy"}},
		{"reality, two relays", "tcp4", labOptions{line: "reality, two relays"}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, tc.opt)
			var wire *timed
			serve, browse := chat(6, 30*time.Millisecond)
			c := l.visit(tc.network, func(c *tls.Conn, w *timed) { wire = w; serve(c, w) }, browse)
			v := judge(l.dump.of(portOf(c)), l.trip)
			answers := wire.took()
			t.Log(table("网站内核报的最小延迟 "+ms(minRTT(c))+" 毫秒",
				"加密握手往返 "+ms(answers[0])+" 毫秒，hello 的应答最快 "+ms(least(answers[1:]))+" 毫秒", v.String()))
			if tc.opt.plain {
				if v.ack > 20*time.Millisecond {
					t.Errorf("没对齐时也看不出差别，测试环境不对")
				}
				return
			}
			check(t, l, c, v)
			if got := minRTT(c); got < l.trip-slack {
				t.Errorf("网站内核报的最小延迟是 %s 毫秒", ms(got))
			}
			// What a website compares: the round trip of TCP and that of TLS on top of it.
			if gap := least(answers) - minRTT(c); gap > 25*time.Millisecond {
				t.Errorf("加密应答比连接延迟多 %s 毫秒", ms(gap))
			}
		})
	}
}

// TestAnswerTakesAck compares with a visitor who gets to the website by themselves. Who answers at once
// has their answers acknowledge what the website says; when none comes, their kernel does so 40 ms
// late, and at once from then on.
func TestAnswerTakesAck(t *testing.T) {
	for _, tc := range []struct {
		name string
		opt  labOptions
	}{{"direct", labOptions{direct: true}}, {"aligned", labOptions{}}, {"aligned, near", labOptions{away: 12 * time.Millisecond}}} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, tc.opt)
			const answered, unanswered = 6, 3
			serve, browse := chat(answered, 30*time.Millisecond)
			c := l.visit("tcp4", func(c *tls.Conn, w *timed) {
				serve(c, w)
				for range unanswered {
					_, _ = io.WriteString(c, "hello?\n")
					time.Sleep(l.trip + 100*time.Millisecond)
				}
			}, func(c *tls.Conn) {
				browse(c)
				_, _ = io.ReadFull(c, make([]byte, unanswered*len("hello?\n")))
			})
			es := exchanges(l.dump.of(portOf(c)))
			es = es[len(es)-answered-unanswered:]
			rows := []string{}
			for i, e := range es {
				late := e.acked - l.trip
				rows = append(rows, fmt.Sprintf("第 %d 句：确认 %s，应答 %s 毫秒", i+1, ms(e.acked), ms(e.answered)))
				switch {
				case i < answered:
					if e.acked != e.answered {
						t.Errorf("第 %d 句的确认没有和应答一起来", i+1)
					}
				case i == answered:
					if late < 40*time.Millisecond-slack || late > 55*time.Millisecond {
						t.Errorf("没人应答的第一句，过了访客的距离又 %s 毫秒才确认，应该是 40 多", ms(late))
					}
				case late < -slack || late > 10*time.Millisecond:
					t.Errorf("没人应答的第 %d 句，过了访客的距离又 %s 毫秒才确认，应该马上", i-answered+1, ms(late))
				}
			}
			t.Log(table(rows...))
			if !tc.opt.direct {
				check(t, l, c, judge(l.dump.of(portOf(c)), l.trip))
			}
		})
	}
}

// TestUploadPace has the visitor send more than they may at first. How soon after the website lets
// them go on the rest comes shows how far away it was kept: the website may say so by its window,
// which it can make as small as it likes, or by its acknowledgments, that TCP starts out slowly by.
func TestUploadPace(t *testing.T) {
	for _, tc := range []struct {
		name string
		opt  labOptions
	}{{"narrow, direct", labOptions{direct: true, narrow: true}}, {"narrow", labOptions{narrow: true}}, {"narrow, naive", labOptions{line: "naive", narrow: true}},
		{"wide, today", labOptions{plain: true, line: "naive"}}, {"wide, direct", labOptions{direct: true}}, {"wide", labOptions{}}, {"wide, naive", labOptions{line: "naive"}}} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, tc.opt)
			size := 600 << 10
			if tc.opt.narrow {
				size = 40 << 10
			}
			var took time.Duration
			once := func() *net.TCPConn {
				return l.visit("tcp4", func(c *tls.Conn, w *timed) {
					start := time.Now()
					if n, err := io.CopyN(io.Discard, c, int64(size)); err != nil {
						t.Errorf("上传到 %d 字节断了：%v", n, err)
					}
					took = time.Since(start)
					_, _ = c.Write([]byte{1})
				}, func(c *tls.Conn) {
					_, _ = c.Write(make([]byte, size))
					_, _ = io.ReadFull(c, make([]byte, 1))
				})
			}
			if tc.opt.line == "naive" {
				once() // over the one connection of all to the first server, which is past starting slowly then
			}
			c := once()
			v, kernel := let(l.dump.of(portOf(c))), time.Duration(info(c).Rcv_rtt)*time.Microsecond
			t.Logf("\n  %d KB 用了 %s 毫秒；窗口放行以后最快 %s 毫秒就来了，慢启动放行以后最快 %s 毫秒；网站内核估的上传往返 %s 毫秒",
				size>>10, ms(took), ms(v.window), ms(v.start), ms(kernel))
			if tc.opt.narrow && v.window < 0 {
				t.Error("没有等过窗口，这一项没测到东西")
			}
			for what, d := range map[string]time.Duration{"窗口放行": v.window, "慢启动放行": v.start, "网站内核估的往返": kernel} {
				if !tc.opt.plain && d > 0 && d < l.trip-slack {
					t.Errorf("%s以后 %s 毫秒就来了，访客至少要 %s 毫秒", what, ms(d), ms(l.trip))
				} else if tc.opt.plain && d > l.trip/2 {
					t.Errorf("没对齐时也看不出差别，测试环境不对：%s %s 毫秒", what, ms(d))
				}
			}
		})
	}
}

// TestOlder has one program of the chain be from before this, as while servers are updated one after
// another. With the switches on everywhere, visitors must get to websites as they did; those see what
// they saw before.
func TestOlder(t *testing.T) {
	for _, tc := range []struct{ line, old string }{
		{"reality", "exit"}, {"reality", "relay"}, {"naive", "exit"}, {"naive", "relay"}, {"naive", "caddy"},
		{"naive behind reality", "relay"}, {"naive behind reality", "caddy"},
	} {
		t.Run(tc.line+", old "+tc.old, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, labOptions{line: tc.line, old: tc.old})
			for i := range 8 {
				// The website answers each time with what it got, to the byte.
				sent := make([]byte, 1<<uint(2*i))
				_, _ = rand.Read(sent)
				got := make(chan []byte, 1)
				c := l.visit("tcp4", func(c *tls.Conn, _ *timed) {
					b := make([]byte, len(sent))
					_, _ = io.ReadFull(c, b)
					_, _ = c.Write(b)
				}, func(c *tls.Conn) {
					go func() { _, _ = c.Write(sent) }()
					b := make([]byte, len(sent))
					_, _ = io.ReadFull(c, b)
					got <- b
				})
				if !bytes.Equal(<-got, sent) {
					t.Fatalf("%d 个字节没有原样来回", len(sent))
				}
				if i == 0 {
					if v := judge(l.dump.of(portOf(c)), l.trip); v.ack > 20*time.Millisecond {
						t.Errorf("确认用了 %s 毫秒，应该和以前一样", ms(v.ack))
					}
				}
			}
		})
	}
}

// TestProbes sends what a website would to make the server's kernel answer by itself.
func TestProbes(t *testing.T) {
	for _, tc := range []struct {
		name string
		opt  labOptions
	}{{"today", labOptions{plain: true}}, {"aligned", labOptions{}}} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, tc.opt)
			serve, browse := chat(1, 0)
			hold := make(chan struct{})
			var once sync.Once
			release := func() { once.Do(func() { close(hold) }) }
			defer release()
			var visitor *tls.Conn
			c := l.visit("tcp4", serve, func(c *tls.Conn) { visitor = c; browse(c) })
			port := portOf(c)
			time.Sleep(300 * time.Millisecond)
			took := map[string]time.Duration{}
			names := []string{"保活探测", "编造的确认号", "窗口外的数据", "重复发过的数据", "关掉以后再发数据"}
			seq := func(tcp []byte, by int32) {
				binary.BigEndian.PutUint32(tcp[4:], binary.BigEndian.Uint32(tcp[4:])+uint32(by))
			}
			took[names[0]] = l.probe(port, time.Second, func(tcp []byte) { seq(tcp, -1) }, "")
			time.Sleep(600 * time.Millisecond) // the kernel answers such probes only so often
			took[names[1]] = l.probe(port, time.Second, func(tcp []byte) {
				binary.BigEndian.PutUint32(tcp[8:], binary.BigEndian.Uint32(tcp[8:])+100000)
			}, "")
			time.Sleep(600 * time.Millisecond)
			took[names[2]] = l.probe(port, time.Second, func(tcp []byte) { seq(tcp, 1<<30) }, "hello")
			time.Sleep(600 * time.Millisecond)
			took[names[3]] = l.probe(port, time.Second, func(tcp []byte) { seq(tcp, -5) }, "hello")
			_ = visitor.NetConn().Close()
			_ = c.Close()
			time.Sleep(700 * time.Millisecond)
			took[names[4]] = l.probe(port, time.Second, func(tcp []byte) { seq(tcp, 1000) }, "hello")
			rows := []string{}
			for _, n := range names {
				rows = append(rows, n+"："+ms(took[n])+" 毫秒")
				if !tc.opt.plain && took[n] >= 0 && took[n] < l.trip-slack {
					t.Errorf("%s %s 毫秒就回了", n, ms(took[n]))
				}
				if tc.opt.plain && took[n] < 0 {
					t.Errorf("%s没有回应，这一项没测到东西", n)
				}
			}
			t.Log(table(rows...))
		})
	}
}

// TestDownload has the visitor ask small questions while a large file comes down, which is where
// an ACK that rides on their data would give away how near the server is.
func TestDownload(t *testing.T) {
	const often, seldom = 37 * time.Millisecond, 400 * time.Millisecond
	for _, tc := range []struct {
		name  string
		opt   labOptions
		every time.Duration
	}{{"today", labOptions{plain: true, rate: "300mbit"}, often}, {"aligned", labOptions{rate: "300mbit"}, often},
		{"aligned, offloaded", labOptions{rate: "300mbit", offload: true}, often},
		{"today, asked seldom", labOptions{plain: true, rate: "300mbit"}, seldom}, {"aligned, asked seldom", labOptions{rate: "300mbit"}, seldom}} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, tc.opt)
			size := 60 << 20
			if testing.Short() {
				size = 8 << 20
			}
			var asked []time.Duration
			var took time.Duration
			c := l.visit("tcp4", func(c *tls.Conn, _ *timed) {
				var mu sync.Mutex
				go func() {
					// Each question carries when it was asked; the lab's machines share a clock.
					b := make([]byte, 8)
					for {
						if _, err := io.ReadFull(c, b); err != nil {
							return
						}
						mu.Lock()
						asked = append(asked, time.Duration(time.Now().UnixNano()-int64(binary.BigEndian.Uint64(b))))
						mu.Unlock()
					}
				}()
				buf := make([]byte, 256<<10)
				for n := 0; n < size; n += len(buf) {
					if _, err := c.Write(buf); err != nil {
						return
					}
				}
				_ = c.CloseWrite()
				time.Sleep(400 * time.Millisecond)
				mu.Lock()
				defer mu.Unlock()
			}, func(c *tls.Conn) {
				_ = c.Handshake()
				stop := make(chan struct{})
				go func() {
					for {
						select {
						case <-stop:
							return
						case <-time.After(tc.every):
							_, _ = c.Write(binary.BigEndian.AppendUint64(nil, uint64(time.Now().UnixNano())))
						}
					}
				}()
				start := time.Now()
				n, _ := io.Copy(io.Discard, c)
				took = time.Since(start)
				close(stop)
				if n != int64(size) {
					t.Errorf("下载到 %d 字节，应有 %d", n, size)
				}
			})
			v := judge(l.dump.of(portOf(c)), l.trip)
			counts, _ := l.at.Counts()
			ti := info(c)
			t.Logf("\n  %d MB 用了 %.2f 秒，平均 %.0f 兆比特每秒；同时发出的 %d 个小请求，单程中间值 %s、最慢 %s 毫秒\n  %s\n  网站重发了 %d 段；内核程序：%+v",
				size>>20, took.Seconds(), float64(size)*8/took.Seconds()/1e6, len(asked), ms(middle(asked)), ms(maxOf(asked)), v, ti.Total_retrans, counts)
			if !tc.opt.plain {
				check(t, l, c, v)
				if ti.Total_retrans > 0 {
					t.Errorf("线路不丢包，网站却重发了 %d 段", ti.Total_retrans)
				}
			}
		})
	}
}

func maxOf(ds []time.Duration) time.Duration {
	m := time.Duration(-1)
	for _, d := range ds {
		m = max(m, d)
	}
	return m
}

// TestPage is what it costs: how long a visitor waits for pages of a few sizes, each on a
// connection of its own. It checks nothing.
func TestPage(t *testing.T) {
	for _, tc := range []struct {
		name string
		opt  labOptions
	}{{"today", labOptions{plain: true, rate: "300mbit"}}, {"aligned", labOptions{rate: "300mbit"}}, {"direct", labOptions{direct: true, rate: "300mbit"}},
		{"far today", labOptions{plain: true, away: 330 * time.Millisecond}}, {"far", labOptions{away: 330 * time.Millisecond}}, {"far direct", labOptions{direct: true, away: 330 * time.Millisecond}}} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, tc.opt)
			rows := []string{}
			for _, size := range []int{10 << 10, 100 << 10, 1 << 20, 10 << 20} {
				var took []time.Duration
				why := ""
				tries := 3
				if tc.opt.away != 0 {
					tries = 1
				}
				for range tries {
					start := time.Now()
					c := l.visit("tcp4", func(c *tls.Conn, _ *timed) {
						b := make([]byte, 1)
						_, _ = io.ReadFull(c, b)
						_, _ = c.Write(make([]byte, size))
						_ = c.CloseWrite()
					}, func(c *tls.Conn) {
						_, _ = c.Write([]byte{1})
						if n, _ := io.Copy(io.Discard, c); n != int64(size) {
							t.Errorf("收到 %d 字节，应有 %d", n, size)
						}
						took = append(took, time.Since(start))
					})
					ti := info(c)
					why += fmt.Sprintf("  [窗口 %d 门限 %d 忙 %d 等收方 %d 等发送缓冲 %d 毫秒 重发 %d]", ti.Snd_cwnd, ti.Snd_ssthresh,
						ti.Busy_time/1000, ti.Rwnd_limited/1000, ti.Sndbuf_limited/1000, ti.Total_retrans)
				}
				rows = append(rows, fmt.Sprintf("%5d KB：%s 毫秒 %s", size>>10, ms(middle(took)), why))
			}
			t.Log(table(rows...))
		})
	}
}

// TestUploadLoss sends a file up a line that drops packets, so the kernel has to repeat some, and
// has the website answer as it goes.
func TestUploadLoss(t *testing.T) {
	for _, tc := range []struct {
		name string
		opt  labOptions
	}{{"today", labOptions{plain: true, loss: "0.5%"}}, {"direct", labOptions{direct: true, loss: "0.5%"}},
		{"aligned", labOptions{loss: "0.5%"}}, {"aligned, nothing lost", labOptions{}},
		{"aligned, far", labOptions{loss: "0.5%", away: 330 * time.Millisecond}}, {"aligned, far, nothing lost", labOptions{away: 330 * time.Millisecond}},
		{"today, far, nothing lost", labOptions{plain: true, away: 330 * time.Millisecond}},
		{"aligned, offloaded", labOptions{loss: "0.5%", offload: true}}, {"aligned, offloaded, nothing lost", labOptions{offload: true}}} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, tc.opt)
			size := 12 << 20
			if testing.Short() || tc.opt.loss != "" && !tc.opt.plain { // at this distance the losses leave little speed
				size = 2 << 20
			}
			var took time.Duration
			c := l.visit("tcp4", func(c *tls.Conn, _ *timed) {
				start := time.Now()
				buf := make([]byte, 64<<10)
				for n := 0; n < size; {
					m, err := c.Read(buf)
					if err != nil {
						t.Errorf("上传到 %d 字节断了：%v", n, err)
						return
					}
					if n>>18 != (n+m)>>18 {
						_, _ = io.WriteString(c, "got it\n")
					}
					n += m
				}
				took = time.Since(start)
			}, func(c *tls.Conn) {
				go func() { _, _ = io.Copy(io.Discard, c) }()
				buf := make([]byte, 64<<10)
				for n := 0; n < size; n += len(buf) {
					if _, err := c.Write(buf); err != nil {
						return
					}
				}
			})
			v := judge(l.dump.of(portOf(c)), l.trip)
			if l.up != nil {
				if ti := info(l.up); ti != nil {
					t.Logf("落地机的内核以为丢了 %d 段，窗口 %d，门限 %d", ti.Total_retrans, ti.Snd_cwnd, ti.Snd_ssthresh)
					// A probe or two, when data waited for a while: those get no further than the program.
					if !tc.opt.plain && tc.opt.loss == "" && ti.Total_retrans > 2 {
						t.Errorf("线路不丢包，落地机的内核却重发了 %d 段", ti.Total_retrans)
					}
				}
			}
			t.Logf("\n  %d MB 用了 %.2f 秒\n  %s\n  不到一个往返就补发的：%v", size>>20, took.Seconds(), v, v.sooner)
			if !tc.opt.plain && !tc.opt.direct {
				check(t, l, c, v)
				if v.twice > max(0, v.repeats/100) {
					t.Errorf("网站已经收到的数据又发了 %d 段：%s", v.twice, v.again)
				}
			}
		})
	}
}

// TestStalledReader fills every buffer to the visitor and lets the website knock on the window.
func TestStalledReader(t *testing.T) {
	for _, tc := range []struct {
		name string
		opt  labOptions
	}{{"today", labOptions{plain: true, buffers: 1 << 20}}, {"aligned", labOptions{buffers: 1 << 20}}} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			l := newLab(t, tc.opt)
			const size = 12 << 20
			var sent atomic.Int64
			c := l.visit("tcp4", func(c *tls.Conn, _ *timed) {
				buf := make([]byte, 64<<10)
				for n := 0; n < size; n += len(buf) {
					if _, err := c.Write(buf); err != nil {
						return
					}
					sent.Add(1)
				}
				_ = c.CloseWrite()
			}, func(c *tls.Conn) {
				_ = c.Handshake()
				// Until nothing more goes in, and long enough after for a knock or two.
				for still, was := 0, int64(0); still < 20; time.Sleep(100 * time.Millisecond) {
					if n := sent.Load(); n > 0 && n == was {
						still++
					} else {
						still, was = 0, n
					}
				}
				if n, err := io.Copy(io.Discard, c); n != size {
					t.Errorf("收到 %d 字节，应有 %d：%v", n, size, err)
				}
			})
			v := judge(l.dump.of(portOf(c)), l.trip)
			t.Log(table(v.String(), fmt.Sprintf("其中 %d 个包说“没地方放了”", v.shut)))
			if v.shut == 0 {
				t.Errorf("缓冲没有填满，这一项没测到东西")
			}
			if !tc.opt.plain {
				check(t, l, c, v)
			}
		})
	}
}

// TestUnmarked makes sure a connection Xray did not mark is left as it is, on the ports of one
// it did.
func TestUnmarked(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	ln := l.listen(l.site, "11.77.1.2:0")
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go func() { _, _ = io.Copy(c, c); c.Close() }()
		}
	}()
	c, err := l.dial(l.exit, ln.Addr().String(), 0)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	b := make([]byte, 1)
	for range 5 {
		_, _ = c.Write(b)
		if _, err := io.ReadFull(c, b); err != nil {
			t.Fatal(err)
		}
	}
	v := judge(l.dump.of(c.LocalAddr().(*net.TCPAddr).Port), l.trip)
	if v.ack > l.trip/2 || v.handshake > l.trip/2 {
		t.Errorf("没有标记的连接也被拖慢了：%s", v)
	}
	if n, _ := l.at.Counts(); n.Conns != 0 {
		t.Errorf("没有标记的连接也记了账：%+v", n)
	}
	m, err := l.dial(l.exit, ln.Addr().String(), l.trip)
	if err != nil {
		t.Fatal(err)
	}
	defer m.Close()
	plain, marked := l.sent(c), l.sent(m)
	if len(plain) == 0 || !bytes.Equal(plain, marked) {
		t.Errorf("标记过的连接，第一个包和没标记的不一样：\n%x\n%x", plain, marked)
	}
}
