/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Paths and the path monitor. The path is read from the kernel: the
 * interfaces and their addresses with getifaddrs(3), the kind of each from
 * its flags and its media (SIOCGIFMEDIA: IEEE 802.11 is Wi-Fi, Ethernet is
 * wired), and the default route from the routing table. The monitor
 * listens on a routing socket (PF_ROUTE, route(4)) and reads the path again
 * on every message; it calls its handler when the path changed.
 *
 * A path is satisfied when an interface that is up and running, not a
 * loopback one (unless the monitor asks for loopback), has an IPv4 address
 * or an IPv6 address that is not link-local; unsatisfied otherwise.
 */

#include "internal.h"
#include <ifaddrs.h>
#include <net/if.h>
#include <net/if_dl.h>
#include <net/if_media.h>
#include <net/if_types.h>
#include <net/route.h>
#include <netinet/in.h>
#include <sys/ioctl.h>
#include <sys/sysctl.h>
#include <unistd.h>
#include <fcntl.h>

/* --------------------------------------------------------------- paths */

NW_CLASS(nw_path)

static void
nw_path_finalize(nw_path_t path)
{
	struct nw_path_s *f = NW_FIELDS(nw_path, path);
	if (f->interfaces)
		CFRelease(f->interfaces);
	nw_release_opt(f->local);
	nw_release_opt(f->remote);
}

static nw_path_t
nw_path_alloc(void)
{
	nw_path_t path = NW_ALLOC(nw_path);
	NW_FIELDS(nw_path, path)->interfaces = nw_object_array_create();
	return path;
}

nw_interface_type_t
nw_interface_type_of(const char *ifname, unsigned int flags)
{
	if (flags == 0) {
		struct ifaddrs *ifa_list;
		if (getifaddrs(&ifa_list) == 0) {
			for (struct ifaddrs *ifa = ifa_list; ifa; ifa = ifa->ifa_next)
				if (strcmp(ifa->ifa_name, ifname) == 0) {
					flags = ifa->ifa_flags;
					break;
				}
			freeifaddrs(ifa_list);
		}
	}
	if (flags & IFF_LOOPBACK)
		return nw_interface_type_loopback;
	int s = socket(AF_INET, SOCK_DGRAM, 0);
	if (s < 0)
		return nw_interface_type_other;
	struct ifmediareq ifmr;
	memset(&ifmr, 0, sizeof(ifmr));
	strlcpy(ifmr.ifm_name, ifname, sizeof(ifmr.ifm_name));
	nw_interface_type_t type = nw_interface_type_other;
	if (ioctl(s, SIOCGIFMEDIA, &ifmr) == 0) {
		int media = ifmr.ifm_current ? ifmr.ifm_current : ifmr.ifm_active;
		if (IFM_TYPE(media) == IFM_IEEE80211)
			type = nw_interface_type_wifi;
		else if (IFM_TYPE(media) == IFM_ETHER)
			type = nw_interface_type_wired;
	}
	close(s);
	return type;
}

/* Whether the routing table has a default route for the family. */
static bool
nw_has_default_route(int family)
{
	int mib[6] = { CTL_NET, PF_ROUTE, 0, family, NET_RT_DUMP, 0 };
	size_t len = 0;
	if (sysctl(mib, 6, NULL, &len, NULL, 0) < 0 || len == 0)
		return false;
	char *buf = malloc(len);
	if (buf == NULL)
		return false;
	bool found = false;
	if (sysctl(mib, 6, buf, &len, NULL, 0) == 0) {
		for (char *p = buf; p < buf + len;) {
			struct rt_msghdr *rtm = (struct rt_msghdr *)(void *)p;
			if (rtm->rtm_msglen == 0)
				break;
			struct sockaddr *dst = (struct sockaddr *)(rtm + 1);
			if ((rtm->rtm_flags & RTF_UP) && (rtm->rtm_addrs & RTA_DST)) {
				if (family == AF_INET && dst->sa_family == AF_INET &&
				    ((struct sockaddr_in *)(void *)dst)->sin_addr.s_addr == 0 &&
				    !(rtm->rtm_flags & RTF_HOST)) {
					found = true;
					break;
				}
				if (family == AF_INET6 && dst->sa_family == AF_INET6 &&
				    IN6_IS_ADDR_UNSPECIFIED(&((struct sockaddr_in6 *)(void *)dst)->sin6_addr) &&
				    !(rtm->rtm_flags & RTF_HOST)) {
					found = true;
					break;
				}
			}
			p += rtm->rtm_msglen;
		}
	}
	free(buf);
	return found;
}

static bool
nw_path_has_interface(nw_path_t path, const char *name)
{
	CFArrayRef a = NW_FIELDS(nw_path, path)->interfaces;
	for (CFIndex i = 0; i < CFArrayGetCount(a); i++)
		if (strcmp(nw_interface_get_name((nw_interface_t)CFArrayGetValueAtIndex(a, i)), name) == 0)
			return true;
	return false;
}

nw_path_t
nw_path_create_current(nw_interface_type_t required, uint32_t prohibited_mask, const char *required_name)
{
	nw_path_t path = nw_path_alloc();
	struct nw_path_s *f = NW_FIELDS(nw_path, path);
	struct ifaddrs *ifa_list;
	f->status = nw_path_status_unsatisfied;
	if (getifaddrs(&ifa_list) != 0)
		return path;
	bool want_loopback = required == nw_interface_type_loopback ||
	    (required_name && strncmp(required_name, "lo", 2) == 0);
	for (struct ifaddrs *ifa = ifa_list; ifa; ifa = ifa->ifa_next) {
		if (ifa->ifa_addr == NULL)
			continue;
		int family = ifa->ifa_addr->sa_family;
		if (family != AF_INET && family != AF_INET6)
			continue;
		if ((ifa->ifa_flags & (IFF_UP | IFF_RUNNING)) != (IFF_UP | IFF_RUNNING))
			continue;
		bool loopback = (ifa->ifa_flags & IFF_LOOPBACK) != 0;
		if (loopback != want_loopback)
			continue;
		if (required_name && strcmp(ifa->ifa_name, required_name) != 0)
			continue;
		bool usable = family == AF_INET ||
		    loopback || !IN6_IS_ADDR_LINKLOCAL(&((struct sockaddr_in6 *)(void *)ifa->ifa_addr)->sin6_addr);
		if (!usable)
			continue;
		nw_interface_type_t type = nw_interface_type_of(ifa->ifa_name, ifa->ifa_flags);
		if (required != nw_interface_type_other && type != required)
			continue;
		if (prohibited_mask & (1u << type))
			continue;
		if (family == AF_INET)
			f->ipv4 = true;
		else
			f->ipv6 = true;
		if (!nw_path_has_interface(path, ifa->ifa_name)) {
			nw_interface_t interface = nw_interface_create(ifa->ifa_name,
			    if_nametoindex(ifa->ifa_name), type);
			/* The interface of the default route first. */
			CFArrayAppendValue(f->interfaces, interface);
			nw_release(interface);
		}
	}
	freeifaddrs(ifa_list);
	if (CFArrayGetCount(f->interfaces) > 0) {
		f->status = nw_path_status_satisfied;
		if (!want_loopback) {
			/* An address without a route reaches only its own network. */
			f->ipv4 = f->ipv4 && nw_has_default_route(AF_INET);
			f->ipv6 = f->ipv6 && nw_has_default_route(AF_INET6);
		}
		f->dns = !want_loopback && (f->ipv4 || f->ipv6);
	} else {
		f->reason = nw_path_unsatisfied_reason_not_available;
	}
	return path;
}

nw_path_t
nw_path_create_for_connection(const struct sockaddr *local, const struct sockaddr *remote,
    nw_endpoint_t local_endpoint, nw_endpoint_t remote_endpoint)
{
	nw_path_t path = nw_path_alloc();
	struct nw_path_s *f = NW_FIELDS(nw_path, path);
	f->status = nw_path_status_satisfied;
	f->ipv4 = remote->sa_family == AF_INET;
	f->ipv6 = remote->sa_family == AF_INET6;
	f->dns = true;
	nw_set((void **)&f->local, local_endpoint);
	nw_set((void **)&f->remote, remote_endpoint);
	/* The interface that has the local address. */
	struct ifaddrs *ifa_list;
	if (local && getifaddrs(&ifa_list) == 0) {
		for (struct ifaddrs *ifa = ifa_list; ifa; ifa = ifa->ifa_next) {
			if (ifa->ifa_addr == NULL || ifa->ifa_addr->sa_family != local->sa_family)
				continue;
			bool same = false;
			if (local->sa_family == AF_INET)
				same = ((struct sockaddr_in *)(void *)ifa->ifa_addr)->sin_addr.s_addr ==
				    ((const struct sockaddr_in *)(const void *)local)->sin_addr.s_addr;
			else if (local->sa_family == AF_INET6)
				same = IN6_ARE_ADDR_EQUAL(&((struct sockaddr_in6 *)(void *)ifa->ifa_addr)->sin6_addr,
				    &((const struct sockaddr_in6 *)(const void *)local)->sin6_addr);
			if (same) {
				nw_interface_t interface = nw_interface_create(ifa->ifa_name,
				    if_nametoindex(ifa->ifa_name), nw_interface_type_of(ifa->ifa_name, ifa->ifa_flags));
				CFArrayAppendValue(f->interfaces, interface);
				nw_release(interface);
				break;
			}
		}
		freeifaddrs(ifa_list);
	}
	return path;
}

nw_path_status_t
nw_path_get_status(nw_path_t path)
{
	return NW_FIELDS(nw_path, path)->status;
}

nw_path_unsatisfied_reason_t
nw_path_get_unsatisfied_reason(nw_path_t path)
{
	return NW_FIELDS(nw_path, path)->reason;
}

bool
nw_path_uses_interface_type(nw_path_t path, nw_interface_type_t type)
{
	CFArrayRef a = NW_FIELDS(nw_path, path)->interfaces;
	for (CFIndex i = 0; i < CFArrayGetCount(a); i++)
		if (nw_interface_get_type((nw_interface_t)CFArrayGetValueAtIndex(a, i)) == type)
			return true;
	return false;
}

void
nw_path_enumerate_interfaces(nw_path_t path, nw_path_enumerate_interfaces_block_t block)
{
	CFArrayRef a = NW_FIELDS(nw_path, path)->interfaces;
	for (CFIndex i = 0; i < CFArrayGetCount(a); i++)
		if (!block((nw_interface_t)CFArrayGetValueAtIndex(a, i)))
			break;
}

bool nw_path_is_expensive(nw_path_t path) { return NW_FIELDS(nw_path, path)->expensive; }
bool nw_path_is_constrained(nw_path_t path) { return NW_FIELDS(nw_path, path)->constrained; }
bool nw_path_has_ipv4(nw_path_t path) { return NW_FIELDS(nw_path, path)->ipv4; }
bool nw_path_has_ipv6(nw_path_t path) { return NW_FIELDS(nw_path, path)->ipv6; }
bool nw_path_has_dns(nw_path_t path) { return NW_FIELDS(nw_path, path)->dns; }

nw_endpoint_t
nw_path_copy_effective_local_endpoint(nw_path_t path)
{
	return nw_retain_opt(NW_FIELDS(nw_path, path)->local);
}

nw_endpoint_t
nw_path_copy_effective_remote_endpoint(nw_path_t path)
{
	return nw_retain_opt(NW_FIELDS(nw_path, path)->remote);
}

bool
nw_path_is_equal(nw_path_t a, nw_path_t b)
{
	struct nw_path_s *x = NW_FIELDS(nw_path, a), *y = NW_FIELDS(nw_path, b);
	if (x->status != y->status || x->ipv4 != y->ipv4 || x->ipv6 != y->ipv6 || x->dns != y->dns ||
	    x->expensive != y->expensive || x->constrained != y->constrained)
		return false;
	CFIndex n = CFArrayGetCount(x->interfaces);
	if (n != CFArrayGetCount(y->interfaces))
		return false;
	for (CFIndex i = 0; i < n; i++) {
		nw_interface_t p = (nw_interface_t)CFArrayGetValueAtIndex(x->interfaces, i);
		nw_interface_t q = (nw_interface_t)CFArrayGetValueAtIndex(y->interfaces, i);
		if (strcmp(nw_interface_get_name(p), nw_interface_get_name(q)) != 0 ||
		    nw_interface_get_type(p) != nw_interface_get_type(q))
			return false;
	}
	return true;
}

/* -------------------------------------------------------- the monitor */

struct nw_path_monitor_s {
	NW_HEADER;
	nw_interface_type_t required;
	uint32_t prohibited;
	dispatch_queue_t queue;		/* the client's */
	dispatch_queue_t internal;	/* serial, targets queue */
	nw_path_monitor_update_handler_t update;
	nw_path_monitor_cancel_handler_t cancel;
	dispatch_source_t source;
	int fd;
	nw_path_t last;
	bool started, cancelled;
};

NW_CLASS(nw_path_monitor)

static void
nw_path_monitor_finalize(nw_path_monitor_t monitor)
{
	struct nw_path_monitor_s *f = NW_FIELDS(nw_path_monitor, monitor);
	nw_set_block((void **)&f->update, NULL);
	nw_set_block((void **)&f->cancel, NULL);
	nw_release_opt(f->last);
	if (f->internal)
		dispatch_release(f->internal);
	if (f->queue)
		dispatch_release(f->queue);
}

nw_path_monitor_t
nw_path_monitor_create(void)
{
	return nw_path_monitor_create_with_type(nw_interface_type_other);
}

nw_path_monitor_t
nw_path_monitor_create_with_type(nw_interface_type_t required)
{
	nw_path_monitor_t monitor = NW_ALLOC(nw_path_monitor);
	NW_FIELDS(nw_path_monitor, monitor)->required = required;
	NW_FIELDS(nw_path_monitor, monitor)->fd = -1;
	return monitor;
}

void
nw_path_monitor_prohibit_interface_type(nw_path_monitor_t monitor, nw_interface_type_t type)
{
	NW_FIELDS(nw_path_monitor, monitor)->prohibited |= 1u << type;
}

void
nw_path_monitor_set_queue(nw_path_monitor_t monitor, dispatch_queue_t queue)
{
	struct nw_path_monitor_s *f = NW_FIELDS(nw_path_monitor, monitor);
	if (f->started)
		return;
	dispatch_retain(queue);
	if (f->queue)
		dispatch_release(f->queue);
	f->queue = queue;
}

void
nw_path_monitor_set_update_handler(nw_path_monitor_t monitor, nw_path_monitor_update_handler_t handler)
{
	nw_set_block((void **)&NW_FIELDS(nw_path_monitor, monitor)->update, handler);
}

void
nw_path_monitor_set_cancel_handler(nw_path_monitor_t monitor, nw_path_monitor_cancel_handler_t handler)
{
	nw_set_block((void **)&NW_FIELDS(nw_path_monitor, monitor)->cancel, handler);
}

/* On the internal queue: read the path, and tell the client if it changed. */
static void
nw_path_monitor_check(nw_path_monitor_t monitor, bool always)
{
	struct nw_path_monitor_s *f = NW_FIELDS(nw_path_monitor, monitor);
	if (f->cancelled)
		return;
	nw_path_t path = nw_path_create_current(f->required, f->prohibited, NULL);
	if (always || f->last == NULL || !nw_path_is_equal(path, f->last)) {
		nw_set((void **)&f->last, path);
		if (f->update)
			f->update(path);
	}
	nw_release(path);
}

void
nw_path_monitor_start(nw_path_monitor_t monitor)
{
	struct nw_path_monitor_s *f = NW_FIELDS(nw_path_monitor, monitor);
	if (f->started || f->queue == NULL)
		return;
	f->started = true;
	f->internal = dispatch_queue_create_with_target("org.minkar.network.path-monitor",
	    DISPATCH_QUEUE_SERIAL, f->queue);
	nw_retain(monitor);	/* until cancelled */
	f->fd = socket(PF_ROUTE, SOCK_RAW, 0);
	if (f->fd >= 0) {
		fcntl(f->fd, F_SETFL, fcntl(f->fd, F_GETFL) | O_NONBLOCK);
		fcntl(f->fd, F_SETFD, FD_CLOEXEC);
		f->source = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, (uintptr_t)f->fd, 0, f->internal);
		int fd = f->fd;
		dispatch_source_set_event_handler(f->source, ^{
			char buf[2048];
			bool any = false;
			while (read(fd, buf, sizeof(buf)) > 0)
				any = true;
			if (any)
				nw_path_monitor_check(monitor, false);
		});
		dispatch_source_set_cancel_handler(f->source, ^{
			close(fd);
		});
		dispatch_resume(f->source);
	}
	dispatch_async(f->internal, ^{
		nw_path_monitor_check(monitor, true);
	});
}

void
nw_path_monitor_cancel(nw_path_monitor_t monitor)
{
	struct nw_path_monitor_s *f = NW_FIELDS(nw_path_monitor, monitor);
	if (!f->started) {
		f->cancelled = true;
		return;
	}
	dispatch_async(f->internal, ^{
		if (f->cancelled)
			return;
		f->cancelled = true;
		if (f->source) {
			dispatch_source_cancel(f->source);
			dispatch_release(f->source);
			f->source = NULL;
		}
		if (f->cancel)
			f->cancel();
		nw_set_block((void **)&f->update, NULL);
		nw_set_block((void **)&f->cancel, NULL);
		nw_release(monitor);
	});
}

nw_path_t
nw_minkar_path_monitor_copy_current_path(nw_path_monitor_t monitor)
{
	struct nw_path_monitor_s *f = NW_FIELDS(nw_path_monitor, monitor);
	return nw_path_create_current(f->required, f->prohibited, NULL);
}
