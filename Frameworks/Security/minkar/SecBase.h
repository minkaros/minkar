/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Security's types and result codes.
 */

#ifndef _SECURITY_SECBASE_H_
#define _SECURITY_SECBASE_H_

#include <CoreFoundation/CoreFoundation.h>
#include <MacTypes.h>
#include <sys/types.h>
#include "SecBaseErrors.h"

#ifdef __cplusplus
extern "C" {
#endif

CF_IMPLICIT_BRIDGING_ENABLED

typedef struct CF_BRIDGED_TYPE(id) __SecKeychain *SecKeychainRef;
typedef struct CF_BRIDGED_TYPE(id) __SecKeychainItem *SecKeychainItemRef;
typedef struct CF_BRIDGED_TYPE(id) __SecKeychainSearch *SecKeychainSearchRef;
typedef struct CF_BRIDGED_TYPE(id) __SecCertificate *SecCertificateRef;
typedef struct CF_BRIDGED_TYPE(id) __SecKey *SecKeyRef;
typedef struct CF_BRIDGED_TYPE(id) __SecIdentity *SecIdentityRef;
typedef struct CF_BRIDGED_TYPE(id) __SecAccess *SecAccessRef;
typedef struct CF_BRIDGED_TYPE(id) __SecACL *SecACLRef;
typedef struct CF_BRIDGED_TYPE(id) __SecTrustedApplication *SecTrustedApplicationRef;
typedef struct CF_BRIDGED_TYPE(id) __SecPolicy *SecPolicyRef;
typedef struct CF_BRIDGED_TYPE(id) __SecTrust *SecTrustRef;

typedef OSType SecKeychainAttrType;
typedef FourCharCode SecItemClass;

typedef struct SecKeychainAttribute {
    SecKeychainAttrType tag;
    UInt32 length;
    void *data;
} SecKeychainAttribute;
typedef SecKeychainAttribute *SecKeychainAttributePtr;

typedef struct SecKeychainAttributeList {
    UInt32 count;
    SecKeychainAttribute *attr;
} SecKeychainAttributeList;

typedef struct SecKeychainAttributeInfo {
    UInt32 count;
    UInt32 *tag;
    UInt32 *format;
} SecKeychainAttributeInfo;


/* CDSA's types that the older calls take (group cr/cyberduck-skim-swift,
   19 Dec 2026), with the values of the tree's APSL 2.0 Security
   (OSX/libsecurity_cssm/lib/cssmtype.h). */
typedef int32_t CSSM_RETURN;
typedef uint32_t CSSM_KEYUSE;
enum {
    CSSM_KEYUSE_ANY = 0x80000000,
    CSSM_KEYUSE_ENCRYPT = 0x00000001,
    CSSM_KEYUSE_DECRYPT = 0x00000002,
    CSSM_KEYUSE_SIGN = 0x00000004,
    CSSM_KEYUSE_VERIFY = 0x00000008,
    CSSM_KEYUSE_SIGN_RECOVER = 0x00000010,
    CSSM_KEYUSE_VERIFY_RECOVER = 0x00000020,
    CSSM_KEYUSE_WRAP = 0x00000040,
    CSSM_KEYUSE_UNWRAP = 0x00000080,
    CSSM_KEYUSE_DERIVE = 0x00000100
};
typedef uint32_t CSSM_KEYATTR_FLAGS;
enum {
    CSSM_KEYATTR_RETURN_DEFAULT = 0x00000000,
    CSSM_KEYATTR_RETURN_DATA = 0x10000000,
    CSSM_KEYATTR_RETURN_REF = 0x20000000,
    CSSM_KEYATTR_RETURN_NONE = 0x40000000,
    CSSM_KEYATTR_PERMANENT = 0x00000001,
    CSSM_KEYATTR_PRIVATE = 0x00000002,
    CSSM_KEYATTR_MODIFIABLE = 0x00000004,
    CSSM_KEYATTR_SENSITIVE = 0x00000008,
    CSSM_KEYATTR_ALWAYS_SENSITIVE = 0x00000010,
    CSSM_KEYATTR_EXTRACTABLE = 0x00000020
};

/* Prints how (when given) and the error's message on the standard error,
   as perror(3) does (SecBase.c). Declared in the tree's APSL 2.0 Security,
   cssm/cssmapple.h. */
void cssmPerror(const char *how, CSSM_RETURN error);

/* A sentence for the result code. */
CFStringRef SecCopyErrorMessageString(OSStatus status, void *reserved);


CF_IMPLICIT_BRIDGING_DISABLED

#ifdef __cplusplus
}
#endif

#endif
