/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ICC profiles. Written in a clean room (group cr/iina-utm-libs, 19 Dec
 * 2026) from the public documentation of ColorSyncProfile
 * (ColorSyncProfileGetTypeID, ColorSyncProfileCreate,
 * ColorSyncProfileCreateWithName, ColorSyncProfileCreateWithDisplayID,
 * ColorSyncProfileCopyData, ColorSyncProfileContainsTag,
 * ColorSyncProfileCopyTag, the profile names and the tag signatures) and
 * the ICC's specification, ICC.1:2010 (the header, section 7.2, and the
 * tag table, section 7.3); UTM imports what it reads a display's
 * primaries and white point with.
 */

#ifndef _COLORSYNC_COLORSYNCPROFILE_H_
#define _COLORSYNC_COLORSYNCPROFILE_H_

#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

CF_IMPLICIT_BRIDGING_ENABLED
CF_ASSUME_NONNULL_BEGIN

typedef const struct ColorSyncProfile *ColorSyncProfileRef;

CFTypeID ColorSyncProfileGetTypeID(void);

/* A profile from its data: NULL, with an error, for data that is no ICC
   profile. */
ColorSyncProfileRef _Nullable ColorSyncProfileCreate(CFDataRef data, CFErrorRef _Nullable *_Nullable error);

/* A system profile by name (kColorSyncGenericRGBProfile; a Core Graphics
   color space name is taken too). */
ColorSyncProfileRef _Nullable ColorSyncProfileCreateWithName(CFStringRef name);

/* A display's profile (0: the main display); NULL for no display. */
ColorSyncProfileRef _Nullable ColorSyncProfileCreateWithDisplayID(uint32_t displayID);

CFDataRef _Nullable ColorSyncProfileCopyData(ColorSyncProfileRef prof, CFErrorRef _Nullable *_Nullable error);

/* A tag, by its signature (one of the kColorSyncSig...Tag constants, or
   the tag's four characters): its whole element, type signature first. */
bool ColorSyncProfileContainsTag(ColorSyncProfileRef prof, CFStringRef signature);
CFDataRef _Nullable ColorSyncProfileCopyTag(ColorSyncProfileRef prof, CFStringRef signature);

extern const CFStringRef kColorSyncGenericRGBProfile;

extern const CFStringRef kColorSyncSigRedColorantTag;
extern const CFStringRef kColorSyncSigGreenColorantTag;
extern const CFStringRef kColorSyncSigBlueColorantTag;
extern const CFStringRef kColorSyncSigMediaWhitePointTag;

CF_ASSUME_NONNULL_END
CF_IMPLICIT_BRIDGING_DISABLED

#ifdef __cplusplus
}
#endif

#endif /* !_COLORSYNC_COLORSYNCPROFILE_H_ */
