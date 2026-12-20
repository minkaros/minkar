/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * SessionGetInfo (AuthSession.h), on the kernel's audit sessions: the
 * session is the process's audit session (getaudit_addr(2)), its
 * identifier the session's, its attributes the session's flags that the
 * header names (their bits are the kernel's, bsm/audit.h:
 * AU_SESSION_FLAG_IS_INITIAL, _HAS_GRAPHIC_ACCESS, _HAS_TTY and
 * _IS_REMOTE). The kernel tells a process only of its own session, so
 * asking about another is errSessionInvalidId.
 */

#include "AuthSession.h"
#include <bsm/audit.h>
#include <errno.h>
#include <string.h>

OSStatus SessionGetInfo(SecuritySessionId session, SecuritySessionId *sessionId, SessionAttributeBits *attributes) {
    struct auditinfo_addr info;
    memset(&info, 0, sizeof(info));
    if (getaudit_addr(&info, sizeof(info)) != 0)
        return errSessionInternal;
    if (session == noSecuritySession)
        return errSessionInvalidId;
    if (session != callerSecuritySession && session != (SecuritySessionId)info.ai_asid)
        return errSessionInvalidId;
    if (sessionId != NULL)
        *sessionId = (SecuritySessionId)info.ai_asid;
    if (attributes != NULL)
        *attributes = (SessionAttributeBits)(info.ai_flags & (sessionIsRoot | sessionHasGraphicAccess |
                                                              sessionHasTTY | sessionIsRemote));
    return errSessionSuccess;
}
