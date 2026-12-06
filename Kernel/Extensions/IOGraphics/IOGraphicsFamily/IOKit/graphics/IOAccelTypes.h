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
 * IOAccelTypes.h: the types IOKit.framework's accelerator surface calls
 * (IOAccelSurfaceControl.c) pass. No driver in Minkar's tree publishes an
 * accelerator, so only what those calls name is here; the ones that pass
 * a structure by pointer and length take it as an opaque type.
 */

#ifndef _IOKIT_IOACCELTYPES_H
#define _IOKIT_IOACCELTYPES_H

#include <IOKit/IOTypes.h>

#ifdef __cplusplus
extern "C" {
#endif

/* A system-wide identifier (IOAccelCreateAccelID). */
typedef SInt32 IOAccelID;

/* What IOAccelSetSurfaceFramebufferShapeWithBacking reads of a region's
 * bounds: its height. */
typedef struct IOAccelBounds {
	SInt16	h;
} IOAccelBounds;

/* A region: its bounds, followed by num_rects more IOAccelBounds. */
typedef struct IOAccelDeviceRegion {
	UInt32		num_rects;
	IOAccelBounds	bounds;
} IOAccelDeviceRegion;

#define IOACCEL_SIZEOF_DEVICE_REGION(_rgn_) \
	(sizeof(IOAccelDeviceRegion) + (_rgn_)->num_rects * sizeof(IOAccelBounds))

/* Passed by pointer and length; their contents are the driver's. */
typedef struct IOAccelSurfaceInformation IOAccelSurfaceInformation;
typedef struct IOAccelSurfaceScaling IOAccelSurfaceScaling;

/* IOAccelReadSurface sends sizeof() of this; nothing in the tree reads or
 * fills its contents. */
typedef struct IOAccelSurfaceReadData {
	UInt8	opaque[32];
} IOAccelSurfaceReadData;

#ifdef __cplusplus
}
#endif

#endif /* ! _IOKIT_IOACCELTYPES_H */
