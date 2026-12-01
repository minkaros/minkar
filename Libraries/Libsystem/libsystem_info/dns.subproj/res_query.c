/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The BIND 4 resolver calls that libSystem itself answers: res_init(),
 * res_query() and res_search(), and the _res state they keep. A query is
 * asked of the system's lookup modules (the "mdns" module, through
 * mDNSResponder), which hand back the DNS reply packet; the full resolver
 * is libresolv's. Written for Minkar from the lookup modules' interface
 * (lookup.subproj/si_module.h) and the published res_query(3).
 */

#include <sys/types.h>
#include <netinet/in.h>
#include <arpa/nameser.h>
#include <netdb.h>
#include <string.h>

/*
 * <resolv.h> renames these calls to libresolv's (res_9_*); this file
 * defines the plain names that libSystem exports.
 */
#include <resolv.h>
#undef res_init
#undef res_query
#undef res_search

#include "si_module.h"

int res_init(void);
int res_query(const char *, int, int, u_char *, int);
int res_search(const char *, int, int, u_char *, int);

struct __res_state _res;

int
res_init(void)
{
	_res.retrans = RES_TIMEOUT;
	_res.retry = RES_DFLRETRY;
	_res.options = RES_DEFAULT | RES_INIT;
	_res.ndots = 1;
	return 0;
}

/*
 * Asks the lookup modules; puts as much of the reply as fits in answer
 * and returns the reply's whole length, or -1 with h_errno set.
 */
static int
ask(int call, const char *name, int class, int type, u_char *answer,
    int anslen)
{
	si_mod_t *si;
	si_item_t *item;
	si_dnspacket_t *p;
	uint32_t err = SI_STATUS_NO_ERROR;
	int len;

	if (name == NULL || answer == NULL || anslen < 0) {
		h_errno = NO_RECOVERY;
		return -1;
	}
	if ((_res.options & RES_INIT) == 0)
		res_init();

	si = si_module_with_name("mdns");
	if (si == NULL) {
		h_errno = NO_RECOVERY;
		return -1;
	}
	item = si_item_call(si, call, name, NULL, NULL, (uint32_t)class,
	    (uint32_t)type, &err);
	if (item == NULL) {
		h_errno = err != SI_STATUS_NO_ERROR ? (int)err : HOST_NOT_FOUND;
		si_module_release(si);
		return -1;
	}

	p = (si_dnspacket_t *)((uintptr_t)item + sizeof(si_item_t));
	len = p->dns_packet_len;
	if (len < 0 || p->dns_packet == NULL) {
		h_errno = NO_RECOVERY;
		len = -1;
	} else {
		memcpy(answer, p->dns_packet, len < anslen ? len : anslen);
	}

	si_item_release(item);
	si_module_release(si);
	return len;
}

int
res_query(const char *name, int class, int type, u_char *answer, int anslen)
{
	return ask(SI_CALL_DNS_QUERY, name, class, type, answer, anslen);
}

int
res_search(const char *name, int class, int type, u_char *answer, int anslen)
{
	return ask(SI_CALL_DNS_SEARCH, name, class, type, answer, anslen);
}
