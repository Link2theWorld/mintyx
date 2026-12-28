package pathrtt

import (
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"net"
	"os/exec"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/vishvananda/netns"
)

// opening connects to the website in the background, and says how that went and how long it took,
// with a byte there and back.
func (l *lab) opening(addr string) (result func() (time.Duration, error)) {
	done, start, took := make(chan error, 1), time.Now(), time.Duration(0)
	go func() {
		c, err := l.dial(l.exit, addr, l.trip)
		if err == nil {
			_, err = ask(c, 3*time.Second)
			c.Close()
		}
		took = time.Since(start)
		done <- err
	}()
	return func() (time.Duration, error) { err := <-done; return took, err }
}

// leaving is what comes out of the last server, before anything else has it.
func (l *lab) leaving() (c *capture) {
	l.t.Helper()
	w, err := netns.GetFromName("w" + l.id)
	if err != nil {
		l.t.Fatal(err)
	}
	defer w.Close()
	l.in(w, func() { c = newCapture(l.t, "wa") })
	return c
}

// TestLostAnswer loses the website's first answer while it waits: the next one will do.
func TestLostAnswer(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	open := l.opening(l.echo("11.77.1.2:0"))
	time.Sleep(50 * time.Millisecond)
	l.in(l.exit, func() {
		if l.at.waiting() == 0 {
			t.Error("没有在等的包，这一项没测到东西")
		}
		if out, err := exec.Command("tc", "qdisc", "del", "dev", l.at.queue.Attrs().Name, "root").CombinedOutput(); err != nil {
			t.Errorf("%v %s", err, out)
		}
		if err := setFq(l.at.queue.Attrs().Index); err != nil {
			t.Error(err)
		}
	})
	took, err := open()
	if err != nil {
		t.Fatalf("网站的第一个应答丢了以后再也连不上：%v", err)
	}
	t.Logf("%s 毫秒后连上", ms(took))
}

// TestOldConnection has the website answer first for an older connection on the same ports, as it
// does when the server has restarted. What the new one sends is still news to it.
func TestOldConnection(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	const n = 24 // what goes wrong hangs on the number the website starts from
	addr, open := l.echo("11.77.1.2:0"), make([]func() (time.Duration, error), n)
	for i := range open {
		open[i] = l.opening(addr)
	}
	forged := map[uint16]bool{}
	for end := time.Now().Add(2 * time.Second); len(forged) < n && time.Now().Before(end); time.Sleep(time.Millisecond) {
		l.dump.mu.Lock()
		answers := slices.DeleteFunc(slices.Clone(l.dump.packets), func(p packet) bool { return p.in || p.flags&(syn|ack) != syn|ack || forged[p.port] })
		l.dump.mu.Unlock()
		for _, p := range answers {
			forged[p.port] = true
			l.forge(p, func(tcp []byte) { binary.BigEndian.PutUint32(tcp[8:], p.ack+1000000) }, "")
		}
	}
	if len(forged) != n {
		t.Fatalf("网站只应答了 %d 条连接", len(forged))
	}
	var bad int
	var last time.Duration
	for _, result := range open {
		took, err := result()
		if err != nil {
			bad++
		}
		last = max(last, took)
	}
	if bad > 0 {
		t.Errorf("网站先答了一句旧连接的，%d 条新连接里有 %d 条不通了", n, bad)
	}
	t.Logf("最慢的 %s 毫秒后连上", ms(last))
}

// TestKeepalive leaves a connection idle until the kernel asks the website whether it is still there.
// The website answers because that packet has an old number: it has to keep it.
func TestKeepalive(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	c, err := l.dial(l.exit, l.echo("11.77.1.2:0"), l.trip)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	if err := c.(*net.TCPConn).SetKeepAliveConfig(net.KeepAliveConfig{Enable: true, Idle: time.Second, Interval: time.Second, Count: 2}); err != nil {
		t.Fatal(err)
	}
	if _, err := ask(c, 5*time.Second); err != nil {
		t.Fatal(err)
	}
	time.Sleep(4500 * time.Millisecond)
	if _, err := ask(c, 5*time.Second); err != nil {
		t.Errorf("闲着的连接断了：%v", err)
	}
	probes, newest := 0, uint32(0)
	for _, p := range l.dump.of(c.LocalAddr().(*net.TCPAddr).Port) {
		if !p.in {
			continue
		}
		if p.end() != p.seq {
			newest = p.end()
		} else if p.seq == newest-1 {
			probes++
		}
	}
	if probes < 2 {
		t.Errorf("只看到 %d 个保活探测，这一项没测到东西", probes)
	}
}

// TestTidy has a network manager set the queue up as it does the line, default routes and all: the
// kernel makes one of the two IPv6 routes, and half of what is new would go by the queue.
func TestTidy(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	const q = "q=mintyx-rtt$(cat /sys/class/net/eth0/ifindex); "
	l.sh(q + `set -e; ip route add default via 11.77.1.2; ip -6 route add default via 2a77::2 dev eth0 metric 1024
echo 0 > /proc/sys/net/ipv6/conf/$q/disable_ipv6
ip addr add 11.77.1.1/24 dev $q; ip addr add 2a77::1/64 dev $q nodad
ip route append default via 11.77.1.2 dev $q; ip route add 11.77.1.2/32 dev $q
ip -6 route append default via 2a77::2 dev $q metric 1024; ip -6 route add 2a77::2/128 dev $q`)
	mess := func() string {
		return l.sh("(ip route show table all; ip -6 route show table all; ip -o addr) | grep mintyx-rtt || true")
	}
	if got := mess(); !strings.Contains(got, "nexthop") || strings.Count(got, "\n") < 6 {
		t.Fatalf("没有弄成那样，这一项没测到东西：\n%s", got)
	}
	l.in(l.exit, l.at.Tidy)
	if got := mess(); got != "" {
		t.Errorf("没有清干净：\n%s", got)
	}
	for _, addr := range []string{l.echo("11.77.1.2:0"), l.echo("[2a77::2]:0")} {
		for range 6 {
			if took, err := l.opening(addr)(); err != nil || took > time.Second {
				t.Errorf("清完以后到 %s：%s 毫秒，%v", addr, ms(took), err)
			}
		}
	}
	if got := l.sh(q + "ip -6 route append default via 2a77::2 dev $q metric 1024 2>&1 || echo refused"); !strings.Contains(got, "refused") {
		t.Errorf("清完以后还能再加：%s", got)
	}
	l.sh(q + "ip route add 11.77.1.2/32 dev $q")
	l.in(l.exit, l.at.Tidy)
	if got := mess(); got != "" {
		t.Errorf("只有路由、没有地址时没有清：\n%s", got)
	}
}

// TestUnheard has somebody else's filter keep what comes in from the program. Its websites are
// reached as they were without it, and Status says that they are not shown anything.
func TestUnheard(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	l.in(l.exit, func() { _ = l.at.Close() })
	l.sh(`ip route add default via 11.77.1.2; tc qdisc add dev eth0 clsact
tc filter add dev eth0 ingress prio 1 protocol all u32 match u32 0 0 action pass`)
	addr := l.echo("11.77.1.2:0")
	k := NewKeeper(nil)
	l.in(l.exit, func() { k.Want(true) })
	defer l.in(l.exit, func() { k.Want(false) })
	for range unanswered {
		if took, err := l.opening(addr)(); err != nil || took > time.Second {
			t.Fatalf("到网站：%s 毫秒，%v", ms(took), err)
		}
	}
	if s := k.Status(); !errors.Is(s.Err, ErrConflict) || s.Conns != unanswered || s.Answered != 0 {
		t.Errorf("状态：%+v", s)
	} else {
		t.Log(s.Err)
	}
	l.sh("tc filter del dev eth0 ingress prio 1")
	c, err := l.dial(l.exit, addr, l.trip)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	if _, err := ask(c, 5*time.Second); err != nil {
		t.Fatal(err)
	}
	if v := judge(l.dump.of(c.LocalAddr().(*net.TCPAddr).Port), l.trip); v.ack < l.trip-slack || k.Status().Err != nil {
		t.Errorf("那条规则拿掉以后：%s，状态 %v", v, k.Status().Err)
	}
}

// TestTwoLayers has the program on the line and on a VLAN over it, by which a connection goes: that
// waits once.
func TestTwoLayers(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	script := fmt.Sprintf(`set -e; for n in 1:e%[1]s 2:s%[1]s; do ip -n ${n#*:} link add link eth0 name eth0.7 type vlan id 7
ip -n ${n#*:} link set eth0.7 up; ip -n ${n#*:} addr add 11.77.7.${n%%%%:*}/24 dev eth0.7; done
ip netns exec e%[1]s ping -qc1 -W2 11.77.7.2`, l.id)
	if out, err := exec.Command("sh", "-c", script).CombinedOutput(); err != nil {
		t.Fatalf("%v\n%s", err, out)
	}
	var upper *Attached
	l.in(l.exit, func() {
		var err error
		if upper, err = Attach("eth0.7"); err != nil {
			t.Error(err)
		}
	})
	if upper == nil {
		return
	}
	defer l.in(l.exit, func() { _ = upper.Close() })
	start := time.Now()
	c, err := l.dial(l.exit, l.echo("11.77.7.2:0"), l.trip)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	if took := time.Since(start); took > l.trip+l.trip/2 {
		t.Errorf("等了 %s 毫秒才连上，像是两层都等了一遍", ms(took))
	}
	for range 3 {
		if _, err := ask(c, 5*time.Second); err != nil {
			t.Fatal(err)
		}
	}
	if v := judge(l.dump.of(c.LocalAddr().(*net.TCPAddr).Port), l.trip); v.ack < l.trip-slack || v.old > 0 {
		t.Errorf("%s", v)
	}
	if n, _ := l.at.Counts(); n.Conns != 0 {
		t.Errorf("下面那层也管了：%+v", n)
	}
}

// TestTagged has somebody take off what untags the packets that waited. The website's answer, which is
// one of them, must not get out in the name of the router it came by: switches would believe it.
func TestTagged(t *testing.T) {
	t.Parallel()
	l := newLab(t, labOptions{})
	all := l.leaving()
	open := l.opening(l.echo("11.77.1.2:0"))
	time.Sleep(50 * time.Millisecond)
	l.sh("tc filter del dev eth0 egress")
	time.Sleep(l.trip + 50*time.Millisecond)
	l.in(l.exit, func() {
		_ = l.at.Close()
		var err error
		if l.at, err = Attach("eth0"); err != nil {
			t.Error(err)
		}
	})
	if took, err := open(); err != nil {
		t.Errorf("装回去以后还是没连上：%s 毫秒，%v", ms(took), err)
	}
	n := 0
	all.mu.Lock()
	for _, p := range all.packets {
		if p.in && p.flags&(syn|ack) == syn|ack {
			n++
		}
	}
	all.mu.Unlock()
	if n == 0 {
		t.Error("网站的应答没有跑出去，这一项没测到东西")
	}
	if n := l.foreign(all); n > 0 {
		t.Errorf("有 %d 个包用路由器的网卡地址发了出去", n)
	}
}

// foreign is how many packets came out of the last server in the name of another network card.
func (l *lab) foreign(c *capture) (n int) {
	c.mu.Lock()
	defer c.mu.Unlock()
	for _, p := range c.packets {
		if p.in && !bytes.Equal(p.frame[6:12], l.card) {
			n++
		}
	}
	return n
}
