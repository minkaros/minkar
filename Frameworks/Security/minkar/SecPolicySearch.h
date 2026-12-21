/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Searches for a policy by its object identifier (deprecated since 10.7,
 * as the SecPolicyCreate functions replace them). The declarations follow
 * the tree's APSL 2.0 Security
 * (OSX/libsecurity_keychain/lib/SecPolicySearch.h); Policy.c. Group
 * cr/cyberduck-skim-swift, 19 Dec 2026.
 */

#ifndef _SECURITY_SECPOLICYSEARCH_H_
#define _SECURITY_SECPOLICYSEARCH_H_

#include "SecBase.h"
#include "SecCertificate.h"
#include <AvailabilityMacros.h>

#ifdef __cplusplus
extern "C" {
#endif

CF_IMPLICIT_BRIDGING_ENABLED

/* An object identifier: its DER contents (X.690), without tag or length. */
#ifndef _SECURITY_CSSM_OID_DEFINED
#define _SECURITY_CSSM_OID_DEFINED
typedef CSSM_DATA CSSM_OID;
#endif

typedef struct CF_BRIDGED_TYPE(id) OpaquePolicySearchRef *SecPolicySearchRef;

CFTypeID SecPolicySearchGetTypeID(void) DEPRECATED_IN_MAC_OS_X_VERSION_10_7_AND_LATER;
/* The policies for certType (CSSM_CERT_X_509v3) named by policyOID; value
   is unused. */
OSStatus SecPolicySearchCreate(CSSM_CERT_TYPE certType, const CSSM_OID *policyOID, const CSSM_DATA *value,
                               SecPolicySearchRef CF_RETURNS_RETAINED *searchRef)
    DEPRECATED_IN_MAC_OS_X_VERSION_10_7_AND_LATER;
/* The next one; errSecPolicyNotFound when there are no more. */
OSStatus SecPolicySearchCopyNext(SecPolicySearchRef searchRef, SecPolicyRef CF_RETURNS_RETAINED *policyRef)
    DEPRECATED_IN_MAC_OS_X_VERSION_10_7_AND_LATER;

CF_IMPLICIT_BRIDGING_DISABLED

#ifdef __cplusplus
}
#endif

#endif
