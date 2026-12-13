/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 *
 * Destination address ordering for libsystem_info (si_compare.h).
 *
 * Written in a clean room. The interface comes from the callers
 * (lookup.subproj/si_getaddrinfo.c, configd's IPMonitor/ip_plugin.c); the
 * rules from RFC 6724, section 6, and from measuring Minkar's reference
 * build from outside; what the kernel tells about a destination from the
 * "com.apple.netsrc" kernel control, as Kernel/xnu/bsd/net/netsrc.h and
 * netsrc.c describe and answer it.
 */

#include <sys/types.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <sys/sysctl.h>
#include <sys/kern_control.h>
#include <sys/sys_domain.h>
#include <net/if.h>
#include <net/route.h>
#include <netinet/in.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "si_compare.h"

/*
 * The netsrc kernel control: its name, request and version 2 reply
 * (Kernel/xnu/bsd/net/netsrc.h, a private header, so declared here with
 * the same layout; the sizes were measured on the reference build: a
 * request of 36 bytes, a reply of 56).
 */
#define SIC_NETSRC_NAME		"com.apple.netsrc"
#define SIC_NETSRC_VERSION	2

#define SIC_FLAG_DEPRECATED	0x0004	/* NETSRC_FLAG_IP6_DEPRECATED */
#define SIC_FLAG_OPTIMISTIC	0x0008	/* NETSRC_FLAG_IP6_OPTIMISTIC */
#define SIC_FLAG_ROUTEABLE	0x0020	/* NETSRC_FLAG_ROUTEABLE */
#define SIC_FLAG_DIRECT		0x0040	/* NETSRC_FLAG_DIRECT */

union sic_sockaddr {
	struct sockaddr sa;
	struct sockaddr_in sin;
	struct sockaddr_in6 sin6;
};

struct sic_request {
	uint32_t ver;
	uint32_t ifscope;
	union sic_sockaddr dst;
};

struct sic_reply {
	union sic_sockaddr src;
	uint32_t min_rtt;
	uint32_t connection_attempts;
	uint32_t connection_successes;
	uint32_t flags;
	uint16_t label;
	uint16_t precedence;
	uint16_t dstlabel;
	uint16_t dstprecedence;
	uint16_t ifindex;
	uint16_t unused;
};

_Static_assert(sizeof(struct sic_request) == 36, "netsrc request");
_Static_assert(sizeof(struct sic_reply) == 56, "netsrc reply");

/* What is known about one destination. */
struct sic_dst {
	const struct sockaddr *sa;
	int scope;			/* the destination's scope */
	bool answered;			/* netsrc answered */
	struct sic_reply rep;
	int src_scope;
	bool loopback;			/* reached through a loopback interface */
};

/*
 * Scopes, as the multicast scope values of RFC 4291, section 2.7, which
 * RFC 6724, section 3.1, compares unicast scopes with: interface-local 1,
 * link-local 2, site-local 5, global 14. IPv4 addresses take RFC 6724's
 * section 3.2: loopback and autoconfiguration (169.254/16) addresses are
 * link-local, every other one global.
 *
 * What the reference build does where the RFCs leave room, measured
 * (registro-si-compare.md, class 2): a multicast address has its own
 * scope only when that is interface-, link- or site-local, and is global
 * otherwise (ff00::, ff03::, ff04::, ff08:: compare as ff0e::); an
 * IPv4-mapped address is global whatever its IPv4 address
 * (::ffff:127.0.0.1 compares as ::ffff:8.8.8.8, and loses to 127.0.0.1).
 */
#define SIC_SCOPE_INTERFACE	0x1
#define SIC_SCOPE_LINK		0x2
#define SIC_SCOPE_SITE		0x5
#define SIC_SCOPE_GLOBAL	0xe

static int
sic_scope(const struct sockaddr *sa)
{
	if (sa->sa_family == AF_INET) {
		const uint8_t *b = (const uint8_t *)&((const struct sockaddr_in *)(const void *)sa)->sin_addr;
		if (b[0] == 127 || (b[0] == 169 && b[1] == 254))
			return SIC_SCOPE_LINK;
		return SIC_SCOPE_GLOBAL;
	}
	if (sa->sa_family != AF_INET6)
		return -1;

	const struct in6_addr *a = &((const struct sockaddr_in6 *)(const void *)sa)->sin6_addr;
	if (IN6_IS_ADDR_MULTICAST(a)) {
		switch (a->s6_addr[1] & 0x0f) {
		case SIC_SCOPE_INTERFACE:
		case SIC_SCOPE_LINK:
		case SIC_SCOPE_SITE:
			return a->s6_addr[1] & 0x0f;
		}
		return SIC_SCOPE_GLOBAL;
	}
	if (IN6_IS_ADDR_LOOPBACK(a) || IN6_IS_ADDR_LINKLOCAL(a))
		return SIC_SCOPE_LINK;
	if (IN6_IS_ADDR_SITELOCAL(a))
		return SIC_SCOPE_SITE;
	return SIC_SCOPE_GLOBAL;
}

/*
 * RFC 6724's default policy table (section 2.1), for the comparison that
 * does not ask the kernel; the kernel's own table, which netsrc answers
 * from, starts out the same (Kernel/xnu/bsd/netinet6/in6_src.c).
 */
struct sic_policy {
	uint8_t prefix[16];
	uint8_t len;
	uint8_t precedence;
	uint8_t label;
};

static const struct sic_policy sic_policies[] = {
	{ { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1 }, 128, 50, 0 },	/* ::1/128 */
	{ { 0 }, 0, 40, 1 },							/* ::/0 */
	{ { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff }, 96, 35, 4 },		/* ::ffff:0:0/96 */
	{ { 0x20, 0x02 }, 16, 30, 2 },						/* 2002::/16 */
	{ { 0x20, 0x01, 0, 0 }, 32, 5, 5 },					/* 2001::/32 */
	{ { 0xfc }, 7, 3, 13 },							/* fc00::/7 */
	{ { 0 }, 96, 1, 3 },							/* ::/96 */
	{ { 0xfe, 0xc0 }, 10, 1, 11 },						/* fec0::/10 */
	{ { 0x3f, 0xfe }, 16, 1, 12 },						/* 3ffe::/16 */
};

static bool
sic_prefix_match(const uint8_t *a, const uint8_t *prefix, unsigned len)
{
	unsigned i;

	for (i = 0; i + 8 <= len; i += 8)
		if (a[i / 8] != prefix[i / 8])
			return false;
	if (i < len) {
		uint8_t mask = (uint8_t)(0xff00 >> (len - i));
		if ((a[i / 8] & mask) != (prefix[i / 8] & mask))
			return false;
	}
	return true;
}

static const struct sic_policy *
sic_policy(const struct sockaddr *sa)
{
	struct in6_addr key;
	const struct sic_policy *best = NULL;

	if (sa->sa_family == AF_INET6) {
		key = ((const struct sockaddr_in6 *)(const void *)sa)->sin6_addr;
		/*
		 * The unspecified address takes ::/0's entry, not ::/96's
		 * (measured: :: is preferred to ::2, ::1.2.3.4 and 3ffe::1,
		 * and ties with 2001:db8::1).
		 */
		if (IN6_IS_ADDR_UNSPECIFIED(&key))
			return &sic_policies[1];
	} else if (sa->sa_family == AF_INET) {
		/* An IPv4 address is looked up as its IPv4-mapped form. */
		memset(&key, 0, sizeof(key));
		key.s6_addr[10] = 0xff;
		key.s6_addr[11] = 0xff;
		memcpy(&key.s6_addr[12], &((const struct sockaddr_in *)(const void *)sa)->sin_addr, 4);
	} else {
		return NULL;
	}
	for (size_t i = 0; i < sizeof(sic_policies) / sizeof(sic_policies[0]); i++) {
		const struct sic_policy *p = &sic_policies[i];
		if (sic_prefix_match(key.s6_addr, p->prefix, p->len) &&
		    (best == NULL || p->len > best->len))
			best = p;
	}
	return best;
}

static bool
sic_is_ip(const struct sockaddr *sa)
{
	return sa->sa_family == AF_INET || sa->sa_family == AF_INET6;
}

/* Families first: an IP destination is preferred to one of any other kind. */
static bool
sic_compare_family(const struct sockaddr *a, const struct sockaddr *b, int *result)
{
	bool ia = sic_is_ip(a), ib = sic_is_ip(b);

	if (ia && ib)
		return false;
	*result = ia == ib ? 0 : ia ? 1 : -1;
	return true;
}

/* A rule: > 0 prefers the first destination, < 0 the second, 0 neither. */
#define SIC_PREFER(x, y)	((x) && !(y) ? 1 : (y) && !(x) ? -1 : 0)

int
si_destination_compare_no_dependencies(const struct sockaddr *dst1,
    const struct sockaddr *dst2)
{
	int r;

	if (dst1 == NULL || dst2 == NULL)
		return 0;
	if (sic_compare_family(dst1, dst2, &r))
		return r;

	/* Rule 6: prefer higher precedence. */
	const struct sic_policy *p1 = sic_policy(dst1), *p2 = sic_policy(dst2);
	if (p1->precedence != p2->precedence)
		return p1->precedence > p2->precedence ? 1 : -1;

	/* Rule 8: prefer smaller scope. */
	int s1 = sic_scope(dst1), s2 = sic_scope(dst2);
	if (s1 != s2)
		return s1 < s2 ? 1 : -1;

	/* Rule 10: otherwise leave the order unchanged. */
	return 0;
}

/* Opens a socket on the netsrc control, or returns -1. */
static int
sic_netsrc_open(void)
{
	struct ctl_info info;
	struct sockaddr_ctl sc;
	int s;

	s = socket(PF_SYSTEM, SOCK_DGRAM, SYSPROTO_CONTROL);
	if (s < 0)
		return -1;
	memset(&info, 0, sizeof(info));
	strlcpy(info.ctl_name, SIC_NETSRC_NAME, sizeof(info.ctl_name));
	if (ioctl(s, CTLIOCGINFO, &info) != 0)
		goto fail;
	memset(&sc, 0, sizeof(sc));
	sc.sc_len = sizeof(sc);
	sc.sc_family = AF_SYSTEM;
	sc.ss_sysaddr = AF_SYS_CONTROL;
	sc.sc_id = info.ctl_id;
	if (connect(s, (struct sockaddr *)&sc, sizeof(sc)) != 0)
		goto fail;
	return s;
fail:
	close(s);
	return -1;
}

/* The size of a family's socket address, or 0 for another family. */
static size_t
sic_family_len(const struct sockaddr *sa)
{
	if (sa->sa_family == AF_INET)
		return sizeof(struct sockaddr_in);
	if (sa->sa_family == AF_INET6)
		return sizeof(struct sockaddr_in6);
	return 0;
}

/* Asks the kernel about one destination. */
static void
sic_lookup(int s, struct sic_dst *d, int ifindex)
{
	struct sic_request req;
	size_t len, family_len;
	ssize_t n;

	/*
	 * The scope is that of the first sa_len bytes of the address, the
	 * rest taken as zero: a destination with a short sa_len, which the
	 * kernel does not answer for, is otherwise compared by its scope
	 * alone (measured, registro-si-compare-2.md, point 5: with sa_len 5,
	 * 169.254.1.1 ties with 8.8.8.8, both global; with 6 it is
	 * link-local and goes first).
	 */
	family_len = sic_family_len(d->sa);
	if (d->sa->sa_len < family_len) {
		union sic_sockaddr part;

		memset(&part, 0, sizeof(part));
		memcpy(&part, d->sa, d->sa->sa_len);
		part.sa.sa_family = d->sa->sa_family;
		d->scope = sic_scope(&part.sa);
	} else {
		d->scope = sic_scope(d->sa);
	}
	d->answered = false;
	d->src_scope = -1;
	memset(&d->rep, 0, sizeof(d->rep));
	if (s < 0 || !sic_is_ip(d->sa) || d->sa->sa_len > sizeof(req.dst))
		return;
	/*
	 * A sa_len shorter than the family's address, or the unspecified
	 * address, is refused by the kernel (netsrc.c: EINVAL), so such a
	 * destination gets no answer and is unusable, as on the reference
	 * build (measured, registro-si-compare-2.md, point 5: sa_len 0 to 15
	 * for IPv4, 0 to 27 for IPv6). It is not sent.
	 */
	if (d->sa->sa_len < family_len)
		return;
	if (d->sa->sa_family == AF_INET ?
	    ((const struct sockaddr_in *)(const void *)d->sa)->sin_addr.s_addr == INADDR_ANY :
	    IN6_IS_ADDR_UNSPECIFIED(&((const struct sockaddr_in6 *)(const void *)d->sa)->sin6_addr))
		return;
	memset(&req, 0, sizeof(req));
	req.ver = SIC_NETSRC_VERSION;
	req.ifscope = (uint32_t)ifindex;
	/*
	 * sa_len bytes, but never more than the family's address holds: a
	 * longer sa_len (up to sizeof(req.dst)) is still compared, as on the
	 * reference build, without reading past the address.
	 */
	len = d->sa->sa_len;
	if (len > family_len)
		len = family_len;
	memcpy(&req.dst, d->sa, len);
	if (send(s, &req, sizeof(req), 0) != (ssize_t)sizeof(req))
		return;
	n = recv(s, &d->rep, sizeof(d->rep), 0);
	if (n != (ssize_t)sizeof(d->rep))
		return;
	d->answered = true;
	if (sic_is_ip(&d->rep.src.sa))
		d->src_scope = sic_scope(&d->rep.src.sa);
}

/*
 * The length of the prefix two IPv6 addresses share, up to 64 bits, the
 * length of the source's prefix that RFC 6724, section 2.2, limits it to
 * (measured: fec0::5d7f:0:0:0 and fec0::ffff:0:0:0 tie against a source of
 * fec0::5d7f:99de:f1f2:bb25). The addresses are compared as they come: a
 * link-local source address the kernel answers with its scope embedded
 * (fe80:4::...) is compared that way, as on the reference build.
 */
static int
sic_common_prefix(const struct in6_addr *a, const struct in6_addr *b)
{
	int n = 0;

	for (int i = 0; i < 8; i++) {
		uint8_t x = a->s6_addr[i] ^ b->s6_addr[i];
		if (x == 0) {
			n += 8;
			continue;
		}
		while ((x & 0x80) == 0) {
			n++;
			x <<= 1;
		}
		break;
	}
	return n;
}

/* Is the destination usable: did the kernel give an IP source address for it? */
static bool
sic_usable(const struct sic_dst *d)
{
	return d->answered && sic_is_ip(&d->rep.src.sa);
}

/*
 * The interfaces that are loopback interfaces, from the interface list
 * (sysctl NET_RT_IFLIST, struct if_msghdr of <net/if.h>).
 */
static void
sic_mark_loopback(struct sic_dst *d1, struct sic_dst *d2)
{
	int mib[6] = { CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST, 0 };
	size_t len = 0;
	char *buf, *p;

	d1->loopback = d2->loopback = false;
	if (sysctl(mib, 6, NULL, &len, NULL, 0) != 0 || len == 0)
		return;
	if ((buf = malloc(len)) == NULL)
		return;
	if (sysctl(mib, 6, buf, &len, NULL, 0) == 0) {
		for (p = buf; p + sizeof(struct if_msghdr) <= buf + len;) {
			const struct if_msghdr *ifm = (const struct if_msghdr *)(void *)p;
			if (ifm->ifm_msglen == 0)
				break;
			if (ifm->ifm_type == RTM_IFINFO && (ifm->ifm_flags & IFF_LOOPBACK) != 0) {
				if (d1->answered && d1->rep.ifindex == ifm->ifm_index)
					d1->loopback = true;
				if (d2->answered && d2->rep.ifindex == ifm->ifm_index)
					d2->loopback = true;
			}
			p += ifm->ifm_msglen;
		}
	}
	free(buf);
}

int
si_destination_compare(const struct sockaddr *dst1, int dst1_ifindex,
    const struct sockaddr *dst2, int dst2_ifindex, bool statistics)
{
	struct sic_dst d1, d2;
	int r, s;

	if (dst1 == NULL || dst2 == NULL)
		return 0;
	if (sic_compare_family(dst1, dst2, &r))
		return r;
	/*
	 * An address longer than the kernel's request can hold is not
	 * compared at all (measured: with sa_len 29 to 255 the result is 0
	 * both ways; 28, sizeof(struct sockaddr_in6), is still compared).
	 */
	if (dst1->sa_len > sizeof(union sic_sockaddr) || dst2->sa_len > sizeof(union sic_sockaddr))
		return 0;

	/*
	 * Each call asks the kernel afresh. The reference build keeps the
	 * answers in a cache of its own for a few seconds and, while it does,
	 * prefers a destination it found there to one it had to ask about
	 * (measured: a destination compared with itself is less desirable
	 * than itself on a process's first call). That depends only on the
	 * cache's private state and is not imitated: equal destinations
	 * compare equal (registro-si-compare.md, class 5).
	 */
	memset(&d1, 0, sizeof(d1));
	memset(&d2, 0, sizeof(d2));
	d1.sa = dst1;
	d2.sa = dst2;
	s = sic_netsrc_open();
	sic_lookup(s, &d1, dst1_ifindex);
	sic_lookup(s, &d2, dst2_ifindex);
	if (s >= 0)
		close(s);

	/*
	 * Rule 1: avoid unusable destinations, those netsrc gives no IP
	 * source for (an IPv6 destination always gets one, :: when there is
	 * no route); with statistics true, then those it finds no route for.
	 * When both are unusable the other rules still order them, on what
	 * netsrc answered (measured, registro-si-compare-2.md, point 1:
	 * 169.254.1.1 before 8.8.8.8 with no route for either, by rule 8;
	 * fec0::2 before 10.0.2.2 with no route for either, by this rule).
	 */
	if ((r = SIC_PREFER(sic_usable(&d1), sic_usable(&d2))) != 0)
		return r;
	if (statistics && (r = SIC_PREFER(d1.rep.flags & SIC_FLAG_ROUTEABLE,
	    d2.rep.flags & SIC_FLAG_ROUTEABLE)) != 0)
		return r;

	/*
	 * What the system knows about the destinations, with statistics
	 * true (measured: the reference build then also reads the interface
	 * list, and prefers a destination reached through a loopback
	 * interface, then one on a directly attached network, before RFC
	 * 6724's rule 2; a destination the kernel finds no route for, without
	 * NETSRC_FLAG_ROUTEABLE, goes after one it finds a route for, above).
	 *
	 * The connection history netsrc gives (attempts and successes on the
	 * destination's route) does not change the order (measured,
	 * registro-si-compare-2.md, point 4: from none to 17136 attempts and
	 * 9072 successes, routes with nearly every connection failed against
	 * routes with nearly every one succeeded, both ways, always 0), and
	 * Minkar does not use it.
	 *
	 * MINKAR-INTERFACE-UNSOURCED: what else the reference build might
	 * order by when statistics is true could not be measured in the test
	 * VM, where every round trip time the kernel records is its minimum,
	 * 32, and every interface is Ethernet, loopback or a tunnel: whether
	 * two different round trip times, Wi-Fi or cellular interfaces, or
	 * the AWDL and temporary-address flags of netsrc's answer change the
	 * order. Minkar uses none of them. Measured: a known round trip time
	 * against an unknown one does not change it.
	 */
	if (statistics) {
		sic_mark_loopback(&d1, &d2);
		/* Prefer a destination reached through a loopback interface. */
		if ((r = SIC_PREFER(d1.loopback, d2.loopback)) != 0)
			return r;
		/* Prefer a destination on a directly attached network. */
		if ((r = SIC_PREFER(d1.rep.flags & SIC_FLAG_DIRECT,
		    d2.rep.flags & SIC_FLAG_DIRECT)) != 0)
			return r;
	}

	/* Rule 2: prefer matching scope. */
	if ((r = SIC_PREFER(d1.scope == d1.src_scope, d2.scope == d2.src_scope)) != 0)
		return r;

	/*
	 * Rule 3: avoid deprecated addresses. RFC 6724, section 6: "If
	 * Source(DA) is deprecated and Source(DB) is not, then prefer DB."
	 * A deliberate difference from the reference build, which prefers
	 * the destination whose source is deprecated (measured,
	 * registro-si-compare.md, class 2); the maintainer decided on
	 * 12 Dec 2026 to follow the RFC.
	 */
	if ((r = SIC_PREFER(!(d1.rep.flags & SIC_FLAG_DEPRECATED),
	    !(d2.rep.flags & SIC_FLAG_DEPRECATED))) != 0)
		return r;

	/*
	 * Rule 3 bis: avoid optimistic addresses (RFC 4429, Optimistic
	 * Duplicate Address Detection, whose address selection prefers a
	 * preferred address to an optimistic one): if Source(DA) is
	 * optimistic and Source(DB) is not, prefer DB, and the other way
	 * round. The kernel marks such a source with netsrc's
	 * NETSRC_FLAG_IP6_OPTIMISTIC. Decided by the maintainer on
	 * 12 Dec 2026 together with rule 3, whatever the reference build
	 * does (registro-si-compare-2.md, point 2).
	 */
	if ((r = SIC_PREFER(!(d1.rep.flags & SIC_FLAG_OPTIMISTIC),
	    !(d2.rep.flags & SIC_FLAG_OPTIMISTIC))) != 0)
		return r;

	/* Rule 4 (home addresses) has nothing to go on: no mobile IPv6. */

	/* Rule 5: prefer matching label. */
	if ((r = SIC_PREFER(d1.rep.label == d1.rep.dstlabel,
	    d2.rep.label == d2.rep.dstlabel)) != 0)
		return r;

	/* Rule 6: prefer higher precedence. */
	if (d1.rep.dstprecedence != d2.rep.dstprecedence)
		return d1.rep.dstprecedence > d2.rep.dstprecedence ? 1 : -1;

	/*
	 * Rule 7 (prefer native transport) is not applied, as on the
	 * reference build (measured, registro-si-compare-2.md, point 3: a
	 * destination reached through the 6to4 interface stf0 and one reached
	 * natively through en1, the same in all else, are ordered by rule 9
	 * alone, both with statistics true and false).
	 */

	/* Rule 8: prefer smaller scope. */
	if (d1.scope != d2.scope)
		return d1.scope < d2.scope ? 1 : -1;

	/*
	 * Rule 9: prefer the longest matching prefix, between two IPv6
	 * destinations only (measured: never between two IPv4 ones), and
	 * only when each shares at least one bit with its source (measured:
	 * against a source 2001:0:0:1::15, a000::1, which shares none, ties
	 * with 2001:db8::1, 3000::1 and 1000::1; 6000::1, which shares one,
	 * loses to 2001:db8::1).
	 */
	if (d1.sa->sa_family == AF_INET6 && d2.sa->sa_family == AF_INET6 &&
	    d1.rep.src.sa.sa_family == AF_INET6 && d2.rep.src.sa.sa_family == AF_INET6) {
		int m1 = sic_common_prefix(&d1.rep.src.sin6.sin6_addr,
		    &((const struct sockaddr_in6 *)(const void *)d1.sa)->sin6_addr);
		int m2 = sic_common_prefix(&d2.rep.src.sin6.sin6_addr,
		    &((const struct sockaddr_in6 *)(const void *)d2.sa)->sin6_addr);
		if (m1 > 0 && m2 > 0 && m1 != m2)
			return m1 > m2 ? 1 : -1;
	}

	/* Rule 10: otherwise leave the order unchanged. */
	return 0;
}
