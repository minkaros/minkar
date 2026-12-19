/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Identities (SecIdentity.h) and trust settings (SecTrustSettings.h).
 */

#include "Security.h"
#include "SecInternal.h"

/* ---- Identities ---- */

struct __SecIdentity {
    CFRuntimeBase base;
    SecCertificateRef certificate;
    SecKeyRef privateKey;
};

static void identityFinalize(CFTypeRef cf) {
    struct __SecIdentity *i = (struct __SecIdentity *)cf;
    if (i->certificate != NULL)
        CFRelease(i->certificate);
    if (i->privateKey != NULL)
        CFRelease(i->privateKey);
}

SEC_TYPE(SecIdentity, "SecIdentity", identityFinalize)

SecIdentityRef _SecIdentityCreate(SecCertificateRef certificate, SecKeyRef privateKey) {
    struct __SecIdentity *i;
    if (certificate == NULL || privateKey == NULL)
        return NULL;
    i = _SecCreateInstance(SecIdentityGetTypeID(), sizeof(struct __SecIdentity));
    if (i == NULL)
        return NULL;
    i->certificate = (SecCertificateRef)CFRetain(certificate);
    i->privateKey = (SecKeyRef)CFRetain(privateKey);
    return i;
}

/* An identity from a certificate and its private key (group
   cr/iina-utm-libs, 19 Dec 2026; IINA imports it). Declared in the tree's
   APSL Security (keychain/headers/SecIdentityPriv.h); NULL when either
   is missing or not of its type. */
SecIdentityRef SecIdentityCreate(CFAllocatorRef allocator, SecCertificateRef certificate, SecKeyRef privateKey) {
    if (certificate == NULL || privateKey == NULL || CFGetTypeID(certificate) != SecCertificateGetTypeID() ||
        CFGetTypeID(privateKey) != SecKeyGetTypeID())
        return NULL;
    return _SecIdentityCreate(certificate, privateKey);
}

static struct __SecIdentity *identityOf(SecIdentityRef identity) {
    if (identity == NULL || CFGetTypeID(identity) != SecIdentityGetTypeID())
        return NULL;
    return (struct __SecIdentity *)identity;
}

OSStatus SecIdentityCopyCertificate(SecIdentityRef identityRef, SecCertificateRef *certificateRef) {
    struct __SecIdentity *i = identityOf(identityRef);
    if (i == NULL || certificateRef == NULL)
        return errSecParam;
    *certificateRef = (SecCertificateRef)CFRetain(i->certificate);
    return errSecSuccess;
}

OSStatus SecIdentityCopyPrivateKey(SecIdentityRef identityRef, SecKeyRef *privateKeyRef) {
    struct __SecIdentity *i = identityOf(identityRef);
    if (i == NULL || privateKeyRef == NULL)
        return errSecParam;
    *privateKeyRef = (SecKeyRef)CFRetain(i->privateKey);
    return errSecSuccess;
}

/* An identity needs the certificate's private key from a keychain: the
 * keychains keep passwords only, so none has it. */
OSStatus SecIdentityCreateWithCertificate(CFTypeRef keychainOrArray, SecCertificateRef certificateRef,
                                          SecIdentityRef *identityRef) {
    (void)keychainOrArray;
    if (identityRef != NULL)
        *identityRef = NULL;
    if (certificateRef == NULL || identityRef == NULL || CFGetTypeID(certificateRef) != SecCertificateGetTypeID())
        return errSecParam;
    return errSecItemNotFound;
}

/*
 * Identity preferences: as on the reference platform, a generic password
 * item of type 'iprf' whose service is the name and whose data is the
 * identity's certificate. The identity's private key is the keychain's
 * key item labelled with the SHA-1 of the public key (Keychain.c); setting
 * a preference keeps the key there if it is not yet. keyUsage is not
 * kept: a preference holds for every use.
 */
#include <CommonCrypto/CommonDigest.h>

#define kPreferenceType 0x69707266      /* 'iprf' */

static CFMutableDictionaryRef preferenceQuery(CFStringRef name) {
    CFMutableDictionaryRef query = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                             &kCFTypeDictionaryValueCallBacks);
    int type = kPreferenceType;
    CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &type);
    CFDictionarySetValue(query, kSecClass, kSecClassGenericPassword);
    CFDictionarySetValue(query, kSecAttrService, name);
    CFDictionarySetValue(query, kSecAttrAccount, CFSTR(""));
    CFDictionarySetValue(query, kSecAttrType, number);
    CFRelease(number);
    return query;
}

/* The label of a certificate's private key: the SHA-1 of its public key. */
static CFDataRef copyKeyLabel(SecCertificateRef certificate) {
    SecKeyRef publicKey = SecCertificateCopyKey(certificate);
    CFDataRef bits = publicKey != NULL ? SecKeyCopyExternalRepresentation(publicKey, NULL) : NULL;
    CFDataRef label = NULL;
    if (bits != NULL) {
        unsigned char hash[CC_SHA1_DIGEST_LENGTH];
        CC_SHA1(CFDataGetBytePtr(bits), (CC_LONG)CFDataGetLength(bits), hash);
        label = CFDataCreate(NULL, hash, sizeof(hash));
        CFRelease(bits);
    }
    if (publicKey != NULL)
        CFRelease(publicKey);
    return label;
}

static CFMutableDictionaryRef keyQuery(CFDataRef label) {
    CFMutableDictionaryRef query = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                             &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(query, kSecClass, kSecClassKey);
    CFDictionarySetValue(query, kSecAttrKeyClass, kSecAttrKeyClassPrivate);
    CFDictionarySetValue(query, kSecAttrApplicationLabel, label);
    return query;
}

/* identity NULL: the name has no preferred identity any more. */
OSStatus SecIdentitySetPreferred(SecIdentityRef identity, CFStringRef name, CFArrayRef keyUsage) {
    (void)keyUsage;
    if (name == NULL || CFGetTypeID(name) != CFStringGetTypeID() ||
        (identity != NULL && CFGetTypeID(identity) != SecIdentityGetTypeID()))
        return errSecParam;
    CFMutableDictionaryRef query = preferenceQuery(name);
    OSStatus status = SecItemDelete(query);
    if (status == errSecItemNotFound)
        status = errSecSuccess;
    if (status != errSecSuccess || identity == NULL) {
        CFRelease(query);
        return status;
    }
    struct __SecIdentity *i = (struct __SecIdentity *)identity;
    CFDataRef label = copyKeyLabel(i->certificate);
    if (label == NULL) {
        CFRelease(query);
        return errSecParam;
    }
    CFMutableDictionaryRef key = keyQuery(label);
    CFDictionarySetValue(key, kSecValueRef, i->privateKey);
    status = SecItemAdd(key, NULL);
    CFRelease(key);
    CFRelease(label);
    if (status == errSecDuplicateItem)
        status = errSecSuccess;
    if (status == errSecSuccess) {
        CFDataRef der = SecCertificateCopyData(i->certificate);
        CFDictionarySetValue(query, kSecValueData, der);
        CFDictionarySetValue(query, kSecAttrLabel, name);
        CFRelease(der);
        status = SecItemAdd(query, NULL);
    }
    CFRelease(query);
    return status;
}

/* The identity preferred for name, if one was set and its key is in the
   keychain. validIssuers is not checked. */
SecIdentityRef SecIdentityCopyPreferred(CFStringRef name, CFArrayRef keyUsage, CFArrayRef validIssuers) {
    (void)keyUsage; (void)validIssuers;
    if (name == NULL || CFGetTypeID(name) != CFStringGetTypeID())
        return NULL;
    CFMutableDictionaryRef query = preferenceQuery(name);
    CFTypeRef der = NULL;
    CFDictionarySetValue(query, kSecReturnData, kCFBooleanTrue);
    OSStatus status = SecItemCopyMatching(query, &der);
    CFRelease(query);
    if (status != errSecSuccess || der == NULL)
        return NULL;
    SecCertificateRef certificate = SecCertificateCreateWithData(NULL, der);
    CFRelease(der);
    if (certificate == NULL)
        return NULL;
    CFDataRef label = copyKeyLabel(certificate);
    SecIdentityRef identity = NULL;
    if (label != NULL) {
        CFMutableDictionaryRef key = keyQuery(label);
        CFTypeRef privateKey = NULL;
        CFDictionarySetValue(key, kSecReturnRef, kCFBooleanTrue);
        if (SecItemCopyMatching(key, &privateKey) == errSecSuccess && privateKey != NULL) {
            identity = _SecIdentityCreate(certificate, (SecKeyRef)privateKey);
            CFRelease(privateKey);
        }
        CFRelease(key);
        CFRelease(label);
    }
    CFRelease(certificate);
    return identity;
}

/* ---- Trust settings ---- */

static Boolean validDomain(SecTrustSettingsDomain domain) {
    return domain == kSecTrustSettingsDomainUser || domain == kSecTrustSettingsDomainAdmin ||
           domain == kSecTrustSettingsDomainSystem;
}

OSStatus SecTrustSettingsCopyTrustSettings(SecCertificateRef certRef, SecTrustSettingsDomain domain,
                                           CFArrayRef *trustSettings) {
    if (certRef == NULL || trustSettings == NULL || !validDomain(domain))
        return errSecParam;
    *trustSettings = NULL;
    return errSecNoTrustSettings;
}

OSStatus SecTrustSettingsCopyCertificates(SecTrustSettingsDomain domain, CFArrayRef *certArray) {
    if (!validDomain(domain))
        return errSecParam;
    if (certArray != NULL)
        *certArray = NULL;
    return errSecNoTrustSettings;
}
