/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See ColorSyncProfile.h. A profile holds its ICC data; the system's and
 * the displays' profiles are Core Graphics' (CGColorSpaceCopyICCData of
 * the named space, or of CGDisplayCopyColorSpace's).
 */

#include <ColorSync/ColorSyncProfile.h>
#include <ColorSync/ColorSyncDevice.h>
#include <CoreFoundation/CFRuntime.h>
#include <CoreGraphics/CGColorSpace.h>
#include <dispatch/dispatch.h>
#include <minkar/stub.h>
#include <string.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the strings of kColorSyncGenericRGBProfile
   and of the four tag signatures: the documentation gives the names, not
   the strings. Each holds its own name (decided 16 Dec 2026); the tags'
   ICC signatures, which ColorSyncProfileCopyTag looks for, are ICC.1's.
   Searched for in group cr/unsourced-11 (21 Dec 2026) without a source; not
   searched again (Docs/Licensing.md). */
const CFStringRef kColorSyncGenericRGBProfile = CFSTR("kColorSyncGenericRGBProfile");
const CFStringRef kColorSyncSigRedColorantTag = CFSTR("kColorSyncSigRedColorantTag");
const CFStringRef kColorSyncSigGreenColorantTag = CFSTR("kColorSyncSigGreenColorantTag");
const CFStringRef kColorSyncSigBlueColorantTag = CFSTR("kColorSyncSigBlueColorantTag");
const CFStringRef kColorSyncSigMediaWhitePointTag = CFSTR("kColorSyncSigMediaWhitePointTag");

struct ColorSyncProfile {
    CFRuntimeBase base;
    CFDataRef data;
};

static CFTypeID profileTypeID;

static void profileFinalize(CFTypeRef cf) {
    struct ColorSyncProfile *p = (struct ColorSyncProfile *)cf;
    if (p->data != NULL)
        CFRelease(p->data);
}

static Boolean profileEqual(CFTypeRef a, CFTypeRef b) {
    return CFEqual(((const struct ColorSyncProfile *)a)->data, ((const struct ColorSyncProfile *)b)->data);
}

static CFHashCode profileHash(CFTypeRef cf) {
    return CFHash(((const struct ColorSyncProfile *)cf)->data);
}

static CFStringRef profileDescribe(CFTypeRef cf) {
    return CFStringCreateWithFormat(NULL, NULL, CFSTR("<ColorSyncProfile %p, %ld bytes>"), cf,
                                    (long)CFDataGetLength(((const struct ColorSyncProfile *)cf)->data));
}

static const CFRuntimeClass profileClass = {
    0, "ColorSyncProfile", NULL, NULL, profileFinalize, profileEqual, profileHash, NULL, profileDescribe
};

CFTypeID ColorSyncProfileGetTypeID(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ profileTypeID = _CFRuntimeRegisterClass(&profileClass); });
    return profileTypeID;
}

static uint32_t be32(const uint8_t *p) {
    return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3];
}

/* ICC.1, section 7.2: a header of 128 bytes whose first word is the
   profile's size and whose bytes 36 to 39 are 'acsp'; the tag table
   (section 7.3) follows it, a count and then twelve bytes a tag. */
#define ICC_HEADER 128
#define ICC_MAGIC 0x61637370u /* 'acsp' */

static bool isProfile(CFDataRef data) {
    if (data == NULL || CFGetTypeID(data) != CFDataGetTypeID())
        return false;
    CFIndex length = CFDataGetLength(data);
    const uint8_t *bytes = CFDataGetBytePtr(data);
    if (length < ICC_HEADER + 4 || be32(bytes + 36) != ICC_MAGIC || be32(bytes) > (uint32_t)length)
        return false;
    uint32_t count = be32(bytes + ICC_HEADER);
    return (uint64_t)ICC_HEADER + 4 + (uint64_t)count * 12 <= (uint64_t)length;
}

static ColorSyncProfileRef createProfile(CFDataRef data) {
    size_t extra = sizeof(struct ColorSyncProfile) - sizeof(CFRuntimeBase);
    struct ColorSyncProfile *p =
        (struct ColorSyncProfile *)_CFRuntimeCreateInstance(NULL, ColorSyncProfileGetTypeID(), extra, NULL);
    if (p == NULL)
        return NULL;
    p->data = CFDataCreateCopy(NULL, data);
    return p;
}

ColorSyncProfileRef ColorSyncProfileCreate(CFDataRef data, CFErrorRef *error) {
    if (error != NULL)
        *error = NULL;
    if (!isProfile(data)) {
        if (error != NULL)
            *error = CFErrorCreate(NULL, kCFErrorDomainOSStatus, -50 /* paramErr */, NULL);
        return NULL;
    }
    return createProfile(data);
}

static ColorSyncProfileRef createFromSpace(CGColorSpaceRef space) {
    if (space == NULL)
        return NULL;
    CFDataRef data = CGColorSpaceCopyICCData(space);
    CGColorSpaceRelease(space);
    if (data == NULL)
        return NULL;
    ColorSyncProfileRef profile = isProfile(data) ? createProfile(data) : NULL;
    CFRelease(data);
    return profile;
}

ColorSyncProfileRef ColorSyncProfileCreateWithName(CFStringRef name) {
    if (name == NULL)
        return NULL;
    if (CFEqual(name, kColorSyncGenericRGBProfile))
        name = kCGColorSpaceGenericRGB;
    return createFromSpace(CGColorSpaceCreateWithName(name));
}

ColorSyncProfileRef ColorSyncProfileCreateWithDisplayID(uint32_t displayID) {
    CGDirectDisplayID display = displayID != 0 ? displayID : CGMainDisplayID();
    CGDirectDisplayID displays[32];
    uint32_t count = 0;
    if (CGGetOnlineDisplayList(32, displays, &count) != kCGErrorSuccess)
        return NULL;
    for (uint32_t i = 0; i < count; i++)
        if (displays[i] == display)
            return createFromSpace(CGDisplayCopyColorSpace(display));
    return NULL;
}

CFDataRef ColorSyncProfileCopyData(ColorSyncProfileRef prof, CFErrorRef *error) {
    if (error != NULL)
        *error = NULL;
    if (prof == NULL)
        return NULL;
    return CFRetain(prof->data);
}

/* The tag's ICC signature: the constants' (ICC.1, section 9.2:
   redColorantTag 'rXYZ', greenColorantTag 'gXYZ', blueColorantTag 'bXYZ',
   mediaWhitePointTag 'wtpt'), or a string of four characters. */
static bool tagSignature(CFStringRef signature, uint32_t *out) {
    static const struct { const CFStringRef *name; uint32_t signature; } known[] = {
        { &kColorSyncSigRedColorantTag, 0x7258595Au },
        { &kColorSyncSigGreenColorantTag, 0x6758595Au },
        { &kColorSyncSigBlueColorantTag, 0x6258595Au },
        { &kColorSyncSigMediaWhitePointTag, 0x77747074u },
    };
    if (signature == NULL)
        return false;
    for (size_t i = 0; i < sizeof(known) / sizeof(known[0]); i++)
        if (CFEqual(signature, *known[i].name)) {
            *out = known[i].signature;
            return true;
        }
    char chars[8];
    if (CFStringGetLength(signature) != 4 ||
        !CFStringGetCString(signature, chars, sizeof(chars), kCFStringEncodingASCII))
        return false;
    *out = (uint32_t)(uint8_t)chars[0] << 24 | (uint32_t)(uint8_t)chars[1] << 16 |
           (uint32_t)(uint8_t)chars[2] << 8 | (uint8_t)chars[3];
    return true;
}

static bool findTag(ColorSyncProfileRef prof, CFStringRef signature, CFRange *range) {
    uint32_t wanted;
    if (prof == NULL || !tagSignature(signature, &wanted))
        return false;
    CFIndex length = CFDataGetLength(prof->data);
    const uint8_t *bytes = CFDataGetBytePtr(prof->data);
    uint32_t count = be32(bytes + ICC_HEADER);
    for (uint32_t i = 0; i < count; i++) {
        const uint8_t *entry = bytes + ICC_HEADER + 4 + 12 * (size_t)i;
        if (be32(entry) != wanted)
            continue;
        uint32_t offset = be32(entry + 4), size = be32(entry + 8);
        if ((uint64_t)offset + size > (uint64_t)length)
            return false;
        *range = CFRangeMake(offset, size);
        return true;
    }
    return false;
}

bool ColorSyncProfileContainsTag(ColorSyncProfileRef prof, CFStringRef signature) {
    CFRange range;
    return findTag(prof, signature, &range);
}

CFDataRef ColorSyncProfileCopyTag(ColorSyncProfileRef prof, CFStringRef signature) {
    CFRange range;
    if (!findTag(prof, signature, &range))
        return NULL;
    return CFDataCreate(NULL, CFDataGetBytePtr(prof->data) + range.location, range.length);
}

/* No device registers a profile with ColorSync on Minkar (the displays'
   are made by Core Graphics, and nothing else has one): there is nothing
   to go through, and the callback is never called. */
void ColorSyncIterateDeviceProfiles(ColorSyncDeviceProfileIterateCallback callBack, void *userInfo) {
    (void)callBack;
    (void)userInfo;
    MINKAR_STUB();
}
