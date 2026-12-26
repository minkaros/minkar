/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What permissionsd (ADR 0010), the Permission Agent, the services that
 * check (notificationd, audiod), the frameworks that ask (Foundation,
 * UserNotifications, AVFoundation, AudioToolbox) and System Preferences
 * share. Minkar's own; not installed: no binary outside the tree sees these
 * messages, so their names and numbers are Minkar's own. The interface the
 * apps see is the public API only.
 *
 * Every message is an XPC pipe dictionary with "op"; every reply has
 * "status" (0, or PERMISSION_ERR_*). Who sends is the message's audit token,
 * given by the kernel, never what the message says.
 *
 * From any process, about itself:
 *   status    service                       state; "options", the
 *                                           notification options granted
 *   request   service, options              state; and "ticket" when the
 *                                           user is to be asked
 * The ticket goes to the Permission Agent (op "ask", ticket); it asks
 * permissionsd, as the agent (checked by its code signature):
 *   question  ticket, for                   service, path, options
 *   answer    ticket, for, choice           choice: PERMISSION_ALLOWED,
 *                                           PERMISSION_DENIED, or
 *                                           PERMISSION_NOT_ASKED (no
 *                                           answer: nothing is kept)
 * "for" is the audit token (bytes) of the process that gave the agent the
 * ticket; a ticket is good only for that process, once.
 *
 * From root only (the services that do the work):
 *   check     service, for                  state; "requirement" when the
 *                                           code has one; "platform", a
 *                                           program of the system's
 *   check-requirement  service, uid, requirement   state
 *
 * From System Preferences (by its code signature) or root:
 *   list      [uid, root only]              "list": a binary property list,
 *                                           a dictionary of the services,
 *                                           each an array of entries
 *   set       service, requirement or (pid, pidversion), state
 *                                           PERMISSION_NOT_ASKED forgets it
 *
 * The store, /private/var/db/permissions/<uid>.plist (root's, 0600, in a
 * directory of root's, 0700): the same dictionary as "list", whose entries
 * have PERMISSION_KEY_REQUIREMENT (what is checked), _IDENTIFIER and _PATH
 * (shown, not checked), _STATE, _OPTIONS and _DATE. Entries of code without
 * a designated requirement are kept in permissionsd's memory only, while
 * their process lives, and are listed with _PID and _PIDVERSION instead of
 * a requirement.
 */

#ifndef _MINKAR_PERMISSIONS_H_
#define _MINKAR_PERMISSIONS_H_

#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define PERMISSIONSD_SERVICE "org.minkar.permissionsd"
#define PERMISSION_AGENT_SERVICE "org.minkar.permissionagent"
/* The Permission Agent's signing identifier (its CFBundleIdentifier): a
   platform binary of the static trust cache. */
#define PERMISSION_AGENT_ID "org.minkar.PermissionAgent"
#define PERMISSION_PREFERENCES_ID "org.minkar.systempreferences"
/* Posted (notify(3)) when a decision changes. Anyone may post it: it only
   makes its listeners ask permissionsd again. */
#define PERMISSIONS_CHANGED "org.minkar.permissions.changed"

#define PERMISSIONS_DIR "/private/var/db/permissions"

/* The services. */
#define PERMISSION_NOTIFICATIONS "notifications"
#define PERMISSION_MICROPHONE "microphone"

/* The states. */
#define PERMISSION_NOT_ASKED 0
#define PERMISSION_DENIED 1
#define PERMISSION_ALLOWED 2

#define PERMISSION_ERR_NOT_ALLOWED (-1)  /* the sender may not send this */
#define PERMISSION_ERR_INVALID (-2)
#define PERMISSION_ERR_NO_TICKET (-3)    /* no such question, or it is over */
#define PERMISSION_ERR_IO (-4)
#define PERMISSION_ERR_BUSY (-5)         /* too many questions waiting */

/* An entry of the store and of "list". */
#define PERMISSION_KEY_REQUIREMENT "Requirement"
#define PERMISSION_KEY_IDENTIFIER "Identifier"
#define PERMISSION_KEY_PATH "Path"
#define PERMISSION_KEY_STATE "State"
#define PERMISSION_KEY_OPTIONS "Options"
#define PERMISSION_KEY_DATE "Date"
#define PERMISSION_KEY_PID "PID"
#define PERMISSION_KEY_PIDVERSION "PIDVersion"

/* The notification options an app asked for (UNAuthorizationOptions'
   bits, as UserNotifications.h has them). */
#define PERMISSION_OPTION_BADGE 1
#define PERMISSION_OPTION_SOUND 2
#define PERMISSION_OPTION_ALERT 4

/*
 * The apps' side, in C only (PERMISSIONS_NO_CLIENT leaves it out, for
 * Objective-C built with ARC: XPC's objects are libxpc's, not Objective-C
 * objects ARC could manage). Each call is a short request to permissionsd, but
 * permission_request, which waits for the user while the window is up:
 * never call it on a thread that must not wait.
 */

#ifndef PERMISSIONS_NO_CLIENT
#include <xpc/xpc.h>
#include <xpc/launchd.h>

static inline xpc_object_t permission_ask_service(xpc_object_t request) {
    xpc_pipe_t pipe = xpc_pipe_create(PERMISSIONSD_SERVICE, XPC_PIPE_PRIVILEGED);
    xpc_object_t reply = NULL;

    if (pipe == NULL)
        return NULL;
    if (xpc_pipe_routine(pipe, request, &reply) != 0)
        reply = NULL;
    xpc_release(pipe);
    return reply;
}

/* The calling process's state for the service, and the notification
   options it was granted (options may be NULL); PERMISSION_NOT_ASKED when
   permissionsd cannot be reached. */
static inline int permission_status_options(const char *service, int64_t *options) {
    xpc_object_t request = xpc_dictionary_create(NULL, NULL, 0), reply;
    int state = PERMISSION_NOT_ASKED;

    if (options != NULL)
        *options = 0;
    xpc_dictionary_set_string(request, "op", "status");
    xpc_dictionary_set_string(request, "service", service);
    reply = permission_ask_service(request);
    if (reply != NULL) {
        if (xpc_dictionary_get_int64(reply, "status") == 0) {
            state = (int)xpc_dictionary_get_int64(reply, "state");
            if (options != NULL)
                *options = xpc_dictionary_get_int64(reply, "options");
        }
        xpc_release(reply);
    }
    xpc_release(request);
    return state;
}

static inline int permission_status(const char *service) {
    return permission_status_options(service, NULL);
}

/* The user is asked when nothing is decided (by the agent of the process's
   graphical session: without one, nobody is asked); the state after.
   options: the notification options asked for, else 0. */
static inline int permission_request(const char *service, int64_t options) {
    xpc_object_t request = xpc_dictionary_create(NULL, NULL, 0), reply;
    uint64_t ticket = 0;
    int state = PERMISSION_NOT_ASKED;

    xpc_dictionary_set_string(request, "op", "request");
    xpc_dictionary_set_string(request, "service", service);
    xpc_dictionary_set_int64(request, "options", options);
    reply = permission_ask_service(request);
    xpc_release(request);
    if (reply == NULL)
        return state;
    if (xpc_dictionary_get_int64(reply, "status") == 0) {
        state = (int)xpc_dictionary_get_int64(reply, "state");
        ticket = xpc_dictionary_get_uint64(reply, "ticket");
    }
    xpc_release(reply);
    if (ticket == 0)
        return state;

    /* The agent's reply says nothing: what the user chose is asked of
       permissionsd again. */
    xpc_pipe_t agent = xpc_pipe_create(PERMISSION_AGENT_SERVICE, 0);
    if (agent == NULL)
        return state;
    request = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_string(request, "op", "ask");
    xpc_dictionary_set_uint64(request, "ticket", ticket);
    reply = NULL;
    if (xpc_pipe_routine(agent, request, &reply) == 0 && reply != NULL)
        xpc_release(reply);
    xpc_release(request);
    xpc_release(agent);
    return permission_status(service);
}

/*
 * Managing (System Preferences' panes; permissionsd answers only them and
 * root). permission_copy_list: the user's decisions, a property list in
 * the bytes returned (malloc'd, *length set; NULL when refused or
 * unreachable). permission_set: an entry changed, by its requirement, or,
 * for code without one, by its process (pid and pid version); 0 or an
 * error.
 */
static inline void *permission_copy_list(size_t *length) {
    xpc_object_t request = xpc_dictionary_create(NULL, NULL, 0), reply;
    void *bytes = NULL;

    *length = 0;
    xpc_dictionary_set_string(request, "op", "list");
    reply = permission_ask_service(request);
    xpc_release(request);
    if (reply != NULL) {
        size_t n = 0;
        const void *data = xpc_dictionary_get_data(reply, "list", &n);
        if (xpc_dictionary_get_int64(reply, "status") == 0 && data != NULL && n > 0 && (bytes = malloc(n)) != NULL) {
            memcpy(bytes, data, n);
            *length = n;
        }
        xpc_release(reply);
    }
    return bytes;
}

static inline int64_t permission_set(const char *service, const char *requirement, int64_t pid, int64_t pidversion,
                                     int state) {
    xpc_object_t request = xpc_dictionary_create(NULL, NULL, 0), reply;
    int64_t status = PERMISSION_ERR_IO;

    xpc_dictionary_set_string(request, "op", "set");
    xpc_dictionary_set_string(request, "service", service);
    xpc_dictionary_set_int64(request, "state", state);
    if (requirement != NULL)
        xpc_dictionary_set_string(request, "requirement", requirement);
    else {
        xpc_dictionary_set_int64(request, "pid", pid);
        xpc_dictionary_set_int64(request, "pidversion", pidversion);
    }
    reply = permission_ask_service(request);
    xpc_release(request);
    if (reply != NULL) {
        status = xpc_dictionary_get_int64(reply, "status");
        xpc_release(reply);
    }
    return status;
}
#endif /* PERMISSIONS_NO_CLIENT */

#endif
