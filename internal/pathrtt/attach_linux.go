package pathrtt

import (
	"bytes"
	_ "embed"
	"errors"
	"fmt"
	"net"
	"os"
	"slices"
	"strings"
	"time"

	"github.com/cilium/ebpf"
	"github.com/cilium/ebpf/rlimit"
	"github.com/vishvananda/netlink"
	"github.com/vishvananda/netlink/nl"
	"golang.org/x/sys/unix"
)

// lab/bpfcheck.sh compiles it, and notes in bpf/SOURCE which source it is of.
//
//go:embed bpf/pathrtt.bpf.o
var object []byte

// The queue packets wait in is that of a VLAN interface on the line. No packet leaves with the tag.
// Its name says whose it is, and on which line, to somebody who finds it.
const (
	queuePrefix = "mintyx-rtt"
	firstTag    = 4094 // and down from there when a tag is taken
	lastTag     = 4000
	// ours begins the name of each of the program's parts, and handle is the number each has in its
	// place. Most others there are have 1, and one put there by that number would take its place.
	ours   = "pathrtt_"
	handle = 0x5254
	// maxTrip is the farthest a visitor can be, and longest what the program holds anything at the
	// most: an ACK that waits for an answer of theirs.
	maxTrip = time.Second
	longest = maxTrip + 45*time.Millisecond
)

func queueName(line netlink.Link) string { return fmt.Sprintf("%s%d", queuePrefix, line.Attrs().Index) }

// Attached is the program at work on one network interface.
type Attached struct {
	coll        *ebpf.Collection
	line, queue netlink.Link
	tag         int
	filters     []*netlink.BpfFilter // in the order they went on
	hooks       []netlink.Link       // that Attach put a clsact on, for the filters
}

func attach(name string) (program, error) {
	a, err := Attach(name)
	if err != nil {
		return nil, fmt.Errorf("interface %s: %w", name, err)
	}
	return a, nil
}

// Attach puts the program on the interface that leads to the websites. The interface keeps its own
// queue, and the filters others have put on it; what has to wait does so in a queue apart.
func Attach(name string) (*Attached, error) {
	if !kernelAtLeast(6, 1) {
		return nil, ErrUnsupported
	}
	line, err := netlink.LinkByName(name)
	if err != nil {
		return nil, err
	}
	if line.Attrs().EncapType != "ether" {
		return nil, fmt.Errorf("%w: %s", ErrInterface, line.Attrs().EncapType)
	}
	// One that resolves no addresses sends to its own, by which the program knows what goes back in.
	if line.Attrs().RawFlags&unix.IFF_NOARP != 0 {
		return nil, fmt.Errorf("%w: it resolves no addresses", ErrInterface)
	}
	_ = rlimit.RemoveMemlock()
	clean(line)
	a := &Attached{line: line}
	if err := a.attach(); err != nil {
		_ = a.Close()
		return nil, err
	}
	return a, nil
}

func kernelAtLeast(major, minor int) bool {
	var u unix.Utsname
	if unix.Uname(&u) != nil {
		return false
	}
	var a, b int
	if n, _ := fmt.Sscanf(unix.ByteSliceToString(u.Release[:]), "%d.%d", &a, &b); n != 2 {
		return false
	}
	return a > major || a == major && b >= minor
}

func (a *Attached) attach() (err error) {
	spec, err := ebpf.LoadCollectionSpecFromReader(bytes.NewReader(object))
	if err != nil {
		return err
	}
	if a.coll, err = ebpf.NewCollection(spec); err != nil {
		return fmt.Errorf("the kernel refused the program: %w", err)
	}
	if err := a.hook(a.line); err != nil {
		return err
	}
	out, err := room(a.line, netlink.HANDLE_MIN_EGRESS, 3)
	if err != nil {
		return err
	}
	in, err := room(a.line, netlink.HANDLE_MIN_INGRESS, 1)
	if err != nil {
		return err
	}
	// Before the queue is there: a network manager may have it ask for an address the moment it
	// appears, and nothing but what pathrtt_out sends that way is to get out.
	if err := a.put("pathrtt_leave", a.line, netlink.HANDLE_MIN_EGRESS, out+1); err != nil {
		return err
	}
	if err := a.keepOrder(out + 2); err != nil {
		return err
	}
	if err := a.makeQueue(); err != nil {
		return fmt.Errorf("queue: %w", err)
	}
	if err := a.put("pathrtt_in", a.line, netlink.HANDLE_MIN_INGRESS, in); err != nil {
		return err
	}
	// From here on packets go through the queue. It has to be ahead of pathrtt_leave, which takes
	// off what it knows them by when they come back.
	return a.put("pathrtt_out", a.line, netlink.HANDLE_MIN_EGRESS, out)
}

// hook makes link ready for filters.
func (a *Attached) hook(link netlink.Link) error {
	err := netlink.QdiscAdd(clsact(link))
	if err == nil {
		a.hooks = append(a.hooks, link)
		return nil
	}
	if !errors.Is(err, unix.EEXIST) {
		return fmt.Errorf("clsact: %w", err)
	}
	// Somebody else's will do, but not the older kind, which is for what comes in only.
	qs, err := netlink.QdiscList(link)
	if slices.ContainsFunc(qs, func(q netlink.Qdisc) bool { return q.Type() == "ingress" }) {
		return fmt.Errorf("%w: an ingress qdisc is where clsact would go", ErrConflict)
	}
	return err
}

// put has one of the program's parts see what passes link at parent, in the place prio.
func (a *Attached) put(part string, link netlink.Link, parent uint32, prio uint16) error {
	filter, err := a.filter(part, link, parent, prio)
	if err != nil {
		return err
	}
	if err := netlink.FilterAdd(filter); err != nil {
		return fmt.Errorf("%s: %w", part, err)
	}
	a.filters = append(a.filters, filter)
	return nil
}

func (a *Attached) filter(part string, link netlink.Link, parent uint32, prio uint16) (*netlink.BpfFilter, error) {
	info, err := a.coll.Programs[part].Info()
	if err != nil {
		return nil, fmt.Errorf("%s: %w", part, err)
	}
	id, _ := info.ID()
	return &netlink.BpfFilter{
		FilterAttrs:  netlink.FilterAttrs{LinkIndex: link.Attrs().Index, Parent: parent, Handle: handle, Protocol: unix.ETH_P_ALL, Priority: prio},
		Fd:           a.coll.Programs[part].FD(),
		Name:         part,
		DirectAction: true,
		Id:           int(id),
	}, nil
}

// keepOrder has what waited leave by the first of the line's queues, if it has several. A program
// cannot choose the queue itself: it says which packets an action of the kernel's is for. The netlink
// package does not know that a filter of this kind may have an action.
func (a *Attached) keepOrder(prio uint16) error {
	if a.line.Attrs().NumTxQueues < 2 {
		return nil
	}
	filter, err := a.filter("pathrtt_order", a.line, netlink.HANDLE_MIN_EGRESS, prio)
	if err != nil {
		return err
	}
	req := nl.NewNetlinkRequest(unix.RTM_NEWTFILTER, unix.NLM_F_CREATE|unix.NLM_F_EXCL|unix.NLM_F_ACK)
	req.AddData(&nl.TcMsg{Family: nl.FAMILY_ALL, Ifindex: int32(filter.LinkIndex), Handle: filter.Handle, Parent: filter.Parent,
		Info: netlink.MakeHandle(filter.Priority, nl.Swap16(filter.Protocol))})
	req.AddData(nl.NewRtAttr(nl.TCA_KIND, nl.ZeroTerminated(filter.Type())))
	opts := nl.NewRtAttr(nl.TCA_OPTIONS, nil)
	opts.AddRtAttr(nl.TCA_BPF_FD, nl.Uint32Attr(uint32(filter.Fd)))
	opts.AddRtAttr(nl.TCA_BPF_NAME, nl.ZeroTerminated(filter.Name))
	first := &netlink.SkbEditAction{ActionAttrs: netlink.ActionAttrs{Action: netlink.TC_ACT_UNSPEC}, QueueMapping: new(uint16)}
	if err := netlink.EncodeActions(opts.AddRtAttr(nl.TCA_BPF_ACT, nil), []netlink.Action{first}); err != nil {
		return err
	}
	req.AddData(opts)
	_, err = req.Execute(unix.NETLINK_ROUTE, 0)
	if errors.Is(err, unix.ENOENT) { // a kernel without that action: the odd packet gets out too early
		return nil
	}
	if err != nil {
		return fmt.Errorf("%s: %w", filter.Name, err)
	}
	a.filters = append(a.filters, filter)
	return nil
}

// there finds a filter that put added, or nil if somebody has taken it off or has theirs in its place.
func there(f *netlink.BpfFilter) netlink.Filter {
	all, _ := netlink.FilterList(&netlink.GenericLink{LinkAttrs: netlink.LinkAttrs{Index: f.LinkIndex}}, f.Parent)
	for _, o := range all {
		if b, ok := o.(*netlink.BpfFilter); ok && b.Id == f.Id && b.Priority == f.Priority {
			return b
		}
	}
	return nil
}

// room is the first of n places in a row nobody has taken among the filters at parent, one of the ways
// through link. As far ahead as can be: a filter that is content with a packet lets none after it see
// it. In a row, for one between pathrtt_out and pathrtt_leave would let out what waits with its tag on,
// and one after that would keep pathrtt_order from it.
func room(link netlink.Link, parent uint32, n uint16) (uint16, error) {
	others, err := netlink.FilterList(link, parent)
	if err != nil {
		return 0, err
	}
	first := uint16(1)
	for prio := first; prio < first+n; prio++ {
		if slices.ContainsFunc(others, func(f netlink.Filter) bool { return f.Attrs().Priority == prio }) {
			first = prio + 1
		}
	}
	return first, nil
}

func clsact(link netlink.Link) netlink.Qdisc {
	return &netlink.GenericQdisc{
		QdiscAttrs: netlink.QdiscAttrs{LinkIndex: link.Attrs().Index, Handle: netlink.MakeHandle(0xffff, 0), Parent: netlink.HANDLE_CLSACT},
		QdiscType:  "clsact",
	}
}

// makeQueue makes the VLAN interface, with fq to keep each packet for as long as it is told to.
func (a *Attached) makeQueue() error {
	name := queueName(a.line)
	attrs := netlink.NewLinkAttrs()
	attrs.Name, attrs.ParentIndex, attrs.MTU = name, a.line.Attrs().Index, a.line.Attrs().MTU
	links, _ := netlink.LinkList()
	for a.tag = firstTag; ; a.tag-- {
		if slices.ContainsFunc(links, func(l netlink.Link) bool {
			v, ok := l.(*netlink.Vlan)
			return ok && v.ParentIndex == attrs.ParentIndex && v.VlanId == a.tag
		}) {
			continue
		}
		if a.tag < lastTag {
			return errors.New("no tag is free")
		}
		// pathrtt_leave is told first: by the time Add returns, somebody may have sent by it.
		if err := a.coll.Variables["queue_tag"].Set(uint32(a.tag)); err != nil {
			return err
		}
		err := netlink.LinkAdd(&netlink.Vlan{LinkAttrs: attrs, VlanId: a.tag, VlanProtocol: netlink.VLAN_PROTOCOL_8021Q})
		if err == nil {
			break
		}
		if !errors.Is(err, unix.EEXIST) { // taken after all: another network namespace has it
			return err
		}
	}
	q, err := netlink.LinkByName(name)
	if err != nil {
		return err
	}
	a.queue = q
	if err := errors.Join(a.coll.Variables["queue"].Set(uint32(q.Attrs().Index)), a.hook(q)); err != nil {
		return err
	}
	if err := a.put("pathrtt_wait", q, netlink.HANDLE_MIN_EGRESS, 1); err != nil {
		return err
	}
	// It has no address, and the kernel need not look for neighbours on it.
	noIPv6(q)
	return errors.Join(netlink.LinkSetARPOff(q), setFq(q.Attrs().Index), netlink.LinkSetUp(q))
}

// noIPv6 takes IPv6 addresses and routes off link, and lets nobody put more on it.
func noIPv6(link netlink.Link) {
	_ = os.WriteFile("/proc/sys/net/ipv6/conf/"+link.Attrs().Name+"/disable_ipv6", []byte("1"), 0)
}

// setFq makes fq the interface's queue. The netlink package has no field for the orphan mask.
func setFq(index int) error {
	req := nl.NewNetlinkRequest(unix.RTM_NEWQDISC, unix.NLM_F_CREATE|unix.NLM_F_REPLACE|unix.NLM_F_ACK)
	req.AddData(&nl.TcMsg{Family: nl.FAMILY_ALL, Ifindex: int32(index), Handle: netlink.MakeHandle(1, 0), Parent: netlink.HANDLE_ROOT})
	req.AddData(nl.NewRtAttr(nl.TCA_KIND, nl.ZeroTerminated("fq")))
	opts := nl.NewRtAttr(nl.TCA_OPTIONS, nil)
	// A held ACK waits here for a whole round trip; the defaults, 100 to a connection, would
	// drop most of a fast download's.
	opts.AddRtAttr(nl.TCA_FQ_PLIMIT, nl.Uint32Attr(50000))
	opts.AddRtAttr(nl.TCA_FQ_FLOW_PLIMIT, nl.Uint32Attr(10000))
	// They belong to no socket. This gives each connection's a queue apart from the others'.
	opts.AddRtAttr(nl.TCA_FQ_ORPHAN_MASK, nl.Uint32Attr(1<<32-1))
	req.AddData(opts)
	_, err := req.Execute(unix.NETLINK_ROUTE, 0)
	return err
}

func (a *Attached) Counts() (Counts, error) {
	var out [5]uint64
	for i := range out {
		var per []uint64
		if err := a.coll.Maps["counts"].Lookup(uint32(i), &per); err != nil {
			return Counts{}, err
		}
		for _, n := range per {
			out[i] += n
		}
	}
	return Counts{out[0], out[1], out[2], out[3], out[4]}, nil
}

// Intact reports whether everything Attach put on is still there.
func (a *Attached) Intact() bool {
	line, err := netlink.LinkByName(a.line.Attrs().Name)
	if err != nil || line.Attrs().Index != a.line.Attrs().Index {
		return false
	}
	queue, err := netlink.LinkByName(a.queue.Attrs().Name)
	if err != nil || queue.Attrs().Index != a.queue.Attrs().Index || queue.Attrs().Flags&net.FlagUp == 0 {
		return false
	}
	waits, err := netlink.QdiscList(queue)
	if err != nil || !slices.ContainsFunc(waits, func(q netlink.Qdisc) bool { return q.Type() == "fq" }) {
		return false
	}
	return !slices.ContainsFunc(a.filters, func(f *netlink.BpfFilter) bool { return there(f) == nil })
}

// Tidy takes addresses and routes off the queue. A network manager told to set up every interface
// there is gives it the line's, and what the server sent by it would get nowhere.
func (a *Attached) Tidy() {
	index := a.queue.Attrs().Index
	noIPv6(a.queue)
	for _, family := range []int{netlink.FAMILY_V4, netlink.FAMILY_V6} {
		addrs, _ := netlink.AddrList(a.queue, family)
		for i := range addrs {
			_ = netlink.AddrDel(a.queue, &addrs[i])
		}
		routes, _ := netlink.RouteListFiltered(family, &netlink.Route{Table: unix.RT_TABLE_UNSPEC}, netlink.RT_FILTER_TABLE)
		for _, r := range routes {
			if r.LinkIndex == index {
				_ = netlink.RouteDel(&r)
			}
			// The kernel makes one of two IPv6 routes that differ in nothing else, and shares out what goes.
			for _, hop := range r.MultiPath {
				if family == netlink.FAMILY_V6 && hop.LinkIndex == index {
					_ = netlink.RouteDel(&netlink.Route{Dst: r.Dst, Table: r.Table, Priority: r.Priority, LinkIndex: index, Gw: hop.Gw})
				}
			}
		}
	}
}

// Close takes the program off the interface, once what waits has left.
func (a *Attached) Close() error {
	var errs []error
	note := func(err error) {
		// What somebody else has taken away already is no trouble.
		if err != nil && !errors.Is(err, unix.ENOENT) && !errors.Is(err, unix.EINVAL) && !errors.Is(err, unix.ENODEV) {
			errs = append(errs, err)
		}
	}
	remove := func(f *netlink.BpfFilter) {
		if on := there(f); on != nil {
			note(netlink.FilterDel(on))
		}
	}
	last := func() string { return a.filters[len(a.filters)-1].Name }
	if len(a.filters) > 0 && (last() == "pathrtt_out" || last() == "pathrtt_in") {
		for last() == "pathrtt_out" || last() == "pathrtt_in" { // which let no more in then
			remove(a.filters[len(a.filters)-1])
			a.filters = a.filters[:len(a.filters)-1]
		}
		// Unless somebody has taken pathrtt_leave: what waits would keep its tag.
		for end := time.Now().Add(longest + 50*time.Millisecond); time.Now().Before(end) && there(a.filters[0]) != nil && a.waiting() > 0; {
			time.Sleep(10 * time.Millisecond)
		}
	}
	if a.queue != nil { // while pathrtt_leave still sees to what others send by it
		note(netlink.LinkDel(a.queue))
		a.queue = nil
	}
	for _, f := range a.filters {
		remove(f)
	}
	a.filters = nil
	for _, link := range a.hooks {
		if len(filters(link)) == 0 { // others may have used it since
			note(netlink.QdiscDel(clsact(link)))
		}
	}
	a.hooks = nil
	if a.coll != nil {
		a.coll.Close()
	}
	return errors.Join(errs...)
}

// waiting is how many packets are in the queue.
func (a *Attached) waiting() (n uint32) {
	qs, _ := netlink.QdiscList(a.queue)
	for _, q := range qs {
		if s := q.Attrs().Statistics; s != nil && s.Queue != nil {
			n += s.Queue.Qlen
		}
	}
	return n
}

// filters is what sees the packets that come and go by link.
func filters(link netlink.Link) (out []netlink.Filter) {
	for _, parent := range []uint32{netlink.HANDLE_MIN_INGRESS, netlink.HANDLE_MIN_EGRESS} {
		fs, _ := netlink.FilterList(link, parent)
		out = append(out, fs...)
	}
	return out
}

// clean takes the program off link that one which did not get to Close has left there.
func clean(link netlink.Link) {
	all := filters(link)
	left := len(all)
	remove := func(prefix string) {
		for _, f := range all {
			if b, ok := f.(*netlink.BpfFilter); ok && strings.HasPrefix(b.Name, prefix) && netlink.FilterDel(f) == nil {
				left--
			}
		}
	}
	remove("pathrtt_out")
	if q, err := netlink.LinkByName(queueName(link)); err == nil && q.Type() == "vlan" {
		_ = netlink.LinkDel(q)
	}
	remove(ours)
	if left == 0 && len(all) > 0 {
		_ = netlink.QdiscDel(clsact(link))
	}
}

func sweep() {
	links, _ := netlink.LinkList()
	for _, l := range links {
		if l.Type() == "vlan" && strings.HasPrefix(l.Attrs().Name, queuePrefix) {
			_ = netlink.LinkDel(l)
		} else if l.Attrs().EncapType == "ether" {
			clean(l)
		}
	}
}

// Addresses of websites, to ask the kernel which way it would take. Nothing is sent there.
var somewhere = []net.IP{net.IPv4(1, 1, 1, 1), net.ParseIP("2606:4700:4700::1111")}

// waysOut is the Ethernet interfaces with a default route, in any routing table: a server may send
// each of its addresses' packets by another. The error is for one that is no Ethernet, if the kernel
// would take it for an address nothing special is said about.
func waysOut() ([]string, error) {
	indexes := map[int]bool{}
	for _, family := range []int{netlink.FAMILY_V4, netlink.FAMILY_V6} {
		routes, err := netlink.RouteListFiltered(family, &netlink.Route{Table: unix.RT_TABLE_UNSPEC, Type: unix.RTN_UNICAST},
			netlink.RT_FILTER_TABLE|netlink.RT_FILTER_TYPE)
		if err != nil {
			if family == netlink.FAMILY_V6 { // a kernel without it
				continue
			}
			return nil, err
		}
		for _, r := range routes {
			if r.Dst != nil {
				if ones, _ := r.Dst.Mask.Size(); ones != 0 {
					continue
				}
			}
			indexes[r.LinkIndex] = true
			for _, hop := range r.MultiPath {
				indexes[hop.LinkIndex] = true
			}
		}
	}
	var errs []error
	taken := map[int]bool{} // for certain
	for _, ip := range somewhere {
		routes, err := netlink.RouteGet(ip)
		if err != nil {
			continue // no way there, which is usual for IPv6
		}
		for _, r := range routes {
			indexes[r.LinkIndex], taken[r.LinkIndex] = true, true
		}
	}
	var names []string
	for index := range indexes {
		link, err := netlink.LinkByIndex(index)
		if err != nil {
			continue
		}
		switch a := link.Attrs(); {
		case strings.HasPrefix(a.Name, queuePrefix): // somebody has given it a route; see Tidy
		case a.EncapType == "ether":
			names = append(names, a.Name)
		case taken[index]:
			errs = append(errs, fmt.Errorf("%w: %s (%s)", ErrInterface, a.Name, a.EncapType))
		}
	}
	if len(indexes) == 0 {
		errs = append(errs, errors.New("this server has no way to the websites"))
	}
	slices.Sort(names)
	return names, errors.Join(errs...)
}

// changes says whenever somebody, this program included, changes an interface, an address, a route, or
// what tc puts on an interface, until done.
func changes(done <-chan struct{}) <-chan struct{} {
	s, err := nl.Subscribe(unix.NETLINK_ROUTE, unix.RTNLGRP_LINK, unix.RTNLGRP_TC, unix.RTNLGRP_IPV4_IFADDR, unix.RTNLGRP_IPV6_IFADDR,
		unix.RTNLGRP_IPV4_ROUTE, unix.RTNLGRP_IPV6_ROUTE)
	if err != nil {
		return nil
	}
	changed, over := make(chan struct{}, 1), make(chan struct{})
	go func() {
		select {
		case <-done:
		case <-over:
		}
		s.Close()
	}()
	go func() {
		defer close(over)
		defer close(changed)
		for {
			if _, _, err := s.Receive(); err != nil && !errors.Is(err, unix.ENOBUFS) { // more than it could keep
				return
			}
			select {
			case changed <- struct{}{}:
			default:
			}
		}
	}()
	return changed
}
