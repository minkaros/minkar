/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Searches for identities (deprecated since 10.7, as SecItemCopyMatching
 * with kSecClassIdentity replaces them). The declarations follow the tree's
 * APSL 2.0 Security (OSX/libsecurity_keychain/lib/SecIdentitySearch.h);
 * Identity.c. Group cr/cyberduck-skim-swift, 19 Dec 2026.
 */

#ifndef _SECURITY_SECIDENTITYSEARCH_H_
#define _SECURITY_SECIDENTITYSEARCH_H_

#include "SecBase.h"
#include <AvailabilityMacros.h>

#ifdef __cplusplus
extern "C" {
#endif

CF_IMPLICIT_BRIDGING_ENABLED

typedef struct CF_BRIDGED_TYPE(id) OpaqueSecIdentitySearchRef *SecIdentitySearchRef;

CFTypeID SecIdentitySearchGetTypeID(void) DEPRECATED_IN_MAC_OS_X_VERSION_10_7_AND_LATER;
/* The identities of keychainOrArray (a keychain, an array of them, or NULL
   for the search list) whose key allows every use in keyUsage (0: all). */
OSStatus SecIdentitySearchCreate(CFTypeRef keychainOrArray, CSSM_KEYUSE keyUsage,
                                 SecIdentitySearchRef CF_RETURNS_RETAINED *searchRef)
    DEPRECATED_IN_MAC_OS_X_VERSION_10_7_AND_LATER;
/* The next one; errSecItemNotFound when there are no more. */
OSStatus SecIdentitySearchCopyNext(SecIdentitySearchRef searchRef, SecIdentityRef CF_RETURNS_RETAINED *identity)
    DEPRECATED_IN_MAC_OS_X_VERSION_10_7_AND_LATER;

CF_IMPLICIT_BRIDGING_DISABLED

#ifdef __cplusplus
}
#endif

#endif
