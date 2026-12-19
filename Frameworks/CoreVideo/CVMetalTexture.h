/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A Metal texture made from an image buffer by a CVMetalTextureCache.
 * Written in a clean room (group cr/iina-utm-libs, 19 Dec 2026) from the
 * public documentation of CVMetalTexture (CVMetalTextureGetTypeID,
 * CVMetalTextureGetTexture, CVMetalTextureIsFlipped,
 * CVMetalTextureGetCleanTexCoords); IINA imports CVMetalTextureGetTexture.
 */

#ifndef __CVMETALTEXTURE_H__
#define __CVMETALTEXTURE_H__

#include <CoreVideo/CVPixelBuffer.h>

#if defined(__OBJC__)
@protocol MTLTexture;
#endif

CF_EXTERN_C_BEGIN

typedef CVImageBufferRef CVMetalTextureRef;

CFTypeID CVMetalTextureGetTypeID(void);

/* The texture (owned by the CVMetalTexture). */
#if defined(__OBJC__)
id<MTLTexture> CVMetalTextureGetTexture(CVMetalTextureRef image);
#else
void *CVMetalTextureGetTexture(CVMetalTextureRef image);
#endif
Boolean CVMetalTextureIsFlipped(CVMetalTextureRef image);
void CVMetalTextureGetCleanTexCoords(CVMetalTextureRef image, float lowerLeft[2], float lowerRight[2],
                                     float upperRight[2], float upperLeft[2]);

CF_EXTERN_C_END

#endif
