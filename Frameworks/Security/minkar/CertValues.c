/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Certificate values: the serial number, the normalized issuer and
 * subject, a description, SecCertificateCopyValues' validity dates, and
 * SecTranslocateCreateOriginalPathForURL. Read from the certificate's DER
 * (RFC 5280, section 4.1) with DERReader.h.
 *
 * Sources (the tree's Security under the APSL 2.0, each file's header
 * checked): what each function does, from the documentation in
 * header_symlinks/Security/SecCertificate.h and SecTrust.h and
 * OSX/libsecurity_translocate/lib/SecTranslocate.h; the strings of
 * kSecPropertyKeyType, kSecPropertyKeyLabel, kSecPropertyKeyLocalizedLabel,
 * kSecPropertyKeyValue and kSecPropertyTypeNumber from
 * OSX/sec/Security/SecCertificate.c; the OIDs of the validity dates, the
 * labels of their entries and the number (an absolute time) they hold from
 * OSX/libsecurity_keychain/Security/CertificateValues.cpp. The normalized
 * names follow RFC 3280, section 4.1.2.4, rules (c) and (d), which that
 * Security applies to PrintableString values: upper case, white space at
 * the ends removed and runs of it made one space.
 */

#include "Security.h"
#include "SecInternal.h"
#include <errno.h>
#include <limits.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include "DERReader.h"

CFDataRef _SecCertificateGetDERData(SecCertificateRef certificate);

const CFStringRef kSecPropertyKeyType = CFSTR("type");
const CFStringRef kSecPropertyKeyLabel = CFSTR("label");
const CFStringRef kSecPropertyKeyLocalizedLabel = CFSTR("localized label");
const CFStringRef kSecPropertyKeyValue = CFSTR("value");
const CFStringRef kSecPropertyTypeNumber = CFSTR("number");

const CFStringRef kSecOIDX509V1ValidityNotBefore = CFSTR("2.16.840.1.113741.2.1.1.1.6");
const CFStringRef kSecOIDX509V1ValidityNotAfter = CFSTR("2.16.840.1.113741.2.1.1.1.7");

static void setError(CFErrorRef *error, OSStatus status) {
    if (error != NULL)
        *error = CFErrorCreate(NULL, kCFErrorDomainOSStatus, status, NULL);
}

/* The fields of the TBSCertificate read here. */
typedef struct {
    der_item_t serial, issuer, validity, subject;
} fields_t;

static bool parseFields(SecCertificateRef certificate, fields_t *f) {
    CFDataRef der = certificate != NULL ? _SecCertificateGetDERData(certificate) : NULL;
    der_t d, t;
    der_item_t cert, item;
    int field = 0;

    memset(f, 0, sizeof(*f));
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
    /* version (optional), serialNumber, signature, issuer, validity, subject */
    while (field < 5 && derNext(&t, &item)) {
        if (field == 0 && item.tag == kTagVersion)
            continue;
        switch (++field) {
        case 1: f->serial = item; break;
        case 3: f->issuer = item; break;
        case 4: f->validity = item; break;
        case 5: f->subject = item; break;
        }
    }
    return field == 5 && f->serial.tag == kTagInteger && f->issuer.tag == kTagSequence &&
        f->validity.tag == kTagSequence && f->subject.tag == kTagSequence;
}

CFDataRef SecCertificateCopySerialNumberData(SecCertificateRef certificate, CFErrorRef *error) {
    fields_t f;

    if (!parseFields(certificate, &f)) {
        setError(error, certificate == NULL ? errSecParam : errSecDecode);
        return NULL;
    }
    return CFDataCreate(NULL, f.serial.data, (CFIndex)f.serial.length);
}

/* ---- Normalized names ---- */

static void appendHeader(CFMutableDataRef out, uint8_t tag, size_t length) {
    uint8_t header[1 + 1 + sizeof(size_t)];
    size_t n = 0, i;

    header[n++] = tag;
    if (length < 0x80)
        header[n++] = (uint8_t)length;
    else {
        size_t bytes = 0;
        for (size_t l = length; l != 0; l >>= 8)
            bytes++;
        header[n++] = (uint8_t)(0x80 | bytes);
        for (i = bytes; i > 0; i--)
            header[n++] = (uint8_t)(length >> (8 * (i - 1)));
    }
    CFDataAppendBytes(out, header, (CFIndex)n);
}

static void appendItem(CFMutableDataRef out, uint8_t tag, const void *bytes, size_t length) {
    appendHeader(out, tag, length);
    if (length > 0)
        CFDataAppendBytes(out, bytes, (CFIndex)length);
}

static bool isBlank(uint8_t c) {
    return c == ' ' || c == '\t';
}

/* A PrintableString's value normalized. */
static CFDataRef copyNormalizedPrintable(const der_item_t *value) {
    CFMutableDataRef out = CFDataCreateMutable(NULL, 0);
    bool blank = false;

    for (size_t i = 0; i < value->length; i++) {
        uint8_t c = value->data[i];
        if (isBlank(c)) {
            blank = CFDataGetLength(out) > 0;
            continue;
        }
        if (blank) {
            uint8_t space = ' ';
            CFDataAppendBytes(out, &space, 1);
            blank = false;
        }
        if (c >= 'a' && c <= 'z')
            c = (uint8_t)(c - 'a' + 'A');
        CFDataAppendBytes(out, &c, 1);
    }
    return out;
}

/* The Name's RDNSequence, each PrintableString normalized, re-encoded;
   NULL when it is malformed. */
static CFDataRef copyNormalizedName(const der_item_t *name) {
    CFMutableDataRef rdns = CFDataCreateMutable(NULL, 0), result = NULL;
    der_t list = derContents(name);
    der_item_t rdn;

    while (derNext(&list, &rdn)) {
        CFMutableDataRef atvs = CFDataCreateMutable(NULL, 0);
        der_t set = derContents(&rdn);
        der_item_t atv;

        if (rdn.tag != kTagSet || rdn.length == 0) {
            CFRelease(atvs);
            goto out;
        }
        while (derNext(&set, &atv)) {
            der_t pair = derContents(&atv);
            der_item_t type, value;
            CFMutableDataRef body;

            if (atv.tag != kTagSequence || !derNext(&pair, &type) || type.tag != kTagOID ||
                type.length == 0 || !derNext(&pair, &value)) {
                CFRelease(atvs);
                goto out;
            }
            body = CFDataCreateMutable(NULL, 0);
            appendItem(body, type.tag, type.data, type.length);
            if (value.tag == kTagPrintableString) {
                CFDataRef normalized = copyNormalizedPrintable(&value);
                appendItem(body, value.tag, CFDataGetBytePtr(normalized), (size_t)CFDataGetLength(normalized));
                CFRelease(normalized);
            } else
                appendItem(body, value.tag, value.data, value.length);
            appendItem(atvs, kTagSequence, CFDataGetBytePtr(body), (size_t)CFDataGetLength(body));
            CFRelease(body);
        }
        appendItem(rdns, kTagSet, CFDataGetBytePtr(atvs), (size_t)CFDataGetLength(atvs));
        CFRelease(atvs);
    }
    result = CFDataCreateMutable(NULL, 0);
    appendItem(result, kTagSequence, CFDataGetBytePtr(rdns), (size_t)CFDataGetLength(rdns));
out:
    CFRelease(rdns);
    return result;
}

CFDataRef SecCertificateCopyNormalizedIssuerSequence(SecCertificateRef certificate) {
    fields_t f;
    return parseFields(certificate, &f) ? copyNormalizedName(&f.issuer) : NULL;
}

CFDataRef SecCertificateCopyNormalizedSubjectSequence(SecCertificateRef certificate) {
    fields_t f;
    return parseFields(certificate, &f) ? copyNormalizedName(&f.subject) : NULL;
}

/* "The format of this string may change" (SecCertificate.h): the
   certificate's subject summary. */
CFStringRef SecCertificateCopyLongDescription(CFAllocatorRef alloc, SecCertificateRef certificate, CFErrorRef *error) {
    CFStringRef summary;

    if (certificate == NULL) {
        setError(error, errSecParam);
        return NULL;
    }
    summary = SecCertificateCopySubjectSummary(certificate);
    if (summary == NULL)
        setError(error, errSecDecode);
    return summary;
}

/* ---- SecCertificateCopyValues ---- */

static void addDate(CFMutableDictionaryRef values, CFStringRef oid, CFStringRef label, const der_item_t *time) {
    CFAbsoluteTime when;
    CFNumberRef number;

    if (!_SecDERParseTime(time, &when))
        return;
    number = CFNumberCreate(NULL, kCFNumberDoubleType, &when);
    const void *keys[] = { kSecPropertyKeyType, kSecPropertyKeyLabel, kSecPropertyKeyLocalizedLabel, kSecPropertyKeyValue };
    const void *items[] = { kSecPropertyTypeNumber, label, label, number };
    CFDictionaryRef entry = CFDictionaryCreate(NULL, keys, items, 4, &kCFTypeDictionaryKeyCallBacks,
        &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(values, oid, entry);
    CFRelease(entry);
    CFRelease(number);
}

static bool wanted(CFArrayRef keys, CFStringRef oid) {
    return keys == NULL || CFArrayContainsValue(keys, CFRangeMake(0, CFArrayGetCount(keys)), oid);
}

/* The validity dates; the other OIDs are not given yet. */
CFDictionaryRef SecCertificateCopyValues(SecCertificateRef certificate, CFArrayRef keys, CFErrorRef *error) {
    CFMutableDictionaryRef values;
    der_item_t notBefore, notAfter;
    fields_t f;
    der_t validity;

    if (!parseFields(certificate, &f)) {
        setError(error, certificate == NULL ? errSecParam : errSecDecode);
        return NULL;
    }
    validity = derContents(&f.validity);
    if (!derNext(&validity, &notBefore) || !derNext(&validity, &notAfter)) {
        setError(error, errSecDecode);
        return NULL;
    }
    values = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    if (wanted(keys, kSecOIDX509V1ValidityNotBefore))
        addDate(values, kSecOIDX509V1ValidityNotBefore, CFSTR("Not Valid Before"), &notBefore);
    if (wanted(keys, kSecOIDX509V1ValidityNotAfter))
        addDate(values, kSecOIDX509V1ValidityNotAfter, CFSTR("Not Valid After"), &notAfter);
    return values;
}

/* ---- App translocation ---- */

/* Minkar does not translocate apps, so no path is translocated. As
   SecTranslocate.h documents: NULL with a POSIX error (EINVAL for a broken
   argument, ENOENT for a path that does not exist, EPERM for one that
   cannot be read), or else the path itself, retained, for a path that is
   not translocated. */
static void setPOSIXError(CFErrorRef *error, int code) {
    if (error != NULL)
        *error = CFErrorCreate(NULL, kCFErrorDomainPOSIX, code, NULL);
}

CFURLRef SecTranslocateCreateOriginalPathForURL(CFURLRef translocatedPath, CFErrorRef *error) {
    char path[PATH_MAX];
    struct stat st;

    if (translocatedPath == NULL ||
        !CFURLGetFileSystemRepresentation(translocatedPath, true, (UInt8 *)path, sizeof(path))) {
        setPOSIXError(error, EINVAL);
        return NULL;
    }
    if (stat(path, &st) != 0) {
        setPOSIXError(error, errno == ENOENT || errno == ENOTDIR ? ENOENT : EPERM);
        return NULL;
    }
    if (access(path, R_OK) != 0) {
        setPOSIXError(error, EPERM);
        return NULL;
    }
    return CFRetain(translocatedPath);
}
