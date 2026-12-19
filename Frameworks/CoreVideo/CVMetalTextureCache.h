/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Metal textures made from image buffers. Written in a clean room (group
 * cr/iina-utm-libs, 19 Dec 2026) from the public documentation of
 * CVMetalTextureCache (CVMetalTextureCacheGetTypeID,
 * CVMetalTextureCacheCreate, CVMetalTextureCacheCreateTextureFromImage,
 * CVMetalTextureCacheFlush); IINA imports the create functions.
 *
 * A texture shares the IOSurface of the image buffer it is made from
 * (the device's newTextureWithDescriptor:iosurface:plane:), so an image
 * buffer without one gives none. The cache keeps no textures: each call
 * makes a new one, and flushing has nothing to do.
 */

#ifndef __CVMETALTEXTURECACHE_H__
#define __CVMETALTEXTURECACHE_H__

#include <CoreVideo/CVMetalTexture.h>

#if defined(__OBJC__)
@protocol MTLDevice;
#endif
/* An MTLPixelFormat (an NSUInteger). */
typedef unsigned long CVMetalTextureCachePixelFormat;

CF_EXTERN_C_BEGIN

typedef struct __CVMetalTextureCache *CVMetalTextureCacheRef;

CFTypeID CVMetalTextureCacheGetTypeID(void);

#if defined(__OBJC__)
CVReturn CVMetalTextureCacheCreate(CFAllocatorRef allocator, CFDictionaryRef cacheAttributes,
                                   id<MTLDevice> metalDevice, CFDictionaryRef textureAttributes,
                                   CVMetalTextureCacheRef *cacheOut);
#else
CVReturn CVMetalTextureCacheCreate(CFAllocatorRef allocator, CFDictionaryRef cacheAttributes,
                                   void *metalDevice, CFDictionaryRef textureAttributes,
                                   CVMetalTextureCacheRef *cacheOut);
#endif

/* pixelFormat is an MTLPixelFormat. */
CVReturn CVMetalTextureCacheCreateTextureFromImage(CFAllocatorRef allocator, CVMetalTextureCacheRef textureCache,
                                                   CVImageBufferRef sourceImage, CFDictionaryRef textureAttributes,
                                                   CVMetalTextureCachePixelFormat pixelFormat, size_t width,
                                                   size_t height, size_t planeIndex, CVMetalTextureRef *textureOut);

void CVMetalTextureCacheFlush(CVMetalTextureCacheRef textureCache, CVOptionFlags options);

CF_EXTERN_C_END

#endif
