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
 * WSCompositor: one display's compositor (WindowServer plan, section 4,
 * Compositor/), with pixman as its backend. Damage collects the screen
 * areas that changed; a display link at the mode's refresh rate (GOP has
 * no vsync) turns it into a frame: a snapshot of the windows is taken on
 * the IPC queue, and only the damaged area is composited, back to front,
 * into a shadow buffer and copied to the framebuffer, cursor last. No
 * damage, no frame.
 */

#import "WSServer.h"

/* A layer under a window's content: its surface, its first pixel and
 * the part seen, in window coordinates. */
@interface WSUnderLayer : NSObject
@property (strong) id surface;		/* WSIOSurfaceBacking */
@property int32_t x, y;
/* Drawn at this size (the surface's own, or scaled), upside down if
 * flipped. */
@property uint32_t drawWidth, drawHeight;
@property BOOL flipped;
@property SLSIntRect clip;
@end

/* One window as a frame draws it: taken on the IPC queue. */
@interface WSFrameItem : NSObject
@property (strong) id surface;		/* WSSurface, or nil */
@property SLSRect frame;		/* global coordinates */
@property double alpha;
@property BOOL solid;			/* a shielding window: opaque black */
@property BOOL shadow;			/* drawn with a shadow */
/* A window with rounded corners (a titled one: a shadow, a normal level):
 * the layers under its content are cut to its rounded shape. */
@property BOOL rounded;
/* A layer over the window's content (SLSWindowSetLayerIOSurface): its
 * surface and where, in window coordinates. */
@property (strong) id layerSurface;
@property SLSIntRect layerRect;
/* Layers under the window's content (SLSWindowSetLayers): each a
 * WSUnderLayer, in order. */
@property (strong) NSArray *underLayers;
/* Set since the last frame: once this frame is on the screen, the window
 * (windowID) is told so at layerNotify, a send right of the item's. */
@property BOOL layerFresh;
@property uint32_t windowID;
@property mach_port_t layerNotify;
/* A sheet opening or closing: drawn at this scale (1: its size) about its
 * centre, without its layers. */
@property double scale;
/* A window under a sheet: dimmed with this premultiplied ARGB colour over
 * its shape (0: not dimmed). */
@property uint32_t dimColor;
@end

@interface WSCompositor : NSObject

/* nil when the display's framebuffer cannot be mapped. */
- (instancetype)initWithDisplay:(WSDisplay *)display;
- (void)start;

/* Any thread: an area of the desktop (global coordinates) to redraw. */
- (void)damageGlobalRect:(SLSRect)rect;
- (void)damageAll;
/* The display's mode or origin changed (IPC queue). */
- (void)displayChanged;

/* Display streams (WSDisplayStream) fed from its frames; any thread. */
- (void)addStream:(id)stream;
/* The stream with this ID, after telling its client it stopped; nil when
 * it has none. */
- (id)removeStreamWithID:(uint32_t)streamID;
/* Stops every stream of a connection. */
- (void)removeStreamsOfOwner:(id)owner;

/* Every compositor's counts together. */
+ (void)getStats:(SLSServerStats *)stats;
+ (void)resetStats;

/* The GPU a compositor draws with (its registry entry ID), 0 when none
 * does: surfaces in its memory are read in place. Any thread. */
+ (uint64_t)gpuEntryID;

@end

/* Damage on every display the rectangle touches. */
void WSDamageGlobalRect(SLSRect rect);
