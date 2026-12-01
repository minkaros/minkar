/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <CoreEntitlements/V2/API.h>: the part of CoreEntitlements' second
 * interface that Darwin 25's xnu names. Not published (only the first
 * interface is, in EXTERNAL_HEADERS/CoreEntitlements); Minkar's own,
 * clean room (ADR 0003, decision 5), from the call sites in
 * xnu-12377.121.6:
 *   libkern/libkern/amfi/amfi.h  (CEContext_t, CEKernelAPI_t)
 *   osfmk/vm/pmap_cs.h           (CEContext_t kept by value)
 *   bsd/kern/kern_codesigning.c, bsd/kern/ubc_subr.c,
 *   bsd/sys/code_signing.h       (const CEContext_t pointers)
 *   osfmk/arm/pmap/pmap.c        (CEReturn_t and its values, CEElement_t,
 *                                 CEBuffer_t, the context types; arm64
 *                                 only, declared so the names exist)
 * Values and layouts are Minkar's; on x86-64 xnu does not look inside.
 */
#ifndef _MINKAR_COREENTITLEMENTS_V2_API_H_
#define _MINKAR_COREENTITLEMENTS_V2_API_H_

#include <sys/cdefs.h>
#include <stdint.h>
#include <stddef.h>
#include <CoreEntitlements/CoreEntitlements.h>

__BEGIN_DECLS

typedef uint32_t CEReturn_t;
enum {
	kCEReturnSuccess                       = 0,
	kCEReturnError                         = 1,
	kCEReturnV1NotEligibleForAcceleration  = 2,
};

/* What a context was made from. */
typedef uint32_t CEContextType_t;
enum {
	kCEContextTypeEntitlements                     = 0,
	kCEContextTypeProvisioningProfile              = 1,
	kCEContextTypeProvisioningProfileEntitlements  = 2,
};

/* A span of bytes. */
typedef struct _CEBuffer {
	const uint8_t *data;
	size_t         length;
} CEBuffer_t;

/* One element of a context, as a query returns it. */
typedef struct _CEElement {
	uint32_t      type;
	CEBuffer_t    value;
	int64_t       integer;
} CEElement_t;

/* A context: the entitlements (or profile) of one code signature. */
typedef struct _CEContext {
	CEContextType_t  type;
	CEQueryContext_t v1;        /* the first interface's context, if any */
	CEBuffer_t       encoded;
	void            *implementation;
} CEContext_t;

/* The library's functions, which AMFI registers (amfi_core_entitlements_register). */
typedef struct _CEKernelAPI CEKernelAPI_t;

__END_DECLS

#endif /* _MINKAR_COREENTITLEMENTS_V2_API_H_ */
