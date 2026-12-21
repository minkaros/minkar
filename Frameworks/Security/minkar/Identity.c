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

static OSStatus copyIdentityFor(CFTypeRef keychainOrArray, SecCertificateRef certificate, uint32_t keyUsage,
                                SecIdentityRef *identity);

/* An identity needs the certificate's private key from a keychain: the
 * key item whose application label is the certificate's public key hash
 * (group cr/cyberduck-skim-swift, 19 Dec 2026; until then the keychain
 * kept no keys and this found none). */
OSStatus SecIdentityCreateWithCertificate(CFTypeRef keychainOrArray, SecCertificateRef certificateRef,
                                          SecIdentityRef *identityRef) {
    if (identityRef != NULL)
        *identityRef = NULL;
    if (certificateRef == NULL || identityRef == NULL || CFGetTypeID(certificateRef) != SecCertificateGetTypeID())
        return errSecParam;
    return copyIdentityFor(keychainOrArray, certificateRef, 0, identityRef);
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

/* The public key hash of a certificate (kSecAttrPublicKeyHash of its
   keychain item, Keychain.c): the label its private key is kept with. */
CFDataRef _SecCertificateCopyPublicKeyHash(SecCertificateRef certificate) {
    return certificate != NULL ? copyKeyLabel(certificate) : NULL;
}

/* ---- Identity searches (SecIdentitySearch.h) ---- */

/*
 * Group cr/cyberduck-skim-swift, 19 Dec 2026 (Cyberduck imports
 * SecIdentitySearchCreate and SecIdentitySearchCopyNext). The functions and
 * their documented behaviour are those of the tree's APSL 2.0 Security
 * (OSX/libsecurity_keychain/lib/SecIdentitySearch.h): the identities of the
 * keychains given (or of the search list, NULL), narrowed to those whose
 * key allows every use in keyUsage (0: every identity; CSSM_KEYUSE_ANY:
 * only those usable for every operation), one by one, then
 * errSecItemNotFound.
 *
 * An identity is a certificate item of the keychain and the private key
 * item labelled with its public key hash (Keychain.c). What a key allows
 * is Minkar's own reading of the CSSM_KEYUSE bits (cssmtype.h, APSL 2.0):
 * what its algorithm can do with the pair (RSA: encrypting, decrypting,
 * signing, verifying, with recovery, wrapping and unwrapping; EC: signing,
 * verifying and deriving), less what the key item says it may not
 * (kSecAttrCanEncrypt, kSecAttrCanDecrypt or kSecAttrCanSign false).
 */
enum {
    kUseEncrypt = 0x00000001, kUseDecrypt = 0x00000002, kUseSign = 0x00000004, kUseVerify = 0x00000008,
    kUseSignRecover = 0x00000010, kUseVerifyRecover = 0x00000020, kUseWrap = 0x00000040,
    kUseUnwrap = 0x00000080, kUseDerive = 0x00000100, kUseAny = 0x80000000,
    kUseAll = 0x000001ff
};

static Boolean isFalse(CFDictionaryRef attributes, CFStringRef key) {
    CFTypeRef v = CFDictionaryGetValue(attributes, key);
    return v != NULL && CFGetTypeID(v) == CFBooleanGetTypeID() && !CFBooleanGetValue(v);
}

static Boolean keyAllows(CFDictionaryRef attributes, uint32_t keyUsage) {
    uint32_t wanted = (keyUsage & kUseAny) ? kUseAll : keyUsage, allowed;
    CFTypeRef type = CFDictionaryGetValue(attributes, kSecAttrKeyType);
    if (wanted == 0)
        return true;
    if (type != NULL && CFEqual(type, kSecAttrKeyTypeRSA))
        allowed = kUseEncrypt | kUseDecrypt | kUseSign | kUseVerify | kUseSignRecover | kUseVerifyRecover |
                  kUseWrap | kUseUnwrap;
    else
        allowed = kUseSign | kUseVerify | kUseDerive;
    if (isFalse(attributes, kSecAttrCanEncrypt))
        allowed &= ~(uint32_t)(kUseEncrypt | kUseWrap);
    if (isFalse(attributes, kSecAttrCanDecrypt))
        allowed &= ~(uint32_t)(kUseDecrypt | kUseUnwrap);
    if (isFalse(attributes, kSecAttrCanSign))
        allowed &= ~(uint32_t)(kUseSign | kUseSignRecover);
    return (wanted & ~allowed) == 0;
}

/* The query's keychains: kSecMatchSearchList, unless the search list. */
static void setKeychains(CFMutableDictionaryRef query, CFTypeRef keychainOrArray) {
    if (keychainOrArray != NULL)
        CFDictionarySetValue(query, kSecMatchSearchList, keychainOrArray);
}

static OSStatus copyIdentityFor(CFTypeRef keychainOrArray, SecCertificateRef certificate, uint32_t keyUsage,
                                SecIdentityRef *identity) {
    *identity = NULL;
    CFDataRef label = copyKeyLabel(certificate);
    if (label == NULL)
        return errSecItemNotFound;
    CFMutableDictionaryRef query = keyQuery(label);
    CFRelease(label);
    setKeychains(query, keychainOrArray);
    CFDictionarySetValue(query, kSecReturnRef, kCFBooleanTrue);
    CFDictionarySetValue(query, kSecReturnAttributes, kCFBooleanTrue);
    CFTypeRef found = NULL;
    OSStatus status = SecItemCopyMatching(query, &found);
    CFRelease(query);
    if (status != errSecSuccess)
        return status;
    CFTypeRef key = CFDictionaryGetValue(found, kSecValueRef);
    if (key == NULL || CFGetTypeID(key) != SecKeyGetTypeID())
        status = errSecItemNotFound;
    else if (!keyAllows(found, keyUsage))
        status = errSecItemNotFound;
    else {
        *identity = _SecIdentityCreate(certificate, (SecKeyRef)key);
        status = *identity != NULL ? errSecSuccess : errSecAllocate;
    }
    CFRelease(found);
    return status;
}

struct __SecIdentitySearch {
    CFRuntimeBase base;
    CFArrayRef identities;
    CFIndex next;
};

static void identitySearchFinalize(CFTypeRef cf) {
    struct __SecIdentitySearch *s = (struct __SecIdentitySearch *)cf;
    if (s->identities != NULL)
        CFRelease(s->identities);
}

SEC_TYPE(SecIdentitySearch, "SecIdentitySearch", identitySearchFinalize)

OSStatus SecIdentitySearchCreate(CFTypeRef keychainOrArray, CSSM_KEYUSE keyUsage, SecIdentitySearchRef *searchRef) {
    if (searchRef == NULL)
        return errSecParam;
    *searchRef = NULL;
    CFMutableDictionaryRef query = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                             &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(query, kSecClass, kSecClassCertificate);
    CFDictionarySetValue(query, kSecMatchLimit, kSecMatchLimitAll);
    CFDictionarySetValue(query, kSecReturnRef, kCFBooleanTrue);
    setKeychains(query, keychainOrArray);
    CFTypeRef certificates = NULL;
    OSStatus status = SecItemCopyMatching(query, &certificates);
    CFRelease(query);
    if (status != errSecSuccess && status != errSecItemNotFound)
        return status;
    CFMutableArrayRef identities = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    for (CFIndex i = 0, n = certificates != NULL ? CFArrayGetCount(certificates) : 0; i < n; i++) {
        CFTypeRef certificate = CFArrayGetValueAtIndex(certificates, i);
        SecIdentityRef identity = NULL;
        if (CFGetTypeID(certificate) != SecCertificateGetTypeID())
            continue;
        status = copyIdentityFor(keychainOrArray, (SecCertificateRef)certificate, keyUsage, &identity);
        if (status != errSecSuccess && status != errSecItemNotFound)
            break;
        status = errSecSuccess;
        if (identity != NULL) {
            CFArrayAppendValue(identities, identity);
            CFRelease(identity);
        }
    }
    if (certificates != NULL)
        CFRelease(certificates);
    if (status != errSecSuccess && status != errSecItemNotFound) {
        CFRelease(identities);
        return status;
    }
    struct __SecIdentitySearch *s = _SecCreateInstance(SecIdentitySearchGetTypeID(), sizeof(struct __SecIdentitySearch));
    if (s == NULL) {
        CFRelease(identities);
        return errSecAllocate;
    }
    s->identities = identities;
    *searchRef = s;
    return errSecSuccess;
}

OSStatus SecIdentitySearchCopyNext(SecIdentitySearchRef searchRef, SecIdentityRef *identity) {
    struct __SecIdentitySearch *s = (struct __SecIdentitySearch *)searchRef;
    if (identity != NULL)
        *identity = NULL;
    if (s == NULL || identity == NULL)
        return errSecParam;
    if (CFGetTypeID(searchRef) != SecIdentitySearchGetTypeID())
        return errSecInvalidSearchRef;
    if (s->next >= CFArrayGetCount(s->identities))
        return errSecItemNotFound;
    *identity = (SecIdentityRef)CFRetain(CFArrayGetValueAtIndex(s->identities, s->next++));
    return errSecSuccess;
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
