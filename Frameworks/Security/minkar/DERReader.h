/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A small DER reader (X.690), for the certificate fields and the CMS
 * attributes that code signing reads.
 */

#ifndef _SECURITY_DERREADER_H_
#define _SECURITY_DERREADER_H_

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

typedef struct {
    const uint8_t *p, *end;
} der_t;

typedef struct {
    uint8_t tag;
    const uint8_t *data;
    size_t length;
} der_item_t;

/* The next element (tag, length, contents) of d; false at its end or if it
   is malformed. Only one-byte tags, which is all X.509 uses. */
static inline bool derNext(der_t *d, der_item_t *item) {
    size_t length;
    if (d->end - d->p < 2)
        return false;
    item->tag = *d->p++;
    length = *d->p++;
    if (length & 0x80) {
        unsigned n = length & 0x7f;
        if (n == 0 || n > sizeof(size_t) || (size_t)(d->end - d->p) < n)
            return false;
        for (length = 0; n > 0; n--)
            length = (length << 8) | *d->p++;
    }
    if ((size_t)(d->end - d->p) < length)
        return false;
    item->data = d->p;
    item->length = length;
    d->p += length;
    return true;
}

static inline der_t derContents(const der_item_t *item) {
    der_t d = { item->data, item->data + item->length };
    return d;
}

enum {
    kTagBoolean = 0x01, kTagInteger = 0x02, kTagOctetString = 0x04, kTagOID = 0x06, kTagUTF8String = 0x0c,
    kTagPrintableString = 0x13, kTagT61String = 0x14, kTagIA5String = 0x16,
    kTagUTCTime = 0x17, kTagGeneralizedTime = 0x18, kTagUniversalString = 0x1c, kTagBMPString = 0x1e,
    kTagSequence = 0x30, kTagSet = 0x31,
    kTagVersion = 0xa0, kTagExtensions = 0xa3, kTagRFC822Name = 0x81
};

static inline bool derOIDEqual(const der_item_t *item, const uint8_t *oid, size_t oidLength) {
    return item->tag == kTagOID && item->length == oidLength && memcmp(item->data, oid, oidLength) == 0;
}

/* A UTCTime or GeneralizedTime in UTC as an absolute time (CertFields.c). */
#include <CoreFoundation/CFDate.h>
bool _SecDERParseTime(const der_item_t *item, CFAbsoluteTime *when);

#endif
