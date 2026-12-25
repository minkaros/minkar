/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What root's programs tell keychaind (ADR 0009, KeychainItem.h): a login
 * password just checked, the end of a session, a password changed.
 * Minkar's own; not installed.
 */

#ifndef _MINKAR_KEYCHAIN_TELL_H_
#define _MINKAR_KEYCHAIN_TELL_H_

#include <dispatch/dispatch.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <xpc/xpc.h>
#include <xpc/launchd.h>
#include "KeychainItem.h"

static inline void _KeychainForget(char *s) {
    if (s != NULL) {
        memset_s(s, strlen(s), 0, strlen(s));
        free(s);
    }
}

/* Waits for the answer at most this many seconds, in the end without it: a
   keychain that does not open must not keep anybody from logging in. The
   words may be NULL. */
static inline void KeychainTell(const char *op, uid_t uid, const char *password, const char *old, const char *new,
                                unsigned seconds) {
    char *p = password != NULL ? strdup(password) : NULL, *o = old != NULL ? strdup(old) : NULL,
         *n = new != NULL ? strdup(new) : NULL;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);

    dispatch_retain(done);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        xpc_pipe_t pipe = xpc_pipe_create(KEYCHAIND_SERVICE, XPC_PIPE_PRIVILEGED);
        xpc_object_t request = xpc_dictionary_create(NULL, NULL, 0), reply = NULL;

        xpc_dictionary_set_string(request, "op", op);
        xpc_dictionary_set_uint64(request, "uid", uid);
        if (p != NULL)
            xpc_dictionary_set_string(request, "password", p);
        if (o != NULL)
            xpc_dictionary_set_string(request, "old", o);
        if (n != NULL)
            xpc_dictionary_set_string(request, "new", n);
        if (pipe != NULL) {
            if (xpc_pipe_routine(pipe, request, &reply) == 0 && reply != NULL)
                xpc_release(reply);
            xpc_release(pipe);
        }
        xpc_release(request);
        _KeychainForget(p);
        _KeychainForget(o);
        _KeychainForget(n);
        dispatch_semaphore_signal(done);
        dispatch_release(done);
    });
    if (seconds > 0)
        dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)seconds * (int64_t)NSEC_PER_SEC));
    dispatch_release(done);
}

#endif
