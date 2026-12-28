// SPDX-License-Identifier: GPL-2.0 OR MIT
/*
 * Keeps what a website can time about a connection in step with how far away its visitor is.
 *
 * A website reached through a chain of servers talks TCP to the last one, whose kernel answers
 * within a few milliseconds, and TLS to the visitor, who is much further off. Xray marks each of
 * its sockets with the round trip between this server and the visitor; for those connections, no
 * packet leaves here that answers the website sooner than the visitor could have:
 *
 *   - whatever the kernel sends by itself (a bare ACK, an answer to a probe, a reset, a
 *     retransmission) waits until one round trip after the website's newest segment;
 *   - data goes out at once, but acknowledges only what the visitor could have received when
 *     they sent it;
 *   - that the website has accepted the connection, the kernel itself is only told when the
 *     visitor would have heard. Data it sent before that would wait here for longer than it
 *     waits for an answer, and it would take the line for one that loses packets.
 *
 * A packet comes to the line's way out twice, with a queue in between:
 *
 *   the line: pathrtt_out says when it leaves
 *     -> a VLAN interface on the line, whose fq sends a packet at its skb->tstamp and not before
 *     -> the line again, with a tag on: pathrtt_leave takes that off and writes what the packet
 *        says, now that it does leave
 *     -> the queue the line always had, or of several, by pathrtt_order, the first
 *
 * What a packet says must be written last. A website drops data stamped earlier than what it has
 * already seen, and only then is it known what went before. A VLAN interface hands a packet to
 * the line within the call that took it from its queue, so none can overtake another there; a
 * veth pair would leave each with whichever processor it came by.
 *
 * fq keeps one queue to a socket and lets nothing out of it before the first, so what the kernel
 * sends by itself is handed over as a copy that belongs to no socket: data does not wait behind
 * it. Nothing here sleeps, and a connection without the mark is left alone.
 *
 * One thing goes for the whole server: it no longer answers UDP to a port no program has.
 */
#include <linux/bpf.h>
#include <linux/if_ether.h>
#include <linux/in.h>
#include <linux/in6.h>
#include <linux/pkt_cls.h>
#include <bpf/bpf_endian.h>
#include <bpf/bpf_helpers.h>

/* SO_MARK is MARK_MAGIC with the round trip in the low half, in MARK_UNIT. */
#define MARK_MAGIC 0x52540000u
#define MARK_MASK 0xffff0000u
#define MARK_UNIT 100000ull
/* What a packet is marked with here whose old sequence number is on purpose. */
#define MARK_OLD (MARK_MAGIC | 0xffff)
/* What pathrtt_leave notes on a packet for pathrtt_order. */
#define WAITED 1
#define MSEC 1000000ull

/* What was acknowledged when, kept for a third longer than one round trip. */
#define SLOTS 32
#define SLOT(n) ((n) & (SLOTS - 1))
#define SLOTS_PER_TRIP 24

/* Data that acknowledges the same as a bare ACK follows it by this much. */
#define SETTLE 100000ull

/* The most segments a packet still to be cut up holds: 64 KiB of the smallest usual ones. */
#define SEGMENTS 64

#define FIN 0x01
#define SYN 0x02
#define RST 0x04
#define ACK 0x10

struct key {
	__u32 site[4];
	__u32 self[4];
	__be16 site_port;
	__be16 self_port;
};

/* One moment of the connection: at `at` the kernel had received everything before `ack`. */
struct slot {
	__u64 since; /* when the first segment it covers arrived; `at` is the last */
	__u64 at;
	__u32 ack;
	__u32 echo; /* the website's timestamp that goes with it */
};

struct conn {
	__u64 trip;      /* ns between the website's segment and the visitor's answer */
	__u64 opened;    /* when the website accepted the connection */
	__u64 last_in;   /* when its newest did */
	__u64 spoke;     /* when its newest data did */
	__u64 missed;    /* when it last acknowledged nothing new */
	__u64 last_ack;  /* when the last bare ACK leaves */
	__u64 last_data; /* when the last new data leaves, which later data may not pass */
	__u64 busy;      /* when the last of all that waits here leaves */
	__u32 heard;     /* the website's newest acknowledgment */
	__u32 beyond;    /* end of the newest data it has said it received out of order */
	__u32 newest;    /* the slot in use, counted from 1 */
	__u32 sent;      /* end of the newest data sent */
	__u32 clock;     /* our timestamp clock, less the milliseconds since boot */
	__u32 left;      /* end of the newest data that has left */
	__u32 told;      /* the newest acknowledgment that has left, */
	__u32 told_echo; /* the timestamp that came back with it, */
	__u32 told_val;  /* and the newest of our own */
	__u32 number;    /* what the next IPv4 packet is to be numbered */
	__u32 flags;
	__u32 pad;
	struct slot slots[SLOTS];
};

#define HAS_CLOCK 1
#define HAS_TOLD 2
#define HAS_TOLD_VAL 4
#define HAS_BEYOND 8
#define HAS_NUMBER 16
/* The website has accepted: that is waiting, has been handed back, is known to the kernel. */
#define ACCEPTED 32
#define HANDED_BACK 64
#define OPEN 128
/* Something has come from the website. */
#define ANSWERED 256

struct {
	__uint(type, BPF_MAP_TYPE_LRU_HASH);
	__uint(max_entries, 8192);
	__type(key, struct key);
	__type(value, struct conn);
} conns SEC(".maps");

/* A segment that is being sent again. The kernel cannot tell that it waits here, takes it for
 * lost, and sends it again and again, more or fewer segments at a time. */
struct repeat_key {
	struct key key;
	__u32 seq;
};

struct {
	__uint(type, BPF_MAP_TYPE_LRU_HASH);
	__uint(max_entries, 16384);
	__type(key, struct repeat_key);
	__type(value, __u64); /* when it leaves */
} repeats SEC(".maps");

struct {
	__uint(type, BPF_MAP_TYPE_ARRAY);
	__uint(max_entries, 1);
	__type(key, __u32);
	__type(value, struct conn);
} blank SEC(".maps");

/* When the packet being handed over on this processor leaves; 0 when there is none. */
struct {
	__uint(type, BPF_MAP_TYPE_PERCPU_ARRAY);
	__uint(max_entries, 1);
	__type(key, __u32);
	__type(value, __u64);
} handing SEC(".maps");

enum { COUNT_CONNS, COUNT_HELD, COUNT_REACKED, COUNT_REPEATS, COUNT_SPARED, COUNT_ANSWERED, COUNT_N };

struct {
	__uint(type, BPF_MAP_TYPE_PERCPU_ARRAY);
	__uint(max_entries, COUNT_N);
	__type(key, __u32);
	__type(value, __u64);
} counts SEC(".maps");

/* The VLAN interface with the queue, and its tag: none until there is one. */
__u32 queue, queue_tag = 0xffff;

struct seg {
	struct key key;
	__u32 l4;
	__u32 payload;
	__u32 seq;
	__u32 ack;
	__u32 val;
	__u32 echo;
	__u32 ts;       /* offset of the timestamps in the packet, 0 without them */
	__u32 sack;     /* offset and length of the SACK option, 0 without it */
	__u32 sack_len;
	__u8 flags;
};

static __always_inline void count(__u32 what)
{
	__u64 *n = bpf_map_lookup_elem(&counts, &what);

	if (n)
		(*n)++;
}

static __always_inline int before(__u32 a, __u32 b) { return (__s32)(a - b) < 0; }

/* set notes something about a connection, while another processor may be noting something else. */
static __always_inline void set(struct conn *c, __u32 flag)
{
	if (!(c->flags & flag))
		__sync_fetch_and_or(&c->flags, flag);
}

/* Always 0, which the verifier cannot know: it then sees every turn of the loop below as the
 * same one, instead of following each way the options could be laid out. */
__u32 nought;

/* options finds the timestamps and SACK options among the len bytes of options at off. */
static __always_inline void options(struct __sk_buff *skb, struct seg *s, __u32 off, __u32 len)
{
	__u32 i = nought, ts = nought, sack = nought, sack_len = nought;
	__u8 opt[64] = {};

	if (len < 1 || len > 40)
		return;
	/* Said again in the one form every kernel's verifier follows. */
	len = ((len - 1) & 63) + 1;
	barrier_var(len);
	if (len > 64 || bpf_skb_load_bytes(skb, off, opt, len))
		return;
	for (int n = 0; n < 20; n++) {
		__u32 kind, size;

		i &= 63;
		barrier_var(i);
		if (i + 1 >= len)
			break;
		kind = opt[i & 63];
		if (kind == 0)
			break;
		if (kind == 1) {
			i++;
			continue;
		}
		size = opt[(i + 1) & 63];
		if (size < 2 || i + size > len)
			break;
		if (kind == 8 && size == 10) {
			ts = i + 2;
		} else if (kind == 5) {
			sack = i + 1; /* past the kind, so that it is not 0 */
			sack_len = size;
		}
		i += size;
	}
	if (ts) {
		__be32 v[2];

		if (!bpf_skb_load_bytes(skb, off + ts, v, sizeof(v))) {
			s->ts = off + ts;
			s->val = bpf_ntohl(v[0]);
			s->echo = bpf_ntohl(v[1]);
		}
	}
	if (sack) {
		s->sack = off + sack - 1;
		s->sack_len = sack_len;
	}
}

/* parse reads a TCP segment; out says it leaves this server. */
static __always_inline int parse(struct __sk_buff *skb, struct seg *s, int out)
{
	__u32 total, off = ETH_HLEN;
	struct {
		__be16 source, dest;
		__be32 seq, ack;
		__u8 doff, flags;
	} __attribute__((packed)) th;
	__u32 *src = out ? s->key.self : s->key.site;
	__u32 *dst = out ? s->key.site : s->key.self;

	if (skb->protocol == bpf_htons(ETH_P_IP)) {
		__be32 h[5];
		__u32 first;

		if (bpf_skb_load_bytes(skb, off, h, sizeof(h)))
			return 0;
		first = bpf_ntohl(h[0]);
		/* TCP, and not a fragment: Linux sends none, and one would have no ports to read. */
		if (((bpf_ntohl(h[2]) >> 16) & 0xff) != IPPROTO_TCP || (bpf_ntohl(h[1]) & 0x3fff))
			return 0;
		src[0] = h[3];
		dst[0] = h[4];
		total = first & 0xffff;
		s->l4 = off + ((first >> 24) & 0xf) * 4;
	} else if (skb->protocol == bpf_htons(ETH_P_IPV6)) {
		__be32 h[10];
		__u32 second;

		if (bpf_skb_load_bytes(skb, off, h, sizeof(h)))
			return 0;
		second = bpf_ntohl(h[1]);
		if (((second >> 8) & 0xff) != IPPROTO_TCP)
			return 0;
		src[0] = h[2], src[1] = h[3], src[2] = h[4], src[3] = h[5];
		dst[0] = h[6], dst[1] = h[7], dst[2] = h[8], dst[3] = h[9];
		total = second >> 16;
		if (total)
			total += 40;
		s->l4 = off + 40;
	} else {
		return 0;
	}
	if (!total) /* longer than the header can say */
		total = skb->len - off;
	if (bpf_skb_load_bytes(skb, s->l4, &th, sizeof(th)))
		return 0;
	s->key.self_port = out ? th.source : th.dest;
	s->key.site_port = out ? th.dest : th.source;
	s->seq = bpf_ntohl(th.seq);
	s->ack = bpf_ntohl(th.ack);
	s->flags = th.flags;
	off = s->l4 - off + (th.doff >> 4) * 4;
	s->payload = total > off ? total - off : 0;
	options(skb, s, s->l4 + 20, (th.doff >> 4) * 4 - 20);
	return 1;
}

/* put32 replaces the 4 bytes of the TCP header at off and mends the checksum. */
static __always_inline void put32(struct __sk_buff *skb, struct seg *s, __u32 off, __u32 was, __u32 is)
{
	__be32 a = bpf_htonl(was), b = bpf_htonl(is);
	__u32 diff;

	if (was == is)
		return;
	diff = bpf_csum_diff(&a, 4, &b, 4, 0);
	if ((off - s->l4) & 1)
		diff = diff << 8 | diff >> 24;
	if (!bpf_skb_store_bytes(skb, off, &b, 4, 0))
		bpf_l4_csum_replace(skb, s->l4 + 16, 0, diff, 0);
}

/* no_sack turns the SACK option into padding. */
static __always_inline void no_sack(struct __sk_buff *skb, struct seg *s)
{
	/* A SACK option is 2 bytes and up to four blocks of 8, after two of padding: whole words. */
	__u32 off = s->sack + 2;

	if (!s->sack || (s->sack - s->l4) % 4 != 2)
		return;
	{
		__be32 v;

		if (bpf_skb_load_bytes(skb, s->sack - 2, &v, 4))
			return;
		put32(skb, s, s->sack - 2, bpf_ntohl(v), 0x01010101);
	}
	for (int i = 0; i < 8; i++) {
		__be32 v;

		if (off + 4 > s->sack + s->sack_len)
			return;
		if (bpf_skb_load_bytes(skb, off, &v, 4))
			return;
		put32(skb, s, off, bpf_ntohl(v), 0x01010101);
		off += 4;
	}
}

static __always_inline struct conn *begin(struct seg *s, __u64 trip)
{
	__u32 zero = 0;
	struct conn *c = bpf_map_lookup_elem(&blank, &zero);

	if (!c || bpf_map_update_elem(&conns, &s->key, c, BPF_ANY))
		return 0;
	c = bpf_map_lookup_elem(&conns, &s->key);
	if (!c)
		return 0;
	c->trip = trip;
	c->sent = c->heard = c->left = s->seq;
	count(COUNT_CONNS);
	return c;
}

/* repeated says when data the kernel sends again may leave: 0 if it should not at all. */
static __always_inline __u64 repeated(struct __sk_buff *skb, struct conn *c, struct seg *s, __u64 now)
{
	struct repeat_key id = { .key = s->key, .seq = s->seq };
	__u32 size = skb->gso_size, n = skb->gso_segs, waits = 1;
	__u64 leave, wait = c->trip / 4;
	struct bpf_sock *sk = skb->sk;

	/* The kernel takes what waits here for sent, and by that guesses at losses early: go by what
	 * the website has said. Without SACK, that is the same acknowledgment again. */
	if ((c->flags & HAS_BEYOND) ? before(s->seq, c->beyond) : s->seq == c->heard && now - c->missed < c->trip) {
		leave = c->last_in + c->trip;
	} else {
		/* It has said nothing of this. The visitor is only at the point of hearing from it after
		 * one trip, and gives up waiting after two. */
		if (now < c->last_data + c->trip)
			return 0;
		leave = c->last_data + 2 * c->trip;
	}
	if (leave < now)
		leave = now;
	if (sk && (sk = bpf_sk_fullsock(sk))) {
		struct bpf_tcp_sock *tp = bpf_tcp_sock(sk);

		if (tp && (__u64)tp->srtt_us * 250 > wait) /* srtt_us is 8 times the time: this is twice */
			wait = (__u64)tp->srtt_us * 250;
	}
	if (!size || !n)
		n = 1;
	/* Not if the one before this has not left yet, or the website's answer to it is still due. */
	for (__u32 i = 0; i < SEGMENTS && i < n; i++, id.seq += size) {
		__u64 *was = bpf_map_lookup_elem(&repeats, &id);

		if (!was || now >= *was + wait) {
			waits = 0;
			break;
		}
	}
	if (waits)
		return 0;
	id.seq = s->seq;
	for (__u32 i = 0; i < SEGMENTS && i < n; i++, id.seq += size)
		bpf_map_update_elem(&repeats, &id, &leave, BPF_ANY);
	return leave;
}

/* until tells pathrtt_wait when the packet that comes to it next leaves. */
static __always_inline void until(struct conn *c, __u64 *handed, __u64 leave)
{
	*handed = leave;
	if (c->busy < leave)
		c->busy = leave;
}

/* hold has a copy of the packet, which belongs to no socket, leave at `leave`. */
static __always_inline int hold(struct __sk_buff *skb, struct conn *c, __u64 *handed, __u64 leave)
{
	until(c, handed, leave);
	bpf_clone_redirect(skb, queue, 0);
	*handed = 0;
	count(COUNT_HELD);
	return TC_ACT_STOLEN; /* which the kernel takes for sent */
}

/* pass has the packet itself leave at `leave`, after its socket's others. */
static __always_inline int pass(struct conn *c, __u64 *handed, __u64 leave)
{
	until(c, handed, leave);
	return bpf_redirect(queue, 0);
}

/* refuses_udp says that the packet tells somebody no program here has the UDP port they sent to.
 * A website that goes on sending over QUIC to a visitor who has left would hear that from the
 * kernel within milliseconds; from the router a visitor sits behind it would hear nothing. */
static __always_inline int refuses_udp(struct __sk_buff *skb)
{
	__u8 h[10], error[2], sent;
	__u32 l4;

	if (skb->protocol == bpf_htons(ETH_P_IP)) {
		if (bpf_skb_load_bytes(skb, ETH_HLEN, h, sizeof(h)) || h[9] != IPPROTO_ICMP)
			return 0;
		l4 = ETH_HLEN + (h[0] & 0xf) * 4;
		return !bpf_skb_load_bytes(skb, l4, error, 2) && error[0] == 3 && error[1] == 3 &&
		       !bpf_skb_load_bytes(skb, l4 + 8 + 9, &sent, 1) && sent == IPPROTO_UDP;
	}
	if (skb->protocol == bpf_htons(ETH_P_IPV6)) {
		if (bpf_skb_load_bytes(skb, ETH_HLEN, h, sizeof(h)) || h[6] != IPPROTO_ICMPV6)
			return 0;
		l4 = ETH_HLEN + 40;
		return !bpf_skb_load_bytes(skb, l4, error, 2) && error[0] == 1 && error[1] == 4 &&
		       !bpf_skb_load_bytes(skb, l4 + 8 + 6, &sent, 1) && sent == IPPROTO_UDP;
	}
	return 0;
}

/* waited says that the packet comes from the queue. */
static __always_inline int waited(struct __sk_buff *skb)
{
	return skb->vlan_present && (skb->vlan_tci & 0xfff) == queue_tag;
}

/* pathrtt_out sees what leaves by the line, and sends it to wait. */
SEC("tc")
int pathrtt_out(struct __sk_buff *skb)
{
	__u64 now, trip, edge, leave, *handed;
	struct seg s = {};
	struct slot *cur;
	struct conn *c;
	__u32 end, marked, zero = 0;

	if (waited(skb))
		return TC_ACT_UNSPEC;
	handed = bpf_map_lookup_elem(&handing, &zero);
	if (!handed || !parse(skb, &s, 1))
		return refuses_udp(skb) ? TC_ACT_SHOT : TC_ACT_UNSPEC;
	now = bpf_ktime_get_ns();
	trip = (__u64)(skb->mark & ~MARK_MASK) * MARK_UNIT;
	marked = (skb->mark & MARK_MASK) == MARK_MAGIC && trip;
	c = bpf_map_lookup_elem(&conns, &s.key);
	if ((s.flags & (SYN | ACK)) == SYN) {
		if (!marked) { /* the same ports, for something else now */
			if (c)
				bpf_map_delete_elem(&conns, &s.key);
			return TC_ACT_UNSPEC;
		}
		if (!c || c->sent != s.seq + 1) { /* or it is the same one again */
			/* While something waits of the connection that had these ports, it would be taken for
			 * this one's. The kernel asks again in a second. */
			if (c && c->busy + 10 * MSEC > now)
				return TC_ACT_STOLEN;
			c = begin(&s, trip);
		}
	} else if (!c && marked) {
		/* Open since before the program was here, or idle for so long that it was forgotten. */
		c = begin(&s, trip);
		if (c) {
			c->opened = c->last_in = c->spoke = now;
			/* What was sent before this may be lost, and come again. */
			c->heard = s.seq - (1u << 30);
			set(c, OPEN);
		}
	}
	if (!c)
		return TC_ACT_UNSPEC;
	/* What the kernel sends once the socket is gone has no mark; the trip is kept for it. */
	if (marked)
		c->trip = trip;
	trip = c->trip;

	/* The kernel stamps a segment with the time it means it to leave, which is in skb->tstamp and
	 * with pacing not now. What it sends without a socket has none. */
	if (s.ts && (skb->tstamp || !(c->flags & HAS_CLOCK))) {
		c->clock = s.val - (__u32)((skb->tstamp ? skb->tstamp : now) / MSEC);
		set(c, HAS_CLOCK);
	}
	end = s.seq + s.payload + !!(s.flags & SYN) + !!(s.flags & FIN);
	if (s.flags & SYN) {
		c->sent = end;
		c->last_data = now;
		return pass(c, handed, now);
	}

	/* Note what the kernel acknowledges now, and since when it could. A reset may say nothing. */
	cur = &c->slots[SLOT(c->newest)];
	if ((s.flags & (ACK | RST)) == ACK &&
	    (!c->newest || before(cur->ack, s.ack) || (s.ts && before(cur->echo, s.echo)))) {
		if (!c->newest || c->last_in - cur->since >= trip / SLOTS_PER_TRIP) {
			cur = &c->slots[SLOT(c->newest + 1)];
			cur->since = c->last_in;
			cur->at = c->last_in;
			barrier();
			c->newest++;
		}
		cur->at = c->last_in;
		barrier();
		cur->ack = s.ack;
		cur->echo = s.echo;
	}
	edge = c->last_in ? c->last_in + trip : 0;

	if (!s.payload && !(s.flags & FIN)) { /* a bare ACK or a reset: the kernel's own */
		leave = edge > now ? edge : now;
		if (!(s.flags & RST)) {
			if (leave < c->last_ack)
				leave = c->last_ack;
			c->last_ack = leave;
		}
		if (before(s.seq, c->sent)) /* a probe, which the website answers because of that */
			skb->mark = MARK_OLD;
		return hold(skb, c, handed, leave);
	}
	if (before(s.seq, c->sent)) {
		count(COUNT_REPEATS);
		leave = repeated(skb, c, &s, now);
		if (!leave)
			return TC_ACT_STOLEN;
		if (s.sack && edge > leave)
			no_sack(skb, &s);
		return hold(skb, c, handed, leave);
	}
	leave = c->last_data > now ? c->last_data : now;
	if (skb->tstamp > leave)
		leave = skb->tstamp; /* the kernel's own pacing */
	/* Not before the ACK that opens the connection. */
	if (c->opened + trip + SETTLE > leave)
		leave = c->opened + trip + SETTLE;
	/* The visitor's answer to the newest data, a little early: the trip varies. */
	if (c->spoke + trip > leave && c->spoke + trip - leave <= trip / 3)
		leave = c->spoke + trip;
	if (s.sack && edge > leave)
		no_sack(skb, &s);
	c->sent = end;
	c->last_data = leave;
	return pass(c, handed, leave);
}

/* pathrtt_wait sees it enter the queue, and tells the queue until when. */
SEC("tc")
int pathrtt_wait(struct __sk_buff *skb)
{
	__u32 zero = 0;
	__u64 *handed = bpf_map_lookup_elem(&handing, &zero);

	if (!handed || !*handed)
		return TC_ACT_SHOT; /* not from pathrtt_out */
	skb->tstamp = *handed;
	*handed = 0;
	return TC_ACT_UNSPEC;
}

/* renumber gives an IPv4 packet the number after that of the one that left before it. The kernel
 * numbered them in the order it made them. What it sends without a socket has 0, and keeps it. */
static __always_inline void renumber(struct __sk_buff *skb, struct conn *c)
{
	__be16 was, is;

	if (skb->protocol != bpf_htons(ETH_P_IP) || bpf_skb_load_bytes(skb, ETH_HLEN + 4, &was, 2) || !was)
		return;
	if (!(c->flags & HAS_NUMBER)) {
		c->number = bpf_ntohs(was);
		set(c, HAS_NUMBER);
	}
	is = bpf_htons(c->number);
	c->number += skb->gso_segs ? skb->gso_segs : 1;
	if (is != was && !bpf_skb_store_bytes(skb, ETH_HLEN + 4, &is, 2, 0))
		bpf_l3_csum_replace(skb, ETH_HLEN + 10, was, is, 2);
}

/* pathrtt_leave sees it come back to the line, and writes what it says. */
SEC("tc")
int pathrtt_leave(struct __sk_buff *skb)
{
	__u32 ack, echo, val, own, end, old;
	struct seg s = {};
	struct conn *c;
	__u64 now;

	skb->cb[0] = 0;
	if (!waited(skb))
		return TC_ACT_UNSPEC;
	if (bpf_skb_vlan_pop(skb) || !parse(skb, &s, 1))
		return TC_ACT_SHOT;
	if ((s.flags & (SYN | ACK)) == (SYN | ACK)) { /* the website's, which pathrtt_in had wait */
		struct key key = { .site_port = s.key.self_port, .self_port = s.key.site_port };

		__builtin_memcpy(key.site, s.key.self, sizeof(key.site));
		__builtin_memcpy(key.self, s.key.site, sizeof(key.self));
		c = bpf_map_lookup_elem(&conns, &key);
		if (!c)
			return TC_ACT_SHOT;
		set(c, HANDED_BACK);
		skb->tstamp = 0;
		return bpf_redirect(skb->ifindex, BPF_F_INGRESS);
	}
	skb->cb[0] = WAITED;
	old = skb->mark == MARK_OLD;
	skb->mark = 0; /* An interface below this one may have the program, too: it has had its wait. */
	c = bpf_map_lookup_elem(&conns, &s.key);
	if (!c)
		return TC_ACT_UNSPEC;
	now = bpf_ktime_get_ns();
	if (!(s.flags & (SYN | RST))) {
		ack = s.ack;
		echo = s.echo;
		own = !s.payload && !(s.flags & FIN);
		if (!own) {
			/* The website has had it since: the first one was not lost after all. */
			if (s.payload && !before(c->heard, s.seq + s.payload)) {
				count(COUNT_SPARED);
				return TC_ACT_SHOT;
			}
			/* The newest moment the visitor can have known of when they sent this. If they are
			 * suddenly much further off, all that is kept is too recent: nothing new then. */
			if (c->flags & HAS_TOLD) {
				ack = c->told;
				echo = c->told_echo;
			}
			for (__u32 i = 0; i < SLOTS && i < c->newest; i++) {
				struct slot *was = &c->slots[SLOT(c->newest - i)];

				if (was->at + c->trip + SETTLE > now)
					continue;
				ack = was->ack;
				echo = was->echo;
				break;
			}
		}
		/* None goes back on what has been said. */
		if (c->flags & HAS_TOLD) {
			if (before(ack, c->told)) {
				if (own && !s.sack)
					return TC_ACT_SHOT;
				ack = c->told;
			}
			if (before(echo, c->told_echo))
				echo = c->told_echo;
		}
		c->told = ack;
		c->told_echo = echo;
		set(c, HAS_TOLD);
		if (ack != s.ack || echo != s.echo) {
			put32(skb, &s, s.l4 + 8, s.ack, ack);
			if (s.ts)
				put32(skb, &s, s.ts + 4, s.echo, echo);
			count(COUNT_REACKED);
		}
	}
	end = s.seq + s.payload + !!(s.flags & SYN) + !!(s.flags & FIN);
	if (end != s.seq) {
		if (before(c->left, end))
			c->left = end;
	} else if (!(s.flags & RST) && !old && before(s.seq, c->left)) {
		/* Data has left while this waited: the website takes no ACK from before that. */
		put32(skb, &s, s.l4 + 4, s.seq, c->left);
	}
	if (s.ts && (c->flags & HAS_CLOCK)) {
		val = c->clock + (__u32)(now / MSEC);
		if ((c->flags & HAS_TOLD_VAL) && before(val, c->told_val))
			val = c->told_val;
		c->told_val = val;
		set(c, HAS_TOLD_VAL);
		put32(skb, &s, s.ts, s.val, val);
	}
	renumber(skb, c);
	return TC_ACT_UNSPEC;
}

/* pathrtt_order says which packets have waited: those go by the first of the line's queues. The kernel
 * would choose one by the processor that sent a packet, and one that goes by another queue can get
 * out ahead of what left before it. */
SEC("tc")
int pathrtt_order(struct __sk_buff *skb)
{
	return skb->cb[0] == WAITED ? -1 : 0;
}

/* pathrtt_in sees what arrives by the line. A server where it does not, because somebody else's
 * filter keeps that or it comes by another interface, still gets to its websites. */
SEC("tc")
int pathrtt_in(struct __sk_buff *skb)
{
	struct seg s = {};
	struct conn *c;
	__u32 news;
	__u64 now;

	if (!parse(skb, &s, 0))
		return TC_ACT_UNSPEC;
	c = bpf_map_lookup_elem(&conns, &s.key);
	if (!c)
		return TC_ACT_UNSPEC;
	if (!(c->flags & ANSWERED)) {
		set(c, ANSWERED);
		count(COUNT_ANSWERED);
	}
	now = bpf_ktime_get_ns();
	/* An acknowledgment of what was never sent is for an older connection on these ports, or forged. */
	news = (s.flags & ACK) && before(c->heard, s.ack) && !before(c->sent, s.ack);
	if ((s.flags & SYN) && news && !(c->flags & OPEN)) {
		__u32 zero = 0;
		__u64 *handed = bpf_map_lookup_elem(&handing, &zero);
		__u8 self[ETH_ALEN];

		if (c->flags & HANDED_BACK) {
			set(c, OPEN);
			return TC_ACT_UNSPEC;
		}
		/* The first will do, unless it was lost while it waited. */
		if (!handed || ((c->flags & ACCEPTED) && now < c->opened + c->trip + 50 * MSEC))
			return TC_ACT_SHOT;
		/* It waits on the way out: should it ever get there, then not in the gateway's name. */
		if (bpf_skb_load_bytes(skb, 0, self, sizeof(self)) ||
		    bpf_skb_store_bytes(skb, ETH_ALEN, self, sizeof(self), 0))
			return TC_ACT_SHOT;
		set(c, ACCEPTED);
		c->opened = c->last_in = c->spoke = now;
		return pass(c, handed, now + c->trip);
	}
	c->last_in = now;
	if (s.payload || (s.flags & (SYN | FIN)))
		c->spoke = now;
	if (!s.payload && s.ack == c->heard)
		c->missed = now;
	for (__u32 i = 0; i < 4 && s.sack && i * 8 + 10 <= s.sack_len; i++) {
		__be32 end;

		if (bpf_skb_load_bytes(skb, s.sack + 6 + i * 8, &end, 4))
			break;
		if (!(c->flags & HAS_BEYOND) || before(c->beyond, bpf_ntohl(end)))
			c->beyond = bpf_ntohl(end);
		set(c, HAS_BEYOND);
	}
	if (news)
		c->heard = s.ack;
	/* The kernel sizes its window by how long data takes from when it asked for it. By the timestamps
	 * that is since its ACK left here, which was a trip later. */
	if (s.ts && s.payload && s.echo && !(s.flags & SYN))
		put32(skb, &s, s.ts + 4, s.echo, s.echo - (__u32)(c->trip / MSEC));
	return TC_ACT_UNSPEC;
}

char LICENSE[] SEC("license") = "Dual MIT/GPL";
