package pathrtt

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"encoding/binary"
	"fmt"
	"io"
	"math/big"
	"net"
	"os"
	"os/exec"
	"runtime"
	"sync"
	"syscall"
	"testing"
	"time"

	"github.com/vishvananda/netns"
	"golang.org/x/sys/unix"
)

// Run it on one processor, a container with --cpuset-cpus: with more, the lab's own links put
// packets out of order now and then, which no website's would.
//
// lab is four machines on one: a visitor, the server they connect to, the server at the end of
// the chain, and a website, each a network namespace. The visitor is an ocean away and the other
// three are close to each other. The addresses are ones a server takes for public; nothing leaves
// the namespaces.
type lab struct {
	t                          *testing.T
	id                         string
	visitor, relay, exit, site netns.NsHandle
	at                         *Attached
	up                         net.Conn // the last server's newest connection to the website
	aligned, direct, offload   bool
	trip                       time.Duration                       // how long the visitor's answer takes to reach the website, the least one may see
	through                    func(addr string) (net.Conn, error) // how the visitor goes, with real servers
	dump                       *capture                            // at the website
	card                       net.HardwareAddr                    // the last server's, on the line to it
	wire                       *capture                            // where the last server's packets leave it
}

const (
	visitorTrip = 137 * time.Millisecond  // visitor to relay and back
	exitTrip    = 4500 * time.Microsecond // relay to exit and back
	siteTrip    = 4 * time.Millisecond    // exit to website and back
)

type labOptions struct {
	away     time.Duration // how far the visitor is from the first server, visitorTrip if 0
	plain    bool          // leave the connections unmarked, as things are today
	direct   bool          // no servers in between: what anyone that far away looks like
	loss     string        // netem loss from the exit to the website
	noStamps bool          // the website does not speak TCP timestamps
	rate     string        // netem rate of the visitor's own line
	buffers  int           // the most a socket may hold, 32 MiB if 0
	narrow   bool          // the website takes a few kilobytes at a time
	offload  bool          // the last server's network card cuts what it sends to size, and joins what comes
	queues   int           // how many that card sends by, 1 if 0
	line     string        // run the real servers, and connect to a line of this kind; see serveChain
	old      string        // which of those is from before this; see serveChain
}

func newLab(t *testing.T, opt labOptions) *lab {
	t.Helper()
	if os.Getenv("PATHRTT_LAB") == "" {
		t.Skip("needs root on Linux and PATHRTT_LAB=1")
	}
	id := fmt.Sprintf("%x", time.Now().UnixNano()&0xfffffff)
	loss, rate := "", ""
	if opt.loss != "" {
		loss = "loss " + opt.loss
	}
	if opt.rate != "" {
		rate = "rate " + opt.rate
	}
	if opt.buffers == 0 {
		opt.buffers = 32 << 20
	}
	if opt.away == 0 {
		opt.away = visitorTrip
	}
	opt.queues = max(opt.queues, 1)
	script := fmt.Sprintf(`set -e
for n in v r e w s; do ip netns add ${n}%[1]s; ip -n ${n}%[1]s link set dev lo up; done
link() { ip link add $2 netns ${1}%[1]s ${5:+numtxqueues $5} type veth peer name $4 netns ${3}%[1]s; ip -n ${1}%[1]s link set dev $2 up; ip -n ${3}%[1]s link set dev $4 up; }
link v vis0 r rel0; link r rel1 e exit0; link e eth0 w wa %[8]d; link w wb s eth0
ip -n v%[1]s addr add 11.77.3.2/24 dev vis0;   ip -n r%[1]s addr add 11.77.3.1/24 dev rel0
ip -n r%[1]s addr add 11.77.2.1/24 dev rel1;  ip -n e%[1]s addr add 11.77.2.2/24 dev exit0
ip -n e%[1]s addr add 11.77.1.1/24 dev eth0; ip -n s%[1]s addr add 11.77.1.2/24 dev eth0
ip -n e%[1]s addr add 2a77::1/64 dev eth0 nodad; ip -n s%[1]s addr add 2a77::2/64 dev eth0 nodad
ip -n w%[1]s link add br0 type bridge; ip -n w%[1]s link set dev wa master br0; ip -n w%[1]s link set dev wb master br0; ip -n w%[1]s link set dev br0 up
tc -n v%[1]s qdisc add dev vis0 root netem limit 200000 delay %[2]dus %[6]s
tc -n r%[1]s qdisc add dev rel0 root netem limit 200000 delay %[2]dus %[6]s
tc -n r%[1]s qdisc add dev rel1 root netem limit 200000 delay %[3]dus
tc -n e%[1]s qdisc add dev exit0 root netem limit 200000 delay %[3]dus
tc -n w%[1]s qdisc add dev wa root netem limit 200000 delay %[4]dus rate 1gbit
tc -n w%[1]s qdisc add dev wb root netem limit 200000 delay %[4]dus rate 1gbit %[5]s
for n in v r e s; do ip netns exec ${n}%[1]s sysctl -qw net.ipv4.tcp_rmem="4096 131072 %[7]d" net.ipv4.tcp_wmem="4096 131072 %[7]d"; done
# Real checksums and segments the size of the wire's, so that a header mended wrongly is dropped.
ip netns exec e%[1]s ethtool -K eth0 tx off >/dev/null; ip netns exec s%[1]s ethtool -K eth0 tx off gro off >/dev/null
`, id, opt.away.Microseconds()/2, exitTrip.Microseconds()/2, siteTrip.Microseconds()/2, loss, rate, opt.buffers, opt.queues)
	// The last server is set up as ours are, where the kernel has BBR.
	script += fmt.Sprintf(`if grep -qw bbr /proc/sys/net/ipv4/tcp_available_congestion_control; then
ip netns exec e%[1]s sysctl -qw net.ipv4.tcp_congestion_control=bbr; tc -n e%[1]s qdisc add dev eth0 root fq; fi
`, id)
	if opt.queues > 1 {
		script += fmt.Sprintf("tc -n e%s qdisc replace dev eth0 root handle 5: mq\n", id)
	}
	if opt.offload {
		// The kernel does here what the card would, on the way out of wc and into eth0.
		script += fmt.Sprintf(`link w wc w wd; ip -n w%[1]s link add br1 type bridge; ip -n w%[1]s link set dev br1 up
ip -n w%[1]s link set dev wc master br0; ip -n w%[1]s link set dev wd master br1; ip -n w%[1]s link set dev wb master br1
ip netns exec e%[1]s ethtool -K eth0 tx on tso on gro on >/dev/null
for d in wa wc; do ip netns exec w%[1]s ethtool -K $d tx off tso off >/dev/null; done
`, id)
	}
	if opt.direct {
		opt.plain = true
		script += fmt.Sprintf(`for n in r e; do ip netns exec ${n}%[1]s sysctl -qw net.ipv4.ip_forward=1; done
ip -n v%[1]s route add default via 11.77.3.1; ip -n r%[1]s route add 11.77.1.0/24 via 11.77.2.2
ip -n e%[1]s route add 11.77.3.0/24 via 11.77.2.1; ip -n s%[1]s route add default via 11.77.1.1
`, id)
	}
	// An idle processor's timers run on others, and what those send would wait in a line apart,
	// which no network card has: keep what arrives on one.
	script += fmt.Sprintf(`only=$(sed -n 's/^Cpus_allowed:[[:space:]]*//p' /proc/self/status)
for n in v r e w s; do ip netns exec ${n}%[1]s sh -c "for f in /sys/class/net/*/queues/rx-*/rps_cpus; do echo $only > \$f; done"; done
`, id)
	// So that no first packet waits for an address to be resolved.
	script += fmt.Sprintf(`ip netns exec v%[1]s ping -qc1 -W2 11.77.3.1 & ip netns exec r%[1]s ping -qc1 -W2 11.77.2.2 &
ip netns exec e%[1]s ping -qc1 -W2 11.77.1.2 & ip netns exec e%[1]s ping -qc1 -W2 2a77::2 & wait
`, id)
	if opt.noStamps {
		script += "ip netns exec s" + id + " sysctl -qw net.ipv4.tcp_timestamps=0\n"
	}
	if opt.narrow {
		script += "ip netns exec s" + id + " sysctl -qw net.ipv4.tcp_rmem='4096 12288 12288'\n"
	}
	if out, err := exec.Command("sh", "-c", script).CombinedOutput(); err != nil {
		t.Fatalf("lab: %v\n%s", err, out)
	}
	l := &lab{t: t, id: id, aligned: !opt.plain, direct: opt.direct, offload: opt.offload, trip: opt.away + exitTrip + siteTrip}
	for _, n := range []struct {
		name string
		to   *netns.NsHandle
	}{{"v", &l.visitor}, {"r", &l.relay}, {"e", &l.exit}, {"s", &l.site}} {
		h, err := netns.GetFromName(n.name + id)
		if err != nil {
			t.Fatal(err)
		}
		*n.to = h
	}
	t.Cleanup(func() {
		_ = exec.Command("sh", "-c", "for n in v r e w s; do ip netns del ${n}"+id+"; done").Run()
	})
	l.in(l.exit, func() {
		var err error
		if l.at, err = Attach("eth0"); err != nil {
			t.Fatal(err)
		}
	})
	l.in(l.site, func() { l.dump = newCapture(t, "eth0") })
	l.in(l.exit, func() {
		l.wire = newCapture(t, "eth0")
		if ifi, err := net.InterfaceByName("eth0"); err == nil {
			l.card = ifi.HardwareAddr
		}
	})
	if opt.line != "" {
		l.serveChain(opt.line, opt.old)
	} else {
		l.serveRelay()
		l.serveExit()
	}
	l.in(l.exit, func() {
		cc, _ := os.ReadFile("/proc/sys/net/ipv4/tcp_congestion_control")
		t.Logf("落地机的发包算法：%s", cc)
	})
	return l
}

// in runs f with its thread in namespace ns; a socket stays in the namespace it was made in.
func (l *lab) in(ns netns.NsHandle, f func()) {
	l.t.Helper()
	done := make(chan struct{})
	go func() {
		defer close(done)
		runtime.LockOSThread() // never unlocked: the thread ends with the goroutine
		if err := netns.Set(ns); err != nil {
			l.t.Error(err)
			return
		}
		f()
	}()
	<-done
}

func (l *lab) listen(ns netns.NsHandle, addr string) net.Listener {
	var ln net.Listener
	l.in(ns, func() {
		var err error
		if ln, err = net.Listen("tcp", addr); err != nil {
			l.t.Error(err)
		}
	})
	if ln == nil {
		l.t.FailNow()
	}
	l.t.Cleanup(func() { ln.Close() })
	return ln
}

func (l *lab) dial(ns netns.NsHandle, addr string, trip time.Duration) (c net.Conn, err error) {
	l.in(ns, func() {
		d := net.Dialer{Timeout: 10 * time.Second}
		if trip != 0 {
			d.Control = func(_, _ string, raw syscall.RawConn) error {
				var serr error
				err := raw.Control(func(fd uintptr) { serr = setTrip(int(fd), trip) })
				if err != nil {
					return err
				}
				return serr
			}
		}
		c, err = d.DialContext(context.Background(), "tcp", addr)
	})
	if err == nil && trip != 0 {
		var raw syscall.RawConn
		if raw, err = c.(*net.TCPConn).SyscallConn(); err == nil {
			_ = raw.Control(func(fd uintptr) { err = widen(int(fd)) })
		}
	}
	return c, err
}

func info(c net.Conn) *unix.TCPInfo {
	raw, err := c.(*net.TCPConn).SyscallConn()
	if err != nil {
		return nil
	}
	var ti *unix.TCPInfo
	_ = raw.Control(func(fd uintptr) { ti, _ = unix.GetsockoptTCPInfo(int(fd), unix.IPPROTO_TCP, unix.TCP_INFO) })
	return ti
}

func minRTT(c net.Conn) time.Duration {
	ti := info(c)
	if ti == nil {
		return 0
	}
	return time.Duration(ti.Min_rtt) * time.Microsecond
}

// pipe copies both ways as a proxy does, passing on the end of each direction.
func pipe(a, b net.Conn) {
	var wg sync.WaitGroup
	for _, d := range [][2]net.Conn{{a, b}, {b, a}} {
		wg.Go(func() {
			_, err := io.CopyBuffer(struct{ io.Writer }{d[0]}, struct{ io.Reader }{d[1]}, make([]byte, 64<<10))
			if err != nil {
				a.Close()
				b.Close()
				return
			}
			_ = d[0].(*net.TCPConn).CloseWrite()
		})
	}
	wg.Wait()
	a.Close()
	b.Close()
}

// serveRelay stands in for the first server: it tells the exit how far away the visitor is.
func (l *lab) serveRelay() {
	ln := l.listen(l.relay, "11.77.3.1:443")
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go func() {
				head := make([]byte, 64)
				if _, err := io.ReadFull(c, head); err != nil {
					c.Close()
					return
				}
				binary.BigEndian.PutUint32(head[60:], uint32(minRTT(c)/time.Microsecond))
				up, err := l.dial(l.relay, "11.77.2.2:28107", 0)
				if err != nil {
					c.Close()
					return
				}
				_, _ = up.Write(head)
				pipe(c, up)
			}()
		}
	}()
}

// serveExit stands in for the last server: it adds its own way to the relay and marks the socket.
func (l *lab) serveExit() {
	ln := l.listen(l.exit, "11.77.2.2:28107")
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go func() {
				head := make([]byte, 64)
				if _, err := io.ReadFull(c, head); err != nil {
					c.Close()
					return
				}
				trip := time.Duration(0)
				if l.aligned {
					trip = time.Duration(binary.BigEndian.Uint32(head[60:]))*time.Microsecond + minRTT(c)
				}
				up, err := l.dial(l.exit, string(head[1:1+head[0]]), trip)
				if err != nil {
					c.Close()
					return
				}
				l.up = up
				pipe(c, up)
			}()
		}
	}()
}

// echo has the website send back what it gets on every connection to the address returned.
func (l *lab) echo(addr string) string {
	ln := l.listen(l.site, addr)
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go func() { _, _ = io.Copy(c, c); c.Close() }()
		}
	}()
	return ln.Addr().String()
}

// ask sends a byte to an echo, and says how long it took to come back.
func ask(c net.Conn, wait time.Duration) (time.Duration, error) {
	b, start := []byte{1}, time.Now()
	_ = c.SetDeadline(start.Add(wait))
	if _, err := c.Write(b); err != nil {
		return 0, err
	}
	_, err := io.ReadFull(c, b)
	return time.Since(start), err
}

// open connects the visitor to the website at addr through both servers.
func (l *lab) open(addr string) (net.Conn, error) {
	if l.direct {
		return l.dial(l.visitor, addr, 0)
	}
	if l.through != nil {
		return l.through(addr)
	}
	c, err := l.dial(l.visitor, "11.77.3.1:443", 0)
	if err != nil {
		return nil, err
	}
	head := make([]byte, 64)
	head[0] = byte(copy(head[1:], addr))
	_, err = c.Write(head)
	return c, err
}

// timed notes how long each answer took that came after something was written.
type timed struct {
	net.Conn
	mu      sync.Mutex
	wrote   time.Time
	answers []time.Duration
}

func (c *timed) Write(p []byte) (int, error) {
	n, err := c.Conn.Write(p)
	c.mu.Lock()
	c.wrote = time.Now()
	c.mu.Unlock()
	return n, err
}

func (c *timed) Read(p []byte) (int, error) {
	n, err := c.Conn.Read(p)
	c.mu.Lock()
	if n > 0 && !c.wrote.IsZero() {
		c.answers = append(c.answers, time.Since(c.wrote))
		c.wrote = time.Time{}
	}
	c.mu.Unlock()
	return n, err
}

func (c *timed) took() []time.Duration {
	c.mu.Lock()
	defer c.mu.Unlock()
	return append([]time.Duration(nil), c.answers...)
}

var labCert = sync.OnceValue(func() tls.Certificate { return certFor("site.test") })

func certFor(domain string) tls.Certificate {
	key, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	tmpl := &x509.Certificate{SerialNumber: big.NewInt(1), DNSNames: []string{domain}, NotAfter: time.Now().Add(time.Hour),
		IsCA: true, BasicConstraintsValid: true}
	der, _ := x509.CreateCertificate(rand.Reader, tmpl, tmpl, &key.PublicKey, key)
	return tls.Certificate{Certificate: [][]byte{der}, PrivateKey: key}
}

// visit opens one TLS connection from the visitor to a website that runs serve on it, and runs
// browse on the visitor's side. It returns the website's TCP connection.
func (l *lab) visit(network string, serve func(c *tls.Conn, wire *timed), browse func(c *tls.Conn)) *net.TCPConn {
	l.t.Helper()
	host := "11.77.1.2"
	if network == "tcp6" {
		host = "2a77::2"
	}
	ln := l.listen(l.site, net.JoinHostPort(host, "0"))
	served := make(chan *net.TCPConn, 1)
	go func() {
		c, err := ln.Accept()
		if err != nil {
			served <- nil
			return
		}
		wire := &timed{Conn: c}
		serve(tls.Server(wire, &tls.Config{Certificates: []tls.Certificate{labCert()}}), wire)
		served <- c.(*net.TCPConn)
	}()
	c, err := l.open(ln.Addr().String())
	if err != nil {
		l.t.Fatal(err)
	}
	l.t.Cleanup(func() { c.Close() })
	browse(tls.Client(c, &tls.Config{ServerName: "site.test", InsecureSkipVerify: true}))
	select {
	case c := <-served:
		if c == nil {
			l.t.Fatal("the website got no connection")
		}
		l.t.Cleanup(func() { c.Close() })
		return c
	case <-time.After(30 * time.Second):
		l.t.Fatal("the website is still busy")
		return nil
	}
}
