/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Access to a keychain item: an access holds access control lists (ACLs),
 * each a set of authorizations (what may be done), the applications
 * trusted to do it (none listed: any application), a description and a
 * prompt selector. Only what VSCodium uses is here. Written on 19 Dec 2026 (group cr/vscodium-libs) from
 * the public documentation; the authorization strings and the selector's
 * values are those of the tree's APSL Security
 * (OSX/libsecurity_keychain/lib/SecAccess.cpp, SecACL.h). See Access.c.
 */

#ifndef _SECURITY_SECACCESS_H_
#define _SECURITY_SECACCESS_H_

#include "SecBase.h"

#ifdef __cplusplus
extern "C" {
#endif

CF_IMPLICIT_BRIDGING_ENABLED

typedef CF_OPTIONS(uint16_t, SecKeychainPromptSelector) {
    kSecKeychainPromptRequirePassphase = 0x0001,
    kSecKeychainPromptUnsigned = 0x0010,
    kSecKeychainPromptUnsignedAct = 0x0020,
    kSecKeychainPromptInvalid = 0x0040,
    kSecKeychainPromptInvalidAct = 0x0080,
};

CF_EXPORT const CFStringRef kSecACLAuthorizationAny;
CF_EXPORT const CFStringRef kSecACLAuthorizationDecrypt;
CF_EXPORT const CFStringRef kSecACLAuthorizationChangeACL;
CF_EXPORT const CFStringRef kSecACLAuthorizationChangeOwner;

CFTypeID SecAccessGetTypeID(void);
CFTypeID SecACLGetTypeID(void);
CFTypeID SecTrustedApplicationGetTypeID(void);

/* An application or tool, by path; NULL is the caller itself. */
OSStatus SecTrustedApplicationCreateFromPath(const char *path, SecTrustedApplicationRef *app);

/* An access with an owner ACL (changing the access) and one ACL for
   everything else, which trusts trustedlist (NULL: the caller only). */
OSStatus SecAccessCreate(CFStringRef descriptor, CFArrayRef trustedlist, SecAccessRef *accessRef);
CFArrayRef SecAccessCopyMatchingACLList(SecAccessRef accessRef, CFTypeRef authorizationTag);

OSStatus SecACLCopyContents(SecACLRef acl, CFArrayRef *applicationList, CFStringRef *description,
                            SecKeychainPromptSelector *promptSelector);
OSStatus SecACLSetContents(SecACLRef acl, CFArrayRef applicationList, CFStringRef description,
                           SecKeychainPromptSelector promptSelector);

CF_IMPLICIT_BRIDGING_DISABLED

#ifdef __cplusplus
}
#endif

#endif
