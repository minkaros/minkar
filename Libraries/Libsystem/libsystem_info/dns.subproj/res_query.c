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
 * (lookup.subproj/si_module.h) and the published res_query(3); the
 * answers' sources are below.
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

/*
 * What these calls answer is measured on the clean-room reference build
 * (clean-room group libsystem_info, 11 Dec 2026), and the
 * rules for a reply that is an error or has no answers come from
 * Libraries/Libsystem/libresolv/res_query.c (ISC AND BSD-3-Clause,
 * res_nquery):
 * - res_init() changes nothing in _res: every byte of _res read zero
 *   before it, after it, and after a query made without it.
 * - When the lookup module gives no reply, h_errno is HOST_NOT_FOUND,
 *   whatever the module's own status (a NULL name: the module says
 *   NO_RECOVERY, res_query's h_errno is HOST_NOT_FOUND).
 * - A negative anslen is noticed only once there is a reply: NO_RECOVERY
 *   then, HOST_NOT_FOUND when there is none.
 * - A reply is returned whole (its length, as much as fits copied), and a
 *   successful call leaves h_errno as it was.
 *
 * resolv.h makes _res a macro (the calling thread's state) when built for
 * 15.4 or later; the process-wide _res is still defined here for the
 * programs built for older systems, which read it directly.
 */
#undef _res
struct __res_state _res;

int
res_init(void)
{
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
	const u_char *pk;
	uint32_t err = SI_STATUS_NO_ERROR;
	int len, rcode = ns_r_noerror, ancount = 0;

	si = si_module_with_name("mdns");
	if (si == NULL) {
		h_errno = HOST_NOT_FOUND;
		return -1;
	}
	item = si_item_call(si, call, name, NULL, NULL, (uint32_t)class,
	    (uint32_t)type, &err);
	if (item == NULL) {
		h_errno = HOST_NOT_FOUND;
		si_module_release(si);
		return -1;
	}

	p = (si_dnspacket_t *)((uintptr_t)item + sizeof(si_item_t));
	len = p->dns_packet_len;
	pk = (const u_char *)p->dns_packet;
	if (pk != NULL && len >= NS_HFIXEDSZ) {
		/* The header's RCODE and ANCOUNT (RFC 1035, 4.1.1). */
		rcode = pk[3] & 0x0f;
		ancount = (pk[6] << 8) | pk[7];
	}
	/*
	 * Minkar: a NULL answer gives -1 with NO_RECOVERY, a deliberate
	 * difference from the reference build (ratified by the maintainer,
	 * 11 Dec 2026).
	 */
	if (len < NS_HFIXEDSZ || pk == NULL || anslen < 0 ||
	    answer == NULL) {
		h_errno = NO_RECOVERY;
		len = -1;
	} else if (rcode != ns_r_noerror || ancount == 0) {
		/* libresolv's res_nquery, for the same reply. */
		switch (rcode) {
		case ns_r_nxdomain:
			h_errno = HOST_NOT_FOUND;
			break;
		case ns_r_servfail:
			h_errno = TRY_AGAIN;
			break;
		case ns_r_noerror:
			h_errno = NO_DATA;
			break;
		default:
			h_errno = NO_RECOVERY;
			break;
		}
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
