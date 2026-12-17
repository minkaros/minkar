/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The fields of a certificate that code signing reads (requirements such
 * as certificate leaf[subject.OU] or certificate leaf[field.1.2.3], and the
 * signer's team), read from its DER (RFC 5280, section 4.1) by a small DER
 * reader of its own.
 */

#include "Security.h"
#include "SecInternal.h"
#include <CommonCrypto/CommonDigest.h>
#include <string.h>
#include <time.h>
#include "DERReader.h"

CFDataRef _SecCertificateGetDERData(SecCertificateRef certificate);

/* The parts of a certificate's TBSCertificate that are read here. */
typedef struct {
    der_item_t subject;
    der_item_t extensions;      /* the SEQUENCE OF Extension, or length 0 */
} tbs_t;

static bool parseTBS(SecCertificateRef certificate, tbs_t *tbs) {
    CFDataRef der = _SecCertificateGetDERData(certificate);
    der_t d, t;
    der_item_t cert, item;
    int field = 0;

    memset(tbs, 0, sizeof(*tbs));
    if (der == NULL)
        return false;
    d.p = CFDataGetBytePtr(der);
    d.end = d.p + CFDataGetLength(der);
    if (!derNext(&d, &cert) || cert.tag != kTagSequence)
        return false;
    d = derContents(&cert);
    if (!derNext(&d, &item) || item.tag != kTagSequence)
        return false;
    t = derContents(&item);
    /* version (optional), serialNumber, signature, issuer, validity, subject, ... */
    while (derNext(&t, &item)) {
        if (field == 0 && item.tag == kTagVersion)
            continue;
        field++;
        if (field == 5)
            tbs->subject = item;
        else if (item.tag == kTagExtensions) {
            der_t e = derContents(&item);
            if (!derNext(&e, &tbs->extensions) || tbs->extensions.tag != kTagSequence)
                memset(&tbs->extensions, 0, sizeof(tbs->extensions));
        }
    }
    return field >= 6;
}

/* The extnValue of the extension named by oid (the contents of its OCTET
   STRING), and whether it is critical. */
static bool findExtension(const tbs_t *tbs, const uint8_t *oid, size_t oidLength, der_item_t *value, bool *critical) {
    der_t list = derContents(&tbs->extensions);
    der_item_t extension, item;

    if (tbs->extensions.length == 0)
        return false;
    while (derNext(&list, &extension)) {
        der_t e = derContents(&extension);
        if (extension.tag != kTagSequence || !derNext(&e, &item) || !derOIDEqual(&item, oid, oidLength))
            continue;
        if (critical != NULL)
            *critical = false;
        if (!derNext(&e, &item))
            return false;
        if (item.tag == kTagBoolean) {
            if (critical != NULL)
                *critical = item.length == 1 && item.data[0] != 0;
            if (!derNext(&e, &item))
                return false;
        }
        if (item.tag != kTagOctetString)
            return false;
        if (value != NULL)
            *value = item;
        return true;
    }
    return false;
}

/* A directory string or the like as a CFString. */
static CFStringRef copyString(const der_item_t *item) {
    switch (item->tag) {
    case kTagUTF8String:
        return CFStringCreateWithBytes(NULL, item->data, (CFIndex)item->length, kCFStringEncodingUTF8, false);
    case kTagPrintableString:
    case kTagIA5String:
    case kTagRFC822Name:
        return CFStringCreateWithBytes(NULL, item->data, (CFIndex)item->length, kCFStringEncodingASCII, false);
    case kTagT61String:
        return CFStringCreateWithBytes(NULL, item->data, (CFIndex)item->length, kCFStringEncodingISOLatin1, false);
    case kTagBMPString:
        return CFStringCreateWithBytes(NULL, item->data, (CFIndex)item->length, kCFStringEncodingUTF16BE, false);
    case kTagUniversalString:
        return CFStringCreateWithBytes(NULL, item->data, (CFIndex)item->length, kCFStringEncodingUTF32BE, false);
    default:
        return NULL;
    }
}

/* The values of the subject's attributes of type oid, in their order. */
static CFMutableArrayRef copySubjectValues(const tbs_t *tbs, const uint8_t *oid, size_t oidLength) {
    CFMutableArrayRef values = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    der_t rdns = derContents(&tbs->subject);
    der_item_t rdn, attribute, item;

    while (derNext(&rdns, &rdn)) {
        der_t set = derContents(&rdn);
        if (rdn.tag != kTagSet)
            continue;
        while (derNext(&set, &attribute)) {
            der_t a = derContents(&attribute);
            if (attribute.tag == kTagSequence && derNext(&a, &item) && derOIDEqual(&item, oid, oidLength)
                    && derNext(&a, &item)) {
                CFStringRef value = copyString(&item);
                if (value != NULL) {
                    CFArrayAppendValue(values, value);
                    CFRelease(value);
                }
            }
        }
    }
    return values;
}

/* A UTCTime or GeneralizedTime (with or without fractions of a second),
   in UTC ("Z"), as an absolute time; false if it is not one. */
bool _SecDERParseTime(const der_item_t *item, CFAbsoluteTime *when) {
    const uint8_t *p = item->data;
    size_t n = item->length, digits = item->tag == kTagUTCTime ? 12 : 14;
    struct tm tm;
    double fraction = 0;
    int v[7] = { 0 };

    if ((item->tag != kTagUTCTime && item->tag != kTagGeneralizedTime) || n < digits + 1 || p[n - 1] != 'Z')
        return false;
    for (size_t i = 0; i < digits; i++)
        if (p[i] < '0' || p[i] > '9')
            return false;
    if (n > digits + 1) {
        /* ".fff": only in a GeneralizedTime */
        if (item->tag != kTagGeneralizedTime || p[digits] != '.' || n < digits + 3)
            return false;
        double scale = 0.1;
        for (size_t i = digits + 1; i < n - 1; i++, scale /= 10) {
            if (p[i] < '0' || p[i] > '9')
                return false;
            fraction += (p[i] - '0') * scale;
        }
    }
    size_t at = 0;
    if (item->tag == kTagUTCTime) {
        int yy = (p[0] - '0') * 10 + (p[1] - '0');
        v[0] = yy < 50 ? 2000 + yy : 1900 + yy;     /* RFC 5280, 4.1.2.5.1 */
        at = 2;
    } else {
        v[0] = (p[0] - '0') * 1000 + (p[1] - '0') * 100 + (p[2] - '0') * 10 + (p[3] - '0');
        at = 4;
    }
    for (int i = 1; i < 6; i++, at += 2)
        v[i] = (p[at] - '0') * 10 + (p[at + 1] - '0');
    if (v[1] < 1 || v[1] > 12 || v[2] < 1 || v[2] > 31 || v[3] > 23 || v[4] > 59 || v[5] > 60)
        return false;
    memset(&tm, 0, sizeof(tm));
    tm.tm_year = v[0] - 1900;
    tm.tm_mon = v[1] - 1;
    tm.tm_mday = v[2];
    tm.tm_hour = v[3];
    tm.tm_min = v[4];
    tm.tm_sec = v[5];
    *when = (CFAbsoluteTime)timegm(&tm) - kCFAbsoluteTimeIntervalSince1970 + fraction;
    return true;
}

/* A date's contents (tag: UTCTime or GeneralizedTime) as an absolute
   time; 0 if it is not a valid one. */
CFAbsoluteTime SecAbsoluteTimeFromDateContent(uint64_t tag, const uint8_t *bytes, size_t length) {
    der_item_t item = { (uint8_t)tag, bytes, length };
    CFAbsoluteTime when;
    if (bytes == NULL || (tag != kTagUTCTime && tag != kTagGeneralizedTime))
        return 0;
    return _SecDERParseTime(&item, &when) ? when : 0;
}

/* ---- The API ---- */

/* The first value of the subject's component (an attribute type's OID,
   without its tag and length); NULL, with success, if there is none. */
OSStatus SecCertificateCopySubjectComponent(SecCertificateRef certificate, const CSSM_DATA *component, CFStringRef *result) {
    tbs_t tbs;
    CFMutableArrayRef values;

    if (certificate == NULL || component == NULL || result == NULL)
        return errSecParam;
    *result = NULL;
    if (!parseTBS(certificate, &tbs))
        return errSecDecode;
    values = copySubjectValues(&tbs, component->Data, component->Length);
    if (CFArrayGetCount(values) > 0)
        *result = CFRetain(CFArrayGetValueAtIndex(values, 0));
    CFRelease(values);
    return errSecSuccess;
}

/* The subject's e-mail addresses (pkcs-9 emailAddress) and the subject
   alternative name's rfc822Names. */
OSStatus SecCertificateCopyEmailAddresses(SecCertificateRef certificate, CFArrayRef *emailAddresses) {
    static const uint8_t emailAddress[] = { 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x01 };
    static const uint8_t subjectAltName[] = { 0x55, 0x1d, 0x11 };
    tbs_t tbs;
    der_item_t value, names, name;
    CFMutableArrayRef addresses;

    if (certificate == NULL || emailAddresses == NULL)
        return errSecParam;
    *emailAddresses = NULL;
    if (!parseTBS(certificate, &tbs))
        return errSecDecode;
    addresses = copySubjectValues(&tbs, emailAddress, sizeof(emailAddress));
    if (findExtension(&tbs, subjectAltName, sizeof(subjectAltName), &value, NULL)) {
        der_t v = derContents(&value);
        if (derNext(&v, &names) && names.tag == kTagSequence) {
            der_t list = derContents(&names);
            while (derNext(&list, &name))
                if (name.tag == kTagRFC822Name) {
                    CFStringRef address = copyString(&name);
                    if (address != NULL) {
                        CFArrayAppendValue(addresses, address);
                        CFRelease(address);
                    }
                }
        }
    }
    *emailAddresses = addresses;
    return errSecSuccess;
}

CFDataRef SecCertificateCopySHA256Digest(SecCertificateRef certificate) {
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CFDataRef der = _SecCertificateGetDERData(certificate);
    if (der == NULL)
        return NULL;
    CC_SHA256(CFDataGetBytePtr(der), (CC_LONG)CFDataGetLength(der), digest);
    return CFDataCreate(NULL, digest, sizeof(digest));
}

/* Whether the certificate has the extension named by oid (contents only). */
Boolean _SecCertificateHasExtension(SecCertificateRef certificate, const uint8_t *oid, size_t oidLength) {
    tbs_t tbs;
    return parseTBS(certificate, &tbs) && findExtension(&tbs, oid, oidLength, NULL, NULL);
}

/* Whether the certificate policies extension names the policy oid. */
Boolean _SecCertificateHasPolicy(SecCertificateRef certificate, const uint8_t *oid, size_t oidLength) {
    static const uint8_t certificatePolicies[] = { 0x55, 0x1d, 0x20 };
    tbs_t tbs;
    der_item_t value, policies, policy, item;

    if (!parseTBS(certificate, &tbs) || !findExtension(&tbs, certificatePolicies, sizeof(certificatePolicies), &value, NULL))
        return false;
    der_t v = derContents(&value);
    if (!derNext(&v, &policies) || policies.tag != kTagSequence)
        return false;
    der_t list = derContents(&policies);
    while (derNext(&list, &policy)) {
        der_t p = derContents(&policy);
        if (policy.tag == kTagSequence && derNext(&p, &item) && derOIDEqual(&item, oid, oidLength))
            return true;
    }
    return false;
}

/* A date kept in an extension as a UTF8String holding a GeneralizedTime
   ("YYYYMMDDHHMMSSZ"), as the vendor's developer certificates do. */
CFDateRef _SecCertificateCopyExtensionDate(SecCertificateRef certificate, const uint8_t *oid, size_t oidLength) {
    tbs_t tbs;
    der_item_t value, string;
    char text[16];
    struct tm tm;

    if (certificate == NULL || !parseTBS(certificate, &tbs) || !findExtension(&tbs, oid, oidLength, &value, NULL))
        return NULL;
    der_t v = derContents(&value);
    if (!derNext(&v, &string) || (string.tag != kTagUTF8String && string.tag != kTagGeneralizedTime)
            || string.length != 15 || string.data[14] != 'Z')
        return NULL;
    memcpy(text, string.data, 14);
    text[14] = '\0';
    for (int i = 0; i < 14; i++)
        if (text[i] < '0' || text[i] > '9')
            return NULL;
    memset(&tm, 0, sizeof(tm));
#define DIGITS(at, n) ({ int _v = 0; for (int _i = 0; _i < (n); _i++) _v = _v * 10 + (text[(at) + _i] - '0'); _v; })
    tm.tm_year = DIGITS(0, 4) - 1900;
    tm.tm_mon = DIGITS(4, 2) - 1;
    tm.tm_mday = DIGITS(6, 2);
    tm.tm_hour = DIGITS(8, 2);
    tm.tm_min = DIGITS(10, 2);
    tm.tm_sec = DIGITS(12, 2);
#undef DIGITS
    if (tm.tm_mon < 0 || tm.tm_mon > 11 || tm.tm_mday < 1 || tm.tm_mday > 31 || tm.tm_hour > 23
            || tm.tm_min > 59 || tm.tm_sec > 60)
        return NULL;
    return CFDateCreate(NULL, (CFAbsoluteTime)timegm(&tm) - kCFAbsoluteTimeIntervalSince1970);
}
