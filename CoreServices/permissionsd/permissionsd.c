/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * permissionsd: whether an app may show notifications and record from the
 * microphone (ADR 0010), for each user. Root's, started by launchd on its
 * first request; the messages are in Permissions.h.
 *
 * - A decision is about the app's code: its designated requirement, checked
 *   against the audit token the kernel gives with each message, never its
 *   path, name or bundle identifier (kept only to be shown). It is kept in a
 *   file of root's per user, which only this service writes. Code without a
 *   valid signature, or without a designated requirement, has nothing to be
 *   known by later: what the user chose holds while its process lives (its
 *   pid and pid version), in memory only.
 * - Minkar's own programs (valid platform binaries of the static trust
 *   cache, not debugged) may always show notifications. Nothing else
 *   changes a decision: no setting, variable or entitlement is read.
 * - The user is asked by the Permission Agent, in the user's session: the
 *   app is given a ticket, good only for that process and that permission,
 *   and gives it to the agent, which asks here what to ask and gives the
 *   answer. The agent is known by the kernel's record of its code signature.
 * - The services that do the work ask here (root only) about the process
 *   they work for, by its token; System Preferences (by its code signature)
 *   and root may list and change the decisions. Each change is posted
 *   (PERMISSIONS_CHANGED), so a recording in progress stops at once.
 *
 * One request at a time, on one thread; nothing here waits for another
 * process.
 */

#include "Permissions.h"

#include <CoreFoundation/CoreFoundation.h>
#include <Security/Security.h>
#include <bsm/libbsm.h>
#include <errno.h>
#include <fcntl.h>
#include <libproc.h>
#include <limits.h>
#include <notify.h>
#include <os/log.h>
#include <servers/bootstrap.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>
#include <xpc/launchd.h>

extern int csops_audittoken(pid_t pid, unsigned int ops, void *useraddr, size_t usersize, audit_token_t *token);

/* The kernel's code signing operations and flags (the tree's
   bsd/sys/codesign.h and osfmk/kern/cs_blobs.h). */
#define CS_OPS_STATUS		0
#define CS_OPS_IDENTITY		11
#define CS_VALID		0x00000001
#define CS_PLATFORM_BINARY	0x04000000
#define CS_DEBUGGED		0x10000000

/* Minkar's own limits: a user's questions waiting at once, how long one
   lives (the agent waits a minute for the user, after the questions before
   it), how large a user's file may be, how many entries a service keeps for
   a user, and how many processes are remembered. */
#define MAX_TICKETS	16
#define TICKET_LIFE	300
#define MAX_FILE	(1024 * 1024)
#define MAX_ENTRIES	512
#define MAX_PROCESSES	256

static const char *const kServices[] = { PERMISSION_NOTIFICATIONS, PERMISSION_MICROPHONE };
#define SERVICE_COUNT 2

static int serviceIndex(const char *service) {
    for (int i = 0; service != NULL && i < SERVICE_COUNT; i++)
        if (strcmp(service, kServices[i]) == 0)
            return i;
    return -1;
}

static CFStringRef serviceKey(int service) {
    return service == 0 ? CFSTR(PERMISSION_NOTIFICATIONS) : CFSTR(PERMISSION_MICROPHONE);
}

/* ---- Who sends ------------------------------------------------------------- */

static bool sameToken(const audit_token_t *a, const audit_token_t *b) {
    return memcmp(a, b, sizeof(*a)) == 0;
}

static uint32_t codeFlags(const audit_token_t *token) {
    audit_token_t copy = *token;
    pid_t pid = audit_token_to_pid(copy);
    uint32_t flags = 0;

    if (pid <= 0 || csops_audittoken(pid, CS_OPS_STATUS, &flags, sizeof(flags), &copy) != 0)
        return 0;
    return flags;
}

/* The process the token names still runs: the kernel checks the pid and its
   version, so a process that took a freed pid is not it. */
static bool alive(const audit_token_t *token) {
    audit_token_t copy = *token;
    uint32_t flags = 0;
    pid_t pid = audit_token_to_pid(copy);

    return pid > 0 && csops_audittoken(pid, CS_OPS_STATUS, &flags, sizeof(flags), &copy) == 0;
}

static bool isPlatform(const audit_token_t *token) {
    uint32_t flags = codeFlags(token);
    return (flags & (CS_VALID | CS_PLATFORM_BINARY)) == (CS_VALID | CS_PLATFORM_BINARY) && !(flags & CS_DEBUGGED);
}

/* Whether the sender is that program of the system's, by the kernel's
   record of its code signature (a copy elsewhere is no platform binary). */
static bool isSystem(const audit_token_t *token, const char *identifier) {
    audit_token_t copy = *token;
    pid_t pid = audit_token_to_pid(copy);
    struct { uint8_t header[8]; char identity[256]; } blob;

    if (!isPlatform(token))
        return false;
    memset(&blob, 0, sizeof(blob));
    if (csops_audittoken(pid, CS_OPS_IDENTITY, &blob, sizeof(blob), &copy) != 0)
        return false;
    blob.identity[sizeof(blob.identity) - 1] = '\0';
    return strcmp(blob.identity, identifier) == 0;
}

static bool mayManage(const audit_token_t *token) {
    return audit_token_to_euid(*token) == 0 || isSystem(token, PERMISSION_PREFERENCES_ID);
}

static SecCodeRef copyCode(const audit_token_t *token) {
    CFDataRef data = CFDataCreate(NULL, (const UInt8 *)token, sizeof(*token));
    const void *key = kSecGuestAttributeAudit, *value = data;
    CFDictionaryRef attributes = CFDictionaryCreate(NULL, &key, &value, 1, &kCFTypeDictionaryKeyCallBacks,
                                                    &kCFTypeDictionaryValueCallBacks);
    SecCodeRef code = NULL;

    if (SecCodeCopyGuestWithAttributes(NULL, attributes, kSecCSDefaultFlags, &code) != errSecSuccess)
        code = NULL;
    else if (SecCodeCheckValidity(code, kSecCSDefaultFlags, NULL) != errSecSuccess) {
        CFRelease(code);
        code = NULL;
    }
    CFRelease(attributes);
    CFRelease(data);
    return code;
}

/* A process, as it was found: its code's designated requirement (NULL: none
   it satisfies, or no valid signature), and what its decisions were the
   last time they were looked at. */
typedef struct {
    audit_token_t token;
    bool used;
    SecCodeRef code;
    CFStringRef requirement;
    CFStringRef identifier;
    uint64_t generation;
    int state[SERVICE_COUNT];
    time_t seen;
} process_t;

static process_t gProcesses[MAX_PROCESSES];
static uint64_t gGeneration = 1;

static void forgetProcess(process_t *p) {
    if (p->code != NULL)
        CFRelease(p->code);
    if (p->requirement != NULL)
        CFRelease(p->requirement);
    if (p->identifier != NULL)
        CFRelease(p->identifier);
    memset(p, 0, sizeof(*p));
}

static process_t *processFor(const audit_token_t *token) {
    process_t *room = NULL, *oldest = NULL;

    for (int i = 0; i < MAX_PROCESSES; i++) {
        process_t *p = &gProcesses[i];
        if (p->used && sameToken(&p->token, token)) {
            p->seen = time(NULL);
            return p;
        }
        if (!p->used && room == NULL)
            room = p;
        if (p->used && (oldest == NULL || p->seen < oldest->seen))
            oldest = p;
    }
    if (room == NULL) {
        for (int i = 0; i < MAX_PROCESSES; i++)
            if (gProcesses[i].used && !alive(&gProcesses[i].token)) {
                forgetProcess(&gProcesses[i]);
                if (room == NULL)
                    room = &gProcesses[i];
            }
    }
    if (room == NULL) {
        forgetProcess(oldest);
        room = oldest;
    }
    room->used = true;
    room->token = *token;
    room->seen = time(NULL);
    room->code = copyCode(token);
    if (room->code != NULL) {
        SecStaticCodeRef staticCode = NULL;
        SecRequirementRef requirement = NULL;
        CFDictionaryRef info = NULL;
        CFStringRef text = NULL;

        if (SecCodeCopyStaticCode(room->code, kSecCSDefaultFlags, &staticCode) == errSecSuccess &&
            SecCodeCopyDesignatedRequirement(staticCode, kSecCSDefaultFlags, &requirement) == errSecSuccess &&
            SecCodeCheckValidity(room->code, kSecCSDefaultFlags, requirement) == errSecSuccess &&
            SecRequirementCopyString(requirement, kSecCSDefaultFlags, &text) == errSecSuccess)
            room->requirement = text;
        if (staticCode != NULL && SecCodeCopySigningInformation(staticCode, kSecCSDefaultFlags, &info) == errSecSuccess &&
            info != NULL) {
            CFTypeRef identifier = CFDictionaryGetValue(info, kSecCodeInfoIdentifier);
            if (identifier != NULL && CFGetTypeID(identifier) == CFStringGetTypeID())
                room->identifier = CFRetain(identifier);
            CFRelease(info);
        }
        if (requirement != NULL)
            CFRelease(requirement);
        if (staticCode != NULL)
            CFRelease(staticCode);
    }
    return room;
}

/* ---- The users' files ------------------------------------------------------- */

typedef struct user {
    struct user *next;
    uid_t uid;
    CFMutableDictionaryRef store;   /* service -> array of entries */
    struct timespec ctime;          /* of the file read; any change shows */
    ino_t inode;
    bool exists;
} user_t;

static user_t *gUsers;

static bool safeOwner(const struct stat *st) {
    return st->st_uid == 0 && (st->st_mode & (S_IWGRP | S_IWOTH)) == 0;
}

static void userPath(uid_t uid, char *path, size_t size) {
    snprintf(path, size, PERMISSIONS_DIR "/%u.plist", (unsigned)uid);
}

/* The directory, root's and 0700, made when missing; 0 or -1. */
static int makeDirectory(void) {
    struct stat st;

    if (mkdir(PERMISSIONS_DIR, 0700) != 0 && errno != EEXIST)
        return -1;
    if (lstat(PERMISSIONS_DIR, &st) != 0 || !S_ISDIR(st.st_mode))
        return -1;
    if (st.st_uid != 0 && chown(PERMISSIONS_DIR, 0, 0) != 0)
        return -1;
    if ((st.st_mode & 07777) != 0700 && chmod(PERMISSIONS_DIR, 0700) != 0)
        return -1;
    return 0;
}

static CFMutableDictionaryRef emptyStore(void) {
    CFMutableDictionaryRef store = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                             &kCFTypeDictionaryValueCallBacks);
    for (int i = 0; i < SERVICE_COUNT; i++) {
        CFMutableArrayRef entries = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
        CFDictionarySetValue(store, serviceKey(i), entries);
        CFRelease(entries);
    }
    return store;
}

/* The file's decisions, kept as they are well formed: an entry needs a
   requirement and a state. A file that is not root's, or that someone
   else may write, is not the user's decisions: nothing is allowed. */
static CFMutableDictionaryRef readStore(uid_t uid, struct stat *st, bool *exists) {
    char path[PATH_MAX];
    struct stat dir;
    CFMutableDictionaryRef store = emptyStore();
    CFMutableDataRef data;
    int fd;

    *exists = false;
    userPath(uid, path, sizeof(path));
    if (lstat(PERMISSIONS_DIR, &dir) != 0 || !S_ISDIR(dir.st_mode) || !safeOwner(&dir))
        return store;
    if ((fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)) < 0)
        return store;
    *exists = true;
    if (fstat(fd, st) != 0 || !S_ISREG(st->st_mode) || !safeOwner(st) || st->st_size > MAX_FILE) {
        os_log_error(OS_LOG_DEFAULT, "permissionsd: %{public}s is not a file of root's that only root writes: "
                     "nothing is allowed", path);
        close(fd);
        return store;
    }
    data = CFDataCreateMutable(NULL, 0);
    CFDataSetLength(data, st->st_size);
    if (read(fd, CFDataGetMutableBytePtr(data), (size_t)st->st_size) == st->st_size) {
        CFPropertyListRef list = CFPropertyListCreateWithData(NULL, data, kCFPropertyListImmutable, NULL, NULL);
        if (list != NULL && CFGetTypeID(list) == CFDictionaryGetTypeID())
            for (int i = 0; i < SERVICE_COUNT; i++) {
                CFArrayRef have = CFDictionaryGetValue(list, serviceKey(i));
                CFMutableArrayRef into = (CFMutableArrayRef)CFDictionaryGetValue(store, serviceKey(i));
                if (have == NULL || CFGetTypeID(have) != CFArrayGetTypeID())
                    continue;
                for (CFIndex k = 0; k < CFArrayGetCount(have) && CFArrayGetCount(into) < MAX_ENTRIES; k++) {
                    CFDictionaryRef e = CFArrayGetValueAtIndex(have, k);
                    CFTypeRef r, s;
                    int state = 0;
                    if (CFGetTypeID(e) != CFDictionaryGetTypeID())
                        continue;
                    r = CFDictionaryGetValue(e, CFSTR(PERMISSION_KEY_REQUIREMENT));
                    s = CFDictionaryGetValue(e, CFSTR(PERMISSION_KEY_STATE));
                    if (r == NULL || CFGetTypeID(r) != CFStringGetTypeID() || s == NULL ||
                        CFGetTypeID(s) != CFNumberGetTypeID() || !CFNumberGetValue(s, kCFNumberIntType, &state) ||
                        (state != PERMISSION_ALLOWED && state != PERMISSION_DENIED))
                        continue;
                    CFMutableDictionaryRef copy = CFDictionaryCreateMutableCopy(NULL, 0, e);
                    CFArrayAppendValue(into, copy);
                    CFRelease(copy);
                }
            }
        if (list != NULL)
            CFRelease(list);
    }
    CFRelease(data);
    close(fd);
    return store;
}

static user_t *userFor(uid_t uid) {
    char path[PATH_MAX];
    struct stat st;
    user_t *u;
    bool exists;

    for (u = gUsers; u != NULL; u = u->next)
        if (u->uid == uid)
            break;
    userPath(uid, path, sizeof(path));
    exists = lstat(path, &st) == 0;
    if (u != NULL && exists == u->exists &&
        (!exists || (st.st_ctimespec.tv_sec == u->ctime.tv_sec && st.st_ctimespec.tv_nsec == u->ctime.tv_nsec &&
                     st.st_ino == u->inode)))
        return u;
    if (u == NULL) {
        if ((u = calloc(1, sizeof(*u))) == NULL)
            return NULL;
        u->uid = uid;
        u->next = gUsers;
        gUsers = u;
    } else {
        CFRelease(u->store);
        gGeneration++;      /* changed by someone else: every process is looked at again */
    }
    memset(&st, 0, sizeof(st));
    u->store = readStore(uid, &st, &exists);
    u->exists = exists;
    u->ctime = st.st_ctimespec;
    u->inode = st.st_ino;
    return u;
}

/* The user's decisions written as a whole (a new file, root's and 0600,
   renamed over the old one). */
static bool writeStore(user_t *u) {
    char path[PATH_MAX], temporary[PATH_MAX];
    CFDataRef data = CFPropertyListCreateData(NULL, u->store, kCFPropertyListXMLFormat_v1_0, 0, NULL);
    struct stat st;
    bool done = false;
    int fd;

    userPath(u->uid, path, sizeof(path));
    if (data == NULL || makeDirectory() != 0 ||
        snprintf(temporary, sizeof(temporary), "%s.XXXXXX", path) >= (int)sizeof(temporary)) {
        if (data != NULL)
            CFRelease(data);
        return false;
    }
    if ((fd = mkstemp(temporary)) >= 0) {
        size_t length = (size_t)CFDataGetLength(data);
        if (fchown(fd, 0, 0) == 0 && fchmod(fd, 0600) == 0 &&
            write(fd, CFDataGetBytePtr(data), length) == (ssize_t)length && fsync(fd) == 0)
            done = true;
        close(fd);
        if (done && rename(temporary, path) != 0)
            done = false;
        if (!done)
            unlink(temporary);
    }
    CFRelease(data);
    if (done && lstat(path, &st) == 0) {
        u->exists = true;
        u->ctime = st.st_ctimespec;
        u->inode = st.st_ino;
    }
    return done;
}

static CFMutableArrayRef entriesOf(user_t *u, int service) {
    return (CFMutableArrayRef)CFDictionaryGetValue(u->store, serviceKey(service));
}

static int entryState(CFDictionaryRef e) {
    CFNumberRef n = CFDictionaryGetValue(e, CFSTR(PERMISSION_KEY_STATE));
    int state = PERMISSION_NOT_ASKED;
    if (n != NULL && CFGetTypeID(n) == CFNumberGetTypeID())
        CFNumberGetValue(n, kCFNumberIntType, &state);
    return state;
}

static CFIndex findRequirement(CFArrayRef entries, CFStringRef requirement) {
    for (CFIndex i = 0; requirement != NULL && i < CFArrayGetCount(entries); i++)
        if (CFEqual(CFDictionaryGetValue(CFArrayGetValueAtIndex(entries, i), CFSTR(PERMISSION_KEY_REQUIREMENT)),
                    requirement))
            return i;
    return -1;
}

/* ---- Processes without a requirement: in memory, while they live --------- */

typedef struct {
    bool used;
    uid_t uid;
    int service;
    audit_token_t token;
    int state;
    int64_t options;
    char path[PROC_PIDPATHINFO_MAXSIZE];
    CFAbsoluteTime date;
} transient_t;

static transient_t gTransient[MAX_PROCESSES];

static void dropDead(void) {
    for (int i = 0; i < MAX_PROCESSES; i++)
        if (gTransient[i].used && !alive(&gTransient[i].token))
            memset(&gTransient[i], 0, sizeof(gTransient[i]));
}

static transient_t *findTransient(const audit_token_t *token, int service) {
    for (int i = 0; i < MAX_PROCESSES; i++)
        if (gTransient[i].used && gTransient[i].service == service && sameToken(&gTransient[i].token, token))
            return &gTransient[i];
    return NULL;
}

/* ---- What a process may do ---------------------------------------------------- */

static void changed(void) {
    gGeneration++;
    notify_post(PERMISSIONS_CHANGED);
}

/* Its state, and its requirement (not retained; NULL: none). */
static int stateOf(const audit_token_t *token, int service, CFStringRef *requirementOut) {
    process_t *p = processFor(token);
    uid_t uid = audit_token_to_euid(*token);
    transient_t *t;
    user_t *u;

    if (requirementOut != NULL)
        *requirementOut = p->requirement;
    if (service == 0 && isPlatform(token))
        return PERMISSION_ALLOWED;
    if ((t = findTransient(token, service)) != NULL) {
        if (alive(token))
            return t->state;
        memset(t, 0, sizeof(*t));
        return PERMISSION_NOT_ASKED;
    }
    if (p->code == NULL)
        return PERMISSION_NOT_ASKED;
    if ((u = userFor(uid)) == NULL)
        return PERMISSION_NOT_ASKED;
    if (p->generation == gGeneration)
        return p->state[service];
    /* By each kept requirement the code satisfies (another version of the
       same app satisfies the same one); the first wins. */
    for (int s = 0; s < SERVICE_COUNT; s++) {
        CFArrayRef entries = entriesOf(u, s);
        int state = PERMISSION_NOT_ASKED;
        CFIndex at = findRequirement(entries, p->requirement);
        if (at >= 0)
            state = entryState(CFArrayGetValueAtIndex(entries, at));
        for (CFIndex i = 0; at < 0 && i < CFArrayGetCount(entries); i++) {
            CFDictionaryRef e = CFArrayGetValueAtIndex(entries, i);
            SecRequirementRef requirement = NULL;
            if (SecRequirementCreateWithString(CFDictionaryGetValue(e, CFSTR(PERMISSION_KEY_REQUIREMENT)),
                                               kSecCSDefaultFlags, &requirement) == errSecSuccess &&
                requirement != NULL &&
                SecCodeCheckValidity(p->code, kSecCSDefaultFlags, requirement) == errSecSuccess) {
                state = entryState(e);
                at = i;
            }
            if (requirement != NULL)
                CFRelease(requirement);
        }
        p->state[s] = state;
    }
    p->generation = gGeneration;
    return p->state[service];
}

/* The user's answer kept: by the code's requirement in the user's file, or
   for the process alone. */
static bool keep(const audit_token_t *token, int service, int state, int64_t options) {
    process_t *p = processFor(token);
    uid_t uid = audit_token_to_euid(*token);
    char path[PROC_PIDPATHINFO_MAXSIZE] = "";

    proc_pidpath(audit_token_to_pid(*token), path, sizeof(path));
    if (p->requirement == NULL) {
        transient_t *t = findTransient(token, service);
        dropDead();
        for (int i = 0; t == NULL && i < MAX_PROCESSES; i++)
            if (!gTransient[i].used)
                t = &gTransient[i];
        if (t == NULL)
            return false;
        t->used = true;
        t->uid = uid;
        t->service = service;
        t->token = *token;
        t->state = state;
        t->options = options;
        t->date = CFAbsoluteTimeGetCurrent();
        strlcpy(t->path, path, sizeof(t->path));
        changed();
        return true;
    }
    user_t *u = userFor(uid);
    if (u == NULL)
        return false;
    CFMutableArrayRef entries = entriesOf(u, service);
    CFIndex at = findRequirement(entries, p->requirement);
    if (at < 0 && CFArrayGetCount(entries) >= MAX_ENTRIES) {
        os_log_error(OS_LOG_DEFAULT, "permissionsd: user %u keeps %d decisions already: not kept", (unsigned)uid,
                     MAX_ENTRIES);
        return false;
    }
    CFMutableDictionaryRef e = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                         &kCFTypeDictionaryValueCallBacks);
    CFNumberRef n = CFNumberCreate(NULL, kCFNumberIntType, &state);
    CFNumberRef o = CFNumberCreate(NULL, kCFNumberSInt64Type, &options);
    CFDateRef date = CFDateCreate(NULL, CFAbsoluteTimeGetCurrent());
    CFStringRef pathString = path[0] != '\0' ? CFStringCreateWithFileSystemRepresentation(NULL, path) : NULL;
    CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_REQUIREMENT), p->requirement);
    CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_STATE), n);
    CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_OPTIONS), o);
    CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_DATE), date);
    if (p->identifier != NULL)
        CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_IDENTIFIER), p->identifier);
    if (pathString != NULL)
        CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_PATH), pathString);
    if (at >= 0)
        CFArraySetValueAtIndex(entries, at, e);
    else
        CFArrayAppendValue(entries, e);
    CFRelease(e);
    CFRelease(n);
    CFRelease(o);
    CFRelease(date);
    if (pathString != NULL)
        CFRelease(pathString);
    if (!writeStore(u)) {
        os_log_error(OS_LOG_DEFAULT, "permissionsd: user %u's decisions could not be written", (unsigned)uid);
        CFRelease(u->store);
        u->store = NULL;
        bool exists;
        struct stat st;
        u->store = readStore(uid, &st, &exists);
        changed();
        return false;
    }
    changed();
    return true;
}

/* ---- The questions -------------------------------------------------------------- */

typedef struct ticket {
    struct ticket *next;
    uint64_t number;
    uid_t uid;
    audit_token_t token;
    int service;
    int64_t options;
    time_t made;
} ticket_t;

static ticket_t *gTickets;

static void dropTicket(ticket_t *gone) {
    for (ticket_t **at = &gTickets; *at != NULL; at = &(*at)->next)
        if (*at == gone) {
            *at = gone->next;
            free(gone);
            return;
        }
}

static void dropStaleTickets(void) {
    time_t now = time(NULL);
    for (ticket_t **at = &gTickets; *at != NULL;) {
        ticket_t *t = *at;
        if (now - t->made > TICKET_LIFE || now < t->made || !alive(&t->token)) {
            *at = t->next;
            free(t);
        } else
            at = &t->next;
    }
}

static ticket_t *findTicket(uint64_t number) {
    for (ticket_t *t = gTickets; t != NULL; t = t->next)
        if (t->number == number && number != 0)
            return t;
    return NULL;
}

static int64_t newTicket(const audit_token_t *token, int service, int64_t options, xpc_object_t reply) {
    uid_t uid = audit_token_to_euid(*token);
    unsigned count = 0;
    ticket_t *t;

    dropStaleTickets();
    for (t = gTickets; t != NULL; t = t->next) {
        if (t->uid == uid)
            count++;
        /* Asked again before the answer: the same question. */
        if (t->service == service && sameToken(&t->token, token)) {
            xpc_dictionary_set_uint64(reply, "ticket", t->number);
            return 0;
        }
    }
    if (count >= MAX_TICKETS) {
        os_log_error(OS_LOG_DEFAULT, "permissionsd: user %u has %u questions waiting: process %d is not asked",
                     (unsigned)uid, count, audit_token_to_pid(*token));
        return PERMISSION_ERR_BUSY;
    }
    if ((t = calloc(1, sizeof(*t))) == NULL)
        return PERMISSION_ERR_IO;
    do
        arc4random_buf(&t->number, sizeof(t->number));
    while (t->number == 0 || findTicket(t->number) != NULL);
    t->uid = uid;
    t->token = *token;
    t->service = service;
    t->options = options;
    t->made = time(NULL);
    t->next = gTickets;
    gTickets = t;
    xpc_dictionary_set_uint64(reply, "ticket", t->number);
    return 0;
}

/* The agent's ticket: the agent of the ticket's user, about the process
   that gave it the ticket, which still runs. */
static ticket_t *agentTicket(const audit_token_t *sender, xpc_object_t request, int64_t *status) {
    size_t size = 0;
    const void *bytes = xpc_dictionary_get_data(request, "for", &size);
    ticket_t *t;

    dropStaleTickets();
    t = findTicket(xpc_dictionary_get_uint64(request, "ticket"));
    *status = PERMISSION_ERR_NO_TICKET;
    if (!isSystem(sender, PERMISSION_AGENT_ID) || (t != NULL && audit_token_to_euid(*sender) != t->uid)) {
        os_log_error(OS_LOG_DEFAULT, "permissionsd: process %d is not the permission agent",
                     audit_token_to_pid(*sender));
        *status = PERMISSION_ERR_NOT_ALLOWED;
        return NULL;
    }
    if (t == NULL)
        return NULL;
    if (bytes == NULL || size != sizeof(audit_token_t) || !sameToken(&t->token, bytes) || !alive(&t->token)) {
        dropTicket(t);
        return NULL;
    }
    *status = 0;
    return t;
}

/* ---- The requests --------------------------------------------------------------- */

static bool tokenOf(xpc_object_t request, const char *key, audit_token_t *token) {
    size_t size = 0;
    const void *bytes = xpc_dictionary_get_data(request, key, &size);
    if (bytes == NULL || size != sizeof(*token))
        return false;
    memcpy(token, bytes, sizeof(*token));
    return true;
}

static CFStringRef copyString(xpc_object_t request, const char *key) {
    const char *text = xpc_dictionary_get_string(request, key);
    return text != NULL && strlen(text) < 65536 ? CFStringCreateWithCString(NULL, text, kCFStringEncodingUTF8) : NULL;
}

static void setString(xpc_object_t reply, const char *key, CFStringRef value) {
    CFIndex size;
    char *text;

    if (value == NULL)
        return;
    size = CFStringGetMaximumSizeForEncoding(CFStringGetLength(value), kCFStringEncodingUTF8) + 1;
    if ((text = malloc((size_t)size)) != NULL && CFStringGetCString(value, text, size, kCFStringEncodingUTF8))
        xpc_dictionary_set_string(reply, key, text);
    free(text);
}

/* The notification options the process was granted: all of them for the
   system's own programs, else those it asked for when the user said yes. */
static int64_t optionsOf(const audit_token_t *token, int service, int state) {
    const int64_t all = PERMISSION_OPTION_BADGE | PERMISSION_OPTION_SOUND | PERMISSION_OPTION_ALERT;
    process_t *p;
    transient_t *t;
    user_t *u;
    CFIndex at;
    int64_t options = 0;

    if (state != PERMISSION_ALLOWED || service != 0)
        return 0;
    if (isPlatform(token))
        return all;
    if ((t = findTransient(token, service)) != NULL)
        return t->options;
    p = processFor(token);
    if ((u = userFor(audit_token_to_euid(*token))) == NULL)
        return 0;
    at = findRequirement(entriesOf(u, service), p->requirement);
    if (at >= 0) {
        CFNumberRef n = CFDictionaryGetValue(CFArrayGetValueAtIndex(entriesOf(u, service), at),
                                             CFSTR(PERMISSION_KEY_OPTIONS));
        if (n != NULL && CFGetTypeID(n) == CFNumberGetTypeID())
            CFNumberGetValue(n, kCFNumberSInt64Type, &options);
    } else
        options = all;      /* allowed by another requirement it satisfies: as it was kept, unknown */
    return options & all;
}

static int64_t opStatus(const audit_token_t *sender, int service, xpc_object_t reply) {
    int state = stateOf(sender, service, NULL);
    xpc_dictionary_set_int64(reply, "state", state);
    xpc_dictionary_set_int64(reply, "options", optionsOf(sender, service, state));
    return 0;
}

static int64_t opRequest(const audit_token_t *sender, int service, xpc_object_t request, xpc_object_t reply) {
    int state = stateOf(sender, service, NULL);
    int64_t options = xpc_dictionary_get_int64(request, "options") &
                      (PERMISSION_OPTION_BADGE | PERMISSION_OPTION_SOUND | PERMISSION_OPTION_ALERT);

    xpc_dictionary_set_int64(reply, "state", state);
    if (state != PERMISSION_NOT_ASKED)
        return 0;
    return newTicket(sender, service, service == 0 ? options : 0, reply);
}

static int64_t opQuestion(const audit_token_t *sender, xpc_object_t request, xpc_object_t reply) {
    int64_t status;
    ticket_t *t = agentTicket(sender, request, &status);
    char path[PROC_PIDPATHINFO_MAXSIZE] = "";

    if (t == NULL)
        return status;
    if (proc_pidpath(audit_token_to_pid(t->token), path, sizeof(path)) <= 0) {
        dropTicket(t);
        return PERMISSION_ERR_NO_TICKET;
    }
    /* Decided meanwhile (another process of the same app, System
       Preferences): nothing to ask. */
    if (stateOf(&t->token, t->service, NULL) != PERMISSION_NOT_ASKED) {
        dropTicket(t);
        return PERMISSION_ERR_NO_TICKET;
    }
    xpc_dictionary_set_string(reply, "service", kServices[t->service]);
    xpc_dictionary_set_string(reply, "path", path);
    xpc_dictionary_set_int64(reply, "options", t->options);
    return 0;
}

static int64_t opAnswer(const audit_token_t *sender, xpc_object_t request) {
    int64_t status;
    ticket_t *t = agentTicket(sender, request, &status);
    int64_t choice = xpc_dictionary_get_int64(request, "choice");
    audit_token_t token;
    int service;
    int64_t options;

    if (t == NULL)
        return status;
    token = t->token;
    service = t->service;
    options = t->options;
    dropTicket(t);
    if (choice != PERMISSION_ALLOWED && choice != PERMISSION_DENIED)
        return 0;   /* no answer: nothing is kept, the app was not allowed */
    if (stateOf(&token, service, NULL) != PERMISSION_NOT_ASKED)
        return 0;   /* decided meanwhile: that decision stands */
    os_log(OS_LOG_DEFAULT, "permissionsd: process %d %{public}s %{public}s", audit_token_to_pid(token),
           choice == PERMISSION_ALLOWED ? "allowed" : "denied", kServices[service]);
    return keep(&token, service, (int)choice, options) ? 0 : PERMISSION_ERR_IO;
}

static int64_t opCheck(const audit_token_t *sender, int service, xpc_object_t request, xpc_object_t reply) {
    audit_token_t token;
    CFStringRef requirement = NULL;

    if (audit_token_to_euid(*sender) != 0)
        return PERMISSION_ERR_NOT_ALLOWED;
    if (!tokenOf(request, "for", &token))
        return PERMISSION_ERR_INVALID;
    xpc_dictionary_set_int64(reply, "state", stateOf(&token, service, &requirement));
    setString(reply, "requirement", requirement);
    xpc_dictionary_set_bool(reply, "platform", isPlatform(&token));
    return 0;
}

static int64_t opCheckRequirement(const audit_token_t *sender, int service, xpc_object_t request, xpc_object_t reply) {
    CFStringRef requirement;
    user_t *u;
    CFIndex at;

    if (audit_token_to_euid(*sender) != 0)
        return PERMISSION_ERR_NOT_ALLOWED;
    if ((requirement = copyString(request, "requirement")) == NULL)
        return PERMISSION_ERR_INVALID;
    u = userFor((uid_t)xpc_dictionary_get_uint64(request, "uid"));
    at = u != NULL ? findRequirement(entriesOf(u, service), requirement) : -1;
    xpc_dictionary_set_int64(reply, "state",
                             at >= 0 ? entryState(CFArrayGetValueAtIndex(entriesOf(u, service), at)) : PERMISSION_NOT_ASKED);
    CFRelease(requirement);
    return 0;
}

static uid_t managedUser(const audit_token_t *sender, xpc_object_t request) {
    if (audit_token_to_euid(*sender) == 0 && xpc_dictionary_get_value(request, "uid") != NULL)
        return (uid_t)xpc_dictionary_get_uint64(request, "uid");
    return audit_token_to_euid(*sender);
}

static int64_t opList(const audit_token_t *sender, xpc_object_t request, xpc_object_t reply) {
    uid_t uid = managedUser(sender, request);
    user_t *u;
    CFMutableDictionaryRef list;
    CFDataRef data;

    if (!mayManage(sender))
        return PERMISSION_ERR_NOT_ALLOWED;
    if ((u = userFor(uid)) == NULL)
        return PERMISSION_ERR_IO;
    dropDead();
    list = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    for (int s = 0; s < SERVICE_COUNT; s++) {
        CFMutableArrayRef entries = CFArrayCreateMutableCopy(NULL, 0, entriesOf(u, s));
        for (int i = 0; i < MAX_PROCESSES; i++) {
            transient_t *t = &gTransient[i];
            if (!t->used || t->uid != uid || t->service != s)
                continue;
            CFMutableDictionaryRef e = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                                 &kCFTypeDictionaryValueCallBacks);
            int pid = audit_token_to_pid(t->token), version = audit_token_to_pidversion(t->token);
            CFNumberRef n = CFNumberCreate(NULL, kCFNumberIntType, &t->state);
            CFNumberRef p = CFNumberCreate(NULL, kCFNumberIntType, &pid);
            CFNumberRef v = CFNumberCreate(NULL, kCFNumberIntType, &version);
            CFNumberRef o = CFNumberCreate(NULL, kCFNumberSInt64Type, &t->options);
            CFDateRef date = CFDateCreate(NULL, t->date);
            CFStringRef path = CFStringCreateWithFileSystemRepresentation(NULL, t->path);
            CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_STATE), n);
            CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_PID), p);
            CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_PIDVERSION), v);
            CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_OPTIONS), o);
            CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_DATE), date);
            if (path != NULL) {
                CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_PATH), path);
                CFRelease(path);
            }
            CFArrayAppendValue(entries, e);
            CFRelease(e);
            CFRelease(n);
            CFRelease(p);
            CFRelease(v);
            CFRelease(o);
            CFRelease(date);
        }
        CFDictionarySetValue(list, serviceKey(s), entries);
        CFRelease(entries);
    }
    data = CFPropertyListCreateData(NULL, list, kCFPropertyListBinaryFormat_v1_0, 0, NULL);
    CFRelease(list);
    if (data == NULL)
        return PERMISSION_ERR_IO;
    xpc_dictionary_set_data(reply, "list", CFDataGetBytePtr(data), (size_t)CFDataGetLength(data));
    CFRelease(data);
    return 0;
}

/* An entry the user changes: allowed, denied, or forgotten (asked again
   next time). Only entries that exist: nothing is granted to code that
   never asked. */
static int64_t opSet(const audit_token_t *sender, int service, xpc_object_t request) {
    uid_t uid = managedUser(sender, request);
    int64_t state = xpc_dictionary_get_int64(request, "state");
    CFStringRef requirement;

    if (!mayManage(sender))
        return PERMISSION_ERR_NOT_ALLOWED;
    if (state != PERMISSION_NOT_ASKED && state != PERMISSION_ALLOWED && state != PERMISSION_DENIED)
        return PERMISSION_ERR_INVALID;
    if ((requirement = copyString(request, "requirement")) == NULL) {
        int64_t pid = xpc_dictionary_get_int64(request, "pid"), version = xpc_dictionary_get_int64(request, "pidversion");
        dropDead();
        for (int i = 0; i < MAX_PROCESSES; i++) {
            transient_t *t = &gTransient[i];
            if (t->used && t->uid == uid && t->service == service && audit_token_to_pid(t->token) == pid &&
                audit_token_to_pidversion(t->token) == version) {
                if (state == PERMISSION_NOT_ASKED)
                    memset(t, 0, sizeof(*t));
                else
                    t->state = (int)state;
                changed();
                return 0;
            }
        }
        return PERMISSION_ERR_INVALID;
    }
    user_t *u = userFor(uid);
    CFMutableArrayRef entries = u != NULL ? entriesOf(u, service) : NULL;
    CFIndex at = entries != NULL ? findRequirement(entries, requirement) : -1;
    CFRelease(requirement);
    if (at < 0)
        return PERMISSION_ERR_INVALID;
    if (state == PERMISSION_NOT_ASKED)
        CFArrayRemoveValueAtIndex(entries, at);
    else {
        CFMutableDictionaryRef e = CFDictionaryCreateMutableCopy(NULL, 0, CFArrayGetValueAtIndex(entries, at));
        int value = (int)state;
        CFNumberRef n = CFNumberCreate(NULL, kCFNumberIntType, &value);
        CFDictionarySetValue(e, CFSTR(PERMISSION_KEY_STATE), n);
        CFArraySetValueAtIndex(entries, at, e);
        CFRelease(n);
        CFRelease(e);
    }
    bool written = writeStore(u);
    if (!written) {
        bool exists;
        struct stat st;
        CFRelease(u->store);
        u->store = readStore(uid, &st, &exists);
    }
    os_log(OS_LOG_DEFAULT, "permissionsd: user %u's decision about %{public}s set to %lld by process %d",
           (unsigned)uid, kServices[service], state, audit_token_to_pid(*sender));
    changed();
    return written ? 0 : PERMISSION_ERR_IO;
}

static void handle(xpc_object_t request, xpc_object_t reply) {
    audit_token_t sender;
    const char *op = xpc_dictionary_get_string(request, "op");
    int service = serviceIndex(xpc_dictionary_get_string(request, "service"));
    int64_t status = PERMISSION_ERR_INVALID;

    memset(&sender, 0xff, sizeof(sender));
    xpc_dictionary_get_audit_token(request, &sender);
    if (op == NULL || audit_token_to_pid(sender) <= 0)
        ;
    else if (strcmp(op, "question") == 0)
        status = opQuestion(&sender, request, reply);
    else if (strcmp(op, "answer") == 0)
        status = opAnswer(&sender, request);
    else if (strcmp(op, "list") == 0)
        status = opList(&sender, request, reply);
    else if (service < 0)
        ;
    else if (strcmp(op, "status") == 0)
        status = opStatus(&sender, service, reply);
    else if (strcmp(op, "request") == 0)
        status = opRequest(&sender, service, request, reply);
    else if (strcmp(op, "check") == 0)
        status = opCheck(&sender, service, request, reply);
    else if (strcmp(op, "check-requirement") == 0)
        status = opCheckRequirement(&sender, service, request, reply);
    else if (strcmp(op, "set") == 0)
        status = opSet(&sender, service, request);
    xpc_dictionary_set_int64(reply, "status", status);
}

int main(void) {
    mach_port_t port = MACH_PORT_NULL;

    if (getuid() != 0) {
        os_log_error(OS_LOG_DEFAULT, "permissionsd: must run as root");
        return 1;
    }
    if (bootstrap_check_in(bootstrap_port, PERMISSIONSD_SERVICE, &port) != KERN_SUCCESS) {
        os_log_error(OS_LOG_DEFAULT, "permissionsd: cannot check in %{public}s", PERMISSIONSD_SERVICE);
        return 1;
    }
    umask(077);
    for (;;) {
        xpc_object_t request = NULL, reply;
        mach_port_t replyPort = MACH_PORT_NULL;
        uint64_t id = 0;

        if (xpc_pipe_receive_request(port, &request, &replyPort, &id) != 0 || request == NULL)
            continue;
        reply = xpc_dictionary_create(NULL, NULL, 0);
        if (xpc_get_type(request) == XPC_TYPE_DICTIONARY)
            handle(request, reply);
        else
            xpc_dictionary_set_int64(reply, "status", PERMISSION_ERR_INVALID);
        xpc_pipe_send_reply(reply, replyPort, id);
        xpc_release(reply);
        xpc_release(request);
    }
}
