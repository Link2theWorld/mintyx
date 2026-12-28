package pathrtt

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net"
	"os/exec"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/vishvananda/netlink"
	"golang.org/x/sys/unix"
)

// sh runs a script on the last server.
func (l *lab) sh(script string) string {
	l.t.Helper()
	out, err := exec.Command("ip", "netns", "exec", "e"+l.id, "sh", "-c", script).CombinedOutput()
	if err != nil {
		l.t.Fatalf("%s: %v\n%s", script, err, out)
	}
	return string(out)
}

// traffic is what is set up on the last server's interfaces.
func (l *lab) traffic() string {
	l.t.Helper()
	return l.sh(`ip -o link | sed -E 's/@.*|: <.*//'; tc qdisc show | sed -E 's/ refcnt.*//'; for d in eth0 exit0; do tc filter show dev $d egress; tc filter show dev $d ingress; done`)
}

// TestAttachAmongOthers puts the program on an interface others use too, and takes it off again.
func TestAttachAmongOthers(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	on := func(f func() error) {
		t.Helper()
		l.in(l.exit, func() {
			if err := f(); err != nil {
				t.Error(err)
			}
		})
	}
	attach := func() (a *Attached) {
		t.Helper()
		on(func() (err error) { a, err = Attach("eth0"); return err })
		if a == nil {
			t.FailNow()
		}
		return a
	}
	intact := func(a *Attached) (yes bool) {
		on(func() error { yes = a.Intact(); return nil })
		return yes
	}
	if !intact(l.at) {
		t.Error("什么都没动过，却说缺了东西")
	}
	on(l.at.Close)
	bare := l.traffic()
	if strings.Contains(bare, "mintyx") || strings.Contains(bare, "clsact") || strings.Contains(bare, "pathrtt") {
		t.Fatalf("没有卸干净：\n%s", bare)
	}

	l.sh(`ip link add link eth0 name other type vlan id 4094
tc qdisc add dev eth0 clsact
tc filter add dev eth0 egress prio 1 protocol ip u32 match ip protocol 17 0xff match ip dport 9 0xffff action drop
tc filter add dev eth0 egress prio 3 protocol ip u32 match ip protocol 17 0xff match ip dport 9 0xffff action drop
tc filter add dev eth0 ingress prio 7 protocol ip u32 match ip protocol 17 0xff match ip dport 9 0xffff action drop`)
	others := l.traffic()
	a := attach()
	if a.tag != firstTag-1 {
		t.Errorf("用了标签 %d，应该让开别人的 %d", a.tag, firstTag)
	}
	if leave, out := a.filters[0], a.filters[len(a.filters)-1]; leave.Name != "pathrtt_leave" || out.Name != "pathrtt_out" || leave.Priority != out.Priority+1 {
		t.Errorf("出口的两段之间夹着别人的：%d 和 %d", out.Priority, leave.Priority)
	}
	on(func() error {
		line, err := netlink.LinkByName("eth0")
		if err == nil && line.Attrs().Promisc != 0 {
			t.Error("网卡进了混杂模式，像是有人在抓包")
		}
		return err
	})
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
	c, err := l.dial(l.exit, ln.Addr().String(), l.trip)
	if err != nil {
		t.Fatal(err)
	}
	b := make([]byte, 1)
	for range 3 {
		_, _ = c.Write(b)
		_, _ = io.ReadFull(c, b)
	}
	c.Close()
	if v := judge(l.dump.of(c.LocalAddr().(*net.TCPAddr).Port), l.trip); v.ack < l.trip-slack {
		t.Errorf("和别人的过滤器一起用时没有对齐：%s", v)
	}

	// One that was killed leaves its own behind; the next takes over.
	b2 := attach()
	if intact(a) {
		t.Error("前一个没有让位")
	}
	on(a.Close)
	if !intact(b2) {
		t.Error("前一个收尾的时候拿掉了后一个的")
	}
	on(b2.Close)
	if got := l.traffic(); got != others {
		t.Errorf("卸掉以后和原来不一样：\n%s\n原来：\n%s", got, others)
	}
	attach()
	on(func() error { sweep(); return nil })
	if got := l.traffic(); got != others {
		t.Errorf("清理以后和原来不一样：\n%s\n原来：\n%s", got, others)
	}

	for _, gone := range []string{"tc filter del dev eth0 egress", "tc qdisc del dev eth0 clsact", "ip link del mintyx-rtt$(cat /sys/class/net/eth0/ifindex)",
		"tc qdisc del dev mintyx-rtt$(cat /sys/class/net/eth0/ifindex) root"} {
		a := attach()
		l.sh(gone)
		if intact(a) {
			t.Errorf("%s 以后没有发现少了东西", gone)
		}
		on(a.Close)
	}

	// Somebody who goes by the place alone puts theirs where one of ours was.
	a = attach()
	theirs := *a.filters[len(a.filters)-1]
	theirs.Name, theirs.Fd = "theirs", a.coll.Programs["pathrtt_wait"].FD()
	on(func() error { return netlink.FilterReplace(&theirs) })
	if intact(a) {
		t.Error("有一段被别人的顶替了，没有发现")
	}
	on(a.Close)
	if !strings.Contains(l.traffic(), "theirs") {
		t.Error("卸的时候把别人的也拿掉了")
	}

	l.sh("tc qdisc del dev eth0 clsact; tc qdisc add dev eth0 ingress")
	on(func() error {
		if _, err := Attach("eth0"); !errors.Is(err, ErrConflict) {
			t.Errorf("网卡上有旧式的入口队列：%v", err)
		}
		return nil
	})
}

// TestMeddling has others take the program away, restart the network, or set up its queue as if it
// were a line, while visitors are on a website, or on their way there: they hardly notice.
func TestMeddling(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	l.in(l.exit, func() { _ = l.at.Close() })
	l.sh("ip route add default via 11.77.1.2")
	k := NewKeeper(nil)
	ctx, cancel := context.WithCancel(context.Background())
	l.in(l.exit, func() { k.Want(true) })
	watched := make(chan struct{})
	go func() {
		defer close(watched)
		l.in(l.exit, func() { k.Watch(ctx); k.Want(false) })
	}()
	defer func() { cancel(); <-watched }()
	all := l.leaving()

	addr := l.echo("11.77.1.2:0")
	open, err := l.dial(l.exit, addr, l.trip)
	if err != nil {
		t.Fatal(err)
	}
	defer open.Close()
	echo := func(c net.Conn) time.Duration {
		t.Helper()
		took, err := ask(c, 10*time.Second)
		if err != nil {
			t.Fatal(err)
		}
		return took
	}
	echo(open)

	// On this one the website talks all the time. The first the program sees of it when it is back is an
	// ACK, not what the visitor said meanwhile, which was lost.
	talk, heard := l.listen(l.site, "11.77.1.2:0"), make(chan struct{}, 10)
	go func() {
		c, err := talk.Accept()
		if err != nil {
			return
		}
		go func() {
			for _, err := c.Write([]byte{1}); err == nil; _, err = c.Write([]byte{1}) {
				time.Sleep(20 * time.Millisecond)
			}
		}()
		for _, err := c.Read(make([]byte, 1)); err == nil; _, err = c.Read(make([]byte, 1)) {
			heard <- struct{}{}
		}
	}()
	busy, err := l.dial(l.exit, talk.Addr().String(), l.trip)
	if err != nil {
		t.Fatal(err)
	}
	defer busy.Close()
	go func() { _, _ = io.Copy(io.Discard, busy) }()

	left := func() string {
		return l.sh("ip route show table all | grep -c mintyx-rtt; ip -6 route show table all | grep -c mintyx-rtt; ip -o addr | grep -c mintyx-rtt; true")
	}
	bare := left()
	enough := 2 * time.Second
	if testing.Short() { // an emulated machine takes seconds to load the program
		enough = 8 * time.Second
	}
	for _, how := range []string{"ip link del $q", "ip link set down dev $q", "tc filter del dev eth0 egress", "tc qdisc del dev eth0 clsact",
		"ip link set eth0 down; sleep 0.3; ip link set eth0 up; ip route add default via 11.77.1.2",
		"echo 0 > /proc/sys/net/ipv6/conf/$q/disable_ipv6; ip addr add 11.77.1.1/24 dev $q; ip addr add 2a77::1/64 dev $q nodad; ip route del default; ip route add default via 11.77.1.2 dev $q; ip route add 11.77.1.2/32 dev $q; ip route add default via 11.77.1.2 dev eth0 metric 9",
		"ip route add 11.77.1.2/32 dev $q"} {
		opening := l.opening(addr)
		time.Sleep(30 * time.Millisecond) // the website's answer to that is waiting now
		l.sh("q=mintyx-rtt$(cat /sys/class/net/eth0/ifindex); " + how)
		start := time.Now()
		_, _ = busy.Write([]byte{1})
		took := echo(open)
		visit := func() int {
			c, err := l.dial(l.exit, addr, l.trip)
			if err != nil {
				t.Fatal(err)
			}
			defer c.Close()
			echo(c)
			return c.LocalAddr().(*net.TCPAddr).Port
		}
		visit()
		t.Logf("%.40s：原有的连接 %s 毫秒后有回音，新连接 %s 毫秒后能用", how, ms(took), ms(time.Since(start)))
		if took > enough || time.Since(start) > 2*enough {
			t.Errorf("断得太久")
		}
		if took, err := opening(); err != nil || took > 2*enough {
			t.Errorf("%.40s：正在连的连接 %s 毫秒，%v", how, ms(took), err)
		}
		select {
		case <-heard:
		case <-time.After(2 * enough):
			t.Errorf("%.40s：网站一直在说话的连接，访客说的到不了网站了", how)
		}
		back := false
		for end := time.Now().Add(2 * enough); !back && time.Now().Before(end); time.Sleep(20 * time.Millisecond) {
			l.in(l.exit, func() {
				k.mu.Lock()
				defer k.mu.Unlock()
				back = k.on["eth0"] != nil && k.on["eth0"].Intact()
			})
		}
		if !back {
			t.Errorf("%.40s：没有装回去", how)
		}
		if v := judge(l.dump.of(visit()), l.trip); v.ack < l.trip-slack {
			t.Errorf("%.40s：补回来以后没有对齐：%s", how, v)
		}
	}
	time.Sleep(1200 * time.Millisecond) // it sees to them once a second at most
	if got := left(); got != bare {
		t.Errorf("别人配的地址和路由还在：%q，原来 %q\n%s", got, bare, l.sh("ip addr; ip route show table all; ip -6 route show table all"))
	}
	if on := k.Status(); !slices.Equal(on.On, []string{"eth0"}) || on.Err != nil {
		t.Errorf("最后装在 %v，%v", on.On, on.Err)
	}
	if n := l.foreign(all); n > 0 {
		t.Errorf("有 %d 个包用别人的网卡地址发了出去", n)
	}
}

// TestNothingElseLeaves has somebody use the queue for sending the moment it appears, as a network
// manager told to set up every interface there is does.
func TestNothingElseLeaves(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	l.in(l.exit, func() { _ = l.at.Close() })
	site := func(script string) string {
		out, err := exec.Command("ip", "netns", "exec", "s"+l.id, "sh", "-c", script).CombinedOutput()
		if err != nil {
			t.Fatalf("%s: %v\n%s", script, err, out)
		}
		return strings.TrimSpace(string(out))
	}
	site("ip link add link eth0 name tagged type vlan id 4094; ip link set tagged up")
	came := func() string { return site("cat /sys/class/net/tagged/statistics/rx_packets") }

	links, done := make(chan netlink.LinkUpdate, 100), make(chan struct{})
	defer close(done)
	sent, stop, stopped := 0, make(chan struct{}), make(chan struct{})
	ready := make(chan error)
	go func() {
		defer close(stopped)
		l.in(l.exit, func() {
			err := netlink.LinkSubscribe(links, done)
			fd, serr := unix.Socket(unix.AF_PACKET, unix.SOCK_RAW, 0)
			ready <- errors.Join(err, serr)
			index := 0
			for index == 0 {
				if u := <-links; strings.HasPrefix(u.Attrs().Name, queuePrefix) {
					index = u.Attrs().Index
				}
			}
			_ = netlink.LinkSetUp(&netlink.GenericLink{LinkAttrs: netlink.LinkAttrs{Index: index}})
			frame := append([]byte{0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 2, 'r', 't', 't', 0, 2, 8, 0}, make([]byte, 60)...)
			for {
				select {
				case <-stop:
					return
				default:
				}
				// ENOBUFS is what a filter that drops it looks like from here.
				if err := unix.Sendto(fd, frame, 0, &unix.SockaddrLinklayer{Ifindex: index}); err == nil || err == unix.ENOBUFS {
					sent++
				}
			}
		})
	}()
	if err := <-ready; err != nil {
		t.Fatal(err)
	}
	l.in(l.exit, func() {
		var err error
		if l.at, err = Attach("eth0"); err != nil {
			t.Error(err)
		}
	})
	time.Sleep(50 * time.Millisecond)
	l.in(l.exit, func() {
		if err := l.at.Close(); err != nil {
			t.Error(err)
		}
	})
	close(stop)
	<-stopped
	time.Sleep(20 * time.Millisecond)
	if n := came(); sent == 0 || n != "0" {
		t.Errorf("别人从排队用的网卡发了 %d 个包，外面收到 %s 个", sent, n)
	}
	t.Logf("别人发了 %d 个包", sent)
}

// TestCloseLetsGo has the program taken off while something waits: it still goes out when it should.
func TestCloseLetsGo(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	ln := l.listen(l.site, "11.77.1.2:0")
	c, err := l.dial(l.exit, ln.Addr().String(), l.trip)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	s, err := ln.Accept()
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	_, _ = s.Write([]byte("hello"))
	time.Sleep(20 * time.Millisecond)
	start := time.Now()
	l.in(l.exit, func() { err = l.at.Close() })
	if err != nil {
		t.Error(err)
	}
	took := time.Since(start)
	es := exchanges(l.dump.of(portOf(s)))
	if len(es) != 1 || es[0].acked < l.trip-slack || es[0].acked > l.trip+30*time.Millisecond {
		t.Errorf("卸的时候还没走的确认：%+v", es)
	}
	if ti := info(s); ti.Total_retrans != 0 {
		t.Errorf("网站重发了 %d 段", ti.Total_retrans)
	}
	t.Logf("卸掉用了 %s 毫秒", ms(took))
}

// TestManyQueues has the last server's card send by several queues, where a packet can overtake one that
// went by another: all that has waited goes by the first, and the rest by whichever the kernel likes.
func TestManyQueues(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{queues: 4})
	if !slices.ContainsFunc(l.at.filters, func(f *netlink.BpfFilter) bool { return f.Name == "pathrtt_order" }) {
		t.Skip("这个内核没有 act_skbedit，要在 VM=12 或 13 里跑")
	}
	sent := func() (first, others int) {
		t.Helper()
		var qs []struct {
			Parent  string
			Packets int
		}
		if err := json.Unmarshal([]byte(l.sh("tc -s -j qdisc show dev eth0")), &qs); err != nil {
			t.Fatal(err)
		}
		for _, q := range qs {
			if q.Parent == "5:1" {
				first += q.Packets
			} else if strings.HasPrefix(q.Parent, "5:") {
				others += q.Packets
			}
		}
		return first, others
	}
	addr := l.echo("11.77.1.2:0")
	talk := func(trip time.Duration) (first, others int) { // the kernel would spread these over the queues
		t.Helper()
		first, others = sent()
		var wg sync.WaitGroup
		for range 8 {
			wg.Go(func() {
				c, err := l.dial(l.exit, addr, trip)
				if err != nil {
					t.Error(err)
					return
				}
				defer c.Close()
				for range 3 {
					if _, err := ask(c, 5*time.Second); err != nil {
						t.Error(err)
					}
				}
			})
		}
		wg.Wait()
		a, b := sent()
		return a - first, b - others
	}
	first, others := talk(l.trip)
	t.Logf("等过的：第一条队列 %d 个包，另外几条 %d 个", first, others)
	if first < 8*6 || others > 5 { // the kernel's own, to find its neighbours, may be among those
		t.Error("等过的包没有都走第一条队列")
	}
	first, others = talk(0)
	t.Logf("没有标记的：第一条队列 %d 个包，另外几条 %d 个", first, others)
	if others < 8*3 {
		t.Error("没有标记的连接也被改了队列")
	}
}

// TestRefusedUDP has a website go on sending over UDP to a visitor who has left.
func TestRefusedUDP(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	for _, addr := range [][2]string{{"11.77.1.2:4433", "11.77.1.1:0"}, {"[2a77::2]:4433", "[2a77::1]:0"}} {
		refused := func() bool {
			var site, visit *net.UDPConn
			l.in(l.exit, func() {
				local, _ := net.ResolveUDPAddr("udp", addr[1])
				visit, _ = net.ListenUDP("udp", local)
			})
			to := visit.LocalAddr().(*net.UDPAddr)
			visit.Close()
			l.in(l.site, func() {
				local, _ := net.ResolveUDPAddr("udp", addr[0])
				site, _ = net.DialUDP("udp", local, to)
			})
			defer site.Close()
			_, _ = site.Write([]byte("hello"))
			_ = site.SetReadDeadline(time.Now().Add(300 * time.Millisecond))
			_, err := site.Read(make([]byte, 1))
			return errors.Is(err, unix.ECONNREFUSED)
		}
		if refused() {
			t.Errorf("%s：访客走了以后，落地机的内核还是马上回了“端口没人用”", addr[0])
		}
		l.sh("tc filter del dev eth0 egress")
		if !refused() {
			t.Errorf("%s：没有内核程序时也没有回，这一项没测到东西", addr[0])
		}
		l.in(l.exit, func() {
			_ = l.at.Close()
			var err error
			if l.at, err = Attach("eth0"); err != nil {
				t.Error(err)
			}
		})
	}
}

func TestWaysOut(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	ways := func() (names []string, err error) {
		l.in(l.exit, func() { names, err = waysOut() })
		return names, err
	}
	if names, err := ways(); len(names) != 0 || err == nil {
		t.Errorf("没有默认路由时得到 %v，%v", names, err)
	}
	l.sh("ip route add default via 11.77.1.2; ip -6 route add default via 2a77::2")
	if names, err := ways(); !slices.Equal(names, []string{"eth0"}) || err != nil {
		t.Errorf("一条默认路由时得到 %v，%v", names, err)
	}
	l.sh("ip route add default via 11.77.2.1 table 100; ip rule add from 11.77.2.2 table 100")
	if names, err := ways(); !slices.Equal(names, []string{"eth0", "exit0"}) || err != nil {
		t.Errorf("另一张路由表也有默认路由时得到 %v，%v", names, err)
	}
	l.sh("ip tuntap add dev tun0 mode tun && ip addr add 10.9.9.1/24 dev tun0 && ip link set tun0 up && ip -6 route replace default dev tun0")
	names, err := ways()
	if !slices.Equal(names, []string{"eth0", "exit0"}) || !errors.Is(err, ErrInterface) {
		t.Errorf("新地址走隧道时得到 %v，%v", names, err)
	}
	t.Logf("说明：%v", err)
	l.sh("ip link set exit0 arp off")
	l.in(l.exit, func() {
		if _, err := Attach("exit0"); !errors.Is(err, ErrInterface) {
			t.Errorf("装在不解析地址的网卡上：%v", err)
		}
	})
}
