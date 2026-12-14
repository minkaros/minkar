/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 *
 * Destination address ordering for libsystem_info (si_compare.h, and
 * si_compare_internal.h within the library).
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
#include <sys/socket_private.h>
#include <sys/uio.h>
#include <fcntl.h>
#include <sys/sys_domain.h>
#include <net/if.h>
#include <net/route.h>
#include <netinet/in.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>
#include <time.h>
#include <unistd.h>

#include "si_compare.h"
#include "si_compare_internal.h"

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
	int ifindex;			/* the interface to ask through, 0 any */
	size_t index;			/* its place in a snapshot */
	bool statistics;		/* the snapshot's */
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


/*
 * Opens a socket on the netsrc control, or returns -1. It does not block
 * (the control answers a request while it is sent, so the answer is there
 * to read at once), raises no SIGPIPE, is not inherited across exec, and
 * is closed as soon as every destination has been asked about.
 */
static int
sic_netsrc_open(void)
{
	struct ctl_info info;
	struct sockaddr_ctl sc;
	int s, on = 1;

	s = socket(PF_SYSTEM, SOCK_DGRAM, SYSPROTO_CONTROL);
	if (s < 0)
		return -1;
	if (fcntl(s, F_SETFD, FD_CLOEXEC) != 0 ||
	    setsockopt(s, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof(on)) != 0)
		goto fail;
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
	/* A new socket has no other status flag to keep. */
	if (fcntl(s, F_SETFL, O_NONBLOCK) != 0)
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

/*
 * Prepares the request for one destination and clears what is known about
 * it. Returns false when the destination is not asked about: it then has
 * no answer, and is unusable.
 */
static bool
sic_request(struct sic_dst *d, struct sic_request *req)
{
	size_t len, family_len;

	/*
	 * The scope is that of the first sa_len bytes of the address, the
	 * rest taken as zero: a destination with a short sa_len, which the
	 * kernel does not answer for, is otherwise compared by its scope
	 * alone (measured, registro-si-compare-2.md, point 5: with sa_len 5,
	 * 169.254.1.1 ties with 8.8.8.8, both global; with 6 it is
	 * link-local and goes first).
	 */
	family_len = sic_family_len(d->sa);
	if (d->sa->sa_len < 2) {
		/*
		 * A sa_len of 0 or 1, which does not even cover sa_family,
		 * gives a scope smaller than any other: such a destination goes
		 * before every other malformed IP one (sa_len 2 to 15 for IPv4,
		 * 2 to 27 for IPv6), whatever either address is, and ties with
		 * another of sa_len 0 or 1 (measured, registro-si-compare-3.md,
		 * point 4: 7 addresses of each family, every short sa_len, both
		 * orders, with statistics true and false, one call per process).
		 * Against a well-formed destination netsrc gives no IP source,
		 * the malformed one goes first (measured,
		 * registro-si-compare-4.md, point 6: sa_len 0 and 1 of four IPv4
		 * and four IPv6 addresses against 192.0.2.6, 169.254.1.1 and
		 * 8.8.8.8 through interface 99, both orders, statistics true and
		 * false). That measurement does not tell which rule decides: rule
		 * 8, by this scope 0, or an earlier one would give the same order.
		 * For sa_len 2 to 4 of 169.254.1.1 it does. Their scope compares
		 * as global (measured, registro-si-compare-6.md, point 4: sa_len
		 * 2, 3 and 4 of 169.254.1.1, 8.8.8.8, 127.0.0.1 and 10.0.2.2, which
		 * reach no byte of the address, tie with 169.254.1.1 and 8.8.8.8 of
		 * sa_len 5, which are global, and go after 169.254.1.1 of sa_len 6
		 * and 7 and 127.0.0.1 of sa_len 5 and 7, which are link-local,
		 * both orders, statistics true and false, one call per process),
		 * and they also beat 169.254.1.1 through interface 99, which rule
		 * 8 would put first, so a rule before rule 8 decides there.
		 * MINKAR-INTERFACE-UNSOURCED: in Minkar rule 5 decides first for
		 * sa_len 0 and 1 too (the malformed destination's labels, both 0,
		 * match; the other's source label is 0 and its destination label
		 * is not), which is this code's choice, not a measurement: for
		 * them no measured case tells rule 8 from an earlier rule. Against
		 * 127.0.0.1 through interface 99, which has a source, the malformed
		 * one goes after (measured, the same point; in Minkar, by rule 1).
		 */
		d->scope = 0;
	} else if (d->sa->sa_len < family_len) {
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
	d->loopback = false;
	memset(&d->rep, 0, sizeof(d->rep));
	if (!sic_is_ip(d->sa) || d->sa->sa_len > sizeof(req->dst))
		return false;
	/*
	 * A sa_len shorter than the family's address, or the unspecified
	 * address, is refused by the kernel (netsrc.c: EINVAL), so such a
	 * destination gets no answer and is unusable, as on the reference
	 * build (measured, registro-si-compare-2.md, point 5: sa_len 0 to 15
	 * for IPv4, 0 to 27 for IPv6). It is not sent: in a batch, the
	 * kernel's refusal would stop the requests after it.
	 */
	if (d->sa->sa_len < family_len)
		return false;
	if (d->sa->sa_family == AF_INET ?
	    ((const struct sockaddr_in *)(const void *)d->sa)->sin_addr.s_addr == INADDR_ANY :
	    IN6_IS_ADDR_UNSPECIFIED(&((const struct sockaddr_in6 *)(const void *)d->sa)->sin6_addr))
		return false;
	memset(req, 0, sizeof(*req));
	req->ver = SIC_NETSRC_VERSION;
	req->ifscope = (uint32_t)d->ifindex;
	/*
	 * sa_len bytes, but never more than the family's address holds: a
	 * longer sa_len (up to sizeof(req->dst)) is still compared, as on the
	 * reference build, without reading past the address.
	 */
	len = d->sa->sa_len;
	if (len > family_len)
		len = family_len;
	memcpy(&req->dst, d->sa, len);
	return true;
}

/* Keeps netsrc's answer for a destination, if it is a whole one. */
static void
sic_answer(struct sic_dst *d, size_t len)
{
	if (len != sizeof(d->rep)) {
		memset(&d->rep, 0, sizeof(d->rep));
		return;
	}
	d->answered = true;
	if (sic_is_ip(&d->rep.src.sa))
		d->src_scope = sic_scope(&d->rep.src.sa);
}

/* Asks about one destination, with a request and an answer of its own. */
static void
sic_ask_one(int s, struct sic_dst *d, const struct sic_request *req)
{
	ssize_t n;

	if (send(s, req, sizeof(*req), 0) != (ssize_t)sizeof(*req))
		return;
	n = recv(s, &d->rep, sizeof(d->rep), 0);
	sic_answer(d, n < 0 ? 0 : (size_t)n);
}

/* Throws away any answer still queued on the socket. */
static void
sic_drain(int s)
{
	struct sic_reply r;

	while (recv(s, &r, sizeof(r), 0) > 0)
		continue;
}

/* Destinations asked about with one sendmsg_x and one recvmsg_x. */
#define SIC_BATCH	32

/*
 * Asks about up to SIC_BATCH destinations with a single call each way
 * (sendmsg_x and recvmsg_x of <sys/socket_private.h>; the kernel control
 * takes a list of requests, netsrc answers each one in order while the
 * list is sent). Destinations left without an answer, if the kernel took
 * or answered only part of the list, are asked about one at a time, after
 * any answer left over is thrown away.
 */
static void
sic_ask_batch(int s, struct sic_dst **d, const struct sic_request *req, size_t n)
{
	struct msghdr_x out[SIC_BATCH], in[SIC_BATCH];
	struct iovec out_iov[SIC_BATCH], in_iov[SIC_BATCH];
	ssize_t sent, got = 0;
	size_t i;

	memset(out, 0, n * sizeof(out[0]));
	memset(in, 0, n * sizeof(in[0]));
	for (i = 0; i < n; i++) {
		out_iov[i].iov_base = (void *)(uintptr_t)&req[i];
		out_iov[i].iov_len = sizeof(req[i]);
		out[i].msg_iov = &out_iov[i];
		out[i].msg_iovlen = 1;
		in_iov[i].iov_base = &d[i]->rep;
		in_iov[i].iov_len = sizeof(d[i]->rep);
		in[i].msg_iov = &in_iov[i];
		in[i].msg_iovlen = 1;
	}
	sent = sendmsg_x(s, out, (u_int)n, 0);
	if (sent > 0)
		got = recvmsg_x(s, in, (u_int)sent, MSG_DONTWAIT);
	if (got < 0)
		got = 0;
	for (i = 0; i < (size_t)got; i++)
		sic_answer(d[i], in[i].msg_datalen);
	if ((size_t)got == n)
		return;
	sic_drain(s);
	for (; i < n; i++) {
		memset(&d[i]->rep, 0, sizeof(d[i]->rep));
		sic_ask_one(s, d[i], &req[i]);
	}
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

/* Connection history (with statistics): only failed attempts, more than 10. */
static bool
sic_failing(const struct sic_dst *d)
{
	return d->answered && d->rep.connection_attempts > 10 &&
	    d->rep.connection_successes == 0;
}

/* Connection history (with statistics): at least one success. */
static bool
sic_succeeded(const struct sic_dst *d)
{
	return d->answered && d->rep.connection_successes > 0;
}

/*
 * Is the destination's source a 6to4 (2002::/16, RFC 3056) or Teredo
 * (2001::/32, RFC 4380) address, the two encapsulating transition
 * mechanisms measured on the reference build? (rule 7) An IPv4-compatible
 * source (::/96, RFC 4291, section 2.5.5.1), which RFC 6724's policy table
 * also lists, is not one of them: see rule 7.
 */
static bool
sic_transition_source(const struct sic_dst *d)
{
	const uint8_t *a = d->rep.src.sin6.sin6_addr.s6_addr;

	if (!d->answered || d->rep.src.sa.sa_family != AF_INET6)
		return false;
	return (a[0] == 0x20 && a[1] == 0x02) ||
	    (a[0] == 0x20 && a[1] == 0x01 && a[2] == 0 && a[3] == 0);
}

/*
 * What the kernel answered, kept for a second (decided by the maintainer
 * on 12 Dec 2026, after measuring that getaddrinfo asking the kernel on
 * every call was slower than on the reference build). As on the reference
 * build (measured, registro-si-compare-2.md, "cache"): an answer is kept
 * per process for one second from when it was asked for, by address,
 * scope and the interface asked through; using it does not renew it, and
 * a change of the routes does not drop it. Unlike the reference build the
 * cache only saves asking again: the comparison never looks at whether an
 * answer came from it, so equal destinations still compare equal and
 * every comparison is symmetric. A destination not sent to the kernel
 * (a malformed one) is never kept.
 */
#define SIC_CACHE_SIZE		128
#define SIC_CACHE_NSEC		1000000000ULL

struct sic_cache_key {
	uint32_t family;
	uint32_t ifscope;
	uint32_t scope_id;
	uint8_t addr[16];
};

struct sic_cache_entry {
	bool used;
	uint64_t time;
	struct sic_cache_key key;
	struct sic_reply rep;
};

static struct {
	pthread_mutex_t mutex;
	pthread_once_t once;
	size_t next;			/* the slot to fill next, the oldest */
	struct sic_cache_entry entry[SIC_CACHE_SIZE];
	uint64_t loopback_time;		/* the loopback interfaces, when read */
	bool loopback_valid;
	size_t loopback_count;
	uint16_t loopback[8];
} sic_cache = { .mutex = PTHREAD_MUTEX_INITIALIZER, .once = PTHREAD_ONCE_INIT };

static void
sic_cache_prepare(void)
{
	pthread_mutex_lock(&sic_cache.mutex);
}

static void
sic_cache_parent(void)
{
	pthread_mutex_unlock(&sic_cache.mutex);
}

/* A child starts with nothing kept. */
static void
sic_cache_child(void)
{
	for (size_t i = 0; i < SIC_CACHE_SIZE; i++)
		sic_cache.entry[i].used = false;
	sic_cache.loopback_valid = false;
	pthread_mutex_unlock(&sic_cache.mutex);
}

static void
sic_cache_init(void)
{
	(void)pthread_atfork(sic_cache_prepare, sic_cache_parent, sic_cache_child);
}

static uint64_t
sic_now(void)
{
	return clock_gettime_nsec_np(CLOCK_MONOTONIC);
}

static bool
sic_fresh(uint64_t then, uint64_t now)
{
	return now - then < SIC_CACHE_NSEC;
}

/* The key of a request: its address, without the port. */
static void
sic_cache_key(const struct sic_request *req, struct sic_cache_key *key)
{
	memset(key, 0, sizeof(*key));
	key->family = req->dst.sa.sa_family;
	key->ifscope = req->ifscope;
	if (key->family == AF_INET) {
		memcpy(key->addr, &req->dst.sin.sin_addr, sizeof(req->dst.sin.sin_addr));
	} else {
		memcpy(key->addr, &req->dst.sin6.sin6_addr, sizeof(req->dst.sin6.sin6_addr));
		key->scope_id = req->dst.sin6.sin6_scope_id;
	}
}

/* Fills a destination's answer from the cache; false if it holds none. */
static bool
sic_cache_find(struct sic_dst *d, const struct sic_request *req, uint64_t now)
{
	struct sic_cache_key key;
	bool found = false;

	sic_cache_key(req, &key);
	pthread_mutex_lock(&sic_cache.mutex);
	for (size_t i = 0; i < SIC_CACHE_SIZE; i++) {
		struct sic_cache_entry *e = &sic_cache.entry[i];
		if (e->used && sic_fresh(e->time, now) &&
		    memcmp(&e->key, &key, sizeof(key)) == 0) {
			d->rep = e->rep;
			found = true;
			break;
		}
	}
	pthread_mutex_unlock(&sic_cache.mutex);
	if (found)
		sic_answer(d, sizeof(d->rep));
	return found;
}

/* Keeps the answers of a batch just asked about, asked at time "then". */
static void
sic_cache_add(struct sic_dst **d, const struct sic_request *req, size_t n, uint64_t then)
{
	struct sic_cache_key key;

	pthread_mutex_lock(&sic_cache.mutex);
	for (size_t j = 0; j < n; j++) {
		struct sic_cache_entry *e = NULL;
		if (!d[j]->answered)
			continue;
		sic_cache_key(&req[j], &key);
		for (size_t i = 0; i < SIC_CACHE_SIZE; i++) {
			if (sic_cache.entry[i].used &&
			    memcmp(&sic_cache.entry[i].key, &key, sizeof(key)) == 0) {
				e = &sic_cache.entry[i];
				break;
			}
		}
		if (e == NULL) {
			e = &sic_cache.entry[sic_cache.next];
			sic_cache.next = (sic_cache.next + 1) % SIC_CACHE_SIZE;
		}
		e->used = true;
		e->time = then;
		e->key = key;
		e->rep = d[j]->rep;
	}
	pthread_mutex_unlock(&sic_cache.mutex);
}

/*
 * Reads the indexes of the loopback interfaces from the interface list
 * (sysctl NET_RT_IFLIST, struct if_msghdr of <net/if.h>), into a buffer on
 * the stack when the list fits in it. False if it cannot be read, or
 * there are more than "max" of them.
 */
static bool
sic_read_loopback(uint16_t *index, size_t max, size_t *count)
{
	int mib[6] = { CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST, 0 };
	char stack[4096], *buf = stack, *p;
	size_t len = sizeof(stack);
	bool ok = true;

	*count = 0;
	if (sysctl(mib, 6, buf, &len, NULL, 0) != 0) {
		len = 0;
		if (sysctl(mib, 6, NULL, &len, NULL, 0) != 0 || len == 0 ||
		    (buf = malloc(len)) == NULL)
			return false;
		if (sysctl(mib, 6, buf, &len, NULL, 0) != 0) {
			free(buf);
			return false;
		}
	}
	for (p = buf; p + sizeof(struct if_msghdr) <= buf + len;) {
		const struct if_msghdr *ifm = (const struct if_msghdr *)(void *)p;
		if (ifm->ifm_msglen == 0)
			break;
		if (ifm->ifm_type == RTM_IFINFO && (ifm->ifm_flags & IFF_LOOPBACK) != 0) {
			if (*count == max) {
				ok = false;
				break;
			}
			index[(*count)++] = ifm->ifm_index;
		}
		p += ifm->ifm_msglen;
	}
	if (buf != stack)
		free(buf);
	return ok;
}

/*
 * Marks the destinations reached through a loopback interface. The list
 * is not read when every answered destination goes through the same
 * interface: the loopback rule could not tell them apart. What it says is
 * kept for a second, as the kernel's answers are.
 */
static void
sic_mark_loopback(struct sic_dst *d, size_t count, uint64_t now)
{
	uint16_t loopback[8];
	size_t n = 0, i, j;
	int ifindex = -1;
	bool several = false, found = false;

	for (i = 0; i < count; i++) {
		if (!d[i].answered)
			continue;
		if (ifindex == -1)
			ifindex = d[i].rep.ifindex;
		else if (d[i].rep.ifindex != ifindex)
			several = true;
	}
	if (!several)
		return;
	pthread_mutex_lock(&sic_cache.mutex);
	if (sic_cache.loopback_valid && sic_fresh(sic_cache.loopback_time, now)) {
		n = sic_cache.loopback_count;
		memcpy(loopback, sic_cache.loopback, n * sizeof(loopback[0]));
		found = true;
	}
	pthread_mutex_unlock(&sic_cache.mutex);
	if (!found) {
		if (!sic_read_loopback(loopback, 8, &n))
			return;
		pthread_mutex_lock(&sic_cache.mutex);
		sic_cache.loopback_count = n;
		memcpy(sic_cache.loopback, loopback, n * sizeof(loopback[0]));
		sic_cache.loopback_time = now;
		sic_cache.loopback_valid = true;
		pthread_mutex_unlock(&sic_cache.mutex);
	}
	for (i = 0; i < count; i++)
		for (j = 0; j < n; j++)
			if (d[i].answered && d[i].rep.ifindex == loopback[j])
				d[i].loopback = true;
}

/*
 * Finds out about every destination: from the cache, or by asking the
 * kernel on one socket, opened only if needed, in batches; with statistics
 * it also finds the loopback interfaces.
 */
static void
sic_fill(struct sic_dst *d, size_t count, bool statistics)
{
	struct sic_request req[SIC_BATCH];
	struct sic_dst *batch[SIC_BATCH];
	size_t n = 0;
	int s = -1;
	bool opened = false;
	uint64_t now;

	pthread_once(&sic_cache.once, sic_cache_init);
	now = sic_now();
	for (size_t i = 0; i < count; i++) {
		if (!sic_request(&d[i], &req[n]) || sic_cache_find(&d[i], &req[n], now))
			continue;
		if (!opened) {
			s = sic_netsrc_open();
			opened = true;
		}
		if (s < 0)
			continue;
		batch[n++] = &d[i];
		if (n == SIC_BATCH) {
			sic_ask_batch(s, batch, req, n);
			sic_cache_add(batch, req, n, now);
			n = 0;
		}
	}
	if (n > 0) {
		sic_ask_batch(s, batch, req, n);
		sic_cache_add(batch, req, n, now);
	}
	if (s >= 0)
		close(s);
	if (statistics)
		sic_mark_loopback(d, count, now);
}

/*
 * Compares two destinations already looked up. Equal answers give 0, and
 * every rule is symmetric: comparing b with a gives the opposite of
 * comparing a with b.
 */
static int
sic_compare(const struct sic_dst *d1, const struct sic_dst *d2, bool statistics)
{
	int r;

	if (d1->sa == NULL || d2->sa == NULL)
		return 0;
	if (sic_compare_family(d1->sa, d2->sa, &r))
		return r;
	/*
	 * An address longer than the kernel's request can hold is not
	 * compared at all (measured: with sa_len 29 to 255 the result is 0
	 * both ways; 28, sizeof(struct sockaddr_in6), is still compared).
	 */
	if (d1->sa->sa_len > sizeof(union sic_sockaddr) || d2->sa->sa_len > sizeof(union sic_sockaddr))
		return 0;

	/*
	 * With statistics true, the connection history netsrc gives (attempts
	 * and successes on the destination's route) comes first: a destination
	 * with more than 10 attempts and no success goes after one with
	 * successes, before every rule below (measured, registro-si-compare-3.md,
	 * point 2: 1 to 10 attempts without success tie with a route with
	 * successes, 11 to 401 lose; against a route without history, or
	 * another one with only failed attempts, they tie; one success is
	 * enough not to lose; the other route's failed attempts do not
	 * matter). registro-si-compare-2.md, point 4, saw no difference
	 * because its failing routes had a few successes. It comes before
	 * rule 1 and NETSRC_FLAG_ROUTEABLE (measured, registro-si-compare-4.md,
	 * point 2: 10.0.3.2, directly on en1 once en1 has no IPv4 address, so
	 * with no source and not routeable, with 3 successes goes before
	 * 10.0.2.9, directly on en0, and 127.0.0.9, on lo0, both routeable
	 * with 15 failed attempts; with statistics false it goes after them,
	 * by rule 1). With 15 failed attempts and no success instead, it
	 * goes after every routeable destination measured, with statistics
	 * true and false (the same point). Against 10.0.2.2, which has
	 * successes, this rule decides when statistics is true (rule 1 would
	 * give the same order, so this case alone does not tell them apart);
	 * against 10.0.2.8 and 8.8.8.8, without history, and against 10.0.2.9
	 * and 127.0.0.9, with only failed attempts too, this rule ties and
	 * rule 1 decides.
	 * So this rule is not transitive: with three destinations otherwise
	 * alike, one with only failures (F), one without history (N) and one
	 * with successes (S), F ties with N and N with S, but S goes before F.
	 * A sort then gives an order that depends on the input's
	 * (registro-si-compare-4.md, point 4: on the reference build, three
	 * loopback aliases in the six input orders, one process each, with
	 * qsort(3) and with getaddrinfo: F N S gives F N S, F S N and S F N
	 * give S F N, N F S and N S F give N S F, S N F gives S N F, the same
	 * three times). Minkar keeps the rule as measured, ties included, and
	 * gives the same orders (si-compare's class 17); why every result is a
	 * permutation of the input is said at sic_sort_compare.
	 * MINKAR-INTERFACE-UNSOURCED: a route with successes also has a round
	 * trip time and one without has none, so whether the reference build
	 * goes by the successes or by the round trip time could not be told
	 * apart; Minkar goes by the successes.
	 */
	if (statistics && (r = SIC_PREFER(!sic_failing(d1) || !sic_succeeded(d2),
	    !sic_failing(d2) || !sic_succeeded(d1))) != 0)
		return r;

	/*
	 * Rule 1: avoid unusable destinations, those netsrc gives no IP
	 * source for (an IPv6 destination always gets one, :: when there is
	 * no route); with statistics true, then those it finds no route for.
	 * When both are unusable the other rules still order them, on what
	 * netsrc answered (measured, registro-si-compare-2.md, point 1:
	 * 169.254.1.1 before 8.8.8.8 with no route for either, by rule 8;
	 * fec0::2 before 10.0.2.2 with no route for either, by this rule).
	 */
	if ((r = SIC_PREFER(sic_usable(d1), sic_usable(d2))) != 0)
		return r;
	if (statistics && (r = SIC_PREFER(d1->rep.flags & SIC_FLAG_ROUTEABLE,
	    d2->rep.flags & SIC_FLAG_ROUTEABLE)) != 0)
		return r;

	/*
	 * What the system knows about the destinations, with statistics
	 * true (measured: the reference build then also reads the interface
	 * list, and prefers a destination reached through a loopback
	 * interface, then one on a directly attached network, before RFC
	 * 6724's rule 2; a destination the kernel finds no route for, without
	 * NETSRC_FLAG_ROUTEABLE, goes after one it finds a route for, above).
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
		/*
		 * Both routeable here, or neither. Between two destinations the
		 * kernel finds no usable route for, being on a directly attached
		 * network makes no difference (measured, registro-si-compare-3.md,
		 * point 3: 10.0.3.2 directly on en1 with no IPv4 address there
		 * against 192.0.2.2 through a gateway on en1, and 3001:a::1
		 * directly on stf0 with no IPv6 address there, source ::, against
		 * one with no route, tie). Nor does being reached through a
		 * loopback interface (measured, registro-si-compare-5.md, lo0
		 * without addresses, and registro-si-compare-6.md, point 1: one
		 * destination through lo0, 192.0.2.5, against four, all IPv4;
		 * IPv6 through lo0 was not measured). With lo0 without addresses
		 * 192.0.2.5, so with no source and not routeable, ties in both
		 * orders, with statistics true and false, with 192.0.2.6 through
		 * an interface that does not exist, with 10.0.3.2 directly on en1
		 * with no IPv4 address there and with 192.0.2.2 through a gateway
		 * on en1, none of them routeable; it goes after 8.8.8.8, which is
		 * routeable. With lo0's addresses (before they were removed, and
		 * with 127.0.0.1 and ::1 put back) it has the source 127.0.0.1 and
		 * is routeable: it goes before those three with statistics true
		 * and false, and before 8.8.8.8 with statistics true only; with
		 * statistics false it goes after 8.8.8.8. Its answer then also
		 * says directly attached, so that pair alone does not tell the
		 * loopback rule from the directly-attached one. Minkar applies
		 * both rules only between routeable destinations, which gives
		 * these orders).
		 */
		if ((d1->rep.flags & SIC_FLAG_ROUTEABLE) != 0) {
			/* Prefer a destination reached through a loopback interface. */
			if ((r = SIC_PREFER(d1->loopback, d2->loopback)) != 0)
				return r;
			/* Prefer a destination on a directly attached network. */
			if ((r = SIC_PREFER(d1->rep.flags & SIC_FLAG_DIRECT,
			    d2->rep.flags & SIC_FLAG_DIRECT)) != 0)
				return r;
		}
	}

	/* Rule 2: prefer matching scope. */
	if ((r = SIC_PREFER(d1->scope == d1->src_scope, d2->scope == d2->src_scope)) != 0)
		return r;

	/*
	 * Rule 3: avoid deprecated addresses. RFC 6724, section 6: "If
	 * Source(DA) is deprecated and Source(DB) is not, then prefer DB."
	 * A deliberate difference from the reference build, which prefers
	 * the destination whose source is deprecated (measured,
	 * registro-si-compare.md, class 2); the maintainer decided on
	 * 12 Dec 2026 to follow the RFC.
	 */
	if ((r = SIC_PREFER(!(d1->rep.flags & SIC_FLAG_DEPRECATED),
	    !(d2->rep.flags & SIC_FLAG_DEPRECATED))) != 0)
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
	if ((r = SIC_PREFER(!(d1->rep.flags & SIC_FLAG_OPTIMISTIC),
	    !(d2->rep.flags & SIC_FLAG_OPTIMISTIC))) != 0)
		return r;

	/* Rule 4 (home addresses) has nothing to go on: no mobile IPv6. */

	/* Rule 5: prefer matching label. */
	if ((r = SIC_PREFER(d1->rep.label == d1->rep.dstlabel,
	    d2->rep.label == d2->rep.dstlabel)) != 0)
		return r;

	/* Rule 6: prefer higher precedence. */
	if (d1->rep.dstprecedence != d2->rep.dstprecedence)
		return d1->rep.dstprecedence > d2->rep.dstprecedence ? 1 : -1;

	/*
	 * Rule 7: prefer native transport. A destination whose source is a
	 * 6to4 (2002::/16) or Teredo (2001::/32) address goes after one whose
	 * source is not, whatever interface either goes out through
	 * (measured, registro-si-compare-3.md, point 1: with labels and
	 * precedences tied, a native ULA or global source beats a 6to4 or
	 * Teredo one, on stf0 or on en0, even where rule 9 favours the
	 * tunnelled one; 6to4 against Teredo, and a 3ffe::/16 source against a
	 * native one, tie; a native source on the tunnel interface gif0, with
	 * its endpoints set, is not affected; rule 6 comes first). Both with
	 * statistics true and false. MINKAR-INTERFACE-UNSOURCED: whether the
	 * reference build goes by the source's address or by its label in the
	 * kernel's policy table could not be told apart with the default
	 * table; Minkar goes by the address, 2002::/16 and 2001::/32 only,
	 * the prefixes of the two mechanisms measured.
	 * MINKAR-INTERFACE-UNSOURCED: an IPv4-compatible source (::/96, which
	 * RFC 6724's policy table also lists, with its own label) could not be
	 * measured: the kernel refuses to assign such an address
	 * (Kernel/xnu/bsd/netinet6/in6.c, in6_control: SIOCAIFADDR_IN6 gives
	 * EINVAL for it; measured on the reference build,
	 * registro-si-compare-3.md, point 1, with ::a00:20f/96), so it is
	 * never a source there. Minkar does not count it as a transition
	 * source.
	 */
	if ((r = SIC_PREFER(!sic_transition_source(d1), !sic_transition_source(d2))) != 0)
		return r;

	/* Rule 8: prefer smaller scope. */
	if (d1->scope != d2->scope)
		return d1->scope < d2->scope ? 1 : -1;

	/*
	 * Rule 9: prefer the longest matching prefix, between two IPv6
	 * destinations only (measured: never between two IPv4 ones), and
	 * only when each shares at least one bit with its source (measured:
	 * against a source 2001:0:0:1::15, a000::1, which shares none, ties
	 * with 2001:db8::1, 3000::1 and 1000::1; 6000::1, which shares one,
	 * loses to 2001:db8::1).
	 */
	if (d1->sa->sa_family == AF_INET6 && d2->sa->sa_family == AF_INET6 &&
	    d1->rep.src.sa.sa_family == AF_INET6 && d2->rep.src.sa.sa_family == AF_INET6) {
		int m1 = sic_common_prefix(&d1->rep.src.sin6.sin6_addr,
		    &((const struct sockaddr_in6 *)(const void *)d1->sa)->sin6_addr);
		int m2 = sic_common_prefix(&d2->rep.src.sin6.sin6_addr,
		    &((const struct sockaddr_in6 *)(const void *)d2->sa)->sin6_addr);
		if (m1 > 0 && m2 > 0 && m1 != m2)
			return m1 > m2 ? 1 : -1;
	}

	/* Rule 10: otherwise leave the order unchanged. */
	return 0;
}

int
si_destination_compare(const struct sockaddr *dst1, int dst1_ifindex,
    const struct sockaddr *dst2, int dst2_ifindex, bool statistics)
{
	struct sic_dst d[2];
	int r;

	if (dst1 == NULL || dst2 == NULL)
		return 0;
	if (sic_compare_family(dst1, dst2, &r))
		return r;
	if (dst1->sa_len > sizeof(union sic_sockaddr) || dst2->sa_len > sizeof(union sic_sockaddr))
		return 0;

	/*
	 * The answers come from the kernel or from the cache of answers kept
	 * for a second (above). The reference build, while it keeps an
	 * answer, also prefers a destination it found there to one it had to
	 * ask about (measured: a destination compared with itself is less
	 * desirable than itself on a process's first call). Minkar does not:
	 * equal destinations compare equal, and comparing b with a gives the
	 * opposite of comparing a with b (a deliberate difference, decided by
	 * the maintainer on 12 Dec 2026; registro-si-compare.md, class 5).
	 */
	memset(d, 0, sizeof(d));
	d[0].sa = dst1;
	d[0].ifindex = dst1_ifindex;
	d[1].sa = dst2;
	d[1].ifindex = dst2_ifindex;
	sic_fill(d, 2, statistics);
	return sic_compare(&d[0], &d[1], statistics);
}

/* A snapshot: the destinations, each with what the kernel said about it. */
struct si_destination_snapshot {
	size_t count;
	bool statistics;
	struct sic_dst *dst;
	struct sic_dst **sorted;
};

si_destination_snapshot_t *
si_destination_snapshot_create(const struct sockaddr * const *dst, size_t count,
    bool statistics)
{
	si_destination_snapshot_t *s;

	if ((s = calloc(1, sizeof(*s))) == NULL)
		return NULL;
	s->count = count;
	s->statistics = statistics;
	if (count > 0) {
		s->dst = calloc(count, sizeof(*s->dst));
		s->sorted = calloc(count, sizeof(*s->sorted));
		if (s->dst == NULL || s->sorted == NULL) {
			si_destination_snapshot_free(s);
			return NULL;
		}
	}
	for (size_t i = 0; i < count; i++) {
		s->dst[i].sa = dst[i];
		s->dst[i].index = i;
		s->dst[i].statistics = statistics;
		s->sorted[i] = &s->dst[i];
	}
	sic_fill(s->dst, count, statistics);
	return s;
}

/*
 * qsort(3)'s order, most desirable first: the second element against the
 * first, as si_getaddrinfo.c's _gai_addr_sort calls si_destination_compare.
 *
 * With statistics the comparison is not transitive (the connection
 * history, in sic_compare), so the order of such a list depends on the
 * qsort(3) implementation as well as on the input's order. Here that is
 * the tree's Libraries/Libsystem/libsystem_c/stdlib/FreeBSD/qsort.c (built
 * by libsystem_c/libFreeBSD/Makefile), which getaddrinfo also uses, through
 * this function or, when the snapshot cannot be made, through
 * _gai_addr_sort. Whatever the comparison returns, it gives a permutation
 * of its input: qsort.c only swaps elements (swap, vecswap and the
 * insertion sort, _isort, for short lists) within the bounds it was
 * given, and past its recursion depth it calls heapsort(3), in
 * libsystem_c/stdlib/FreeBSD/heapsort.c, which moves each element through
 * one saved copy and puts it back ("no element is 'lost'"), and which
 * returns without touching the list if that copy cannot be allocated.
 * Checked by reading those two files, not by a test of their own.
 *
 * With statistics true the comparison also has strict cycles (A before
 * B, B before C, C before A). What was measured on the reference build
 * (registro-si-compare-6.md, point 2, scenario B: every pair of six IPv4
 * destinations, in both orders, within one network state) and what this
 * code gives for the same pairs, the same results. Five of the six
 * destinations are in these strict cycles; the sixth, 10.0.2.2 (on en0,
 * 20 successes), is in none of them, though it is in two of the cycles
 * with ties below:
 *   R   10.0.3.2, directly on en1 once en1 has no IPv4 address, so with
 *       no source and not routeable; 3 successes;
 *   D0  10.0.2.8, directly on en0 by a host route; no history;
 *   DF  10.0.2.9, the same; 15 failed attempts and no success;
 *   DL  127.0.0.9, on lo0; 15 failed attempts and no success;
 *   N   8.8.8.8, through en0's default route; no history.
 * "X before Y" below means that si_destination_compare(X, Y) gives 1 and
 * si_destination_compare(Y, X) gives -1, with statistics true. The three
 * cycles, each written as three such pairs:
 *   R before DL, DL before D0, D0 before R;
 *   R before DF, DF before N, N before R;
 *   R before DL, DL before N, N before R.
 * qsort(3) of R, DL and D0 in their six input orders gives three orders,
 * R DL D0, D0 R DL and DL D0 R, each from two input orders, on both.
 * With statistics false those pairs give no strict cycle; nor, with
 * statistics true or false, do the same six destinations when R has only
 * failed attempts (15 and no success), nor four IPv6 destinations
 * (3001:a::1, whose source is ::, 2001:db8::1, 2001:db8:5::9 and
 * fec0::2). Only cycles of three were looked for.
 *
 * Besides the strict cycles, with statistics true the same pairs have
 * cycles with ties: three destinations whose results no order, ties
 * allowed, gives (two pairs tie and the third does not, or one pair
 * ties and the other two put one of its destinations before and the
 * other after the third). Three, with "X ties Y" meaning that both
 * si_destination_compare(X, Y) and si_destination_compare(Y, X) give 0:
 *   10.0.2.2 ties D0, D0 ties DF, 10.0.2.2 before DF;
 *   10.0.2.2 before DL, DL before D0, D0 ties 10.0.2.2;
 *   D0 before R, R before DF, DF ties D0.
 * When R has only failed attempts, the first two and not the third; with
 * statistics false, and among the four IPv6 destinations, none. Every
 * trio of the measured pairs was checked against every order with ties
 * (registro-si-compare-8.md, point 2); the same on both builds. Which
 * rule of either build makes each tie is not said here.
 *
 * The image test si-compare measures every pair of the six, with
 * 127.0.0.19 for DL, within one network state, and checks their results,
 * the three strict cycles and the three cycles with ties, as cycles,
 * none with statistics false nor without dependencies, and the six
 * sorts; it passes on both builds (registro-si-compare-7.md, point 3;
 * registro-si-compare-9.md, point 2). There 10.0.2.2 has failed
 * attempts as well as successes (1200 and 802 on the reference build,
 * from the test's earlier classes), and its five pairs give, on both,
 * the results they give in scenario B.
 *
 * The measurement shows these results, not which rule of the reference
 * build decides each pair. In this code, whose rules come in the order
 * of sic_compare (the history rule; rule 1 and the routeable check; then
 * the loopback and the directly-attached rules), R goes before DL and DF
 * by the history rule (R has successes, they have failures only); D0
 * and N go before R by rule 1 (R has no source; the history rule ties,
 * since D0 and N have no history); DL goes before D0 and N by the
 * loopback rule; and DF goes before N by the directly-attached rule
 * (between DL, DF, D0 and N the history rule ties: none of them has a
 * success).
 */
static int
sic_sort_compare(const void *a, const void *b)
{
	const struct sic_dst *da = *(const struct sic_dst * const *)a;
	const struct sic_dst *db = *(const struct sic_dst * const *)b;

	return sic_compare(db, da, da->statistics);
}

void
si_destination_snapshot_sort(si_destination_snapshot_t *s, size_t *order)
{
	if (s == NULL)
		return;
	if (s->count > 1)
		qsort(s->sorted, s->count, sizeof(*s->sorted), sic_sort_compare);
	for (size_t i = 0; i < s->count; i++)
		order[i] = s->sorted[i]->index;
}

void
si_destination_snapshot_free(si_destination_snapshot_t *s)
{
	if (s == NULL)
		return;
	free(s->dst);
	free(s->sorted);
	free(s);
}
