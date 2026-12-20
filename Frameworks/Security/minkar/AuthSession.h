/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Security sessions: a process's audit session, and what it can reach (a
 * display, a terminal). The names and values follow the tree's APSL 2.0
 * Security (OSX/libsecurity_authorization/lib/AuthSession.h); the bits
 * are the kernel's audit session flags (bsm/audit.h). Session.c. Group
 * cr/cyberduck-skim-swift, 19 Dec 2026: only SessionGetInfo, which
 * Cyberduck imports.
 */

#ifndef _SECURITY_AUTHSESSION_H_
#define _SECURITY_AUTHSESSION_H_

#include <CoreFoundation/CoreFoundation.h>
#include <MacTypes.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef UInt32 SecuritySessionId;

CF_ENUM(SecuritySessionId) {
    noSecuritySession = 0,                                  /* never a session */
    callerSecuritySession = ((SecuritySessionId)-1)         /* the caller's own */
};

typedef CF_OPTIONS(UInt32, SessionAttributeBits) {
    sessionIsRoot = 0x0001,             /* the root session (startup and system programs) */
    sessionHasGraphicAccess = 0x0010,   /* a display is available */
    sessionHasTTY = 0x0020,             /* /dev/tty is available */
    sessionIsRemote = 0x1000,           /* established over the network */
};

CF_ENUM(OSStatus) {
    errSessionSuccess = 0,
    errSessionInvalidId = -60500,
    errSessionInvalidAttributes = -60501,
    errSessionAuthorizationDenied = -60502,
    errSessionValueNotSet = -60503,
    errSessionInternal = -60008,
    errSessionInvalidFlags = -60011,
};

/* The session's identifier (never one of the constants) and attributes,
   either optional. A process can ask about its own session only (by
   callerSecuritySession or its identifier): another session's attributes
   are not given to it (errSessionInvalidId). */
OSStatus SessionGetInfo(SecuritySessionId session, SecuritySessionId *sessionId, SessionAttributeBits *attributes);

#ifdef __cplusplus
}
#endif

#endif
