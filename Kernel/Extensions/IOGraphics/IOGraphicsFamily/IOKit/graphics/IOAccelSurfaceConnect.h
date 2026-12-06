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
 * IOAccelSurfaceConnect.h: the connection types, method numbers and bits
 * IOKit.framework's accelerator surface calls (IOAccelSurfaceControl.c)
 * use.
 */

#ifndef _IOKIT_IOACCELSURFACECONNECT_H
#define _IOKIT_IOACCELSURFACECONNECT_H

#include <IOKit/graphics/IOAccelTypes.h>
#include <IOKit/graphics/IOAccelClientConnect.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Connection types for IOServiceOpen on an accelerator. */
enum {
	kIOAccelSurfaceClientType	= 0,
	kIOAccelSurface2ClientType	= 2
};

/* The methods, in this order. */
enum {
	kIOAccelSurfaceSetIDMode,		/* in: window ID, mode bits */
	kIOAccelSurfaceSetShape,		/* in: options, framebuffer; region */
	kIOAccelSurfaceSetShapeBackingAndLength, /* in: options, fb, backing,
						    row bytes, length; region */
	kIOAccelSurfaceSetScale,		/* in: options; scaling */
	kIOAccelSurfaceControl,			/* in: selector, arg; out: result */
	kIOAccelSurfaceReadLock,		/* out: information */
	kIOAccelSurfaceReadLockOptions,		/* in: options; out: information */
	kIOAccelSurfaceReadUnlock,
	kIOAccelSurfaceReadUnlockOptions,	/* in: options */
	kIOAccelSurfaceWriteLock,		/* out: information */
	kIOAccelSurfaceWriteLockOptions,	/* in: options; out: information */
	kIOAccelSurfaceWriteUnlock,
	kIOAccelSurfaceWriteUnlockOptions,	/* in: options */
	kIOAccelSurfaceQueryLock,
	kIOAccelSurfaceFlush,			/* in: framebuffer mask, options */
	kIOAccelSurfaceRead			/* in: IOAccelSurfaceReadData */
};

/* IOAccelCreateSurface's mode bits. */
typedef enum eIOAccelSurfaceModeBits {
	kIOAccelSurfaceModeSurface2		= 0x00000100
} eIOAccelSurfaceModeBits;

/* The shape calls' options. */
typedef IOOptionBits eIOAccelSurfaceShapeBits;

#ifdef __cplusplus
}
#endif

#endif /* ! _IOKIT_IOACCELSURFACECONNECT_H */
