/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Noisy stubs (16 Dec 2026) for the HITheme menu and text-box drawing
 * LibreOffice links: each logs once and does nothing, answering
 * unimpErr. The menu drawing follows, written from the documentation.
 * No header declares them yet; their types come with that work.
 */

#include <CoreServices/CoreServices.h>
#include <CoreGraphics/CoreGraphics.h>
#include <minkar/stub.h>

OSStatus HIThemeDrawMenuBackground(const CGRect *inMenuRect, const void *inMenuDrawInfo, CGContextRef inContext,
                                   UInt32 inOrientation);
OSStatus HIThemeDrawMenuItem(const CGRect *inMenuRect, const CGRect *inItemRect, const void *inItemDrawInfo,
                             CGContextRef inContext, UInt32 inOrientation, CGRect *outContentRect);
OSStatus HIThemeDrawTextBox(CFTypeRef inString, const CGRect *inBounds, void *inTextInfo, CGContextRef inContext,
                            UInt32 inOrientation);

OSStatus HIThemeDrawMenuBackground(const CGRect *inMenuRect, const void *inMenuDrawInfo, CGContextRef inContext,
                                   UInt32 inOrientation) {
    MINKAR_STUB();
    return unimpErr;
}

OSStatus HIThemeDrawMenuItem(const CGRect *inMenuRect, const CGRect *inItemRect, const void *inItemDrawInfo,
                             CGContextRef inContext, UInt32 inOrientation, CGRect *outContentRect) {
    MINKAR_STUB();
    return unimpErr;
}

OSStatus HIThemeDrawTextBox(CFTypeRef inString, const CGRect *inBounds, void *inTextInfo, CGContextRef inContext,
                            UInt32 inOrientation) {
    MINKAR_STUB();
    return unimpErr;
}
