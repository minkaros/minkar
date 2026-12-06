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
 * IOAccelTypes.h: the types an accelerator's surface connection
 * (IOAccelSurfaceConnect.h) passes: rectangles, regions, a surface's
 * memory as the client sees it.
 */

#ifndef _IOKIT_IOACCELTYPES_H
#define _IOKIT_IOACCELTYPES_H

#include <IOKit/IOTypes.h>

#ifdef __cplusplus
extern "C" {
#endif

#define IOACCEL_TYPES_REV	12

/* A system-wide identifier (IOAccelCreateAccelID: the display wrangler
 * hands them out). */
typedef SInt32 IOAccelID;

enum {
	kIOAccelPrivateID	= 0x00000001
};

typedef struct IOAccelBounds {
	SInt16	x;
	SInt16	y;
	SInt16	w;
	SInt16	h;
} IOAccelBounds;

typedef struct IOAccelSize {
	SInt16	w;
	SInt16	h;
} IOAccelSize;

/* A region: its bounds, then num_rects rectangles. */
typedef struct IOAccelDeviceRegion {
	UInt32		num_rects;
	IOAccelBounds	bounds;
	IOAccelBounds	rect[0];
} IOAccelDeviceRegion;

#define IOACCEL_SIZEOF_DEVICE_REGION(_rgn_) \
	(sizeof(IOAccelDeviceRegion) + (_rgn_)->num_rects * sizeof(IOAccelBounds))

/* A surface's memory, as a lock returns it. */
typedef struct IOAccelSurfaceInformation {
	IOVirtualAddress	address[4];
	UInt32			width;
	UInt32			height;
	UInt32			rowBytes;
	UInt32			pixelFormat;
	IOOptionBits		flags;
	IOFixed			colorTemperature[4];
	UInt32			typeDependent[4];
} IOAccelSurfaceInformation;

/* A rectangle of a surface to read into the client's memory. */
typedef struct IOAccelSurfaceReadData {
	SInt32			x;
	SInt32			y;
	SInt32			w;
	SInt32			h;
	UInt32			client_row_bytes;
	IOVirtualAddress	client_addr;
} IOAccelSurfaceReadData;

/* What a surface's content is scaled to, and from which part of it. */
typedef struct IOAccelSurfaceScaling {
	IOAccelBounds	buffer;
	IOAccelSize	source;
	UInt32		reserved[8];
} IOAccelSurfaceScaling;

#ifdef __cplusplus
}
#endif

#endif /* ! _IOKIT_IOACCELTYPES_H */
