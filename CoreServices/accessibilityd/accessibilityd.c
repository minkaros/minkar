/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * accessibilityd: the broker of accessibility between processes
 * (org.minkar.accessibility, a launchd daemon running as root).
 *
 * - Every AppKit app gives it, at launch, a send right to the port it
 *   answers on (AXW_OP_REGISTER; Frameworks/AppKit/NSAccessibilityServer.m).
 *   Nobody else gets one: a client's request comes here, and is forwarded
 *   only when the client may make it, with the client's reply right, so
 *   the app answers the client directly.
 * - A client may make a request about another app only when the user
 *   granted it the permission, and the app runs as the same user in the
 *   same session. The permission is the user's: a list of code signing
 *   requirements in a file of root's (TRUSTED_FILE), written by
 *   accessibilityctl; a client is checked against it by the audit token of
 *   the message it sent (its code signature as the kernel holds it, not its
 *   path or name). Unsigned code is never trusted. Nothing else changes
 *   this: no setting, variable or entitlement is read.
 * - A process may always ask about its own elements.
 * - Every send to an app is made without waiting: an app that does not read
 *   its port does not hold this service, and the client is told it cannot
 *   complete.
 * - When the permission is withdrawn, the apps are told to drop the
 *   withdrawn client's registrations (AXW_OP_DROP_OWNER).
 *
 * The messages are in Frameworks/ApplicationServices/AXWire.h.
 */

#include <CoreFoundation/CoreFoundation.h>
#include <Security/Security.h>
#include <bsm/libbsm.h>
#include <errno.h>
#include <fcntl.h>
#include <libproc.h>
#include <mach/mach.h>
#include <mach/notify.h>
#include <pthread.h>
#include <servers/bootstrap.h>
#include <signal.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <syslog.h>
#include <time.h>
#include <unistd.h>
#include "AXWire.h"
#include "accessibilityd.h"

/* The AXError values the service answers with (AXUIElement.h). */
enum {
    errSuccess = 0,
    errFailure = -25200,
    errIllegalArgument = -25201,
    errInvalidUIElement = -25202,
    errCannotComplete = -25204,
    errAPIDisabled = -25211,
};

static mach_port_t gService;

static void dropOwner(uint64_t owner);
static void reload(void);

/* ---- The apps ---- */

typedef struct {
    pid_t pid;
    int pidversion;
    uid_t euid;
    au_asid_t asid;
    mach_port_t port;
} app_t;

static app_t *gApps;
static size_t gAppCount, gAppCapacity;

static app_t *findApp(pid_t pid) {
    for (size_t i = 0; i < gAppCount; i++)
        if (gApps[i].pid == pid)
            return &gApps[i];
    return NULL;
}

static void removeAppAt(size_t i) {
    mach_port_deallocate(mach_task_self(), gApps[i].port);
    gApps[i] = gApps[--gAppCount];
}

static void registerApp(const audit_token_t *token, mach_port_t port) {
    pid_t pid = audit_token_to_pid(*token);
    mach_port_t previous = MACH_PORT_NULL;
    app_t *app;

    if (!MACH_PORT_VALID(port))
        return;
    for (size_t i = 0; i < gAppCount; i++)
        if (gApps[i].pid == pid || gApps[i].port == port) {
            removeAppAt(i);
            break;
        }
    if (gAppCount == gAppCapacity) {
        size_t capacity = gAppCapacity ? gAppCapacity * 2 : 32;
        app_t *grown = realloc(gApps, capacity * sizeof(app_t));
        if (grown == NULL) {
            mach_port_deallocate(mach_task_self(), port);
            return;
        }
        gApps = grown;
        gAppCapacity = capacity;
    }
    app = &gApps[gAppCount++];
    app->pid = pid;
    app->pidversion = audit_token_to_pidversion(*token);
    app->euid = audit_token_to_euid(*token);
    app->asid = audit_token_to_asid(*token);
    app->port = port;
    /* Told here when the app goes. */
    if (mach_port_request_notification(mach_task_self(), port, MACH_NOTIFY_DEAD_NAME, 0, gService,
                                       MACH_MSG_TYPE_MAKE_SEND_ONCE, &previous) == KERN_SUCCESS &&
        previous != MACH_PORT_NULL)
        mach_port_deallocate(mach_task_self(), previous);
}

/* ---- The permission ---- */

typedef struct {
    pid_t pid;
    int pidversion;
    uint64_t owner;   /* the key the apps keep its registrations under */
    bool trusted;
    uint64_t generation; /* of the list it was checked against */
    audit_token_t token; /* of its last message */
} client_t;

#define MAX_CLIENTS 512

static client_t gClients[MAX_CLIENTS];
static size_t gClientCount;
static CFStringRef *gRequirements;   /* the designated requirements granted, as text */
static size_t gRequirementCount;
static uint64_t gGeneration = 1;
static struct timespec gLoadedTime; /* its ctime: any write, chmod or chown */
static mode_t gLoadedMode;
static uid_t gLoadedOwner;
static dev_t gLoadedDevice;
static ino_t gLoadedInode;
static bool gLoadedExists;

static void freeRequirements(void) {
    for (size_t i = 0; i < gRequirementCount; i++)
        CFRelease(gRequirements[i]);
    free(gRequirements);
    gRequirements = NULL;
    gRequirementCount = 0;
}

/* Whether the directory and the file are root's and nobody else may write
   them: anything else is not the user's decision, and trusts nobody. */
static bool safeOwner(const struct stat *st) {
    return st->st_uid == 0 && (st->st_mode & (S_IWGRP | S_IWOTH)) == 0;
}

/* The file's data, or NULL (no file, or one not to be believed). */
static CFDataRef readTrusted(struct stat *fileStat) {
    struct stat dirStat;
    CFMutableDataRef data;
    int fd;

    if (lstat(ACCESSIBILITY_DB_DIR, &dirStat) != 0 || !S_ISDIR(dirStat.st_mode) || !safeOwner(&dirStat))
        return NULL;
    fd = open(ACCESSIBILITY_TRUSTED_FILE, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0)
        return NULL;
    if (fstat(fd, fileStat) != 0 || !S_ISREG(fileStat->st_mode) || !safeOwner(fileStat) ||
        fileStat->st_size > ACCESSIBILITY_MAX_FILE) {
        syslog(LOG_ERR, "%s is not a regular file of root's that only root may write: nobody is trusted",
               ACCESSIBILITY_TRUSTED_FILE);
        close(fd);
        return NULL;
    }
    data = CFDataCreateMutable(NULL, 0);
    CFDataSetLength(data, fileStat->st_size);
    if (read(fd, CFDataGetMutableBytePtr(data), (size_t)fileStat->st_size) != fileStat->st_size) {
        CFRelease(data);
        data = NULL;
    }
    close(fd);
    return data;
}

static void loadTrusted(void) {
    struct stat st;
    CFDataRef data = readTrusted(&st);
    CFPropertyListRef list = NULL;
    CFArrayRef apps = NULL;

    freeRequirements();
    gGeneration++;
    gLoadedExists = data != NULL;
    if (data == NULL) {
        /* Seen again when it changes, whatever was wrong with it. */
        if (stat(ACCESSIBILITY_TRUSTED_FILE, &st) == 0) {
            gLoadedExists = true;
            gLoadedTime = st.st_ctimespec;
            gLoadedMode = st.st_mode;
            gLoadedOwner = st.st_uid;
            gLoadedDevice = st.st_dev;
            gLoadedInode = st.st_ino;
        }
        return;
    }
    gLoadedTime = st.st_ctimespec;
    gLoadedMode = st.st_mode;
    gLoadedOwner = st.st_uid;
    gLoadedDevice = st.st_dev;
    gLoadedInode = st.st_ino;
    list = CFPropertyListCreateWithData(NULL, data, kCFPropertyListImmutable, NULL, NULL);
    CFRelease(data);
    if (list != NULL && CFGetTypeID(list) == CFDictionaryGetTypeID())
        apps = CFDictionaryGetValue(list, CFSTR(ACCESSIBILITY_KEY_APPLICATIONS));
    if (apps != NULL && CFGetTypeID(apps) == CFArrayGetTypeID()) {
        CFIndex n = CFArrayGetCount(apps);
        gRequirements = calloc((size_t)n + 1, sizeof(CFStringRef));
        for (CFIndex i = 0; gRequirements != NULL && i < n; i++) {
            CFDictionaryRef entry = CFArrayGetValueAtIndex(apps, i);
            CFStringRef text;
            if (CFGetTypeID(entry) != CFDictionaryGetTypeID())
                continue;
            text = CFDictionaryGetValue(entry, CFSTR(ACCESSIBILITY_KEY_REQUIREMENT));
            if (text == NULL || CFGetTypeID(text) != CFStringGetTypeID())
                continue;
            gRequirements[gRequirementCount++] = CFRetain(text);
        }
    }
    if (list != NULL)
        CFRelease(list);
}

/* Read again when it changed since it was read (or appeared or went). */
static void refreshTrusted(void) {
    struct stat st;
    bool exists = stat(ACCESSIBILITY_TRUSTED_FILE, &st) == 0;

    if (exists != gLoadedExists ||
        (exists && (st.st_ctimespec.tv_sec != gLoadedTime.tv_sec || st.st_ctimespec.tv_nsec != gLoadedTime.tv_nsec ||
                    st.st_mode != gLoadedMode || st.st_uid != gLoadedOwner || st.st_dev != gLoadedDevice ||
                    st.st_ino != gLoadedInode)))
        reload();
}

/* Whether the user granted the code of the process that sent the message
   with this token: it is valid and its designated requirement, which it
   satisfies, is one of those kept, the same text. Not whether it satisfies
   one of them: an app writes its own, and one that any code satisfies would
   be a permission for every program (as permissionsd does, ADR 0010). */
static bool evaluate(const audit_token_t *token) {
    CFDataRef auditData;
    CFMutableDictionaryRef attributes;
    SecCodeRef code = NULL;
    bool result = false;

    if (gRequirementCount == 0)
        return false;
    auditData = CFDataCreate(NULL, (const UInt8 *)token, sizeof(*token));
    attributes = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(attributes, kSecGuestAttributeAudit, auditData);
    CFRelease(auditData);
    if (SecCodeCopyGuestWithAttributes(NULL, attributes, kSecCSDefaultFlags, &code) == errSecSuccess && code != NULL) {
        SecStaticCodeRef staticCode = NULL;
        SecRequirementRef requirement = NULL;
        CFStringRef text = NULL;
        if (SecCodeCopyStaticCode(code, kSecCSDefaultFlags, &staticCode) == errSecSuccess &&
            SecCodeCopyDesignatedRequirement(staticCode, kSecCSDefaultFlags, &requirement) == errSecSuccess &&
            SecCodeCheckValidity(code, kSecCSDefaultFlags, requirement) == errSecSuccess &&
            SecRequirementCopyString(requirement, kSecCSDefaultFlags, &text) == errSecSuccess)
            for (size_t i = 0; i < gRequirementCount && !result; i++)
                result = CFEqual(text, gRequirements[i]);
        if (text != NULL)
            CFRelease(text);
        if (requirement != NULL)
            CFRelease(requirement);
        if (staticCode != NULL)
            CFRelease(staticCode);
        CFRelease(code);
    }
    CFRelease(attributes);
    return result;
}

static uint64_t newOwner(void) {
    uint64_t owner = 0;
    while (owner == 0)
        arc4random_buf(&owner, sizeof(owner));
    return owner;
}

/* The client that sent a message with this token (made when new; an
   entry of a process that is gone makes room). */
static client_t *clientFor(const audit_token_t *token) {
    pid_t pid = audit_token_to_pid(*token);
    int pidversion = audit_token_to_pidversion(*token);
    client_t *client = NULL;

    for (size_t i = 0; i < gClientCount; i++)
        if (gClients[i].pid == pid) {
            client = &gClients[i];
            if (client->pidversion != pidversion) {
                /* Another process with the same pid: nothing of the old. */
                client->pidversion = pidversion;
                client->owner = newOwner();
                client->generation = 0;
            }
            break;
        }
    if (client == NULL) {
        if (gClientCount == MAX_CLIENTS) {
            size_t kept = 0;
            for (size_t i = 0; i < gClientCount; i++)
                if (kill(gClients[i].pid, 0) == 0 || errno != ESRCH)
                    gClients[kept++] = gClients[i];
            gClientCount = kept;
            if (gClientCount == MAX_CLIENTS)
                gClientCount--; /* the last one goes */
        }
        client = &gClients[gClientCount++];
        client->pid = pid;
        client->pidversion = pidversion;
        client->owner = newOwner();
        client->generation = 0;
        client->trusted = false;
    }
    client->token = *token;
    refreshTrusted();
    if (client->generation != gGeneration) {
        bool was = client->trusted && client->generation != 0;
        client->trusted = evaluate(token);
        client->generation = gGeneration;
        if (was && !client->trusted) {
            uint64_t old = client->owner;
            client->owner = newOwner();
            dropOwner(old);
        }
    }
    return client;
}

/* Tells every app to drop the registrations made under a key. */
static void dropOwner(uint64_t owner) {
    for (size_t i = 0; i < gAppCount; i++) {
        axw_msg_t m;
        axw_msg_init(&m, AXW_OP_DROP_OWNER, gApps[i].port, MACH_MSG_TYPE_COPY_SEND, MACH_PORT_NULL, 0,
                     MACH_PORT_NULL, 0, NULL, 0, 0);
        m.owner = owner;
        axw_send(&m, 0);
    }
}

/* After the list changed: each client is checked again, by the token of
   its last message (which names that process only: one that took its pid
   since is not it, and fails); those that lost the permission lose what
   they registered. */
static void reload(void) {
    loadTrusted();
    for (size_t i = 0; i < gClientCount; i++) {
        client_t *client = &gClients[i];
        bool was = client->trusted && client->generation != 0;

        client->trusted = evaluate(&client->token);
        client->generation = gGeneration;
        if (was && !client->trusted) {
            uint64_t old = client->owner;
            client->owner = newOwner();
            dropOwner(old);
        }
    }
}

/* ---- Granting, for the agent that asks the user ---- */

extern int csops_audittoken(pid_t pid, unsigned int ops, void *useraddr, size_t usersize, audit_token_t *token);

/* The kernel's code signing operations and flags (the tree's
   bsd/sys/codesign.h and osfmk/kern/cs_blobs.h). */
#define CS_OPS_STATUS 0
#define CS_OPS_IDENTITY 11
#define CS_VALID 0x00000001
#define CS_PLATFORM_BINARY 0x04000000
#define CS_DEBUGGED 0x10000000

#define AGENT_IDENTIFIER "org.minkar.AccessibilityAgent"

#define PREFERENCES_IDENTIFIER "org.minkar.systempreferences"

/* Whether the sender is that program of the system's, by the kernel's
   record of its code signature (a copy elsewhere is no platform binary). */
static bool isSystem(audit_token_t token, const char *identifier) {
    pid_t pid = audit_token_to_pid(token);
    uint32_t flags = 0;
    struct { uint8_t header[8]; char identity[256]; } blob;

    if (csops_audittoken(pid, CS_OPS_STATUS, &flags, sizeof(flags), &token) != 0 ||
        (flags & (CS_VALID | CS_PLATFORM_BINARY)) != (CS_VALID | CS_PLATFORM_BINARY) || (flags & CS_DEBUGGED))
        return false;
    memset(&blob, 0, sizeof(blob));
    if (csops_audittoken(pid, CS_OPS_IDENTITY, &blob, sizeof(blob), &token) != 0)
        return false;
    blob.identity[sizeof(blob.identity) - 1] = '\0';
    return strcmp(blob.identity, identifier) == 0;
}

/* An administrator's name and password, asked for in the Authorization
   Agent's window. The right has its own rule in authd's database: the
   password is asked for each time, not taken from another request. */
static bool authorized(const char *prompt) {
    AuthorizationRef authorization = NULL;
    AuthorizationItem item = { AXW_GRANT_RIGHT, 0, NULL, 0 };
    AuthorizationRights rights = { 1, &item };
    AuthorizationItem words = { kAuthorizationEnvironmentPrompt, strlen(prompt), (void *)(uintptr_t)prompt, 0 };
    AuthorizationEnvironment environment = { 1, &words };
    OSStatus status = AuthorizationCreate(NULL, kAuthorizationEmptyEnvironment, kAuthorizationFlagDefaults,
                                          &authorization);

    if (status == errAuthorizationSuccess) {
        status = AuthorizationCopyRights(authorization, &rights, &environment,
                                         kAuthorizationFlagInteractionAllowed | kAuthorizationFlagExtendRights, NULL);
        AuthorizationFree(authorization, kAuthorizationFlagDestroyRights);
    }
    return status == errAuthorizationSuccess;
}

/* The running code of the token's process added to the list, by its
   designated requirement: not its path or its name. Code without a valid
   signature is not granted anything. */
static bool grantProcess(const audit_token_t *token) {
    CFDataRef auditData = CFDataCreate(NULL, (const UInt8 *)token, sizeof(*token)), old, data = NULL;
    const void *key = kSecGuestAttributeAudit, *value = auditData;
    CFDictionaryRef attributes = CFDictionaryCreate(NULL, &key, &value, 1, &kCFTypeDictionaryKeyCallBacks,
                                                    &kCFTypeDictionaryValueCallBacks);
    SecCodeRef code = NULL;
    SecStaticCodeRef staticCode = NULL;
    SecRequirementRef requirement = NULL;
    CFDictionaryRef info = NULL;
    CFStringRef text = NULL;
    char path[PROC_PIDPATHINFO_MAXSIZE];
    bool done = false;

    if (SecCodeCopyGuestWithAttributes(NULL, attributes, kSecCSDefaultFlags, &code) == errSecSuccess &&
        SecCodeCheckValidity(code, kSecCSDefaultFlags, NULL) == errSecSuccess &&
        SecCodeCopyStaticCode(code, kSecCSDefaultFlags, &staticCode) == errSecSuccess &&
        SecCodeCopyDesignatedRequirement(staticCode, kSecCSDefaultFlags, &requirement) == errSecSuccess &&
        SecCodeCheckValidity(code, kSecCSDefaultFlags, requirement) == errSecSuccess &&
        SecRequirementCopyString(requirement, kSecCSDefaultFlags, &text) == errSecSuccess) {
        struct stat st;
        CFMutableArrayRef apps = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
        CFMutableDictionaryRef entry = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                                 &kCFTypeDictionaryValueCallBacks);
        CFPropertyListRef list = NULL;

        if ((old = readTrusted(&st)) != NULL) {
            list = CFPropertyListCreateWithData(NULL, old, kCFPropertyListImmutable, NULL, NULL);
            CFRelease(old);
        }
        if (list != NULL && CFGetTypeID(list) == CFDictionaryGetTypeID()) {
            CFArrayRef have = CFDictionaryGetValue(list, CFSTR(ACCESSIBILITY_KEY_APPLICATIONS));
            if (have != NULL && CFGetTypeID(have) == CFArrayGetTypeID())
                for (CFIndex i = 0; i < CFArrayGetCount(have); i++) {
                    CFDictionaryRef one = CFArrayGetValueAtIndex(have, i);
                    CFTypeRef its;
                    if (CFGetTypeID(one) != CFDictionaryGetTypeID())
                        continue;
                    its = CFDictionaryGetValue(one, CFSTR(ACCESSIBILITY_KEY_REQUIREMENT));
                    if (its == NULL || !CFEqual(its, text))
                        CFArrayAppendValue(apps, one);
                }
        }
        if (list != NULL)
            CFRelease(list);
        CFDictionarySetValue(entry, CFSTR(ACCESSIBILITY_KEY_REQUIREMENT), text);
        if (SecCodeCopySigningInformation(staticCode, kSecCSDefaultFlags, &info) == errSecSuccess && info != NULL) {
            CFTypeRef identifier = CFDictionaryGetValue(info, kSecCodeInfoIdentifier);
            if (identifier != NULL)
                CFDictionarySetValue(entry, CFSTR(ACCESSIBILITY_KEY_IDENTIFIER), identifier);
            CFRelease(info);
        }
        if (proc_pidpath(audit_token_to_pid(*token), path, sizeof(path)) > 0) {
            CFStringRef string = CFStringCreateWithFileSystemRepresentation(NULL, path);
            if (string != NULL) {
                CFDictionarySetValue(entry, CFSTR(ACCESSIBILITY_KEY_PATH), string);
                CFRelease(string);
            }
        }
        CFArrayAppendValue(apps, entry);
        CFRelease(entry);
        key = CFSTR(ACCESSIBILITY_KEY_APPLICATIONS);
        value = apps;
        CFDictionaryRef plist = CFDictionaryCreate(NULL, &key, &value, 1, &kCFTypeDictionaryKeyCallBacks,
                                                   &kCFTypeDictionaryValueCallBacks);
        data = CFPropertyListCreateData(NULL, plist, kCFPropertyListXMLFormat_v1_0, 0, NULL);
        CFRelease(plist);
        CFRelease(apps);
        if (data != NULL) {
            done = accessibility_write_file(ACCESSIBILITY_TRUSTED_FILE, CFDataGetBytePtr(data),
                                            (size_t)CFDataGetLength(data)) == 0;
            CFRelease(data);
        }
    }
    if (text != NULL)
        CFRelease(text);
    if (requirement != NULL)
        CFRelease(requirement);
    if (staticCode != NULL)
        CFRelease(staticCode);
    if (code != NULL)
        CFRelease(code);
    CFRelease(attributes);
    CFRelease(auditData);
    return done;
}

/* A grant takes as long as the administrator does: on a thread of its own,
   one at a time, while the requests go on. */
typedef struct {
    audit_token_t app;
    char prompt[512];
    mach_port_t replyPort;
    mach_msg_type_name_t replyType;
} grant_t;

static atomic_bool gGranting;

static void reply(mach_port_t port, mach_msg_type_name_t type, int32_t status);

static void *grantThread(void *argument) {
    grant_t *g = argument;
    bool granted = authorized(g->prompt) && grantProcess(&g->app);

    if (granted) {
        /* The list is read again on the main thread, by its own request. */
        axw_msg_t m;
        syslog(LOG_NOTICE, "granted to pid %d", audit_token_to_pid(g->app));
        axw_msg_init(&m, AXW_OP_RELOAD, gService, MACH_MSG_TYPE_MAKE_SEND, MACH_PORT_NULL, 0, MACH_PORT_NULL, 0, NULL,
                     0, 0);
        axw_send(&m, 1000);
    }
    atomic_store(&gGranting, false);
    if (g->replyType == MACH_MSG_TYPE_MOVE_SEND_ONCE)
        reply(g->replyPort, g->replyType, granted ? 1 : 0);
    else if (MACH_PORT_VALID(g->replyPort))
        mach_port_deallocate(mach_task_self(), g->replyPort);
    free(g);
    return NULL;
}

/* Whether the grant was taken, and with it the reply port. */
static bool startGrant(const audit_token_t *sender, const axw_msg_t *m, mach_port_t replyPort,
                       mach_msg_type_name_t replyType) {
    axw_grant_t request;
    grant_t *g;
    pthread_t thread;

    if (!isSystem(*sender, AGENT_IDENTIFIER)) {
        syslog(LOG_WARNING, "pid %d is not the agent: nothing is granted", audit_token_to_pid(*sender));
        return false;
    }
    if (m->data.size != sizeof(request) || m->data.address == NULL || atomic_exchange(&gGranting, true))
        return false;
    memcpy(&request, m->data.address, sizeof(request));
    request.prompt[sizeof(request.prompt) - 1] = '\0';
    if ((g = malloc(sizeof(*g))) != NULL) {
        g->app = request.app;
        strlcpy(g->prompt, request.prompt, sizeof(g->prompt));
        g->replyPort = replyPort;
        g->replyType = replyType;
        if (pthread_create(&thread, NULL, grantThread, g) == 0) {
            pthread_detach(thread);
            return true;
        }
        free(g);
    }
    atomic_store(&gGranting, false);
    return false;
}

/* ---- Requests to ask the user ---- */

/* Kept for the window that asks (the main lane's; accessibilityctl
   requests lists them): the executable's path, once each. */
static void recordRequest(const audit_token_t *token) {
    char path[PROC_PIDPATHINFO_MAXSIZE];
    CFMutableArrayRef requests;
    CFDataRef data = NULL;
    CFStringRef pathString;
    CFIndex n;
    struct stat st;
    int fd;

    if (proc_pidpath(audit_token_to_pid(*token), path, sizeof(path)) <= 0)
        return;
    pathString = CFStringCreateWithFileSystemRepresentation(NULL, path);
    if (pathString == NULL)
        return;
    requests = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    fd = open(ACCESSIBILITY_REQUESTS_FILE, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd >= 0) {
        if (fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_size <= ACCESSIBILITY_MAX_FILE) {
            CFMutableDataRef bytes = CFDataCreateMutable(NULL, 0);
            CFDataSetLength(bytes, st.st_size);
            if (read(fd, CFDataGetMutableBytePtr(bytes), (size_t)st.st_size) == st.st_size) {
                CFPropertyListRef old = CFPropertyListCreateWithData(NULL, bytes, kCFPropertyListImmutable, NULL, NULL);
                if (old != NULL && CFGetTypeID(old) == CFArrayGetTypeID())
                    CFArrayAppendArray(requests, old, CFRangeMake(0, CFArrayGetCount(old)));
                if (old != NULL)
                    CFRelease(old);
            }
            CFRelease(bytes);
        }
        close(fd);
    }
    n = CFArrayGetCount(requests);
    for (CFIndex i = 0; i < n; i++) {
        CFTypeRef item = CFArrayGetValueAtIndex(requests, i);
        if (CFGetTypeID(item) == CFStringGetTypeID() && CFEqual(item, pathString)) {
            CFRelease(pathString);
            CFRelease(requests);
            return;
        }
    }
    CFArrayAppendValue(requests, pathString);
    while (CFArrayGetCount(requests) > ACCESSIBILITY_MAX_REQUESTS)
        CFArrayRemoveValueAtIndex(requests, 0);
    CFRelease(pathString);
    data = CFPropertyListCreateData(NULL, requests, kCFPropertyListXMLFormat_v1_0, 0, NULL);
    CFRelease(requests);
    if (data != NULL) {
        accessibility_write_file(ACCESSIBILITY_REQUESTS_FILE, CFDataGetBytePtr(data), (size_t)CFDataGetLength(data));
        CFRelease(data);
    }
}

/* ---- Messages ---- */

/* An answer with bytes; the port goes with it. */
static void replyWith(mach_port_t port, mach_msg_type_name_t type, int32_t status, CFDataRef data) {
    axw_msg_t m;
    if (!MACH_PORT_VALID(port))
        return;
    axw_msg_init(&m, AXW_OP_REPLY, port, type, MACH_PORT_NULL, 0, MACH_PORT_NULL, 0,
                 data != NULL ? CFDataGetBytePtr(data) : NULL, data != NULL ? (uint32_t)CFDataGetLength(data) : 0, 0);
    m.status = status;
    axw_send(&m, 0);
}

static bool mayManage(const audit_token_t *token) {
    return audit_token_to_euid(*token) == 0 || isSystem(*token, PREFERENCES_IDENTIFIER);
}

/* The entries whose requirement is not the one given, written: true when
   there was one to take away and it is gone. */
static bool revokeCode(const void *bytes, size_t length) {
    struct stat st;
    CFStringRef requirement = length > 0 && length < 65536 ?
        CFStringCreateWithBytes(NULL, bytes, (CFIndex)length, kCFStringEncodingUTF8, false) : NULL;
    CFDataRef old = requirement != NULL ? readTrusted(&st) : NULL;
    CFPropertyListRef list = old != NULL ?
        CFPropertyListCreateWithData(NULL, old, kCFPropertyListMutableContainers, NULL, NULL) : NULL;
    bool done = false;

    if (list != NULL && CFGetTypeID(list) == CFDictionaryGetTypeID()) {
        CFMutableArrayRef apps = (CFMutableArrayRef)CFDictionaryGetValue(list, CFSTR(ACCESSIBILITY_KEY_APPLICATIONS));
        CFIndex removed = 0;
        if (apps != NULL && CFGetTypeID(apps) == CFArrayGetTypeID())
            for (CFIndex i = CFArrayGetCount(apps) - 1; i >= 0; i--) {
                CFDictionaryRef one = CFArrayGetValueAtIndex(apps, i);
                CFTypeRef its = CFGetTypeID(one) == CFDictionaryGetTypeID() ?
                    CFDictionaryGetValue(one, CFSTR(ACCESSIBILITY_KEY_REQUIREMENT)) : NULL;
                if (its != NULL && CFEqual(its, requirement)) {
                    CFArrayRemoveValueAtIndex(apps, i);
                    removed++;
                }
            }
        CFDataRef data = removed > 0 ?
            CFPropertyListCreateData(NULL, list, kCFPropertyListXMLFormat_v1_0, 0, NULL) : NULL;
        if (data != NULL) {
            done = accessibility_write_file(ACCESSIBILITY_TRUSTED_FILE, CFDataGetBytePtr(data),
                                            (size_t)CFDataGetLength(data)) == 0;
            CFRelease(data);
        }
    }
    if (list != NULL)
        CFRelease(list);
    if (old != NULL)
        CFRelease(old);
    if (requirement != NULL)
        CFRelease(requirement);
    if (done)
        reload();   /* those that lost it lose what they registered */
    return done;
}

static void reply(mach_port_t port, mach_msg_type_name_t type, int32_t status) {
    axw_msg_t m;
    if (!MACH_PORT_VALID(port))
        return;
    axw_msg_init(&m, AXW_OP_REPLY, port, type, MACH_PORT_NULL, 0, MACH_PORT_NULL, 0, NULL, 0, 0);
    m.status = status;
    axw_send(&m, 0);
}

/* The client's request, to the app, with the client's reply right: or an
   error to the client. The message is consumed either way. */
static void forward(axw_msg_t *m, const audit_token_t *token) {
    mach_port_t replyPort = m->head.msgh_remote_port;
    mach_msg_type_name_t replyType = MACH_MSGH_BITS_REMOTE(m->head.msgh_bits);
    pid_t clientPid = audit_token_to_pid(*token), target = (pid_t)m->pid;
    client_t *client;
    app_t *app;
    int32_t status = errSuccess;
    mach_msg_return_t kr;

    /* A request without a reply right is answered to nobody. */
    if (replyType != MACH_MSG_TYPE_MOVE_SEND_ONCE || !MACH_PORT_VALID(replyPort)) {
        mach_msg_destroy(&m->head);
        return;
    }
    client = clientFor(token);
    app = findApp(target);
    if (target <= 0)
        status = errInvalidUIElement;
    else if (target == clientPid && app != NULL && app->pidversion == audit_token_to_pidversion(*token))
        status = errSuccess; /* its own elements */
    else if (!client->trusted)
        status = errAPIDisabled;
    else if (app == NULL)
        status = (kill(target, 0) != 0 && errno == ESRCH) ? errInvalidUIElement : errCannotComplete;
    else if (app->euid != audit_token_to_euid(*token) || app->asid != audit_token_to_asid(*token))
        status = errAPIDisabled; /* another user's, or another session's */
    if (status == errSuccess && app == NULL)
        status = errCannotComplete;
    if (status != errSuccess) {
        m->head.msgh_remote_port = MACH_PORT_NULL;
        m->head.msgh_bits &= ~MACH_MSGH_BITS_REMOTE_MASK;
        axw_msg_release_body(m);
        reply(replyPort, replyType, status);
        return;
    }

    m->head.msgh_bits = MACH_MSGH_BITS_SET(MACH_MSG_TYPE_COPY_SEND, MACH_MSG_TYPE_MOVE_SEND_ONCE, 0,
                                           MACH_MSGH_BITS_COMPLEX);
    m->head.msgh_size = sizeof(*m);
    m->head.msgh_remote_port = app->port;
    m->head.msgh_local_port = replyPort;
    m->head.msgh_voucher_port = MACH_PORT_NULL;
    m->port.disposition = MACH_PORT_VALID(m->port.name) ? MACH_MSG_TYPE_MOVE_SEND : MACH_MSG_TYPE_COPY_SEND;
    if (!MACH_PORT_VALID(m->port.name))
        m->port.name = MACH_PORT_NULL;
    m->data.deallocate = (m->data.address != NULL && m->data.size > 0) ? 1 : 0;
    m->data.copy = MACH_MSG_VIRTUAL_COPY;
    m->owner = client->owner;
    m->client = clientPid;
    m->status = 0;
    /* Never waits for the app. */
    kr = mach_msg(&m->head, MACH_SEND_MSG | MACH_SEND_TIMEOUT, sizeof(*m), 0, MACH_PORT_NULL, 0, MACH_PORT_NULL);
    if (kr != MACH_MSG_SUCCESS) {
        /* What it carried came back: the reply right too, for the error. */
        mach_port_t back = m->head.msgh_local_port;
        mach_msg_type_name_t backType = MACH_MSGH_BITS_LOCAL(m->head.msgh_bits);
        m->head.msgh_local_port = MACH_PORT_NULL;
        m->head.msgh_bits &= ~MACH_MSGH_BITS_LOCAL_MASK;
        mach_msg_destroy(&m->head);
        if (kr == MACH_SEND_INVALID_DEST) {
            for (size_t i = 0; i < gAppCount; i++)
                if (gApps[i].pid == target) {
                    removeAppAt(i);
                    break;
                }
        }
        if (MACH_PORT_VALID(back) && backType != 0)
            reply(back, backType == MACH_MSG_TYPE_PORT_SEND_ONCE ? MACH_MSG_TYPE_MOVE_SEND_ONCE : backType,
                  errCannotComplete);
    }
}

static void handle(axw_rcv_t *buf) {
    mach_msg_header_t *h = &buf->msg.head;
    axw_msg_t *m = &buf->msg;
    mach_msg_audit_trailer_t *trailer = (mach_msg_audit_trailer_t *)((uint8_t *)h + round_msg(h->msgh_size));
    audit_token_t token = trailer->msgh_audit;

    /* The kernel's notifications: an app that went. Only the kernel's
       (whose pid is 0) are believed. */
    if (h->msgh_id == MACH_NOTIFY_DEAD_NAME) {
        if (audit_token_to_pid(token) == 0 && h->msgh_size >= sizeof(mach_dead_name_notification_t) -
                                                                  sizeof(mach_msg_format_0_trailer_t)) {
            mach_port_t name = ((mach_dead_name_notification_t *)h)->not_port;
            for (size_t i = 0; i < gAppCount; i++)
                if (gApps[i].port == name) {
                    removeAppAt(i);
                    break;
                }
            mach_port_deallocate(mach_task_self(), name);
        } else
            mach_msg_destroy(h);
        return;
    }
    if (h->msgh_id == MACH_NOTIFY_PORT_DELETED || h->msgh_id == MACH_NOTIFY_SEND_ONCE) {
        if (audit_token_to_pid(token) != 0)
            mach_msg_destroy(h);
        return;
    }
    if (!axw_msg_valid(h, h->msgh_size)) {
        mach_msg_destroy(h);
        return;
    }
    switch (m->op) {
    case AXW_OP_REGISTER: {
        mach_port_t port = m->port.name;
        m->port.name = MACH_PORT_NULL;
        registerApp(&token, port);
        mach_msg_destroy(h);
        break;
    }
    case AXW_OP_TRUST: {
        mach_port_t replyPort = h->msgh_remote_port;
        mach_msg_type_name_t replyType = MACH_MSGH_BITS_REMOTE(h->msgh_bits);
        client_t *client = clientFor(&token);
        bool trusted = client->trusted;
        if (!trusted && (m->flags & AXW_FLAG_PROMPT))
            recordRequest(&token);
        h->msgh_remote_port = MACH_PORT_NULL;
        h->msgh_bits &= ~MACH_MSGH_BITS_REMOTE_MASK;
        mach_msg_destroy(h);
        if (replyType == MACH_MSG_TYPE_MOVE_SEND_ONCE)
            reply(replyPort, replyType, trusted ? 1 : 0);
        else if (MACH_PORT_VALID(replyPort))
            mach_port_deallocate(mach_task_self(), replyPort);
        break;
    }
    case AXW_OP_GRANT: {
        mach_port_t replyPort = h->msgh_remote_port;
        mach_msg_type_name_t replyType = MACH_MSGH_BITS_REMOTE(h->msgh_bits);
        bool taken = startGrant(&token, m, replyPort, replyType);
        h->msgh_remote_port = MACH_PORT_NULL;
        h->msgh_bits &= ~MACH_MSGH_BITS_REMOTE_MASK;
        mach_msg_destroy(h);
        if (taken)
            break;
        if (replyType == MACH_MSG_TYPE_MOVE_SEND_ONCE)
            reply(replyPort, replyType, 0);
        else if (MACH_PORT_VALID(replyPort))
            mach_port_deallocate(mach_task_self(), replyPort);
        break;
    }
    case AXW_OP_LIST:
    case AXW_OP_REVOKE: {
        mach_port_t replyPort = h->msgh_remote_port;
        mach_msg_type_name_t replyType = MACH_MSGH_BITS_REMOTE(h->msgh_bits);
        struct stat st;
        CFDataRef list = NULL;
        bool done = false;
        if (mayManage(&token)) {
            if (m->op == AXW_OP_LIST) {
                list = readTrusted(&st);
                done = true;
            } else
                done = m->data.address != NULL && revokeCode(m->data.address, m->data.size);
        }
        h->msgh_remote_port = MACH_PORT_NULL;
        h->msgh_bits &= ~MACH_MSGH_BITS_REMOTE_MASK;
        mach_msg_destroy(h);
        if (replyType == MACH_MSG_TYPE_MOVE_SEND_ONCE)
            replyWith(replyPort, replyType, done ? 1 : 0, list);
        else if (MACH_PORT_VALID(replyPort))
            mach_port_deallocate(mach_task_self(), replyPort);
        if (list != NULL)
            CFRelease(list);
        break;
    }
    case AXW_OP_RELOAD:
        if (audit_token_to_euid(token) == 0)
            reload();
        mach_msg_destroy(h);
        break;
    default:
        if (m->op >= AXW_OP_FIRST_REQUEST && m->op <= AXW_OP_LAST_REQUEST)
            forward(m, &token);
        else
            mach_msg_destroy(h);
        break;
    }
}

int main(void) {
    union {
        axw_rcv_t msg;
        uint8_t bytes[16384];
    } buf;
    mach_port_limits_t limits = { MACH_PORT_QLIMIT_LARGE };

    openlog("accessibilityd", LOG_PID, LOG_DAEMON);
    if (getuid() != 0) {
        syslog(LOG_ERR, "must run as root");
        return 1;
    }
    if (bootstrap_check_in(bootstrap_port, AXW_SERVICE_NAME, &gService) != KERN_SUCCESS) {
        syslog(LOG_ERR, "cannot check in %s", AXW_SERVICE_NAME);
        return 1;
    }
    mach_port_set_attributes(mach_task_self(), gService, MACH_PORT_LIMITS_INFO, (mach_port_info_t)&limits,
                             MACH_PORT_LIMITS_INFO_COUNT);
    loadTrusted();
    for (;;) {
        mach_msg_return_t kr = mach_msg(&buf.msg.msg.head,
                                        MACH_RCV_MSG | MACH_RCV_TRAILER_TYPE(MACH_MSG_TRAILER_FORMAT_0) |
                                            MACH_RCV_TRAILER_ELEMENTS(MACH_RCV_TRAILER_AUDIT),
                                        0, sizeof(buf), gService, MACH_MSG_TIMEOUT_NONE, MACH_PORT_NULL);
        if (kr == MACH_MSG_SUCCESS)
            handle(&buf.msg);
        else if (kr != MACH_RCV_TOO_LARGE && kr != MACH_RCV_INTERRUPTED)
            syslog(LOG_ERR, "mach_msg: %#x", kr);
    }
}
