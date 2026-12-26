/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#ifndef _SECURITY_SECINTERNAL_H_
#define _SECURITY_SECINTERNAL_H_

#include <CoreFoundation/CoreFoundation.h>
#include <CoreFoundation/CFRuntime.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>

CFTypeID _SecRegisterClass(CFTypeID *storage, const char *name, void (*finalize)(CFTypeRef));
CFTypeID _SecRegisterClassWithEquality(CFTypeID *storage, const char *name, void (*finalize)(CFTypeRef),
                                       Boolean (*equal)(CFTypeRef, CFTypeRef), CFHashCode (*hash)(CFTypeRef));
void *_SecCreateInstance(CFTypeID type, size_t size);

/* A type registered on first use, with its GetTypeID function. */
#define SEC_TYPE(Name, label, finalizer) \
    static CFTypeID Name##TypeID; \
    static pthread_once_t Name##Once = PTHREAD_ONCE_INIT; \
    static void Name##Register(void) { _SecRegisterClass(&Name##TypeID, label, finalizer); } \
    CFTypeID Name##GetTypeID(void) { pthread_once(&Name##Once, Name##Register); return Name##TypeID; }

/* The same, for a type whose values are equal by their contents. */
#define SEC_TYPE_EQUAL(Name, label, finalizer, equal, hash) \
    static CFTypeID Name##TypeID; \
    static pthread_once_t Name##Once = PTHREAD_ONCE_INIT; \
    static void Name##Register(void) { _SecRegisterClassWithEquality(&Name##TypeID, label, finalizer, equal, hash); } \
    CFTypeID Name##GetTypeID(void) { pthread_once(&Name##Once, Name##Register); return Name##TypeID; }

/* Access control objects, kept by the keychain (SecAccessControl.c). */
Boolean _SecIsAccessibleValue(CFTypeRef value);
CFDictionaryRef _SecAccessControlCopyPropertyList(struct __SecAccessControl *access);
CFStringRef _SecAccessControlGetProtection(struct __SecAccessControl *access);
struct __SecAccessControl *_SecAccessControlCreateFromPropertyList(CFTypeRef plist);
Boolean _SecAccessControlPropertyListNeedsUser(CFTypeRef plist);
int _SecAccessControlPropertyListUserNeed(CFTypeRef plist);
Boolean _SecAccessControlPropertyListNeedsApplicationPassword(CFTypeRef plist);
Boolean _SecIsAccess(CFTypeRef value);
CFArrayRef _SecAccessCopyPropertyList(SecAccessRef access);

/* libcrypto, loaded when first needed (it is built after the frameworks). */
typedef struct evp_pkey_st EVP_PKEY;
EVP_PKEY *_SecKeyGetPKey(SecKeyRef key);
SecKeyRef _SecKeyCreateWithPKey(EVP_PKEY *pkey, Boolean isPrivate);
int _SecCryptoVerify(EVP_PKEY *pkey, const char *digestName, const uint8_t *data, size_t length, Boolean isDigest,
                     const uint8_t *signature, size_t signatureLength);
Boolean _SecCryptoAvailable(void);
SecIdentityRef _SecIdentityCreate(SecCertificateRef certificate, SecKeyRef privateKey);
/* The SHA-1 of a certificate's public key: its keychain item's public key
   hash and its private key's application label (Identity.c). */
CFDataRef _SecCertificateCopyPublicKeyHash(SecCertificateRef certificate);
/* A certificate's libcrypto X509 (owned by the certificate). */
void *_SecCertificateGetX509(SecCertificateRef certificate);
/* A policy's parts, for trust evaluation. */
Boolean _SecPolicyIsSSL(SecPolicyRef policy);
Boolean _SecPolicyIsServer(SecPolicyRef policy);
CFStringRef _SecPolicyGetHostname(SecPolicyRef policy);
Boolean _SecPolicyHasOid(SecPolicyRef policy, CFStringRef oid);
/* Every failure of a trust's last evaluation, as CFNumbers of OSStatus. */
CFArrayRef _SecTrustCopyFailures(SecTrustRef trust);
/* SecureTransport.c: a pre-shared key and its identity for the context
   (RFC 4279; sec_protocol_options_add_pre_shared_key). */
struct SSLContext;
OSStatus _SSLAddPreSharedKey(struct SSLContext *context, CFDataRef key, CFDataRef identity);
extern const CFStringRef kSecPolicyAppleSoftwareSigning;
CFArrayRef SecGetAppleTrustAnchors(bool allowNonProduction);

#endif
