/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * IOGraphicsInterfaceTypes.h: the types of the user-space blit plug-in
 * interface (IOGraphicsInterface.h). Minkar has no such plug-ins; the
 * window server composites on its own. These types let code that names
 * them build.
 */

#ifndef _IOKIT_IOGRAPHICSINTERFACETYPES_H
#define _IOKIT_IOGRAPHICSINTERFACETYPES_H

#include <IOKit/graphics/IOAccelTypes.h>

#ifdef __cplusplus
extern "C" {
#endif

#define IO_FOUR_CHAR_CODE(x)	(x)

typedef UInt32 IOBlitOperation;
typedef UInt32 IOBlitType;
typedef UInt32 IOBlitSourceType;
typedef UInt32 IOBlitCompletionToken;

enum {
	kIOBlitTypeVerbMask		= 0x000000ff,
	kIOBlitTypeRects		= 0,
	kIOBlitTypeCopyRects		= 1,
	kIOBlitTypeCopyRegion		= 2,
	kIOBlitTypeScanlines		= 3,
	kIOBlitTypeVerbCount		= 4
};

enum {
	kIOBlitSourceDefault		= 0x00000000,
	kIOBlitSourceFramebuffer	= 0x00001000,
	kIOBlitSourceMemory		= 0x00002000,
	kIOBlitSourceSolid		= 0x00008000
};

typedef struct IOBlitRectangle {
	SInt32	x;
	SInt32	y;
	SInt32	width;
	SInt32	height;
} IOBlitRectangle;

typedef struct IOBlitRectangles {
	IOBlitOperation	operation;
	IOItemCount	count;
	IOBlitRectangle	rects[1];
} IOBlitRectangles;

typedef struct IOBlitCopyRectangle {
	SInt32	sourceX;
	SInt32	sourceY;
	SInt32	x;
	SInt32	y;
	SInt32	width;
	SInt32	height;
} IOBlitCopyRectangle;

typedef struct IOBlitCopyRectangles {
	IOBlitOperation		operation;
	IOItemCount		count;
	IOBlitCopyRectangle	rects[1];
} IOBlitCopyRectangles;

#ifdef __cplusplus
}
#endif

#endif /* ! _IOKIT_IOGRAPHICSINTERFACETYPES_H */
