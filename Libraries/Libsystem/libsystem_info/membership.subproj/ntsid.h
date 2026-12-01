/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A Windows security identifier (SID): revision, the number of
 * sub-authorities, a 48-bit identifier authority (big-endian) and the
 * sub-authorities. Written for Minkar from the interface of the system's
 * published header.
 */

#ifndef _NTSID_H_
#define _NTSID_H_

#include <sys/types.h>

#define NTSID_MAX_AUTHORITIES 16

typedef struct {
	u_int8_t	sid_kind;
	u_int8_t	sid_authcount;
	u_int8_t	sid_authority[6];
	u_int32_t	sid_authorities[NTSID_MAX_AUTHORITIES];
} nt_sid_t;

#endif /* _NTSID_H_ */
