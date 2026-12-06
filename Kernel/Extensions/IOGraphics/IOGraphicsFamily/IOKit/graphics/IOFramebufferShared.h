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
 * IOFramebufferShared.h: the memory an IOFramebuffer shares with the
 * window server for the cursor (connection kIOFBSharedConnectType,
 * memory type kIOFBCursorMemory). The server writes the cursor's images
 * and position; the framebuffer shows it (by hardware or by drawing it)
 * and moves it as IOHIDSystem reports the pointer.
 */

#ifndef _IOKIT_IOFRAMEBUFFERSHARED_H
#define _IOKIT_IOFRAMEBUFFERSHARED_H

#include <IOKit/IOTypes.h>
#include <IOKit/graphics/IOGraphicsTypes.h>

#ifdef __cplusplus
extern "C" {
#endif

#define IOFB_SHMEM_VERSION	3	/* StdFBShmem_t.version */

enum {
	kIOFBMaxCursorDepth	= 32,
	kIOFBNumCursorFrames	= 4,	/* the wait cursor's frames, and the arrow */
	kIOFBNumCursorFramesShift = 2,
	kIOFBMaxCursorWidth	= 64,
	kIOFBMaxCursorHeight	= 64
};

/* A lock word the server and the kernel take with an atomic exchange. */
typedef volatile int IOFBShmemLock;

/* The cursor's pixels: 32 bits per pixel, premultiplied ARGB. */
typedef struct StdFBShmem_t {
	IOFBShmemLock	cursorSema;
	int		frame;		/* which of the frames is shown */
	char		cursorShow;	/* > 0: hidden by that many requests */
	char		cursorObscured;
	char		shieldFlag;
	char		shielded;
	IOGBounds	saveRect;	/* under the cursor, when drawn */
	IOGBounds	shieldRect;
	IOGPoint	cursorLoc;	/* the hot spot, in the screen's pixels */
	IOGBounds	cursorRect;	/* where the cursor is drawn */
	IOGBounds	oldCursorRect;
	IOGBounds	screenBounds;	/* the screen, in desktop coordinates */
	int		version;
	int		structSize;
	AbsoluteTime	vblTime;	/* the last vertical blank */
	AbsoluteTime	vblDelta;	/* between the last two */
	UInt64		vblCount;
	unsigned int	reservedC[23];
	unsigned char	hardwareCursorCapable;
	unsigned char	hardwareCursorActive;
	unsigned char	hardwareCursorShields;
	unsigned char	reservedB;
	IOGSize		cursorSize[kIOFBNumCursorFrames];
	IOGPoint	hotSpot[kIOFBNumCursorFrames];
	/* The frames' pixels, each kIOFBMaxCursorWidth x kIOFBMaxCursorHeight
	 * (cursorSize says how much of it is used). */
	unsigned int	cursor[kIOFBNumCursorFrames]
			    [kIOFBMaxCursorWidth * kIOFBMaxCursorHeight];
} StdFBShmem_t;

/* Methods of the shared connection (kIOFBSharedConnectType). */
enum {
	kIOFBSharedMethodSetCursorImage		= 0,	/* in: frame */
	kIOFBSharedMethodSetCursorState		= 1,	/* in: x, y, visible */
	kIOFBSharedMethodGetCursorState		= 2,	/* out: x, y, visible */
	kIOFBSharedMethodCount			= 3
};

#ifdef __cplusplus
}
#endif

#endif /* ! _IOKIT_IOFRAMEBUFFERSHARED_H */
