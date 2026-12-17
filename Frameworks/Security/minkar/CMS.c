/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Verifying a CMS SignedData message (RFC 5652), as code signatures are,
 * on libcrypto: the signature over the content and the signed attributes
 * is checked by libcrypto; the signer's chain is left to SecTrust, with
 * the caller's policies. The signed attributes that code signing reads
 * (signing time, the hash agility attributes) and the signer's RFC 3161
 * time stamp (checked here: its own signature, and that it stamps this
 * signature) are returned by name.
 */

#include "Security.h"
#include "SecInternal.h"
#include "DERReader.h"
#include <CommonCrypto/CommonDigest.h>
#include <dlfcn.h>
#include <pthread.h>
#include <time.h>

#define kLibCrypto "/usr/lib/libcrypto.3.dylib"

/* The names of the attributes returned (the public ones as the reference
   names them; the time stamp's are Minkar's own, read by code signing). */
const void *kSecCMSSignDate = CFSTR("kSecCMSSignDate");
const void *kSecCMSHashAgility = CFSTR("kSecCMSHashAgility");
const void *kSecCMSHashAgilityV2 = CFSTR("kSecCMSHashAgilityV2");
const void *_kSecCMSMinkarTimestampDate = CFSTR("_kSecCMSMinkarTimestampDate");
const void *_kSecCMSMinkarTimestampCertificates = CFSTR("_kSecCMSMinkarTimestampCertificates");

typedef struct bio_st BIO;
typedef struct bio_method_st BIO_METHOD;
typedef struct x509_st X509;
typedef struct stack_st OPENSSL_STACK;
typedef struct CMS_ContentInfo_st CMS_ContentInfo;
typedef struct CMS_SignerInfo_st CMS_SignerInfo;
typedef struct x509_attributes_st X509_ATTRIBUTE;
typedef struct asn1_type_st ASN1_TYPE;
typedef struct asn1_object_st ASN1_OBJECT;
typedef struct asn1_string_st ASN1_STRING;

enum { CMS_NO_SIGNER_CERT_VERIFY = 0x20, CMS_BINARY = 0x80, BIO_CTRL_INFO = 3 };

static struct {
    void *image;
    CMS_ContentInfo *(*d2i_CMS_ContentInfo)(CMS_ContentInfo **, const unsigned char **, long);
    void (*CMS_ContentInfo_free)(CMS_ContentInfo *);
    int (*CMS_verify)(CMS_ContentInfo *, OPENSSL_STACK *, void *, BIO *, BIO *, unsigned int);
    OPENSSL_STACK *(*CMS_get0_signers)(CMS_ContentInfo *);
    OPENSSL_STACK *(*CMS_get1_certs)(CMS_ContentInfo *);
    OPENSSL_STACK *(*CMS_get0_SignerInfos)(CMS_ContentInfo *);
    const ASN1_OBJECT *(*CMS_get0_eContentType)(CMS_ContentInfo *);
    int (*CMS_signed_get_attr_by_OBJ)(const CMS_SignerInfo *, const ASN1_OBJECT *, int);
    X509_ATTRIBUTE *(*CMS_signed_get_attr)(const CMS_SignerInfo *, int);
    int (*CMS_unsigned_get_attr_by_OBJ)(const CMS_SignerInfo *, const ASN1_OBJECT *, int);
    X509_ATTRIBUTE *(*CMS_unsigned_get_attr)(const CMS_SignerInfo *, int);
    ASN1_STRING *(*CMS_SignerInfo_get0_signature)(CMS_SignerInfo *);
    int (*X509_ATTRIBUTE_count)(const X509_ATTRIBUTE *);
    ASN1_TYPE *(*X509_ATTRIBUTE_get0_type)(X509_ATTRIBUTE *, int);
    int (*i2d_ASN1_TYPE)(const ASN1_TYPE *, unsigned char **);
    ASN1_OBJECT *(*OBJ_txt2obj)(const char *, int);
    int (*OBJ_cmp)(const ASN1_OBJECT *, const ASN1_OBJECT *);
    void (*ASN1_OBJECT_free)(ASN1_OBJECT *);
    const unsigned char *(*ASN1_STRING_get0_data)(const ASN1_STRING *);
    int (*ASN1_STRING_length)(const ASN1_STRING *);
    BIO *(*BIO_new_mem_buf)(const void *, int);
    BIO *(*BIO_new)(const BIO_METHOD *);
    const BIO_METHOD *(*BIO_s_mem)(void);
    long (*BIO_ctrl)(BIO *, int, long, void *);
    int (*BIO_free)(BIO *);
    int (*OPENSSL_sk_num)(const OPENSSL_STACK *);
    void *(*OPENSSL_sk_value)(const OPENSSL_STACK *, int);
    void (*OPENSSL_sk_free)(OPENSSL_STACK *);
    void (*OPENSSL_sk_pop_free)(OPENSSL_STACK *, void (*)(void *));
    void (*X509_free)(X509 *);
    int (*X509_cmp)(const X509 *, const X509 *);
    int (*i2d_X509)(X509 *, unsigned char **);
    void (*CRYPTO_free)(void *, const char *, int);
} M;

static pthread_once_t sCMSOnce = PTHREAD_ONCE_INIT;

#define LOAD(name) if ((*(void **)&M.name = dlsym(M.image, #name)) == NULL) ok = 0

static void loadCMS(void) {
    int ok = 1;
    M.image = dlopen(kLibCrypto, RTLD_LAZY | RTLD_LOCAL);
    if (M.image == NULL)
        return;
    LOAD(d2i_CMS_ContentInfo); LOAD(CMS_ContentInfo_free); LOAD(CMS_verify); LOAD(CMS_get0_signers); LOAD(CMS_get1_certs);
    LOAD(CMS_get0_SignerInfos); LOAD(CMS_get0_eContentType); LOAD(CMS_signed_get_attr_by_OBJ); LOAD(CMS_signed_get_attr);
    LOAD(CMS_unsigned_get_attr_by_OBJ); LOAD(CMS_unsigned_get_attr); LOAD(CMS_SignerInfo_get0_signature);
    LOAD(X509_ATTRIBUTE_count); LOAD(X509_ATTRIBUTE_get0_type); LOAD(i2d_ASN1_TYPE); LOAD(OBJ_txt2obj); LOAD(OBJ_cmp);
    LOAD(ASN1_OBJECT_free); LOAD(ASN1_STRING_get0_data); LOAD(ASN1_STRING_length); LOAD(BIO_new_mem_buf); LOAD(BIO_new);
    LOAD(BIO_s_mem); LOAD(BIO_ctrl); LOAD(BIO_free); LOAD(OPENSSL_sk_num); LOAD(OPENSSL_sk_value); LOAD(OPENSSL_sk_free);
    LOAD(OPENSSL_sk_pop_free); LOAD(X509_free); LOAD(X509_cmp); LOAD(i2d_X509); LOAD(CRYPTO_free);
    if (!ok) {
        dlclose(M.image);
        M.image = NULL;
    }
}

/* Object identifiers, dotted and as DER contents. */
#define OID_SIGNING_TIME "1.2.840.113549.1.9.5"
#define OID_HASH_AGILITY "1.2.840.113635.100.9.1"
#define OID_HASH_AGILITY_V2 "1.2.840.113635.100.9.2"
#define OID_TIME_STAMP_TOKEN "1.2.840.113549.1.9.16.2.14"
#define OID_TST_INFO "1.2.840.113549.1.9.16.1.4"

static const uint8_t kSHA1[] = { 0x2b, 0x0e, 0x03, 0x02, 0x1a };
static const uint8_t kSHA256[] = { 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x01 };
static const uint8_t kSHA384[] = { 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x02 };
static const uint8_t kSHA512[] = { 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x03 };

/* The digests by their CMS tags (SECOidTag, as SecCmsBase.h numbers
   them), which key the hash agility v2 attribute. */
enum { SEC_OID_SHA1 = 4, SEC_OID_SHA256 = 192, SEC_OID_SHA384 = 193, SEC_OID_SHA512 = 194 };

static const struct digest {
    const uint8_t *oid;
    size_t oidLength;
    int tag;
    size_t length;
    unsigned char *(*digest)(const void *, CC_LONG, unsigned char *);
} kDigests[] = {
    { kSHA1, sizeof(kSHA1), SEC_OID_SHA1, CC_SHA1_DIGEST_LENGTH, CC_SHA1 },
    { kSHA256, sizeof(kSHA256), SEC_OID_SHA256, CC_SHA256_DIGEST_LENGTH, CC_SHA256 },
    { kSHA384, sizeof(kSHA384), SEC_OID_SHA384, CC_SHA384_DIGEST_LENGTH, CC_SHA384 },
    { kSHA512, sizeof(kSHA512), SEC_OID_SHA512, CC_SHA512_DIGEST_LENGTH, CC_SHA512 },
};

static const struct digest *digestFor(const der_item_t *oid) {
    for (size_t i = 0; i < sizeof(kDigests) / sizeof(kDigests[0]); i++)
        if (derOIDEqual(oid, kDigests[i].oid, kDigests[i].oidLength))
            return &kDigests[i];
    return NULL;
}

/* An ASN1_TYPE's DER encoding (the caller frees it with M.CRYPTO_free). */
static unsigned char *encodeType(const ASN1_TYPE *type, der_item_t *item) {
    unsigned char *der = NULL;
    int length = type != NULL ? M.i2d_ASN1_TYPE(type, &der) : -1;
    der_t d;
    if (length <= 0)
        return NULL;
    d.p = der;
    d.end = der + length;
    if (!derNext(&d, item) || d.p != d.end) {
        M.CRYPTO_free(der, __FILE__, __LINE__);
        return NULL;
    }
    return der;
}

/* The attribute named oid among the signer's signed (or unsigned) ones:
   NULL if there is none; *duplicate if it is there twice. */
static X509_ATTRIBUTE *findAttribute(CMS_SignerInfo *signer, const char *oid, bool isSigned, bool *duplicate) {
    ASN1_OBJECT *object = M.OBJ_txt2obj(oid, 1);
    int at, again;
    X509_ATTRIBUTE *attribute = NULL;

    *duplicate = false;
    if (object == NULL)
        return NULL;
    if (isSigned) {
        at = M.CMS_signed_get_attr_by_OBJ(signer, object, -1);
        again = at >= 0 ? M.CMS_signed_get_attr_by_OBJ(signer, object, at) : -1;
        attribute = at >= 0 ? M.CMS_signed_get_attr(signer, at) : NULL;
    } else {
        at = M.CMS_unsigned_get_attr_by_OBJ(signer, object, -1);
        again = at >= 0 ? M.CMS_unsigned_get_attr_by_OBJ(signer, object, at) : -1;
        attribute = at >= 0 ? M.CMS_unsigned_get_attr(signer, at) : NULL;
    }
    M.ASN1_OBJECT_free(object);
    *duplicate = again >= 0;
    return attribute;
}

/* The only value of a single-valued attribute, encoded. */
static unsigned char *singleValue(X509_ATTRIBUTE *attribute, der_item_t *item) {
    if (attribute == NULL || M.X509_ATTRIBUTE_count(attribute) != 1)
        return NULL;
    return encodeType(M.X509_ATTRIBUTE_get0_type(attribute, 0), item);
}

static SecCertificateRef certificateOf(X509 *x509) {
    unsigned char *der = NULL;
    int length = M.i2d_X509(x509, &der);
    SecCertificateRef certificate = NULL;
    if (length > 0) {
        CFDataRef data = CFDataCreate(NULL, der, length);
        certificate = SecCertificateCreateWithData(NULL, data);
        CFRelease(data);
        M.CRYPTO_free(der, __FILE__, __LINE__);
    }
    return certificate;
}

/* The message's certificates, its (only) signer's first. */
static CFMutableArrayRef copyCertificates(CMS_ContentInfo *cms, X509 *signer) {
    CFMutableArrayRef certificates = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    OPENSSL_STACK *all = M.CMS_get1_certs(cms);
    SecCertificateRef certificate = certificateOf(signer);

    if (certificate == NULL) {
        CFRelease(certificates);
        certificates = NULL;
        goto out;
    }
    CFArrayAppendValue(certificates, certificate);
    CFRelease(certificate);
    for (int i = 0; all != NULL && i < M.OPENSSL_sk_num(all); i++) {
        X509 *x509 = M.OPENSSL_sk_value(all, i);
        if (M.X509_cmp(x509, signer) == 0)
            continue;
        if ((certificate = certificateOf(x509)) != NULL) {
            CFArrayAppendValue(certificates, certificate);
            CFRelease(certificate);
        }
    }
out:
    if (all != NULL)
        M.OPENSSL_sk_pop_free(all, (void (*)(void *))M.X509_free);
    return certificates;
}

/* The verified message, its only signer and that signer's certificate;
   the content, if wanted, into content. */
static OSStatus verifyMessage(CFDataRef message, CFDataRef detached, CMS_ContentInfo **cmsOut,
                              CMS_SignerInfo **signerOut, X509 **signerCertificate, CFDataRef *content) {
    const unsigned char *p = CFDataGetBytePtr(message);
    CMS_ContentInfo *cms = M.d2i_CMS_ContentInfo(NULL, &p, CFDataGetLength(message));
    BIO *in = NULL, *out = NULL;
    OPENSSL_STACK *infos, *signers;
    OSStatus status = errSecAuthFailed;

    if (cms == NULL || p != CFDataGetBytePtr(message) + CFDataGetLength(message)) {
        status = errSecDecode;
        goto fail;
    }
    infos = M.CMS_get0_SignerInfos(cms);
    if (infos == NULL || M.OPENSSL_sk_num(infos) != 1) {
        status = errSecDecode;
        goto fail;
    }
    if (detached != NULL && (in = M.BIO_new_mem_buf(CFDataGetBytePtr(detached), (int)CFDataGetLength(detached))) == NULL)
        goto fail;
    if ((out = M.BIO_new(M.BIO_s_mem())) == NULL)
        goto fail;
    /* The signature over the content and the signed attributes; the
       signer's chain is SecTrust's. */
    if (M.CMS_verify(cms, NULL, NULL, in, out, CMS_NO_SIGNER_CERT_VERIFY | CMS_BINARY) != 1)
        goto fail;
    signers = M.CMS_get0_signers(cms);
    if (signers == NULL || M.OPENSSL_sk_num(signers) != 1) {
        if (signers != NULL)
            M.OPENSSL_sk_free(signers);
        goto fail;
    }
    *signerCertificate = M.OPENSSL_sk_value(signers, 0);
    M.OPENSSL_sk_free(signers);
    *signerOut = M.OPENSSL_sk_value(infos, 0);
    if (content != NULL) {
        char *bytes = NULL;
        long length = M.BIO_ctrl(out, BIO_CTRL_INFO, 0, &bytes);
        *content = detached == NULL ? CFDataCreate(NULL, (const UInt8 *)bytes, length > 0 ? length : 0) : NULL;
    }
    *cmsOut = cms;
    cms = NULL;
    status = errSecSuccess;
fail:
    if (in != NULL)
        M.BIO_free(in);
    if (out != NULL)
        M.BIO_free(out);
    if (cms != NULL)
        M.CMS_ContentInfo_free(cms);
    return status;
}

/* The signer's time stamp (RFC 3161): a SignedData whose content is a
   TSTInfo that stamps this signer's signature value. Its date and its
   certificates (the authority's first) are put in attributes; its
   authority's chain is for the caller to trust. */
static OSStatus addTimeStamp(CMS_SignerInfo *signer, CFMutableDictionaryRef attributes) {
    bool duplicate;
    X509_ATTRIBUTE *attribute = findAttribute(signer, OID_TIME_STAMP_TOKEN, false, &duplicate);
    der_item_t token, item, imprint, algorithm, oid, hashed;
    unsigned char *der;
    CMS_ContentInfo *ts = NULL;
    CMS_SignerInfo *tsSigner;
    X509 *authority;
    CFDataRef tstInfo = NULL;
    OSStatus status = errSecAuthFailed;

    if (attribute == NULL)
        return duplicate ? errSecDecode : errSecSuccess;
    if (duplicate || (der = singleValue(attribute, &token)) == NULL || token.tag != kTagSequence)
        return errSecDecode;
    /* The token is a ContentInfo: verify it as a message of its own. */
    CFDataRef tokenData = CFDataCreate(NULL, der, (CFIndex)(token.data + token.length - der));
    M.CRYPTO_free(der, __FILE__, __LINE__);
    status = verifyMessage(tokenData, NULL, &ts, &tsSigner, &authority, &tstInfo);
    CFRelease(tokenData);
    if (status != errSecSuccess)
        return status;
    status = errSecAuthFailed;
    {
        ASN1_OBJECT *expected = M.OBJ_txt2obj(OID_TST_INFO, 1);
        const ASN1_OBJECT *type = M.CMS_get0_eContentType(ts);
        bool isTSTInfo = expected != NULL && type != NULL && M.OBJ_cmp(type, expected) == 0;
        if (expected != NULL)
            M.ASN1_OBJECT_free(expected);
        if (!isTSTInfo || tstInfo == NULL)
            goto out;
    }

    /* TSTInfo ::= SEQUENCE { version, policy, messageImprint, serialNumber, genTime, ... } */
    der_t d = { CFDataGetBytePtr(tstInfo), CFDataGetBytePtr(tstInfo) + CFDataGetLength(tstInfo) };
    if (!derNext(&d, &item) || item.tag != kTagSequence || d.p != d.end)
        goto out;
    d = derContents(&item);
    if (!derNext(&d, &item) || item.tag != kTagInteger || !derNext(&d, &item) || item.tag != kTagOID)
        goto out;
    if (!derNext(&d, &imprint) || imprint.tag != kTagSequence)
        goto out;
    der_t m = derContents(&imprint);
    if (!derNext(&m, &algorithm) || algorithm.tag != kTagSequence || !derNext(&m, &hashed) || hashed.tag != kTagOctetString)
        goto out;
    der_t a = derContents(&algorithm);
    if (!derNext(&a, &oid))
        goto out;
    const struct digest *digest = digestFor(&oid);
    ASN1_STRING *signature = M.CMS_SignerInfo_get0_signature(signer);
    unsigned char value[CC_SHA512_DIGEST_LENGTH];
    if (digest == NULL || signature == NULL || hashed.length != digest->length)
        goto out;
    digest->digest(M.ASN1_STRING_get0_data(signature), (CC_LONG)M.ASN1_STRING_length(signature), value);
    if (memcmp(value, hashed.data, digest->length) != 0)
        goto out;
    CFAbsoluteTime when;
    if (!derNext(&d, &item) || item.tag != kTagInteger || !derNext(&d, &item) || !_SecDERParseTime(&item, &when))
        goto out;

    CFMutableArrayRef certificates = copyCertificates(ts, authority);
    CFDateRef date = CFDateCreate(NULL, when);
    if (certificates != NULL && date != NULL) {
        CFDictionarySetValue(attributes, _kSecCMSMinkarTimestampDate, date);
        CFDictionarySetValue(attributes, _kSecCMSMinkarTimestampCertificates, certificates);
        status = errSecSuccess;
    }
    if (certificates != NULL)
        CFRelease(certificates);
    if (date != NULL)
        CFRelease(date);
out:
    if (tstInfo != NULL)
        CFRelease(tstInfo);
    M.CMS_ContentInfo_free(ts);
    return status;
}

/* The signed attributes code signing reads. */
static OSStatus addSignedAttributes(CMS_SignerInfo *signer, CFMutableDictionaryRef attributes) {
    bool duplicate;
    X509_ATTRIBUTE *attribute;
    der_item_t item;
    unsigned char *der;

    attribute = findAttribute(signer, OID_SIGNING_TIME, true, &duplicate);
    if (duplicate)
        return errSecDecode;
    if (attribute != NULL) {
        CFAbsoluteTime when;
        if ((der = singleValue(attribute, &item)) == NULL)
            return errSecDecode;
        bool ok = _SecDERParseTime(&item, &when);
        M.CRYPTO_free(der, __FILE__, __LINE__);
        if (!ok)
            return errSecDecode;
        CFDateRef date = CFDateCreate(NULL, when);
        CFDictionarySetValue(attributes, kSecCMSSignDate, date);
        CFRelease(date);
    }

    /* v1: an OCTET STRING (a property list of the cdhashes) */
    attribute = findAttribute(signer, OID_HASH_AGILITY, true, &duplicate);
    if (duplicate)
        return errSecDecode;
    if (attribute != NULL) {
        if ((der = singleValue(attribute, &item)) == NULL)
            return errSecDecode;
        CFDataRef value = item.tag == kTagOctetString ? CFDataCreate(NULL, item.data, (CFIndex)item.length) : NULL;
        M.CRYPTO_free(der, __FILE__, __LINE__);
        if (value == NULL)
            return errSecDecode;
        CFDictionarySetValue(attributes, kSecCMSHashAgility, value);
        CFRelease(value);
    }

    /* v2: values SEQUENCE { digestAlgorithm OID, hash OCTET STRING },
       keyed by the digest's tag */
    attribute = findAttribute(signer, OID_HASH_AGILITY_V2, true, &duplicate);
    if (duplicate)
        return errSecDecode;
    if (attribute != NULL) {
        CFMutableDictionaryRef hashes = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                                  &kCFTypeDictionaryValueCallBacks);
        OSStatus status = errSecSuccess;
        for (int i = 0; status == errSecSuccess && i < M.X509_ATTRIBUTE_count(attribute); i++) {
            der_item_t oid, hash;
            const struct digest *digest;
            der = encodeType(M.X509_ATTRIBUTE_get0_type(attribute, i), &item);
            der_t s = derContents(&item);
            if (der == NULL || item.tag != kTagSequence || !derNext(&s, &oid) || !derNext(&s, &hash)
                    || hash.tag != kTagOctetString || s.p != s.end) {
                status = errSecDecode;
            } else if ((digest = digestFor(&oid)) != NULL) {
                CFNumberRef key = CFNumberCreate(NULL, kCFNumberIntType, &digest->tag);
                CFDataRef value = CFDataCreate(NULL, hash.data, (CFIndex)hash.length);
                if (CFDictionaryContainsKey(hashes, key))
                    status = errSecDecode;
                else
                    CFDictionarySetValue(hashes, key, value);
                CFRelease(key);
                CFRelease(value);
            } else {
                /* a digest Minkar does not know: no CodeDirectory of ours
                   can match it, so the count check fails as it should */
                CFNumberRef key = CFNumberCreate(NULL, kCFNumberIntType, &(int){ -1 - i });
                CFDictionarySetValue(hashes, key, kCFNull);
                CFRelease(key);
            }
            if (der != NULL)
                M.CRYPTO_free(der, __FILE__, __LINE__);
        }
        if (status == errSecSuccess)
            CFDictionarySetValue(attributes, kSecCMSHashAgilityV2, hashes);
        CFRelease(hashes);
        if (status != errSecSuccess)
            return status;
    }
    return errSecSuccess;
}

OSStatus SecCMSVerifyCopyDataAndAttributes(CFDataRef message, CFDataRef detached_contents, CFTypeRef policy,
                                           SecTrustRef *trustref, CFDataRef *attached_contents,
                                           CFDictionaryRef *signed_attributes) {
    CMS_ContentInfo *cms = NULL;
    CMS_SignerInfo *signer = NULL;
    X509 *signerCertificate = NULL;
    CFMutableDictionaryRef attributes = NULL;
    CFMutableArrayRef certificates = NULL;
    SecTrustRef trust = NULL;
    OSStatus status;

    if (trustref != NULL)
        *trustref = NULL;
    if (attached_contents != NULL)
        *attached_contents = NULL;
    if (signed_attributes != NULL)
        *signed_attributes = NULL;
    if (message == NULL || CFGetTypeID(message) != CFDataGetTypeID()
            || (detached_contents != NULL && CFGetTypeID(detached_contents) != CFDataGetTypeID()))
        return errSecParam;
    pthread_once(&sCMSOnce, loadCMS);
    if (M.image == NULL)
        return errSecUnimplemented;

    status = verifyMessage(message, detached_contents, &cms, &signer, &signerCertificate, attached_contents);
    if (status != errSecSuccess)
        return status;
    attributes = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    if ((status = addSignedAttributes(signer, attributes)) != errSecSuccess || (status = addTimeStamp(signer, attributes)) != errSecSuccess)
        goto out;

    if (policy != NULL) {
        status = errSecAuthFailed;
        certificates = copyCertificates(cms, signerCertificate);
        if (certificates == NULL || SecTrustCreateWithCertificates(certificates, policy, &trust) != errSecSuccess)
            goto out;
        if (trustref != NULL) {
            /* left for the caller to evaluate */
            *trustref = trust;
            trust = NULL;
        } else {
            SecTrustResultType result;
            if (SecTrustEvaluate(trust, &result) != errSecSuccess
                    || (result != kSecTrustResultUnspecified && result != kSecTrustResultProceed))
                goto out;
        }
    }
    status = errSecSuccess;
    if (signed_attributes != NULL) {
        *signed_attributes = attributes;
        attributes = NULL;
    }
out:
    if (status != errSecSuccess && attached_contents != NULL && *attached_contents != NULL) {
        CFRelease(*attached_contents);
        *attached_contents = NULL;
    }
    if (attributes != NULL)
        CFRelease(attributes);
    if (certificates != NULL)
        CFRelease(certificates);
    if (trust != NULL)
        CFRelease(trust);
    M.CMS_ContentInfo_free(cms);
    return status;
}

OSStatus SecCMSVerify(CFDataRef message, CFDataRef detached_contents, CFTypeRef policy, SecTrustRef *trustref,
                      CFDataRef *attached_contents) {
    return SecCMSVerifyCopyDataAndAttributes(message, detached_contents, policy, trustref, attached_contents, NULL);
}
