/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Access to keychain items (SecAccess.h): an access is a list of access
 * control lists (ACLs); each ACL has the authorizations it grants, the
 * applications trusted for them (none listed: any application), a
 * description and a prompt selector. Written on 19 Dec 2026 (group
 * cr/vscodium-libs) from the public documentation. The authorization
 * strings, and the ACLs SecAccessCreate makes (an owner ACL that may
 * change the access, one that lets any application encrypt, and one that
 * lets the trusted applications decrypt, sign, MAC, derive and export),
 * are those of the tree's APSL Security
 * (OSX/libsecurity_keychain/lib/SecAccess.cpp and Access.cpp).
 *
 * An item added with kSecAttrAccess keeps its access (Keychain.c). Its
 * secret is given only to an application one of its decrypt ACLs trusts;
 * any other would have to be allowed by the user, and Minkar cannot ask
 * the user yet, so it is refused as an item that needs the user is
 * (errSecAuthFailed, or errSecInteractionNotAllowed with
 * kSecUseAuthenticationUIFail). The check is made in the calling process,
 * which owns the keychain file: it keeps an application from reading
 * another's secret through this API, not a process that reads the file.
 */

#include "Security.h"
#include "SecInternal.h"
#include "SecAccess.h"
#include <mach-o/dyld.h>
#include <sys/param.h>
#include <sys/stat.h>
#include <limits.h>

const CFStringRef kSecACLAuthorizationAny = CFSTR("ACLAuthorizationAny");
const CFStringRef kSecACLAuthorizationDecrypt = CFSTR("ACLAuthorizationDecrypt");
const CFStringRef kSecACLAuthorizationChangeACL = CFSTR("ACLAuthorizationChangeACL");
const CFStringRef kSecACLAuthorizationChangeOwner = CFSTR("ACLAuthorizationChangeOwner");

/* The other authorizations of the standard access, with the same strings. */
#define kAuthorizationEncrypt		CFSTR("ACLAuthorizationEncrypt")
#define kAuthorizationSign		CFSTR("ACLAuthorizationSign")
#define kAuthorizationMAC		CFSTR("ACLAuthorizationMAC")
#define kAuthorizationDerive		CFSTR("ACLAuthorizationDerive")
#define kAuthorizationExportClear	CFSTR("ACLAuthorizationExportClear")
#define kAuthorizationExportWrapped	CFSTR("ACLAuthorizationExportWrapped")

/* An access's property list, as items keep it. */
#define kPlistAuthorizations	CFSTR("authorizations")
#define kPlistApplications	CFSTR("applications")
#define kPlistDescription	CFSTR("description")
#define kPlistPrompt		CFSTR("prompt")

/* ---- Trusted applications ---- */

struct __SecTrustedApplication {
    CFRuntimeBase base;
    CFStringRef path;
};

static void applicationFinalize(CFTypeRef cf) {
    struct __SecTrustedApplication *a = (struct __SecTrustedApplication *)cf;
    if (a->path != NULL) CFRelease(a->path);
}

SEC_TYPE(SecTrustedApplication, "SecTrustedApplication", applicationFinalize)

/* An application by its bundle, a tool by its file: the executable of a
   bundle (X.app/Contents/MacOS/X) stands for its bundle. */
static CFStringRef copyApplicationPath(const char *path) {
    char real[PATH_MAX];
    char *contents;

    if (realpath(path, real) == NULL)
        return NULL;
    if ((contents = strstr(real, ".app/Contents/MacOS/")) != NULL)
        contents[4] = '\0';
    return CFStringCreateWithFileSystemRepresentation(NULL, real);
}

/* The calling application's path. */
static CFStringRef copyCallerPath(void) {
    char path[PATH_MAX];
    uint32_t size = sizeof(path);

    if (_NSGetExecutablePath(path, &size) != 0)
        return NULL;
    return copyApplicationPath(path);
}

OSStatus SecTrustedApplicationCreateFromPath(const char *path, SecTrustedApplicationRef *app) {
    struct __SecTrustedApplication *a;
    struct stat st;
    CFStringRef resolved;

    if (app == NULL)
        return errSecParam;
    *app = NULL;
    if (path != NULL && stat(path, &st) != 0)
        return errSecItemNotFound;
    resolved = path != NULL ? copyApplicationPath(path) : copyCallerPath();
    if (resolved == NULL)
        return errSecItemNotFound;
    a = _SecCreateInstance(SecTrustedApplicationGetTypeID(), sizeof(struct __SecTrustedApplication));
    if (a == NULL) {
        CFRelease(resolved);
        return errSecAllocate;
    }
    a->path = resolved;
    *app = a;
    return errSecSuccess;
}

/* ---- ACLs ---- */

struct __SecACL {
    CFRuntimeBase base;
    CFMutableArrayRef authorizations;
    CFArrayRef applications;    /* of SecTrustedApplicationRef; NULL: any */
    CFStringRef description;
    SecKeychainPromptSelector prompt;
};

static void aclFinalize(CFTypeRef cf) {
    struct __SecACL *acl = (struct __SecACL *)cf;
    if (acl->authorizations != NULL) CFRelease(acl->authorizations);
    if (acl->applications != NULL) CFRelease(acl->applications);
    if (acl->description != NULL) CFRelease(acl->description);
}

SEC_TYPE(SecACL, "SecACL", aclFinalize)

static struct __SecACL *createACL(CFStringRef description, const CFStringRef *authorizations, size_t count,
                                  CFArrayRef applications) {
    struct __SecACL *acl = _SecCreateInstance(SecACLGetTypeID(), sizeof(struct __SecACL));
    if (acl == NULL)
        return NULL;
    acl->authorizations = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    for (size_t i = 0; i < count; i++)
        CFArrayAppendValue(acl->authorizations, authorizations[i]);
    acl->applications = applications != NULL ? CFArrayCreateCopy(NULL, applications) : NULL;
    acl->description = description != NULL ? CFRetain(description) : CFSTR("");
    acl->prompt = 0;
    return acl;
}

static Boolean allApplications(CFArrayRef list) {
    for (CFIndex i = 0, n = CFArrayGetCount(list); i < n; i++) {
        CFTypeRef app = CFArrayGetValueAtIndex(list, i);
        if (app == NULL || CFGetTypeID(app) != SecTrustedApplicationGetTypeID())
            return false;
    }
    return true;
}

OSStatus SecACLCopyContents(SecACLRef aclRef, CFArrayRef *applicationList, CFStringRef *description,
                            SecKeychainPromptSelector *promptSelector) {
    struct __SecACL *acl = (struct __SecACL *)aclRef;

    if (acl == NULL || CFGetTypeID(acl) != SecACLGetTypeID())
        return errSecParam;
    if (applicationList != NULL)
        *applicationList = acl->applications != NULL ? CFRetain(acl->applications) : NULL;
    if (description != NULL)
        *description = CFRetain(acl->description);
    if (promptSelector != NULL)
        *promptSelector = acl->prompt;
    return errSecSuccess;
}

/* applicationList NULL: any application; empty: none without the user. */
OSStatus SecACLSetContents(SecACLRef aclRef, CFArrayRef applicationList, CFStringRef description,
                           SecKeychainPromptSelector promptSelector) {
    struct __SecACL *acl = (struct __SecACL *)aclRef;

    if (acl == NULL || CFGetTypeID(acl) != SecACLGetTypeID() || description == NULL ||
        (applicationList != NULL && !allApplications(applicationList)))
        return errSecParam;
    if (acl->applications != NULL)
        CFRelease(acl->applications);
    acl->applications = applicationList != NULL ? CFArrayCreateCopy(NULL, applicationList) : NULL;
    CFRelease(acl->description);
    acl->description = CFStringCreateCopy(NULL, description);
    acl->prompt = promptSelector;
    return errSecSuccess;
}

/* ---- Accesses ---- */

struct __SecAccess {
    CFRuntimeBase base;
    CFMutableArrayRef acls;
};

static void accessFinalize(CFTypeRef cf) {
    struct __SecAccess *a = (struct __SecAccess *)cf;
    if (a->acls != NULL) CFRelease(a->acls);
}

SEC_TYPE(SecAccess, "SecAccess", accessFinalize)

static struct __SecAccess *createAccess(void) {
    struct __SecAccess *a = _SecCreateInstance(SecAccessGetTypeID(), sizeof(struct __SecAccess));
    if (a != NULL)
        a->acls = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    return a;
}

static void addACL(struct __SecAccess *access, struct __SecACL *acl) {
    if (acl != NULL) {
        CFArrayAppendValue(access->acls, acl);
        CFRelease(acl);
    }
}

OSStatus SecAccessCreate(CFStringRef descriptor, CFArrayRef trustedlist, SecAccessRef *accessRef) {
    static const CFStringRef owner[] = { CFSTR("ACLAuthorizationChangeACL") };
    static const CFStringRef unlimited[] = { kAuthorizationEncrypt };
    static const CFStringRef limited[] = { CFSTR("ACLAuthorizationDecrypt"), kAuthorizationSign, kAuthorizationMAC,
                                           kAuthorizationDerive, kAuthorizationExportClear, kAuthorizationExportWrapped };
    struct __SecAccess *access;
    CFArrayRef trusted = trustedlist;
    SecTrustedApplicationRef self = NULL;
    OSStatus status;

    if (accessRef == NULL)
        return errSecParam;
    *accessRef = NULL;
    if (descriptor == NULL || CFGetTypeID(descriptor) != CFStringGetTypeID() ||
        (trustedlist != NULL && !allApplications(trustedlist)))
        return errSecParam;
    /* No list: the caller only. */
    if (trusted == NULL) {
        if ((status = SecTrustedApplicationCreateFromPath(NULL, &self)) != errSecSuccess)
            return status;
        trusted = CFArrayCreate(NULL, (const void **)&self, 1, &kCFTypeArrayCallBacks);
        CFRelease(self);
    }
    if ((access = createAccess()) == NULL) {
        if (trusted != trustedlist)
            CFRelease(trusted);
        return errSecAllocate;
    }
    addACL(access, createACL(descriptor, owner, 1, trusted));
    addACL(access, createACL(descriptor, unlimited, 1, NULL));
    addACL(access, createACL(descriptor, limited, sizeof(limited) / sizeof(*limited), trusted));
    if (trusted != trustedlist)
        CFRelease(trusted);
    *accessRef = access;
    return errSecSuccess;
}

static Boolean grants(CFArrayRef authorizations, CFTypeRef tag) {
    CFRange all = CFRangeMake(0, CFArrayGetCount(authorizations));
    return CFArrayContainsValue(authorizations, all, kSecACLAuthorizationAny) ||
           CFArrayContainsValue(authorizations, all, tag);
}

/* The ACLs that grant authorizationTag (or any authorization); NULL for
   a bad argument. The ACLs are the access's own: changing one changes it. */
CFArrayRef SecAccessCopyMatchingACLList(SecAccessRef accessRef, CFTypeRef authorizationTag) {
    struct __SecAccess *access = (struct __SecAccess *)accessRef;
    CFMutableArrayRef found;

    if (access == NULL || CFGetTypeID(access) != SecAccessGetTypeID() || authorizationTag == NULL ||
        CFGetTypeID(authorizationTag) != CFStringGetTypeID())
        return NULL;
    found = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    for (CFIndex i = 0, n = CFArrayGetCount(access->acls); i < n; i++) {
        struct __SecACL *acl = (struct __SecACL *)CFArrayGetValueAtIndex(access->acls, i);
        if (grants(acl->authorizations, authorizationTag))
            CFArrayAppendValue(found, acl);
    }
    return found;
}

/* ---- Accesses kept with items (Keychain.c) ---- */

Boolean _SecIsAccess(CFTypeRef value) {
    return value != NULL && CFGetTypeID(value) == SecAccessGetTypeID();
}

CFArrayRef _SecAccessCopyPropertyList(SecAccessRef accessRef) {
    struct __SecAccess *access = (struct __SecAccess *)accessRef;
    CFMutableArrayRef plist = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);

    for (CFIndex i = 0, n = CFArrayGetCount(access->acls); i < n; i++) {
        struct __SecACL *acl = (struct __SecACL *)CFArrayGetValueAtIndex(access->acls, i);
        CFMutableDictionaryRef entry = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                                 &kCFTypeDictionaryValueCallBacks);
        int prompt = acl->prompt;
        CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &prompt);

        CFDictionarySetValue(entry, kPlistAuthorizations, acl->authorizations);
        CFDictionarySetValue(entry, kPlistDescription, acl->description);
        CFDictionarySetValue(entry, kPlistPrompt, number);
        CFRelease(number);
        if (acl->applications != NULL) {
            CFMutableArrayRef paths = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
            for (CFIndex j = 0, m = CFArrayGetCount(acl->applications); j < m; j++)
                CFArrayAppendValue(paths,
                    ((struct __SecTrustedApplication *)CFArrayGetValueAtIndex(acl->applications, j))->path);
            CFDictionarySetValue(entry, kPlistApplications, paths);
            CFRelease(paths);
        }
        CFArrayAppendValue(plist, entry);
        CFRelease(entry);
    }
    return plist;
}

/* Whether an item's access (as kept) lets the caller have its secret:
   an ACL that grants decrypting trusts any application or the caller.
   No access kept: the item has no ACLs to keep anyone out. */
Boolean _SecAccessPropertyListTrustsCaller(CFTypeRef plist) {
    CFStringRef caller;
    Boolean trusted = false;

    if (plist == NULL)
        return true;
    if (CFGetTypeID(plist) != CFArrayGetTypeID())
        return false;
    caller = copyCallerPath();
    for (CFIndex i = 0, n = CFArrayGetCount(plist); i < n && !trusted; i++) {
        CFDictionaryRef entry = CFArrayGetValueAtIndex(plist, i);
        CFArrayRef authorizations, paths;

        if (CFGetTypeID(entry) != CFDictionaryGetTypeID() ||
            (authorizations = CFDictionaryGetValue(entry, kPlistAuthorizations)) == NULL ||
            CFGetTypeID(authorizations) != CFArrayGetTypeID() ||
            !grants(authorizations, kSecACLAuthorizationDecrypt))
            continue;
        paths = CFDictionaryGetValue(entry, kPlistApplications);
        if (paths == NULL)
            trusted = true;
        else if (caller != NULL && CFGetTypeID(paths) == CFArrayGetTypeID())
            trusted = CFArrayContainsValue(paths, CFRangeMake(0, CFArrayGetCount(paths)), caller);
    }
    if (caller != NULL)
        CFRelease(caller);
    return trusted;
}
