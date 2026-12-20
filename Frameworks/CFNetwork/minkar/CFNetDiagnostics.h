/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Network diagnostics: what a program tells the system about a
 * connection that failed, for the user to diagnose. The names, types and
 * values follow the tree's APSL 2.0 CFNetwork
 * (Frameworks/CFNetwork/CFNetDiagnostics.h). Group
 * cr/cyberduck-skim-swift, 19 Dec 2026: the two calls Cyberduck imports.
 */

#ifndef __CFNETDIAGNOSTICS__
#define __CFNETDIAGNOSTICS__

#include <CoreFoundation/CoreFoundation.h>
#include <stdint.h>

CF_EXTERN_C_BEGIN

typedef int32_t CFNetDiagnosticStatus;
typedef struct __CFNetDiagnostic *CFNetDiagnosticRef;

enum CFNetDiagnosticStatusValues {
    kCFNetDiagnosticNoErr = 0,
    kCFNetDiagnosticErr = -66560L,
    kCFNetDiagnosticConnectionUp = -66559L,
    kCFNetDiagnosticConnectionIndeterminate = -66558L,
    kCFNetDiagnosticConnectionDown = -66557L
};
typedef enum CFNetDiagnosticStatusValues CFNetDiagnosticStatusValues;

/* The diagnosis of a connection to url's host (NULL when url has none). */
CFNetDiagnosticRef CFNetDiagnosticCreateWithURL(CFAllocatorRef alloc, CFURLRef url) CF_RETURNS_RETAINED;
/* Opens the diagnosis for the user and returns. Minkar has no network
   diagnosis to open yet: kCFNetDiagnosticErr. */
CFNetDiagnosticStatus CFNetDiagnosticDiagnoseProblemInteractively(CFNetDiagnosticRef details);

CF_EXTERN_C_END

#endif /* __CFNETDIAGNOSTICS__ */
