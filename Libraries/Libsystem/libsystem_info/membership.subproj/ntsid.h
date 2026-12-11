/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A Windows security identifier (SID): revision, the number of
 * sub-authorities, a 48-bit identifier authority (big-endian) and the
 * sub-authorities.
 *
 * nt_sid_t has the layout of the kernel's ntsid_t, the same identifier as
 * the kernel hands it over: Kernel/xnu/bsd/sys/kauth.h (APSL 2.0), byte
 * packed, with KAUTH_NTSID_MAX_AUTHORITIES sub-authorities (16). Source
 * recorded in clean-room group libsystem_info, 11 Dec 2026.
 */

#ifndef _NTSID_H_
#define _NTSID_H_

#include <sys/types.h>

#define NTSID_MAX_AUTHORITIES 16	/* KAUTH_NTSID_MAX_AUTHORITIES */

#pragma pack(1)
typedef struct {
	u_int8_t	sid_kind;
	u_int8_t	sid_authcount;
	u_int8_t	sid_authority[6];
	u_int32_t	sid_authorities[NTSID_MAX_AUTHORITIES];
} nt_sid_t;
#pragma pack()

#endif /* _NTSID_H_ */
