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
 * IOGraphicsTypesPrivate.h: values IOGraphics shares with Minkar's own
 * user side but does not publish as API.
 */

#ifndef _IOKIT_IOGRAPHICSTYPESPRIVATE_H
#define _IOKIT_IOGRAPHICSTYPESPRIVATE_H

#include <IOKit/graphics/IOGraphicsTypes.h>

#ifdef __cplusplus
extern "C" {
#endif

/* The window server's connection's methods that IOFramebufferUserClient
 * dispatches (WSDisplay.m calls 1, 2, 4, 5, 6, 7 and 19 by number). Each
 * takes a call of a fixed shape. Any other selector is not implemented: a
 * noisy stub (kIOReturnUnsupported and a line in the kernel log). */
enum {
	kIOFBMethodGetPixelInformation		= 1,	/* in: mode, depth, aperture; out: struct */
	kIOFBMethodGetCurrentDisplayMode	= 2,	/* out: mode, depth */
	kIOFBMethodSetStartupDisplayMode	= 3,	/* in: mode, depth */
	kIOFBMethodSetDisplayMode		= 4,	/* in: mode, depth */
	kIOFBMethodGetInformationForDisplayMode	= 5,	/* in: mode; out: struct */
	kIOFBMethodGetDisplayModeCount		= 6,	/* out: count */
	kIOFBMethodGetDisplayModes		= 7,	/* out: IDs */
	kIOFBMethodGetVRAMMapOffset		= 8,	/* in: aperture; out: offset */
	kIOFBMethodSetBounds			= 9,	/* in: IOGBounds */
	kIOFBMethodAcknowledgeNotification	= 14,
	kIOFBMethodGetAttribute			= 18,	/* in: attribute; out: value */
	kIOFBMethodSetAttribute			= 19,	/* in: attribute, value */
	kIOFBMethodCount			= 20
};

/* More of an IOFramebuffer's properties. */
#define kIOFBIntegratedKey		"IOFBIntegrated"
#define kIOFBUIScaleKey			"IOFBUIScale"
#define kIOFBOpenGLIndexKey		"IOFramebufferOpenGLIndex"

/* A connection's backlight (Minkar's own attribute): getAttribute gives
 * the highest level (0: no backlight to set), setAttribute sets one. */
enum {
	kConnectionMinkarBacklight	= 'mbkl'
};

#ifdef __cplusplus
}
#endif

#endif /* ! _IOKIT_IOGRAPHICSTYPESPRIVATE_H */
