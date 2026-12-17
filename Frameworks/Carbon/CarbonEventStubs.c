/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Noisy stubs (16 Dec 2026) for the Carbon Event Manager functions and
 * the HITheme menu and text-box drawing LibreOffice links: each logs once
 * and does nothing, answering unimpErr (or no target). A first step: the
 * Event Manager (handlers, the dispatcher target, event parameters, hot
 * keys) and the menu drawing follow, written from the documentation.
 * No header declares them yet; their types come with that work.
 */

#include <CoreServices/CoreServices.h>
#include <CoreGraphics/CoreGraphics.h>
#include <minkar/stub.h>

void *GetEventDispatcherTarget(void);
OSStatus InstallEventHandler(void *inTarget, void *inHandler, ItemCount inNumTypes, const void *inList,
                             void *inUserData, void **outRef);
OSStatus RemoveEventHandler(void *inHandlerRef);
OSStatus GetEventParameter(void *inEvent, OSType inName, OSType inDesiredType, OSType *outActualType,
                           ByteCount inBufferSize, ByteCount *outActualSize, void *outData);
OSStatus RegisterEventHotKey(UInt32 inHotKeyCode, UInt32 inHotKeyModifiers, UInt64 inHotKeyID, void *inTarget,
                             OptionBits inOptions, void **outRef);
OSStatus HIThemeDrawMenuBackground(const CGRect *inMenuRect, const void *inMenuDrawInfo, CGContextRef inContext,
                                   UInt32 inOrientation);
OSStatus HIThemeDrawMenuItem(const CGRect *inMenuRect, const CGRect *inItemRect, const void *inItemDrawInfo,
                             CGContextRef inContext, UInt32 inOrientation, CGRect *outContentRect);
OSStatus HIThemeDrawTextBox(CFTypeRef inString, const CGRect *inBounds, void *inTextInfo, CGContextRef inContext,
                            UInt32 inOrientation);

void *GetEventDispatcherTarget(void) {
    MINKAR_STUB();
    return NULL;
}

OSStatus InstallEventHandler(void *inTarget, void *inHandler, ItemCount inNumTypes, const void *inList,
                             void *inUserData, void **outRef) {
    MINKAR_STUB();
    if (outRef != NULL)
        *outRef = NULL;
    return unimpErr;
}

OSStatus RemoveEventHandler(void *inHandlerRef) {
    MINKAR_STUB();
    return unimpErr;
}

OSStatus GetEventParameter(void *inEvent, OSType inName, OSType inDesiredType, OSType *outActualType,
                           ByteCount inBufferSize, ByteCount *outActualSize, void *outData) {
    MINKAR_STUB();
    return unimpErr;
}

OSStatus RegisterEventHotKey(UInt32 inHotKeyCode, UInt32 inHotKeyModifiers, UInt64 inHotKeyID, void *inTarget,
                             OptionBits inOptions, void **outRef) {
    MINKAR_STUB();
    if (outRef != NULL)
        *outRef = NULL;
    return unimpErr;
}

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
