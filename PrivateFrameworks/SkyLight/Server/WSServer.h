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
 * What the new server's parts share: the displays, the connections and
 * the windows, all used on the IPC queue only.
 */

#import <Foundation/Foundation.h>
#include <bsm/libbsm.h>
#include "SkyLight.h"
#import "WSDisplay.h"

@class WSConnection, WSWindow, WSFrameItem;

/* The queue every request is served on; the model changes only there. */
extern dispatch_queue_t WSIPCQueue;
/* Input's own high-priority queue (WSEvents.m); it never waits for the IPC
 * queue. The IPC queue marks the model changed and publishes a snapshot
 * of it for input after each request. */
extern dispatch_queue_t WSInputQueue;
void WSInputModelChanged(void);
void WSInputPublish(void);

/* Displays (WSDisplayServices.m). The first is the main display. */
extern NSArray<WSDisplay *> *WSDisplays;
WSDisplay *WSDisplayWithID(uint32_t displayID);
/* Framebuffers registered after the server started become displays. */
void WSDisplaysWatch(dispatch_queue_t queue);
/* The connection is the Dock's (it keeps minimized windows). */
BOOL WSIsDock(audit_token_t token);
/* A display's colour table (transfer table and fade), 3 x 256 bytes, or
 * nil for none (IPC queue). */
NSData *WSDisplayColorTable(WSDisplay *display, BOOL *animating);
/* A connection's process exited: release what it held on the displays. */
void WSDisplayServicesConnectionDied(WSConnection *connection);
/* Applies the configuration last saved permanently (/var/db/WindowServer/
 * Displays.plist), at startup, before the compositors start. */
void WSDisplaysRestoreSaved(void);

/* Window shadows: how far they reach out of the window, and how far
 * down they are; the compositor draws them, the window list damages them. */
/* Window shadows: how far they fade out, how far down they fall, and the
   window corners' radius they follow (AppKit's NSWindowCornerRadius). */
enum { kWSShadowRadius = 16, kWSShadowOffsetY = 6, kWSShadowCornerRadius = 8 };

/* Windows (WSWindowList.m). */
WSWindow *WSWindowCreate(WSConnection *owner, int32_t level, SLSRect frame);
void WSWindowRelease(WSWindow *window);
void WSWindowSetFrame(WSWindow *window, SLSRect frame);
int WSWindowOrder(WSWindow *window, int32_t place, SLSWindowID relativeTo);
/* The status items laid out again at the main display's right edge (its
 * size or place changed). */
void WSWindowsLayoutStatusItems(void);
/* Releases every window of the connection; returns how many. */
unsigned WSWindowsConnectionDied(WSConnection *connection);
/* A cursor image an app set (SLSSetCursorImage): premultiplied BGRA,
 * width * 4 bytes a row, its hot spot from the top left. */
@interface WSCursorShape : NSObject
@property (readonly) NSData *pixels;
@property (readonly) uint32_t width;
@property (readonly) uint32_t height;
@property (readonly) double hotX;
@property (readonly) double hotY;
- (instancetype)initWithPixels:(NSData *)pixels width:(uint32_t)width height:(uint32_t)height
    hotX:(double)hotX hotY:(double)hotY;
@end
/* The front app changed: the cursor shown may be another one. */
void WSCursorShapeChanged(void);
/* Watches the front app: busy (its events unread 3 s), the spinning busy
   cursor is shown instead of its own (WSDisplayServices). */
void WSCursorBusyStart(void);
/* The server's arrow: its size and hot spot (WSCompositor). */
void WSCursorArrowMetrics(int *width, int *height, int *hotX, int *hotY);
/* The server's arrow as a shape (WSCompositor). */
WSCursorShape *WSCursorArrowShape(void);

/* The on-screen windows back to front, for a frame (IPC queue). */
NSArray<WSFrameItem *> *WSWindowSnapshot(void);
/* The cursor's position; YES when it shows (IPC queue). */
BOOL WSCursorSnapshot(SLSPoint *position, WSCursorShape **shape);
/* Counts a surface commit in the statistics. */
void WSStatsCountCommit(void);
/* The window list: the on-screen window at a point (front most), or nil;
 * any window by its ID. */
WSWindow *WSWindowAtPoint(double x, double y);
WSWindow *WSWindowWithID(SLSWindowID windowID);
/* A connection's front most on-screen window, or nil. */
WSWindow *WSWindowFrontmostOf(WSConnection *connection);
/* The cursor: where it is, and a move by input (kept on the displays). */
SLSPoint WSCursorPosition(void);
void WSCursorMoveTo(double x, double y);
/* The box the cursor stays in: around the displays (IPC queue). */
void WSCursorSetBounds(double minX, double minY, double maxX, double maxY);
/* The on-screen windows, front to back (IPC queue). */
NSArray<WSWindow *> *WSWindowStack(void);
/* Counts an input event in the statistics. */
void WSStatsCountEvent(void);
/* An input event, at mach_absolute_time when (IOHIDSystem's time): the
 * next frame's present measures the input-to-present latency from it. */
void WSStatsNoteInput(uint64_t when);
/* Queues an event for a connection (WSEvents.m). */
void WSEventsEnqueue(WSConnection *connection, const SLSEvent *event);
/* Whether a connection may control input: post, filter, listen to keys,
 * claim symbolic hotkeys (WSTaps.m). */
BOOL WSMayControlInput(WSConnection *connection);
/* Symbolic hotkeys (WSHotKeys.m): reads the table at start; for a key
 * down that is one, sends it to its owner and returns YES (the key and its
 * up are not delivered). keyTarget is the key window, for hotkeys owned by
 * the front app. */
void WSHotKeysStart(void);
BOOL WSHotKeysHandle(const SLSEvent *event, WSConnection *keyOwner, SLSWindowID keyWindow,
    WSConnection *front);
/* A hotkey that no key makes (the keyboard's sound keys, WSInput.m): sent
 * to its owner with the modifiers held. */
void WSHotKeysSystemKey(uint32_t hotkey, uint32_t flags);
/* A connection's process exited: its application hotkeys go (IPC queue). */
void WSHotKeysConnectionDied(WSConnection *connection);
/* Tells the HID system where the displays are now (WSInput.m). */
void WSInputDisplaysChanged(void);
/* Tells the HID system where a warp put the cursor (WSInput.m). */
void WSInputSetCursor(double x, double y);
/* A posted key event without characters gets the keymap's (WSInput.m). */
void WSInputTranslatePosted(SLSEvent *event);
