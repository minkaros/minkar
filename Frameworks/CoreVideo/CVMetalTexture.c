/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CVMetalTextureCache and CVMetalTexture (CVMetalTextureCache.h,
 * CVMetalTexture.h). CoreVideo is built before Metal, so the device and
 * the texture descriptor are reached through the Objective-C runtime:
 * the device's newTextureWithDescriptor:iosurface:plane: with an
 * MTLTextureDescriptor (Metal.framework's) set to the size and format
 * asked for.
 */

#include <CoreVideo/CVMetalTextureCache.h>
#include <CoreFoundation/CFRuntime.h>
#include <dispatch/dispatch.h>
#include <objc/runtime.h>
#include <objc/message.h>
#include <pthread.h>
#include <string.h>

/* MTLTextureType2D and MTLTextureUsageShaderRead, as Metal's
   MTLDescriptors.h gives them. */
#define MTL_TEXTURE_TYPE_2D 2UL
#define MTL_TEXTURE_USAGE_SHADER_READ 1UL

/* ---------------------------------------------------------------- objc */

typedef void *objc_object_t;

static objc_object_t sendObject(objc_object_t receiver, const char *selector) {
    return ((objc_object_t(*)(objc_object_t, SEL))objc_msgSend)(receiver, sel_getUid(selector));
}

static void sendUnsigned(objc_object_t receiver, const char *selector, unsigned long value) {
    ((void (*)(objc_object_t, SEL, unsigned long))objc_msgSend)(receiver, sel_getUid(selector), value);
}

static Boolean respondsTo(objc_object_t receiver, const char *selector) {
    return receiver != NULL && class_respondsToSelector(object_getClass((id)receiver), sel_getUid(selector));
}

/* --------------------------------------------------------------- cache */

struct __CVMetalTextureCache {
    CFRuntimeBase base;
    objc_object_t device;   /* retained */
};

static CFTypeID cacheTypeID;

static void cacheFinalize(CFTypeRef cf) {
    struct __CVMetalTextureCache *c = (struct __CVMetalTextureCache *)cf;
    if (c->device != NULL)
        sendObject(c->device, "release");
}

static CFStringRef cacheDescribe(CFTypeRef cf) {
    return CFStringCreateWithFormat(NULL, NULL, CFSTR("<CVMetalTextureCache %p>"), cf);
}

static const CFRuntimeClass cacheClass = {
    0, "CVMetalTextureCache", NULL, NULL, cacheFinalize, NULL, NULL, NULL, cacheDescribe
};

CFTypeID CVMetalTextureCacheGetTypeID(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cacheTypeID = _CFRuntimeRegisterClass(&cacheClass); });
    return cacheTypeID;
}

CVReturn CVMetalTextureCacheCreate(CFAllocatorRef allocator, CFDictionaryRef cacheAttributes, void *metalDevice,
                                   CFDictionaryRef textureAttributes, CVMetalTextureCacheRef *cacheOut) {
    (void)cacheAttributes;
    (void)textureAttributes;
    if (cacheOut == NULL)
        return kCVReturnInvalidArgument;
    *cacheOut = NULL;
    if (!respondsTo(metalDevice, "newTextureWithDescriptor:iosurface:plane:"))
        return kCVReturnInvalidArgument;
    size_t extra = sizeof(struct __CVMetalTextureCache) - sizeof(CFRuntimeBase);
    struct __CVMetalTextureCache *c = (struct __CVMetalTextureCache *)_CFRuntimeCreateInstance(
        allocator, CVMetalTextureCacheGetTypeID(), extra, NULL);
    if (c == NULL)
        return kCVReturnAllocationFailed;
    c->device = sendObject(metalDevice, "retain");
    *cacheOut = c;
    return kCVReturnSuccess;
}

void CVMetalTextureCacheFlush(CVMetalTextureCacheRef textureCache, CVOptionFlags options) {
    (void)textureCache;
    (void)options;
}

/* ------------------------------------------------------------- texture */

/*
 * A CVBuffer: its first members are CVPixelBuffer.c's struct __CVBuffer's
 * (the lock and the two attachment dictionaries), so that CVBuffer's
 * attachment functions work on it as on any other buffer.
 */
struct __CVMetalTexture {
    CFRuntimeBase base;
    pthread_mutex_t lock;
    CFMutableDictionaryRef propagated;
    CFMutableDictionaryRef unpropagated;
    objc_object_t texture;  /* retained */
    CVImageBufferRef source;
};

static CFTypeID textureTypeID;

static void textureFinalize(CFTypeRef cf) {
    struct __CVMetalTexture *t = (struct __CVMetalTexture *)cf;
    if (t->texture != NULL)
        sendObject(t->texture, "release");
    if (t->source != NULL)
        CFRelease(t->source);
    if (t->propagated != NULL)
        CFRelease(t->propagated);
    if (t->unpropagated != NULL)
        CFRelease(t->unpropagated);
    pthread_mutex_destroy(&t->lock);
}

static CFStringRef textureDescribe(CFTypeRef cf) {
    return CFStringCreateWithFormat(NULL, NULL, CFSTR("<CVMetalTexture %p>"), cf);
}

static const CFRuntimeClass textureClass = {
    0, "CVMetalTexture", NULL, NULL, textureFinalize, NULL, NULL, NULL, textureDescribe
};

CFTypeID CVMetalTextureGetTypeID(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ textureTypeID = _CFRuntimeRegisterClass(&textureClass); });
    return textureTypeID;
}

static Boolean isTexture(CVMetalTextureRef image) {
    return image != NULL && CFGetTypeID(image) == CVMetalTextureGetTypeID();
}

CVReturn CVMetalTextureCacheCreateTextureFromImage(CFAllocatorRef allocator, CVMetalTextureCacheRef textureCache,
                                                   CVImageBufferRef sourceImage, CFDictionaryRef textureAttributes,
                                                   CVMetalTextureCachePixelFormat pixelFormat, size_t width,
                                                   size_t height, size_t planeIndex, CVMetalTextureRef *textureOut) {
    (void)textureAttributes;
    if (textureOut == NULL)
        return kCVReturnInvalidArgument;
    *textureOut = NULL;
    if (textureCache == NULL || CFGetTypeID(textureCache) != CVMetalTextureCacheGetTypeID() || sourceImage == NULL ||
        CFGetTypeID(sourceImage) != CVPixelBufferGetTypeID() || width == 0 || height == 0)
        return kCVReturnInvalidArgument;

    /* The texture shares the buffer's IOSurface: without one, there is
       nothing to share. */
    IOSurfaceRef surface = CVPixelBufferGetIOSurface(sourceImage);
    if (surface == NULL)
        return kCVReturnPixelBufferNotOpenGLCompatible;
    size_t planes = CVPixelBufferGetPlaneCount(sourceImage);
    if (planeIndex >= (planes == 0 ? 1 : planes))
        return kCVReturnInvalidArgument;

    Class descriptorClass = objc_getClass("MTLTextureDescriptor");
    if (descriptorClass == Nil)
        return kCVReturnUnsupported;
    objc_object_t descriptor = sendObject(sendObject((objc_object_t)descriptorClass, "alloc"), "init");
    if (descriptor == NULL)
        return kCVReturnAllocationFailed;
    sendUnsigned(descriptor, "setTextureType:", MTL_TEXTURE_TYPE_2D);
    sendUnsigned(descriptor, "setPixelFormat:", pixelFormat);
    sendUnsigned(descriptor, "setWidth:", width);
    sendUnsigned(descriptor, "setHeight:", height);
    sendUnsigned(descriptor, "setUsage:", MTL_TEXTURE_USAGE_SHADER_READ);

    struct __CVMetalTextureCache *c = (struct __CVMetalTextureCache *)textureCache;
    objc_object_t texture = ((objc_object_t(*)(objc_object_t, SEL, objc_object_t, IOSurfaceRef, unsigned long))
                                 objc_msgSend)(c->device, sel_getUid("newTextureWithDescriptor:iosurface:plane:"),
                                               descriptor, surface, planeIndex);
    sendObject(descriptor, "release");
    if (texture == NULL)
        return kCVReturnPixelBufferNotOpenGLCompatible;

    size_t extra = sizeof(struct __CVMetalTexture) - sizeof(CFRuntimeBase);
    struct __CVMetalTexture *t =
        (struct __CVMetalTexture *)_CFRuntimeCreateInstance(allocator, CVMetalTextureGetTypeID(), extra, NULL);
    if (t == NULL) {
        sendObject(texture, "release");
        return kCVReturnAllocationFailed;
    }
    memset((char *)t + sizeof(CFRuntimeBase), 0, extra);
    pthread_mutex_init(&t->lock, NULL);
    t->texture = texture;
    t->source = (CVImageBufferRef)CFRetain(sourceImage);
    /* The image's attachments that propagate (its color space, say) go
       with the texture. */
    CVBufferPropagateAttachments(sourceImage, (CVBufferRef)t);
    *textureOut = (CVMetalTextureRef)t;
    return kCVReturnSuccess;
}

void *CVMetalTextureGetTexture(CVMetalTextureRef image) {
    return isTexture(image) ? ((struct __CVMetalTexture *)image)->texture : NULL;
}

/* Rows go from the top, as in the image buffer. */
Boolean CVMetalTextureIsFlipped(CVMetalTextureRef image) {
    (void)image;
    return false;
}

void CVMetalTextureGetCleanTexCoords(CVMetalTextureRef image, float lowerLeft[2], float lowerRight[2],
                                     float upperRight[2], float upperLeft[2]) {
    /* The whole texture, rows from the top: the lower left corner is at
       (0, 1). The clean aperture is not applied. */
    (void)image;
    if (lowerLeft != NULL) { lowerLeft[0] = 0; lowerLeft[1] = 1; }
    if (lowerRight != NULL) { lowerRight[0] = 1; lowerRight[1] = 1; }
    if (upperRight != NULL) { upperRight[0] = 1; upperRight[1] = 0; }
    if (upperLeft != NULL) { upperLeft[0] = 0; upperLeft[1] = 0; }
}
