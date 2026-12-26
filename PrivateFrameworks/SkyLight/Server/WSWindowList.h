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
 * WSWindow: a window of the new server, as far as the window list needs
 * it and the compositor draws it: a global ID, its owner, a level, a
 * frame, an alpha, its surface and its place in the on-screen order.
 */

#import "WSServer.h"

@interface WSWindow : NSObject

@property (readonly) SLSWindowID windowID;
@property (readonly, weak) WSConnection *owner;
@property (readonly) int32_t level;
@property (readonly) SLSRect frame;
@property (readonly) BOOL onScreen;
@property (readonly) double alpha;
/* WSSurface, made by window_surface for the window's size. */
@property (readonly, strong) id surface;
/* A capture's shielding window: drawn opaque black. */
@property BOOL shield;
/* Minimized (SLSSetWindowMinimized): out of the screen, kept by the Dock. */
@property BOOL minimized;
/* It has a shadow (SLSSetWindowShadow). */
@property BOOL hasShadow;
/* Child windows (SLSSetWindowParent): the parent, the children in the
 * order they were attached, which side of the parent the window goes, and
 * whether it is out of the screen only because its parent is. */
@property (weak) WSWindow *parent;
@property (readonly) NSMutableArray<WSWindow *> *children;
@property int32_t childPlace;
@property BOOL hiddenWithParent;
/* Its drag regions (SLSIntRect arrays, window coordinates). */
@property (copy) NSData *dragRects;
/* Its title, as its owner set it (the window list's kCGWindowName). */
@property (copy) NSString *title;
@property (copy) NSData *dragExcludes;
/* Takes no posted input (SLSWindowSetUserInputOnly). */
@property BOOL userInputOnly;

/* Whether (x, y), in the window's coordinates, starts a server-side move. */
- (BOOL)dragRegionContainsX:(double)x y:(double)y;

@end
