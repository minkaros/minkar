/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * keychaind: the users' keychains (ADR 0009). Security asks it for the
 * items of the caller's user, over the messages of KeychainItem.h; no
 * other process opens the file (store.h says what is in it).
 *
 * Who asks is the message's audit token, given by the kernel, never what
 * the message says. A secret goes only to code that satisfies one of the
 * item's requirements: the designated one of the application that added
 * it, or those of the applications its access names. No entitlement,
 * setting or environment variable changes that.
 *
 * One request at a time, on one thread: the user's files are opened with
 * the user's identity (a home may hold links the user made), which is the
 * process's while it does.
 */

#include "KeychainItem.h"
#include "store.h"

#include <CoreFoundation/CoreFoundation.h>
#include <OpenDirectory/OpenDirectory.h>
#include <Security/Security.h>
#include <bsm/libbsm.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <os/log.h>
#include <pwd.h>
#include <servers/bootstrap.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>
#include <xpc/xpc.h>

extern int xpc_pipe_receive_request(mach_port_t, xpc_object_t *, mach_port_t *, uint64_t *);
extern int xpc_pipe_send_reply(xpc_object_t, mach_port_t, uint64_t);
extern void xpc_dictionary_get_audit_token(xpc_object_t, audit_token_t *);
/* Security's (SecAccessControl.c): an access control that asks for the user. */
extern Boolean _SecAccessControlPropertyListNeedsUser(CFTypeRef plist);

#define MAX_ITEM (16u * 1024 * 1024)
#define OLD_FILE "items.plist"

typedef struct keychain {
    struct keychain *next;
    uid_t uid;
    kc_open_t *kc;              /* locked in memory; NULL while locked */
    CFMutableArrayRef items;    /* while unlocked */
    unsigned wrong;             /* wrong passwords in a row */
    time_t retry;               /* and when the next one is looked at */
    char *login;                /* a login password that did not open it */
} keychain_t;

static keychain_t *gKeychains;

static keychain_t *keychainFor(uid_t uid) {
    keychain_t *k;

    for (k = gKeychains; k != NULL; k = k->next)
        if (k->uid == uid)
            return k;
    if ((k = calloc(1, sizeof(*k))) == NULL)
        return NULL;
    k->uid = uid;
    k->next = gKeychains;
    gKeychains = k;
    return k;
}

static void forgetLogin(keychain_t *k) {
    if (k->login != NULL) {
        size_t n = strlen(k->login);
        kc_clear(k->login, n);
        munlock(k->login, n + 1);
        free(k->login);
        k->login = NULL;
    }
}

static void lockKeychain(keychain_t *k) {
    forgetLogin(k);
    if (k->kc != NULL) {
        kc_forget(k->kc);
        munlock(k->kc, sizeof(*k->kc));
        free(k->kc);
        k->kc = NULL;
        os_log(OS_LOG_DEFAULT, "keychaind: user %d's keychain locked", k->uid);
    }
    if (k->items != NULL) {
        CFRelease(k->items);
        k->items = NULL;
    }
}

/* ---- The user's files, as the user ---------------------------------------- */

static bool asUser(uid_t uid, gid_t gid) {
    if (uid == 0)
        return true;
    if (setegid(gid) != 0)
        return false;
    if (seteuid(uid) != 0) {
        setegid(0);
        return false;
    }
    return true;
}

static void asRoot(void) {
    /* Without it every later request would run as somebody. */
    if (seteuid(0) != 0 || setegid(0) != 0)
        abort();
}

/* The Keychains directory of the user's home, open; -1 when it is not the
   user's own directory. */
static int openDirectory(uid_t uid, bool make) {
    struct passwd *pw = getpwuid(uid);
    char path[PATH_MAX];
    struct stat st;
    int fd;

    if (pw == NULL || pw->pw_dir == NULL || pw->pw_dir[0] != '/' ||
        snprintf(path, sizeof(path), "%s/Library/Keychains", pw->pw_dir) >= (int)sizeof(path))
        return -1;
    if (!asUser(uid, pw->pw_gid))
        return -1;
    if (make) {
        char library[PATH_MAX];
        snprintf(library, sizeof(library), "%s/Library", pw->pw_dir);
        mkdir(library, 0700);
        mkdir(path, 0700);
    }
    fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd >= 0 && (fstat(fd, &st) != 0 || st.st_uid != uid || (st.st_mode & 022) != 0)) {
        close(fd);
        fd = -1;
    }
    asRoot();
    return fd;
}

/* A regular file of the user's, whole and malloc'd: 0, ENOENT, or an error. */
static int readFile(int dir, uid_t uid, const char *name, size_t max, uint8_t **bytes, size_t *size) {
    struct passwd *pw = getpwuid(uid);
    struct stat st;
    int fd, error = 0;
    size_t got = 0;

    *bytes = NULL;
    *size = 0;
    if (pw == NULL || !asUser(uid, pw->pw_gid))
        return EPERM;
    fd = openat(dir, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
    error = fd < 0 ? errno : 0;
    asRoot();
    if (fd < 0)
        return error;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_uid != uid || st.st_size < 0 || (size_t)st.st_size > max)
        error = EINVAL;
    else if ((*bytes = malloc((size_t)st.st_size + 1)) == NULL)
        error = ENOMEM;
    while (error == 0 && got < (size_t)st.st_size) {
        ssize_t n = read(fd, *bytes + got, (size_t)st.st_size - got);
        if (n <= 0)
            error = n < 0 ? errno : EIO;
        else
            got += (size_t)n;
    }
    close(fd);
    if (error != 0) {
        free(*bytes);
        *bytes = NULL;
    } else
        *size = got;
    return error;
}

/* The file replaced whole: a crash leaves the old one or the new one. */
static bool writeFile(int dir, uid_t uid, const char *name, const uint8_t *bytes, size_t size) {
    struct passwd *pw = getpwuid(uid);
    char temporary[64];
    bool ok = false;
    size_t done = 0;
    int fd;

    snprintf(temporary, sizeof(temporary), ".%s.%08x", name, arc4random());
    if (pw == NULL || !asUser(uid, pw->pw_gid))
        return false;
    fd = openat(dir, temporary, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd >= 0) {
        while (done < size) {
            ssize_t n = write(fd, bytes + done, size - done);
            if (n <= 0)
                break;
            done += (size_t)n;
        }
        ok = done == size && fsync(fd) == 0;
        ok = close(fd) == 0 && ok;
        ok = ok && renameat(dir, temporary, dir, name) == 0;
        if (!ok)
            unlinkat(dir, temporary, 0);
        else
            fsync(dir);
    }
    asRoot();
    return ok;
}

/* ---- Opening and keeping a keychain --------------------------------------- */

static CFMutableArrayRef arrayFromBytes(const uint8_t *bytes, size_t size) {
    CFDataRef data = CFDataCreateWithBytesNoCopy(NULL, bytes, (CFIndex)size, kCFAllocatorNull);
    CFPropertyListRef plist = data != NULL ?
        CFPropertyListCreateWithData(NULL, data, kCFPropertyListMutableContainers, NULL, NULL) : NULL;

    if (data != NULL)
        CFRelease(data);
    if (plist != NULL && CFGetTypeID(plist) == CFArrayGetTypeID()) {
        for (CFIndex i = 0; i < CFArrayGetCount(plist); i++) {
            CFTypeRef e = CFArrayGetValueAtIndex(plist, i);
            CFTypeRef id = CFGetTypeID(e) == CFDictionaryGetTypeID() ? CFDictionaryGetValue(e, kItemIDKey) : NULL;
            if (id == NULL || CFGetTypeID(id) != CFStringGetTypeID() || CFDictionaryGetValue(e, kItemClassKey) == NULL) {
                CFRelease(plist);
                return NULL;
            }
        }
        return (CFMutableArrayRef)plist;
    }
    if (plist != NULL)
        CFRelease(plist);
    return NULL;
}

/* These items, encrypted, in the user's file. */
static bool save(keychain_t *k, const kc_open_t *kc, CFArrayRef items) {
    CFDataRef data = CFPropertyListCreateData(NULL, items, kCFPropertyListBinaryFormat_v1_0, 0, NULL);
    uint8_t *file = NULL;
    size_t size = 0;
    int dir = openDirectory(k->uid, true);
    bool ok = data != NULL && dir >= 0 &&
        kc_seal(kc, CFDataGetBytePtr(data), (size_t)CFDataGetLength(data), &file, &size) == KC_OK &&
        writeFile(dir, k->uid, KEYCHAIN_FILE, file, size);

    if (!ok)
        os_log_error(OS_LOG_DEFAULT, "keychaind: user %d's keychain could not be written", k->uid);
    if (dir >= 0)
        close(dir);
    free(file);
    if (data != NULL)
        CFRelease(data);
    return ok;
}

/* The items kept before this service, not encrypted: none has an owner. */
static CFMutableArrayRef copyOldItems(int dir, uid_t uid, bool *there) {
    uint8_t *bytes;
    size_t size;
    int error = readFile(dir, uid, OLD_FILE, KC_MAX_BODY, &bytes, &size);
    CFMutableArrayRef items = NULL;

    *there = error == 0;
    if (error == 0) {
        items = arrayFromBytes(bytes, size);
        kc_clear(bytes, size);
        free(bytes);
    }
    for (CFIndex i = 0; items != NULL && i < CFArrayGetCount(items); i++) {
        CFMutableDictionaryRef item = (CFMutableDictionaryRef)CFArrayGetValueAtIndex(items, i);
        CFDictionaryRemoveValue(item, kItemOwnersKey);
        CFDictionaryRemoveValue(item, kItemAnyoneKey);
        CFDictionaryRemoveValue(item, kItemAllowedKey);
        CFDictionarySetValue(item, kItemUnclaimedKey, kCFBooleanTrue);
    }
    return items;
}

/* The whole way back: the file as it is on the disk, opened with the
   password, has these items. */
static bool readsBack(keychain_t *k, CFArrayRef items, const char *password, size_t length) {
    int dir = openDirectory(k->uid, false);
    uint8_t *file = NULL, *body = NULL;
    size_t size = 0, bodySize = 0;
    kc_open_t kc;
    bool same = false;

    if (dir >= 0 && readFile(dir, k->uid, KEYCHAIN_FILE, KC_MAX_BODY, &file, &size) == 0 &&
        kc_unlock(&kc, k->uid, file, size, password, length) == KC_OK) {
        if (kc_unseal(&kc, file, size, &body, &bodySize) == KC_OK) {
            CFArrayRef read = arrayFromBytes(body, bodySize);
            same = read != NULL && CFEqual(read, items);
            if (read != NULL)
                CFRelease(read);
            kc_clear(body, bodySize);
        }
        kc_forget(&kc);
    }
    if (dir >= 0)
        close(dir);
    free(body);
    free(file);
    return same;
}

static void removeOldFile(uid_t uid) {
    struct passwd *pw = getpwuid(uid);
    int dir = openDirectory(uid, false);

    if (dir >= 0 && pw != NULL && asUser(uid, pw->pw_gid)) {
        unlinkat(dir, OLD_FILE, 0);
        unlinkat(dir, OLD_FILE ".new", 0);
        unlinkat(dir, OLD_FILE ".lock", 0);
        asRoot();
    }
    if (dir >= 0)
        close(dir);
}

static kc_open_t *newOpen(void) {
    kc_open_t *kc = calloc(1, sizeof(*kc));

    if (kc != NULL)
        mlock(kc, sizeof(*kc));
    return kc;
}

static void freeOpen(kc_open_t *kc) {
    kc_forget(kc);
    munlock(kc, sizeof(*kc));
    free(kc);
}

/* The user's login password, asked of the directory. */
static bool isLoginPassword(uid_t uid, const char *password) {
    struct passwd *pw = getpwuid(uid);
    ODNodeRef node = pw != NULL ? ODNodeCreateWithNodeType(NULL, kODSessionDefault, kODNodeTypeAuthentication, NULL) : NULL;
    CFStringRef name = pw != NULL ? CFStringCreateWithCString(NULL, pw->pw_name, kCFStringEncodingUTF8) : NULL;
    CFStringRef text = CFStringCreateWithCString(NULL, password, kCFStringEncodingUTF8);
    ODRecordRef record = node != NULL && name != NULL ? ODNodeCopyRecord(node, kODRecordTypeUsers, name, NULL, NULL) : NULL;
    bool ok = record != NULL && text != NULL && ODRecordVerifyPassword(record, text, NULL);

    if (record != NULL)
        CFRelease(record);
    if (text != NULL)
        CFRelease(text);
    if (name != NULL)
        CFRelease(name);
    if (node != NULL)
        CFRelease(node);
    return ok;
}

/* Opens the user's keychain; the first time, makes it, with the items of
   the file before it. checked: the password is known to be the login's. */
static OSStatus unlockKeychain(keychain_t *k, const char *password, size_t length, bool checked) {
    uint8_t *file = NULL, *body = NULL;
    size_t size = 0, bodySize = 0;
    time_t now = time(NULL);
    int dir, error;
    OSStatus status = errSecIO;
    kc_open_t *kc;

    if (!checked && k->wrong >= 5 && now < k->retry)
        return errSecAuthFailed;
    if ((kc = newOpen()) == NULL)
        return errSecAllocate;
    dir = openDirectory(k->uid, true);
    error = dir >= 0 ? readFile(dir, k->uid, KEYCHAIN_FILE, KC_MAX_BODY + KC_HEAD + KC_NONCE + KC_TAG, &file, &size) : EPERM;
    if (error == 0) {
        int r = kc_unlock(kc, k->uid, file, size, password, length);
        CFMutableArrayRef items = NULL;

        if (r == KC_OK && k->kc != NULL)
            status = errSecSuccess;     /* it was: only the password was checked */
        else if (r == KC_OK && kc_unseal(kc, file, size, &body, &bodySize) == KC_OK &&
                 (items = arrayFromBytes(body, bodySize)) != NULL) {
            k->kc = kc;
            k->items = items;
            kc = NULL;
            status = errSecSuccess;
        } else
            status = r == KC_WRONG_PASSWORD ? errSecAuthFailed : errSecDecode;
    } else if (error == ENOENT) {
        bool there = false;
        CFMutableArrayRef items;

        if (!checked && !isLoginPassword(k->uid, password))
            status = errSecAuthFailed;
        else {
            items = copyOldItems(dir, k->uid, &there);
            if (there && items == NULL)
                /* Not a keychain any more: left where it is, not taken as empty. */
                os_log_error(OS_LOG_DEFAULT, "keychaind: user %d's old keychain cannot be read; left as it is", k->uid);
            if (items == NULL)
                items = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
            if (kc_create(kc, k->uid, password, length, KC_ITERATIONS) == KC_OK && save(k, kc, items) &&
                readsBack(k, items, password, length)) {
                k->kc = kc;
                k->items = (CFMutableArrayRef)CFRetain(items);
                kc = NULL;
                status = errSecSuccess;
                os_log(OS_LOG_DEFAULT, "keychaind: user %d's keychain made, %ld items from before", k->uid,
                       (long)CFArrayGetCount(items));
                if (there && CFArrayGetCount(items) > 0)
                    removeOldFile(k->uid);
            }
            CFRelease(items);
        }
    }
    if (dir >= 0)
        close(dir);
    kc_clear(body, bodySize);
    free(body);
    free(file);
    if (kc != NULL)
        freeOpen(kc);
    if (status == errSecSuccess) {
        k->wrong = 0;
        os_log(OS_LOG_DEFAULT, "keychaind: user %d's keychain unlocked", k->uid);
    } else if (status == errSecAuthFailed && !checked) {
        unsigned n = ++k->wrong > 5 ? k->wrong - 5 : 0;
        k->retry = now + (n > 6 ? 60 : (time_t)1 << n);
    }
    return status;
}

/* The login password changed: the same key under the new one. */
static OSStatus changePassword(keychain_t *k, const char *old, size_t oldLength, const char *new, size_t newLength) {
    uint8_t *file = NULL, *body = NULL;
    size_t size = 0, bodySize = 0;
    int dir = openDirectory(k->uid, false);
    int error = dir >= 0 ? readFile(dir, k->uid, KEYCHAIN_FILE, KC_MAX_BODY + KC_HEAD + KC_NONCE + KC_TAG, &file, &size) : ENOENT;
    CFMutableArrayRef items = NULL;
    OSStatus status = errSecAuthFailed;
    kc_open_t *kc = newOpen();

    if (dir >= 0)
        close(dir);
    if (error == ENOENT)
        status = errSecSuccess;     /* none yet: made with the new one */
    else if (error != 0 || kc == NULL)
        status = errSecIO;
    else if (old != NULL && kc_unlock(kc, k->uid, file, size, old, oldLength) == KC_OK) {
        status = errSecIO;
        if (kc_unseal(kc, file, size, &body, &bodySize) == KC_OK && (items = arrayFromBytes(body, bodySize)) != NULL &&
            kc_set_password(kc, new, newLength, KC_ITERATIONS) == KC_OK && save(k, kc, items)) {
            status = errSecSuccess;
            if (k->kc != NULL)
                *k->kc = *kc;
        }
    }
    if (items != NULL)
        CFRelease(items);
    kc_clear(body, bodySize);
    free(body);
    free(file);
    if (kc != NULL)
        freeOpen(kc);
    return status;
}

/* The login's password, changed where the old one was not known (by an
   administrator, or passwd(1)), does not open the keychain: it is kept
   until the end of the session, and once the user gives the old one the
   keychain follows it. */
static OSStatus loginPassword(keychain_t *k, const char *password, size_t length) {
    OSStatus status = unlockKeychain(k, password, length, true);

    if (status == errSecAuthFailed) {
        forgetLogin(k);
        if ((k->login = strdup(password)) != NULL)
            mlock(k->login, length + 1);
    }
    return status;
}

static OSStatus userPassword(keychain_t *k, const char *password, size_t length) {
    OSStatus status = unlockKeychain(k, password, length, false);

    if (status == errSecSuccess && k->login != NULL) {
        if (changePassword(k, password, length, k->login, strlen(k->login)) == errSecSuccess)
            os_log(OS_LOG_DEFAULT, "keychaind: user %d's keychain follows the login password again", k->uid);
        forgetLogin(k);
    }
    return status;
}

/* ---- Who asks -------------------------------------------------------------- */

typedef struct {
    audit_token_t token;
    SecCodeRef code;            /* its running code, valid; NULL when it is not */
    CFMutableDictionaryRef seen;    /* requirement -> whether it satisfies it */
} caller_t;

static void identify(caller_t *c) {
    CFDataRef data = CFDataCreate(NULL, (const UInt8 *)&c->token, sizeof(c->token));
    const void *key = kSecGuestAttributeAudit, *value = data;
    CFDictionaryRef attributes = CFDictionaryCreate(NULL, &key, &value, 1, &kCFTypeDictionaryKeyCallBacks,
                                                    &kCFTypeDictionaryValueCallBacks);

    if (SecCodeCopyGuestWithAttributes(NULL, attributes, kSecCSDefaultFlags, &c->code) != errSecSuccess)
        c->code = NULL;
    else if (SecCodeCheckValidity(c->code, kSecCSDefaultFlags, NULL) != errSecSuccess) {
        CFRelease(c->code);
        c->code = NULL;
    }
    CFRelease(attributes);
    CFRelease(data);
    c->seen = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
}

/* The designated requirement, as text, of code valid by itself. */
static CFStringRef copyRequirement(SecStaticCodeRef code) {
    SecRequirementRef requirement = NULL;
    CFStringRef text = NULL;

    if (code != NULL && SecCodeCopyDesignatedRequirement(code, kSecCSDefaultFlags, &requirement) == errSecSuccess &&
        SecRequirementCopyString(requirement, kSecCSDefaultFlags, &text) != errSecSuccess)
        text = NULL;
    if (requirement != NULL)
        CFRelease(requirement);
    return text;
}

static bool satisfies(caller_t *c, CFTypeRef text) {
    CFTypeRef known;
    SecRequirementRef requirement = NULL;
    bool ok;

    if (c->code == NULL || text == NULL || CFGetTypeID(text) != CFStringGetTypeID())
        return false;
    if ((known = CFDictionaryGetValue(c->seen, text)) != NULL)
        return CFEqual(known, kCFBooleanTrue);
    ok = SecRequirementCreateWithString(text, kSecCSDefaultFlags, &requirement) == errSecSuccess && requirement != NULL &&
        SecCodeCheckValidity(c->code, kSecCSDefaultFlags, requirement) == errSecSuccess;
    if (requirement != NULL)
        CFRelease(requirement);
    CFDictionarySetValue(c->seen, text, ok ? kCFBooleanTrue : kCFBooleanFalse);
    return ok;
}

static bool isTrue(CFDictionaryRef item, CFStringRef key) {
    CFTypeRef v = CFDictionaryGetValue(item, key);
    return v != NULL && CFEqual(v, kCFBooleanTrue);
}

/* Whether the caller may change or delete the item; to read its secret,
   being let by its access is enough. */
static bool owns(caller_t *c, CFDictionaryRef item) {
    CFTypeRef owners = CFDictionaryGetValue(item, kItemOwnersKey);

    if (c->code == NULL)
        return false;
    if (isTrue(item, kItemUnclaimedKey))
        return true;
    if (owners != NULL && CFGetTypeID(owners) == CFArrayGetTypeID())
        for (CFIndex i = 0; i < CFArrayGetCount(owners); i++)
            if (satisfies(c, CFArrayGetValueAtIndex(owners, i)))
                return true;
    return false;
}

static bool mayRead(caller_t *c, CFDictionaryRef item) {
    return owns(c, item) || (c->code != NULL && isTrue(item, kItemAnyoneKey));
}

/* The caller, and the applications the item's access names, as it is now
   on the disk: a path alone is no identity. False when the caller has none. */
static bool setOwners(caller_t *c, CFMutableDictionaryRef item) {
    CFTypeRef acls = CFDictionaryGetValue(item, kItemACLKey);
    CFMutableArrayRef owners;
    CFStringRef text = copyRequirement((SecStaticCodeRef)c->code);

    CFDictionaryRemoveValue(item, kItemAnyoneKey);
    CFDictionaryRemoveValue(item, kItemUnclaimedKey);
    if (text == NULL)
        return false;
    owners = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    CFArrayAppendValue(owners, text);
    CFRelease(text);
    if (acls != NULL && CFGetTypeID(acls) == CFArrayGetTypeID())
        for (CFIndex i = 0; i < CFArrayGetCount(acls); i++) {
            CFTypeRef entry = CFArrayGetValueAtIndex(acls, i), authorizations, paths;
            CFRange all;

            if (CFGetTypeID(entry) != CFDictionaryGetTypeID() ||
                (authorizations = CFDictionaryGetValue(entry, CFSTR("authorizations"))) == NULL ||
                CFGetTypeID(authorizations) != CFArrayGetTypeID())
                continue;
            all = CFRangeMake(0, CFArrayGetCount(authorizations));
            if (!CFArrayContainsValue(authorizations, all, kSecACLAuthorizationAny) &&
                !CFArrayContainsValue(authorizations, all, kSecACLAuthorizationDecrypt))
                continue;
            if ((paths = CFDictionaryGetValue(entry, CFSTR("applications"))) == NULL) {
                CFDictionarySetValue(item, kItemAnyoneKey, kCFBooleanTrue);
                continue;
            }
            for (CFIndex j = 0; CFGetTypeID(paths) == CFArrayGetTypeID() && j < CFArrayGetCount(paths); j++) {
                CFTypeRef path = CFArrayGetValueAtIndex(paths, j);
                SecStaticCodeRef code = NULL;
                CFURLRef url = CFGetTypeID(path) == CFStringGetTypeID() ?
                    CFURLCreateWithFileSystemPath(NULL, path, kCFURLPOSIXPathStyle, false) : NULL;

                if (url != NULL && SecStaticCodeCreateWithPath(url, kSecCSDefaultFlags, &code) == errSecSuccess &&
                    SecStaticCodeCheckValidity(code, kSecCSDefaultFlags, NULL) == errSecSuccess &&
                    (text = copyRequirement(code)) != NULL) {
                    CFArrayAppendValue(owners, text);
                    CFRelease(text);
                }
                if (code != NULL)
                    CFRelease(code);
                if (url != NULL)
                    CFRelease(url);
            }
        }
    CFDictionarySetValue(item, kItemOwnersKey, owners);
    CFRelease(owners);
    return true;
}

/* ---- The requests ----------------------------------------------------------- */

static CFIndex indexOf(CFArrayRef items, xpc_object_t request) {
    const char *id = xpc_dictionary_get_string(request, "id");
    CFStringRef want = id != NULL ? CFStringCreateWithCString(NULL, id, kCFStringEncodingUTF8) : NULL;
    CFIndex found = -1;

    for (CFIndex i = 0; want != NULL && found < 0 && i < CFArrayGetCount(items); i++)
        if (CFEqual(CFDictionaryGetValue(CFArrayGetValueAtIndex(items, i), kItemIDKey), want))
            found = i;
    if (want != NULL)
        CFRelease(want);
    return found;
}

static CFMutableDictionaryRef copyRequestItem(xpc_object_t request) {
    size_t size = 0;
    const void *bytes = xpc_dictionary_get_data(request, "item", &size);
    CFDataRef data;
    CFPropertyListRef plist;

    if (bytes == NULL || size == 0 || size > MAX_ITEM)
        return NULL;
    data = CFDataCreateWithBytesNoCopy(NULL, bytes, (CFIndex)size, kCFAllocatorNull);
    plist = CFPropertyListCreateWithData(NULL, data, kCFPropertyListMutableContainers, NULL, NULL);
    CFRelease(data);
    if (plist != NULL && (CFGetTypeID(plist) != CFDictionaryGetTypeID() || CFDictionaryGetValue(plist, kItemClassKey) == NULL ||
                          CFGetTypeID(CFDictionaryGetValue(plist, kItemClassKey)) != CFStringGetTypeID())) {
        CFRelease(plist);
        return NULL;
    }
    if (plist != NULL) {
        CFMutableDictionaryRef item = (CFMutableDictionaryRef)plist;
        CFDictionaryRemoveValue(item, kItemOwnersKey);
        CFDictionaryRemoveValue(item, kItemAnyoneKey);
        CFDictionaryRemoveValue(item, kItemUnclaimedKey);
        CFDictionaryRemoveValue(item, kItemAllowedKey);
    }
    return (CFMutableDictionaryRef)plist;
}

static OSStatus answerWith(xpc_object_t reply, const char *key, CFPropertyListRef plist) {
    CFDataRef data = CFPropertyListCreateData(NULL, plist, kCFPropertyListBinaryFormat_v1_0, 0, NULL);

    if (data == NULL)
        return errSecAllocate;
    xpc_dictionary_set_data(reply, key, CFDataGetBytePtr(data), (size_t)CFDataGetLength(data));
    CFRelease(data);
    return errSecSuccess;
}

/* A copy to send: none of the service's own keys, and with its secret or
   without. A certificate, and a public key, are no secret. */
static CFMutableDictionaryRef copyForCaller(caller_t *c, CFDictionaryRef item, bool secret) {
    CFMutableDictionaryRef copy = CFDictionaryCreateMutableCopy(NULL, 0, item);
    CFTypeRef cls = CFDictionaryGetValue(item, kItemClassKey), kind = CFDictionaryGetValue(item, CFSTR("kcls"));
    bool open = CFEqual(cls, CFSTR("cert")) || (CFEqual(cls, CFSTR("keys")) && kind != NULL && CFEqual(kind, kSecAttrKeyClassPublic));

    if (!secret && !open)
        CFDictionaryRemoveValue(copy, kItemDataKey);
    CFDictionaryRemoveValue(copy, kItemOwnersKey);
    CFDictionaryRemoveValue(copy, kItemAnyoneKey);
    CFDictionaryRemoveValue(copy, kItemUnclaimedKey);
    CFDictionarySetValue(copy, kItemAllowedKey, mayRead(c, item) ? kCFBooleanTrue : kCFBooleanFalse);
    return copy;
}

/* Kept only once they are in the file. */
static OSStatus commit(keychain_t *k, CFMutableArrayRef items) {
    if (!save(k, k->kc, items))
        return errSecIO;
    CFRelease(k->items);
    k->items = (CFMutableArrayRef)CFRetain(items);
    return errSecSuccess;
}

static OSStatus answerItems(keychain_t *k, caller_t *c, const char *op, xpc_object_t request, xpc_object_t reply) {
    CFMutableArrayRef items;
    CFMutableDictionaryRef item = NULL;
    CFDictionaryRef kept;
    OSStatus status = errSecSuccess;
    CFIndex at;

    if (strcmp(op, "list") == 0) {
        items = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
        for (CFIndex i = 0; i < CFArrayGetCount(k->items); i++) {
            item = copyForCaller(c, CFArrayGetValueAtIndex(k->items, i), false);
            CFArrayAppendValue(items, item);
            CFRelease(item);
        }
        status = answerWith(reply, "items", items);
        CFRelease(items);
        return status;
    }
    items = CFArrayCreateMutableCopy(NULL, 0, k->items);
    if (strcmp(op, "add") == 0) {
        if ((item = copyRequestItem(request)) == NULL || CFDictionaryGetValue(item, kItemIDKey) == NULL ||
            CFGetTypeID(CFDictionaryGetValue(item, kItemIDKey)) != CFStringGetTypeID())
            status = errSecParam;
        for (CFIndex i = 0; status == errSecSuccess && i < CFArrayGetCount(items); i++)
            if (_KeychainSameIdentity(CFArrayGetValueAtIndex(items, i), item) ||
                CFEqual(CFDictionaryGetValue(CFArrayGetValueAtIndex(items, i), kItemIDKey), CFDictionaryGetValue(item, kItemIDKey)))
                status = errSecDuplicateItem;
        if (status == errSecSuccess && !setOwners(c, item)) {
            /* Without a signature nobody could tell it from another. */
            os_log_error(OS_LOG_DEFAULT, "keychaind: process %d has no valid signature: it cannot keep an item",
                         audit_token_to_pid(c->token));
            status = errSecAuthFailed;
        }
        if (status == errSecSuccess) {
            CFArrayAppendValue(items, item);
            status = commit(k, items);
        }
    } else if ((at = indexOf(items, request)) < 0)
        status = errSecItemNotFound;
    else if (kept = CFArrayGetValueAtIndex(items, at), !(strcmp(op, "item") == 0 ? mayRead(c, kept) : owns(c, kept)))
        status = errSecAuthFailed;
    else if (strcmp(op, "item") == 0) {
        if (_SecAccessControlPropertyListNeedsUser(CFDictionaryGetValue(kept, kItemAccessKey)))
            status = errSecInteractionRequired;
        else if (isTrue(kept, kItemUnclaimedKey)) {
            /* From before the service: it is this application's now. */
            CFMutableDictionaryRef claimed = CFDictionaryCreateMutableCopy(NULL, 0, kept);
            if (!setOwners(c, claimed))
                status = errSecAuthFailed;
            else {
                CFArraySetValueAtIndex(items, at, claimed);
                status = commit(k, items);
            }
            CFRelease(claimed);
        }
        if (status == errSecSuccess) {
            CFMutableDictionaryRef copy = copyForCaller(c, CFArrayGetValueAtIndex(k->items, at), true);
            status = answerWith(reply, "item", copy);
            CFRelease(copy);
        }
    } else if (strcmp(op, "update") == 0) {
        const CFStringRef fixed[] = { kItemIDKey, kItemClassKey, kItemAccessKey, kItemACLKey, kItemOwnersKey, kItemAnyoneKey };

        if ((item = copyRequestItem(request)) == NULL)
            status = errSecParam;
        else if (_SecAccessControlPropertyListNeedsUser(CFDictionaryGetValue(kept, kItemAccessKey)))
            status = errSecInteractionRequired;
        else {
            for (size_t i = 0; i < sizeof(fixed) / sizeof(*fixed); i++)
                if (CFDictionaryGetValue(kept, fixed[i]) != NULL)
                    CFDictionarySetValue(item, fixed[i], CFDictionaryGetValue(kept, fixed[i]));
                else
                    CFDictionaryRemoveValue(item, fixed[i]);
            if (CFDictionaryGetValue(item, kItemDataKey) == NULL && CFDictionaryGetValue(kept, kItemDataKey) != NULL)
                CFDictionarySetValue(item, kItemDataKey, CFDictionaryGetValue(kept, kItemDataKey));
            if (isTrue(kept, kItemUnclaimedKey) && !setOwners(c, item))
                status = errSecAuthFailed;
            else {
                CFArraySetValueAtIndex(items, at, item);
                status = commit(k, items);
            }
        }
    } else if (strcmp(op, "delete") == 0) {
        CFArrayRemoveValueAtIndex(items, at);
        status = commit(k, items);
    } else
        status = errSecUnimplemented;
    if (item != NULL)
        CFRelease(item);
    CFRelease(items);
    return status;
}

/* A password of the message, as a C string in it; NULL without one. */
static const char *passwordOf(xpc_object_t request, const char *key, size_t *length) {
    const char *p = xpc_dictionary_get_string(request, key);
    *length = p != NULL ? strlen(p) : 0;
    return *length <= 4096 ? p : NULL;
}

static OSStatus answer(xpc_object_t request, xpc_object_t reply) {
    const char *op = xpc_dictionary_get_string(request, "op"), *password, *old;
    caller_t c;
    keychain_t *k;
    uid_t uid;
    size_t length, oldLength;
    OSStatus status;

    memset(&c, 0, sizeof(c));
    memset(&c.token, 0xff, sizeof(c.token));
    xpc_dictionary_get_audit_token(request, &c.token);
    uid = audit_token_to_euid(c.token);
    if (op == NULL || uid == (uid_t)-1)
        return errSecParam;
    if (strcmp(op, "login") == 0 || strcmp(op, "logout") == 0 || strcmp(op, "password") == 0) {
        uint64_t whose = xpc_dictionary_get_uint64(request, "uid");
        if (uid != 0)
            return errSecAuthFailed;
        if (xpc_dictionary_get_value(request, "uid") == NULL || whose >= UINT32_MAX || (k = keychainFor((uid_t)whose)) == NULL)
            return errSecParam;
        if (strcmp(op, "logout") == 0) {
            lockKeychain(k);
            return errSecSuccess;
        }
        if ((password = passwordOf(request, op[0] == 'l' ? "password" : "new", &length)) == NULL)
            return errSecParam;
        if (strcmp(op, "login") == 0)
            status = loginPassword(k, password, length);
        else {
            old = passwordOf(request, "old", &oldLength);
            status = changePassword(k, old, oldLength, password, length);
            kc_clear((void *)old, old != NULL ? oldLength : 0);
        }
        kc_clear((void *)password, length);
        return status;
    }
    if ((k = keychainFor(uid)) == NULL)
        return errSecAllocate;
    if (strcmp(op, "state") == 0) {
        int state = KEYCHAIN_UNLOCKED;
        if (k->kc == NULL) {
            int dir = openDirectory(uid, false);
            struct stat st;
            state = dir >= 0 && fstatat(dir, KEYCHAIN_FILE, &st, AT_SYMLINK_NOFOLLOW) == 0 ? KEYCHAIN_LOCKED : KEYCHAIN_NONE;
            if (dir >= 0)
                close(dir);
        }
        xpc_dictionary_set_int64(reply, "state", state);
        return errSecSuccess;
    }
    if (strcmp(op, "lock") == 0) {
        lockKeychain(k);
        return errSecSuccess;
    }
    if (strcmp(op, "unlock") == 0) {
        if ((password = passwordOf(request, "password", &length)) == NULL)
            return errSecParam;
        status = userPassword(k, password, length);
        kc_clear((void *)password, length);
        return status;
    }
    if (k->kc == NULL)
        return errSecInteractionNotAllowed;
    identify(&c);
    status = answerItems(k, &c, op, request, reply);
    if (c.code != NULL)
        CFRelease(c.code);
    CFRelease(c.seen);
    return status;
}

int main(void) {
    struct rlimit none = { 0, 0 };
    mach_port_t port = MACH_PORT_NULL;
    kern_return_t kr;

    /* No core file with keys and secrets in it; nobody's groups but root's. */
    setrlimit(RLIMIT_CORE, &none);
    umask(077);
    setgroups(0, NULL);
    kr = bootstrap_check_in(bootstrap_port, KEYCHAIND_SERVICE, &port);
    if (kr != KERN_SUCCESS) {
        fprintf(stderr, "keychaind: no %s service (0x%x)\n", KEYCHAIND_SERVICE, kr);
        return 1;
    }
    for (;;) {
        xpc_object_t request = NULL, reply;
        mach_port_t replyPort = MACH_PORT_NULL;
        uint64_t id = 0;

        if (xpc_pipe_receive_request(port, &request, &replyPort, &id) != 0)
            continue;
        reply = xpc_dictionary_create(NULL, NULL, 0);
        xpc_dictionary_set_int64(reply, "status", answer(request, reply));
        xpc_pipe_send_reply(reply, replyPort, id);
        xpc_release(reply);
        xpc_release(request);
    }
}
