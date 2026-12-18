/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * VTPixelTransferSession: an image copied into another pixel buffer, in
 * that buffer's pixel format and size, by swscale (VTDecoder.c's
 * _VTTransferImage). The session keeps swscale's context between images.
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
};

static void finalize(CFTypeRef cf) {
    VTPixelTransferSessionRef s = (VTPixelTransferSessionRef)cf;
    _VTFreeScaler(s->sws);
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
    return noErr;
}

OSStatus VTPixelTransferSessionTransferImage(VTPixelTransferSessionRef session, CVPixelBufferRef sourceBuffer,
                                             CVPixelBufferRef destinationBuffer) {
    if (session == NULL || CFGetTypeID(session) != VTPixelTransferSessionGetTypeID())
        return kVTParameterErr;
    pthread_mutex_lock(&session->lock);
    OSStatus status = session->invalid ? kVTInvalidSessionErr
                                       : _VTTransferImage(&session->sws, sourceBuffer, destinationBuffer);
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
