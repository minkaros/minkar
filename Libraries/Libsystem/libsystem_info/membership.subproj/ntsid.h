/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A Windows security identifier (SID): revision, the number of
 * sub-authorities, a 48-bit identifier authority (big-endian) and the
 * sub-authorities.
 *
 * MINKAR-INTERFACE-UNSOURCED: the layout of nt_sid_t (its members, their
 * order and types). No allowed input gives the user-space type: the
 * kernel's <sys/kauth.h> describes the kernel's ntsid_t, not this one, so
 * it is not a source for nt_sid_t's layout or packing (maintainer's
 * decision, 11 Dec 2026). The members written there are kept, with the
 * natural alignment of their types and no packing, because apps use this
 * interface; their only recorded origin is the incident of 1 Dec 2026,
 * and the layout has no allowed source.
 */

#ifndef _NTSID_H_
#define _NTSID_H_

#include <sys/types.h>

/*
 * The most sub-authorities a SID holds: KAUTH_NTSID_MAX_AUTHORITIES,
 * Kernel/xnu/bsd/sys/kauth.h (APSL 2.0).
 */
#define NTSID_MAX_AUTHORITIES 16

typedef struct {
	u_int8_t	sid_kind;
	u_int8_t	sid_authcount;
	u_int8_t	sid_authority[6];
	u_int32_t	sid_authorities[NTSID_MAX_AUTHORITIES];
} nt_sid_t;

#endif /* _NTSID_H_ */
