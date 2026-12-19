/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * VTPixelTransferSession: an image copied into another pixel buffer, in
 * that buffer's pixel format and size, by swscale (VTDecoder.c's
 * _VTTransferImage). The session keeps swscale's context between images.
 *
 * Its properties (group cr/iina-utm-libs, 19 Dec 2026, from the public
 * documentation of kVTPixelTransferPropertyKey_ScalingMode,
 * _DestinationColorPrimaries, _DestinationTransferFunction and
 * _DestinationYCbCrMatrix): the destination's Y'CbCr matrix is the one
 * swscale converts into. swscale converts neither primaries nor transfer
 * functions, so a destination's that differs from the source's makes the
 * transfer fail (kVTPixelTransferNotSupportedErr); one that does not, or
 * a source that names none, labels the destination. The scaling mode
 * kVTScalingMode_CropSourceToCleanAperture is the whole image unless the
 * source's clean aperture is smaller, which is not done (the same error).
 */

#include "VTSession.h"
#include <CoreFoundation/CFRuntime.h>
#include <dispatch/dispatch.h>
#include <pthread.h>

struct SwsContext;
OSStatus _VTTransferImage(struct SwsContext **cache, CVPixelBufferRef source, CVPixelBufferRef destination);
void _VTFreeScaler(struct SwsContext *sws);

struct OpaqueVTPixelTransferSession {
    CFRuntimeBase base;
    pthread_mutex_t lock;
    struct SwsContext *sws;
    Boolean invalid;
    CFMutableDictionaryRef properties;
};

/* MINKAR-INTERFACE-UNSOURCED: the strings of these keys and of the
   scaling mode: the documentation gives the names, not the strings. Each
   holds its own name (decided 16 Dec 2026). */
const CFStringRef kVTPixelTransferPropertyKey_ScalingMode = CFSTR("kVTPixelTransferPropertyKey_ScalingMode");
const CFStringRef kVTPixelTransferPropertyKey_DestinationColorPrimaries =
    CFSTR("kVTPixelTransferPropertyKey_DestinationColorPrimaries");
const CFStringRef kVTPixelTransferPropertyKey_DestinationTransferFunction =
    CFSTR("kVTPixelTransferPropertyKey_DestinationTransferFunction");
const CFStringRef kVTPixelTransferPropertyKey_DestinationYCbCrMatrix =
    CFSTR("kVTPixelTransferPropertyKey_DestinationYCbCrMatrix");
const CFStringRef kVTScalingMode_CropSourceToCleanAperture = CFSTR("kVTScalingMode_CropSourceToCleanAperture");

static void finalize(CFTypeRef cf) {
    VTPixelTransferSessionRef s = (VTPixelTransferSessionRef)cf;
    _VTFreeScaler(s->sws);
    if (s->properties != NULL)
        CFRelease(s->properties);
    pthread_mutex_destroy(&s->lock);
}

static const CFRuntimeClass transferClass = { 0, "VTPixelTransferSession", NULL, NULL, finalize, NULL, NULL, NULL, NULL };

CFTypeID VTPixelTransferSessionGetTypeID(void) {
    static CFTypeID typeID;
    static dispatch_once_t once;

    dispatch_once(&once, ^{ typeID = _CFRuntimeRegisterClass(&transferClass); });
    return typeID;
}

OSStatus VTPixelTransferSessionCreate(CFAllocatorRef allocator, VTPixelTransferSessionRef *pixelTransferSessionOut) {
    if (pixelTransferSessionOut == NULL)
        return kVTParameterErr;
    VTPixelTransferSessionRef s = (VTPixelTransferSessionRef)_CFRuntimeCreateInstance(
        allocator, VTPixelTransferSessionGetTypeID(), sizeof(*s) - sizeof(CFRuntimeBase), NULL);
    *pixelTransferSessionOut = s;
    if (s == NULL)
        return kVTAllocationFailedErr;
    pthread_mutex_init(&s->lock, NULL);
    s->properties = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    return noErr;
}

Boolean _VTIsPixelTransferSession(CFTypeRef cf) {
    return cf != NULL && CFGetTypeID(cf) == VTPixelTransferSessionGetTypeID();
}

static Boolean isTransferKey(CFStringRef key) {
    return CFEqual(key, kVTPixelTransferPropertyKey_ScalingMode) ||
           CFEqual(key, kVTPixelTransferPropertyKey_DestinationColorPrimaries) ||
           CFEqual(key, kVTPixelTransferPropertyKey_DestinationTransferFunction) ||
           CFEqual(key, kVTPixelTransferPropertyKey_DestinationYCbCrMatrix);
}

/* For VTSessionSetProperty and VTSessionCopyProperty. A NULL value
   removes the property. */
OSStatus _VTPixelTransferSessionSetProperty(CFTypeRef cf, CFStringRef key, CFTypeRef value) {
    VTPixelTransferSessionRef s = (VTPixelTransferSessionRef)cf;
    if (!isTransferKey(key))
        return kVTPropertyNotSupportedErr;
    if (value != NULL && CFGetTypeID(value) != CFStringGetTypeID())
        return kVTParameterErr;
    pthread_mutex_lock(&s->lock);
    OSStatus status = noErr;
    if (s->invalid)
        status = kVTInvalidSessionErr;
    else if (value == NULL)
        CFDictionaryRemoveValue(s->properties, key);
    else
        CFDictionarySetValue(s->properties, key, value);
    pthread_mutex_unlock(&s->lock);
    return status;
}

OSStatus _VTPixelTransferSessionCopyProperty(CFTypeRef cf, CFStringRef key, CFTypeRef *value) {
    VTPixelTransferSessionRef s = (VTPixelTransferSessionRef)cf;
    if (!isTransferKey(key))
        return kVTPropertyNotSupportedErr;
    pthread_mutex_lock(&s->lock);
    CFTypeRef v = CFDictionaryGetValue(s->properties, key);
    *value = v != NULL ? CFRetain(v) : NULL;
    pthread_mutex_unlock(&s->lock);
    return s->invalid ? kVTInvalidSessionErr : noErr;
}

/* Whether the destination's primaries or transfer function, if asked
   for, need a conversion swscale does not do. */
static Boolean needsConversion(CFDictionaryRef properties, CVPixelBufferRef source, CFStringRef property,
                               CFStringRef attachment) {
    CFTypeRef wanted = CFDictionaryGetValue(properties, property);
    if (wanted == NULL)
        return false;
    CFTypeRef has = CVBufferGetAttachment(source, attachment, NULL);
    return has != NULL && !CFEqual(has, wanted);
}

/* The source's clean aperture, when it is smaller than the image. */
static Boolean hasSmallerCleanAperture(CVPixelBufferRef source) {
    CFTypeRef aperture = CVBufferGetAttachment(source, kCVImageBufferCleanApertureKey, NULL);
    if (aperture == NULL || CFGetTypeID(aperture) != CFDictionaryGetTypeID())
        return false;
    CGRect clean = CVImageBufferGetCleanRect(source);
    return clean.size.width < (CGFloat)CVPixelBufferGetWidth(source) ||
           clean.size.height < (CGFloat)CVPixelBufferGetHeight(source);
}

static void label(CFDictionaryRef properties, CVPixelBufferRef destination, CFStringRef property,
                  CFStringRef attachment) {
    CFTypeRef value = CFDictionaryGetValue(properties, property);
    if (value != NULL)
        CVBufferSetAttachment(destination, attachment, value, kCVAttachmentMode_ShouldPropagate);
}

static OSStatus transfer(VTPixelTransferSessionRef session, CVPixelBufferRef source, CVPixelBufferRef destination) {
    if (session->invalid)
        return kVTInvalidSessionErr;
    if (source == NULL || destination == NULL || CFGetTypeID(source) != CVPixelBufferGetTypeID() ||
        CFGetTypeID(destination) != CVPixelBufferGetTypeID())
        return kVTParameterErr;
    CFDictionaryRef p = session->properties;
    if (needsConversion(p, source, kVTPixelTransferPropertyKey_DestinationColorPrimaries,
                        kCVImageBufferColorPrimariesKey) ||
        needsConversion(p, source, kVTPixelTransferPropertyKey_DestinationTransferFunction,
                        kCVImageBufferTransferFunctionKey))
        return kVTPixelTransferNotSupportedErr;
    CFTypeRef mode = CFDictionaryGetValue(p, kVTPixelTransferPropertyKey_ScalingMode);
    if (mode != NULL && CFEqual(mode, kVTScalingMode_CropSourceToCleanAperture) && hasSmallerCleanAperture(source))
        return kVTPixelTransferNotSupportedErr;
    /* The matrix swscale converts into is the destination's. */
    label(p, destination, kVTPixelTransferPropertyKey_DestinationYCbCrMatrix, kCVImageBufferYCbCrMatrixKey);
    OSStatus status = _VTTransferImage(&session->sws, source, destination);
    if (status != noErr)
        return status;
    label(p, destination, kVTPixelTransferPropertyKey_DestinationColorPrimaries, kCVImageBufferColorPrimariesKey);
    label(p, destination, kVTPixelTransferPropertyKey_DestinationTransferFunction, kCVImageBufferTransferFunctionKey);
    label(p, destination, kVTPixelTransferPropertyKey_DestinationYCbCrMatrix, kCVImageBufferYCbCrMatrixKey);
    return noErr;
}

OSStatus VTPixelTransferSessionTransferImage(VTPixelTransferSessionRef session, CVPixelBufferRef sourceBuffer,
                                             CVPixelBufferRef destinationBuffer) {
    if (session == NULL || CFGetTypeID(session) != VTPixelTransferSessionGetTypeID())
        return kVTParameterErr;
    pthread_mutex_lock(&session->lock);
    OSStatus status = transfer(session, sourceBuffer, destinationBuffer);
    pthread_mutex_unlock(&session->lock);
    return status;
}

void VTPixelTransferSessionInvalidate(VTPixelTransferSessionRef session) {
    if (session == NULL || CFGetTypeID(session) != VTPixelTransferSessionGetTypeID())
        return;
    pthread_mutex_lock(&session->lock);
    session->invalid = true;
    _VTFreeScaler(session->sws);
    session->sws = NULL;
    pthread_mutex_unlock(&session->lock);
}
