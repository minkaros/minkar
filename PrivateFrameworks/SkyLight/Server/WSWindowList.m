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
 * The window list of the new server. The on-screen windows are kept front
 * to back, sorted by level; the windows ordered out follow in the order
 * they were made.
 */

#include <libproc.h>
#include <math.h>
#include <pixman.h>
#include <stdio.h>
#include <string.h>
#import "WSWindowList.h"
#import "WSConnection.h"
#import "WSCompositor.h"
#import "WSSurface.h"
#import "WSEvents.h"
#include "WindowServerServer.h"	/* MIG server side */

/* IOSurfaces kept per window: a CAMetalLayer's drawables, three, and one
 * to spare; and more for a list of layers (SLSWindowSetLayers) longer
 * than that: all its surfaces and as many spare (a video's frames turn
 * through a few). Fewer than the list made every list look each surface
 * up again. */
enum { kRecentIOSurfaces = 16 };

/* A sheet's opening or closing: its progress (0 gone, 1 shown) goes from
 * `from` to `to` in `duration` nanoseconds from `start`; start 0 is an
 * opening waiting for the sheet's first picture. */
typedef struct {
	double from, to;
	uint64_t start, duration;
} WSSheetMotion;

/* A copy of a sheet's last picture, for its closing after its app
 * ordered it out (the app may draw in its buffers again, or release
 * them). Drawn as a surface: pixels in memory, uploaded as they are. */
@interface WSPictureCopy : NSObject
@property (readonly) uint32_t width, height, rowBytes;
@property (readonly) BOOL committed, live;
- (instancetype)initWithSurface:(id)surface;
- (const uint8_t *)lockFront;
- (void)unlock;
@end

@implementation WSPictureCopy {
	NSMutableData *_pixels;
}
- (instancetype)initWithSurface:(id)surface
{
	WSSurface *s = surface;

	if ((self = [super init]) == nil || s == nil || !s.committed || s.width == 0 ||
	    s.height == 0)
		return nil;
	_width = s.width;
	_height = s.height;
	_rowBytes = s.rowBytes;
	_committed = YES;
	const uint8_t *from = [s lockFront];
	if (from == NULL) {
		[s unlock];
		return nil;
	}
	_pixels = [NSMutableData dataWithBytes:from length:(NSUInteger)_rowBytes * _height];
	[s unlock];
	return self;
}
- (const uint8_t *)lockFront { return _pixels.bytes; }
- (void)unlock {}
@end

/* A sheet closing after its window left the screen: drawn over its parent
 * where it was, until its progress is 0. */
@interface WSSheetGhost : NSObject
@property (weak) WSWindow *parent;
@property SLSWindowID windowID;		/* the sheet's */
@property (strong) WSPictureCopy *picture;
@property SLSRect offset;		/* from the parent's origin; its size */
@property SLSRect drawn;		/* where it was drawn last, global */
@property BOOL shadow;
@property SLSSheetStyle style;
@property WSSheetMotion motion;
@end

@implementation WSSheetGhost
@end

@interface WSWindow ()
@property (readwrite) int32_t level;
@property (readwrite) SLSRect frame;
@property (readwrite) BOOL onScreen;
@property (readwrite) double alpha;
@property (readwrite, strong) id surface;
/* A surface of the new size, given to the client but not committed yet. */
@property (strong) WSSurface *pendingSurface;
/* Resized, its old surface still shown: shown in its old frame
 * (shownFrame) until the new surface comes, so the old picture is never
 * seen in the new frame (a label whose name changed showed the old name
 * in the new place for a frame); for kResizeWaitNs at most. */
@property BOOL resizing;
@property SLSRect shownFrame;
@property uint64_t resizingSince;
/* The IOSurfaces it showed last (SLSWindowSetIOSurface), most recent
 * last: an app that shows a few in turn (a CAMetalLayer's drawables) gets
 * the same backing again, and the compositor keeps what it took of it (a
 * GPU import). */
@property (strong) NSMutableArray<WSIOSurfaceBacking *> *recentIOSurfaces;
/* Its layer (SLSWindowSetLayerIOSurface) and where it goes. */
@property (strong) WSIOSurfaceBacking *layerSurface;
@property SLSIntRect layerRect;
/* Its layers under its content (SLSWindowSetLayers), WSUnderLayers. */
@property (strong) NSArray *underLayers;
/* Where to say its layer is shown (a send right), and which setting of
 * the layer is the last and which was last put in a frame. */
@property mach_port_t layerNotify;
@property uint64_t layerSerial, layerSnapshotSerial;
/* A sheet (SLSSetWindowSheet): the window it dims, how, and its opening;
 * whether it was drawn since it was ordered in, and when that was. */
@property (weak) WSWindow *sheetParent;
@property SLSSheetStyle sheetStyle;
@property WSSheetMotion sheetMotion;
@property BOOL sheetPictured;
@property uint64_t sheetShownAt;
@end

@implementation WSWindow
- (instancetype)initWithID:(SLSWindowID)windowID owner:(WSConnection *)owner
{
	if ((self = [super init]) != nil) {
		_windowID = windowID;
		_owner = owner;
		_alpha = 1;
		_children = [NSMutableArray array];
	}
	return self;
}

- (void)dealloc
{
	if (_layerNotify != MACH_PORT_NULL)
		mach_port_deallocate(mach_task_self(), _layerNotify);
}

static BOOL
rectsContain(NSData *rects, double x, double y)
{
	const SLSIntRect *r = rects.bytes;
	NSUInteger n = rects.length / sizeof(SLSIntRect);

	for (NSUInteger i = 0; i < n; i++)
		if (x >= r[i].x && x < r[i].x + r[i].width && y >= r[i].y &&
		    y < r[i].y + r[i].height)
			return YES;
	return NO;
}

- (BOOL)dragRegionContainsX:(double)x y:(double)y
{
	return rectsContain(self.dragRects, x, y) && !rectsContain(self.dragExcludes, x, y);
}
@end

static NSMutableArray<WSWindow *> *stack;	/* on screen, front to back */
static NSMutableArray<WSWindow *> *allWindows;	/* in the order they were made */
static SLSWindowID nextWindowID = 1;

static WSWindow *windowWithID(SLSWindowID windowID);

WSWindow *
WSWindowAtPoint(double x, double y)
{
	for (WSWindow *w in stack) {
		SLSRect f = w.frame;
		if (x >= f.x && x < f.x + f.width && y >= f.y && y < f.y + f.height)
			return w;
	}
	return nil;
}

NSArray<WSWindow *> *
WSWindowStack(void)
{
	return stack ? [stack copy] : @[];
}

WSWindow *
WSWindowFrontmostOf(WSConnection *c)
{
	for (WSWindow *w in stack)
		if (w.owner == c)
			return w;
	return nil;
}

WSWindow *
WSWindowWithID(SLSWindowID windowID)
{
	return windowWithID(windowID);
}

static WSWindow *
windowWithID(SLSWindowID windowID)
{
	for (WSWindow *w in allWindows)
		if (w.windowID == windowID)
			return w;
	return nil;
}

/* What the window covers on screen, if it is on screen: its frame, or its
 * surface where a surface of the old size is still shown. */
static void damageRect(WSWindow *w, SLSRect r);

static void
damageWindow(WSWindow *w)
{
	SLSRect r = w.frame;
	WSSurface *surface = w.surface;

	if (!w.onScreen)
		return;
	if (w.resizing)
		damageRect(w, w.shownFrame);
	if (surface != nil && surface.width > r.width)
		r.width = surface.width;
	if (surface != nil && surface.height > r.height)
		r.height = surface.height;
	damageRect(w, r);
}

static void
damageRect(WSWindow *w, SLSRect r)
{
	if (w.hasShadow) {
		r.x -= kWSShadowRadius;
		r.y -= kWSShadowRadius - kWSShadowOffsetY;
		r.width += 2 * kWSShadowRadius;
		r.height += 2 * kWSShadowRadius;
	}
	WSDamageGlobalRect(r);
}

/* 400 ms: a heavy window (System Preferences' General pane at 3440x1440
   on PC 1) took longer than 100 ms to draw its new size, and its new
   frame's shadow and empty area showed first. A window resized by hand
   commits each size at once, so it does not wait. */
static const uint64_t kResizeWaitNs = 400000000;

/* The resize shown: the old frame and the new one drawn again. */
static void
endResizing(WSWindow *w)
{
	if (!w.resizing)
		return;
	damageWindow(w);
	w.resizing = NO;
}

static BOOL
frameIsValid(SLSRect f)
{
	return isfinite(f.x) && isfinite(f.y) && isfinite(f.width) && isfinite(f.height) &&
	    f.width >= 0 && f.height >= 0;
}

/* ---- The status area ---- */

/* Status items, right to left by position (MB1): each one's position is
 * its app's saved one, or past the others' when it came. */
static NSMutableArray<WSWindow *> *statusItems;
static NSMapTable<WSWindow *, NSNumber *> *statusPositions;

static double
statusPosition(WSWindow *w)
{
	return [[statusPositions objectForKey:w] doubleValue];
}

static void
sortStatusItems(void)
{
	[statusItems sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(WSWindow *a, WSWindow *b) {
		double pa = statusPosition(a), pb = statusPosition(b);
		return pa < pb ? NSOrderedAscending : pa > pb ? NSOrderedDescending : NSOrderedSame;
	}];
}

static void
layoutStatusArea(void)
{
	WSDisplay *d = WSDisplays.firstObject;
	double right;

	if (d == nil)
		return;
	sortStatusItems();
	right = d.x + d.width;
	for (WSWindow *w in statusItems) {
		if (!w.onScreen)
			continue;
		SLSRect f = w.frame;
		right -= f.width;
		if (f.x == right && f.y == d.y)
			continue;
		f.x = right;
		f.y = d.y;
		WSWindowSetFrame(w, f);
		/* Its app learns where it is, as after a move. */
		SLSEvent moved;
		memset(&moved, 0, sizeof(moved));
		moved.type = kSLSEventWindowMoved;
		moved.window = w.windowID;
		moved.x = f.x;
		moved.y = f.y;
		moved.clickCount = 1;
		moved.timestamp = WSNanoseconds();
		if (w.owner != nil)
			WSEventsEnqueue(w.owner, &moved);
	}
}

void
WSWindowsLayoutStatusItems(void)
{
	layoutStatusArea();
}

/* A window went: the items left of it close up. */
static void
statusItemGone(WSWindow *w)
{
	if (![statusItems containsObject:w])
		return;
	[statusItems removeObject:w];
	[statusPositions removeObjectForKey:w];
	layoutStatusArea();
}

static BOOL
isStatusItem(WSWindow *w)
{
	return [statusItems containsObject:w];
}

/* ---- Minimized windows ---- */

/* Tells the connections that asked: w was minimized, or restored. */
static void
notifyMinimized(WSWindow *w)
{
	SLSEvent e;

	memset(&e, 0, sizeof(e));
	e.type = w.minimized ? kSLSEventWindowMinimized : kSLSEventWindowRestored;
	e.window = w.windowID;
	e.x = w.frame.x;
	e.y = w.frame.y;
	e.timestamp = WSNanoseconds();
	for (WSConnection *c in [WSConnection allConnections])
		if (c.windowNotifications || c == w.owner)
			WSEventsEnqueue(c, &e);
}

static void detach(WSWindow *child);

WSWindow *
WSWindowCreate(WSConnection *owner, int32_t level, SLSRect frame)
{
	if (allWindows == nil) {
		allWindows = [NSMutableArray array];
		stack = [NSMutableArray array];
	}
	WSWindow *w = [[WSWindow alloc] initWithID:nextWindowID++ owner:owner];
	w.level = level;
	w.frame = frame;
	[allWindows addObject:w];
	return w;
}

static void sheetOrderedOut(WSWindow *w);

void
WSWindowRelease(WSWindow *w)
{
	/* A sheet released on the screen closes as if ordered out. */
	if (w.onScreen && w.sheetParent != nil)
		sheetOrderedOut(w);
	damageWindow(w);
	[stack removeObject:w];
	[allWindows removeObject:w];
	w.onScreen = NO;
	WSInputModelChanged();
	statusItemGone(w);
	WSEventsWindowGone(w);
	detach(w);
	for (WSWindow *child in [w.children copy])
		detach(child);
}

/* Tells a window's app the server moved it, as after a move. */
static void
notifyMoved(WSWindow *w)
{
	SLSEvent moved;

	if (w.owner == nil)
		return;
	memset(&moved, 0, sizeof(moved));
	moved.type = kSLSEventWindowMoved;
	moved.window = w.windowID;
	moved.x = w.frame.x;
	moved.y = w.frame.y;
	moved.clickCount = 1;
	moved.timestamp = WSNanoseconds();
	WSEventsEnqueue(w.owner, &moved);
}

/* Its children (and theirs) move with a window. */
void
WSWindowSetFrame(WSWindow *w, SLSRect frame)
{
	double dx = frame.x - w.frame.x, dy = frame.y - w.frame.y;
	BOOL resized = frame.width != w.frame.width || frame.height != w.frame.height;
	WSSurface *shown = w.surface;

	/* A new size with a picture shown: that picture stays in its frame
	 * until the window's new one comes (wss_window_commit). */
	if (resized && !w.resizing && w.onScreen && [shown isKindOfClass:[WSSurface class]] &&
	    shown.committed) {
		w.shownFrame = w.frame;
		w.resizing = YES;
		w.resizingSince = WSNanoseconds();
		__weak WSWindow *weak = w;
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)kResizeWaitNs + 1000000), WSIPCQueue, ^{
			WSWindow *later = weak;
			if (later != nil && later.resizing && WSNanoseconds() - later.resizingSince >= kResizeWaitNs)
				endResizing(later);
		});
	}
	damageWindow(w);
	w.frame = frame;
	damageWindow(w);
	WSInputModelChanged();
	if (dx == 0 && dy == 0)
		return;
	for (WSWindow *child in [w.children copy]) {
		SLSRect f = child.frame;
		f.x += dx;
		f.y += dy;
		WSWindowSetFrame(child, f);
		notifyMoved(child);
	}
}

/* ---- Child windows ---- */

static NSUInteger levelEdge(int32_t level, BOOL front);

/* Puts a window's children next to it in the order, and back on the
 * screen if they left with it. */
static void
placeChildren(WSWindow *w)
{
	/* Last attached nearest the parent: the first goes on the outside. */
	for (WSWindow *child in [w.children reverseObjectEnumerator]) {
		if (!child.onScreen && !child.hiddenWithParent)
			continue;
		damageWindow(child);
		[stack removeObject:child];
		NSUInteger index = [stack indexOfObject:w];
		if (index == NSNotFound)
			continue;
		if (child.level != w.level)
			index = levelEdge(child.level, child.childPlace != kSLSOrderBelow);
		else if (child.childPlace == kSLSOrderBelow)
			index++;
		[stack insertObject:child atIndex:index];
		child.onScreen = YES;
		child.hiddenWithParent = NO;
		damageWindow(child);
		placeChildren(child);
	}
}

/* Its children leave the screen with a window, to come back with it. */
static void
hideChildren(WSWindow *w)
{
	for (WSWindow *child in w.children) {
		if (!child.onScreen)
			continue;
		damageWindow(child);
		[stack removeObject:child];
		child.onScreen = NO;
		child.hiddenWithParent = YES;
		WSEventsWindowGone(child);
		hideChildren(child);
	}
}

static void
detach(WSWindow *child)
{
	[child.parent.children removeObject:child];
	child.parent = nil;
	child.hiddenWithParent = NO;
}

/* Where a window of this level goes: the front of its level, or the back. */
static NSUInteger
levelEdge(int32_t level, BOOL front)
{
	NSUInteger i = 0;

	while (i < stack.count &&
	    (front ? stack[i].level > level : stack[i].level >= level))
		i++;
	return i;
}

/* ---- Sheets ---- */

/* Sheets closing after their windows left the screen. */
static NSMutableArray<WSSheetGhost *> *sheetGhosts;

/* How long an opening waits for the sheet's first picture after it was
 * ordered in (one drawn before shows then). */
static const uint64_t kSheetPictureWaitNs = 100000000;

/* Where a motion is now; *running when it is not over. */
static double
motionProgress(WSSheetMotion m, uint64_t now, BOOL *running)
{
	if (m.start == 0) {
		*running = m.from != m.to;
		return m.from;
	}
	if (m.duration == 0 || now >= m.start + m.duration) {
		*running = NO;
		return m.to;
	}
	double t = (double)(now - m.start) / (double)m.duration;
	double eased = 1 - (1 - t) * (1 - t) * (1 - t);	/* fast, then slowing */
	*running = YES;
	return m.from + (m.to - m.from) * eased;
}

static uint64_t
millisToNs(uint32_t ms, double part)
{
	return (uint64_t)(ms * part * 1000000.0);
}

/* A shadow's reach around a rectangle, for damage. */
static SLSRect
withShadow(SLSRect r)
{
	r.x -= kWSShadowRadius;
	r.y -= kWSShadowRadius;
	r.width += 2 * kWSShadowRadius;
	r.height += 2 * kWSShadowRadius + kWSShadowOffsetY;
	return r;
}

/* A sheet comes on the screen: it opens from where a closing of it got
 * to (0 when there is none), once it is drawn. */
static void
sheetOrderedIn(WSWindow *w)
{
	double from = 0;
	uint64_t now = WSNanoseconds();

	for (WSSheetGhost *g in [sheetGhosts copy])
		if (g.windowID == w.windowID) {
			BOOL running;
			from = motionProgress(g.motion, now, &running);
			WSWindow *parent = g.parent;
			if (parent != nil && parent.onScreen)
				WSDamageGlobalRect(withShadow(parent.frame));
			[sheetGhosts removeObject:g];
		}
	w.sheetMotion = (WSSheetMotion){ from, 1, 0, millisToNs(w.sheetStyle.openMillis, 1 - from) };
	w.sheetPictured = NO;
	w.sheetShownAt = now;
	/* Drawn already (its buffers kept from before): it opens with that. */
	__weak WSWindow *weak = w;
	dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)kSheetPictureWaitNs + 1000000),
	    WSIPCQueue, ^{
		WSWindow *later = weak;
		if (later != nil && later.onScreen)
			damageWindow(later);
	});
}

/* A sheet leaves the screen (or goes away): it closes from where it is,
 * from a copy of its picture. */
static void
sheetOrderedOut(WSWindow *w)
{
	WSWindow *parent = w.sheetParent;
	BOOL running;
	uint64_t now = WSNanoseconds();
	double at = motionProgress(w.sheetMotion, now, &running);

	w.sheetMotion = (WSSheetMotion){ 0, 0, 0, 0 };
	if (parent == nil || !parent.onScreen)
		return;
	WSDamageGlobalRect(withShadow(parent.frame));
	if (at <= 0 || w.sheetStyle.closeMillis == 0)
		return;
	WSPictureCopy *picture = [[WSPictureCopy alloc] initWithSurface:w.surface];
	if (picture == nil)
		return;
	WSSheetGhost *g = [[WSSheetGhost alloc] init];
	g.parent = parent;
	g.windowID = w.windowID;
	g.picture = picture;
	g.offset = (SLSRect){ w.frame.x - parent.frame.x, w.frame.y - parent.frame.y,
	    w.frame.width, w.frame.height };
	g.shadow = w.hasShadow;
	g.style = w.sheetStyle;
	g.motion = (WSSheetMotion){ at, 0, now, millisToNs(w.sheetStyle.closeMillis, at) };
	if (sheetGhosts == nil)
		sheetGhosts = [NSMutableArray array];
	[sheetGhosts addObject:g];
	WSDamageGlobalRect(withShadow(w.frame));
}

/* A sheet's scale at a progress. */
static double
sheetScale(SLSSheetStyle style, double progress)
{
	if ((style.flags & kSLSSheetReduceMotion) || style.startScale == 0)
		return 1;
	double from = style.startScale / 1000.0;
	return from + (1 - from) * progress;
}

/* A premultiplied colour faded to a part of itself. */
static uint32_t
fadeColor(uint32_t argb, double part)
{
	uint32_t r = 0;

	if (part <= 0)
		return 0;
	if (part >= 1)
		return argb;
	for (int i = 0; i < 4; i++)
		r |= (uint32_t)(((argb >> (8 * i)) & 0xff) * part + 0.5) << (8 * i);
	return r;
}

int
WSWindowOrder(WSWindow *w, int32_t place, SLSWindowID relativeTo)
{
	WSWindow *relative = nil;

	if (place != kSLSOrderOut && place != kSLSOrderAbove && place != kSLSOrderBelow)
		return kSLSErrorIllegalArgument;
	if (relativeTo != 0) {
		relative = windowWithID(relativeTo);
		if (relative == nil || relative == w)
			return kSLSErrorIllegalArgument;
	}
	BOOL wasOnScreen = w.onScreen;
	damageWindow(w);
	[stack removeObject:w];
	w.onScreen = NO;
	WSInputModelChanged();
	if (place == kSLSOrderOut) {
		if (wasOnScreen && w.sheetParent != nil)
			sheetOrderedOut(w);
		/* The status items left of it close up. */
		if (isStatusItem(w))
			layoutStatusArea();
		WSEventsWindowGone(w);
		hideChildren(w);
		return kSLSErrorSuccess;
	}
	w.hiddenWithParent = NO;
	/* Ordered in, a minimized window is restored. */
	if (w.minimized) {
		w.minimized = NO;
		notifyMinimized(w);
	}

	NSUInteger index;
	/* Next to the relative window when it is on screen at the same level;
	 * otherwise at the front (above) or back (below) of the level. */
	if (relative != nil && relative.onScreen && relative.level == w.level) {
		index = [stack indexOfObject:relative];
		if (place == kSLSOrderBelow)
			index++;
	} else
		index = levelEdge(w.level, place == kSLSOrderAbove);
	[stack insertObject:w atIndex:index];
	w.onScreen = YES;
	if (!wasOnScreen && w.sheetParent != nil)
		sheetOrderedIn(w);
	damageWindow(w);
	if (isStatusItem(w))
		layoutStatusArea();
	/* A child stays next to its parent; the parent brings its children. */
	if (w.parent != nil && w.parent.onScreen)
		placeChildren(w.parent);
	else
		placeChildren(w);
	return kSLSErrorSuccess;
}

unsigned
WSWindowsConnectionDied(WSConnection *c)
{
	unsigned n = 0;

	for (WSWindow *w in [allWindows copy])
		if (w.owner == c || w.owner == nil) {
			WSWindowRelease(w);
			n++;
		}
	return n;
}

/* ---- Routines ---- */

/* The caller's own window, or why not. */
static WSWindow *
ownWindow(audit_token_t token, SLSWindowID windowID, int32_t *result)
{
	WSConnection *c = [WSConnection connectionForToken:token];
	WSWindow *w = windowWithID(windowID);

	if (c == nil)
		*result = kSLSErrorInvalidConnection;
	else if (w == nil)
		*result = kSLSErrorIllegalArgument;
	else if (w.owner != c)
		*result = kSLSErrorCannotComplete;
	else {
		*result = kSLSErrorSuccess;
		return w;
	}
	return nil;
}

kern_return_t
wss_window_create(mach_port_t server, audit_token_t token, int32_t level, SLSRect frame,
    int32_t *result, uint32_t *window)
{
	WSConnection *c = [WSConnection connectionForToken:token];

	*window = 0;
	if (c == nil)
		*result = kSLSErrorInvalidConnection;
	else if (!frameIsValid(frame))
		*result = kSLSErrorIllegalArgument;
	else {
		*window = WSWindowCreate(c, level, frame).windowID;
		*result = kSLSErrorSuccess;
	}
	return KERN_SUCCESS;
}

kern_return_t
wss_window_release(mach_port_t server, audit_token_t token, uint32_t window,
    int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	if (w != nil) {
		/* A shielding window goes with its capture. */
		for (WSDisplay *d in WSDisplays)
			if (d.shield == w) {
				*result = kSLSErrorCannotComplete;
				return KERN_SUCCESS;
			}
		WSWindowRelease(w);
	}
	return KERN_SUCCESS;
}

kern_return_t
wss_window_set_frame(mach_port_t server, audit_token_t token, uint32_t window,
    SLSRect frame, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	if (w != nil) {
		if (frameIsValid(frame)) {
			WSWindowSetFrame(w, frame);
			/* A status item's width is its own, its place the server's. */
			if (isStatusItem(w))
				layoutStatusArea();
		} else
			*result = kSLSErrorIllegalArgument;
	}
	return KERN_SUCCESS;
}

kern_return_t
wss_window_set_status_item(mach_port_t server, audit_token_t token, uint32_t window,
    int32_t item, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	if (w == nil)
		return KERN_SUCCESS;
	if (statusItems == nil) {
		statusItems = [NSMutableArray array];
		statusPositions = [NSMapTable strongToStrongObjectsMapTable];
	}
	if (item && !isStatusItem(w)) {
		/* Left of the others until its app gives its saved place. */
		double last = 0;
		for (WSWindow *o in statusItems)
			last = MAX(last, statusPosition(o));
		[statusItems addObject:w];
		[statusPositions setObject:@(last + 1) forKey:w];
		layoutStatusArea();
	} else if (!item)
		statusItemGone(w);
	return KERN_SUCCESS;
}

kern_return_t
wss_window_set_shadow(mach_port_t server, audit_token_t token, uint32_t window, int32_t shadow,
    int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	if (w != nil && w.hasShadow != (shadow != 0)) {
		damageWindow(w);
		w.hasShadow = shadow != 0;
		damageWindow(w);
	}
	return KERN_SUCCESS;
}

kern_return_t
wss_window_set_parent(mach_port_t server, audit_token_t token, uint32_t child,
    uint32_t parent, int32_t place, int32_t *result)
{
	WSWindow *c = ownWindow(token, child, result);
	WSWindow *p = nil;

	if (c == nil)
		return KERN_SUCCESS;
	if (parent != 0) {
		p = ownWindow(token, parent, result);
		if (p == nil)
			return KERN_SUCCESS;
		if (place != kSLSOrderAbove && place != kSLSOrderBelow) {
			*result = kSLSErrorIllegalArgument;
			return KERN_SUCCESS;
		}
		/* Not itself, nor one of its own children. */
		for (WSWindow *a = p; a != nil; a = a.parent)
			if (a == c) {
				*result = kSLSErrorIllegalArgument;
				return KERN_SUCCESS;
			}
	}
	detach(c);
	if (p != nil) {
		c.parent = p;
		c.childPlace = place;
		[p.children addObject:c];
		if (p.onScreen && c.onScreen)
			placeChildren(p);
	}
	*result = kSLSErrorSuccess;
	return KERN_SUCCESS;
}

kern_return_t
wss_window_set_sheet(mach_port_t server, audit_token_t token, uint32_t window, uint32_t parent,
    SLSSheetStyle style, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);
	WSWindow *p = nil;

	if (w == nil)
		return KERN_SUCCESS;
	if (parent != 0) {
		p = ownWindow(token, parent, result);
		if (p == nil)
			return KERN_SUCCESS;
		if (p == w || style.startScale > 1000 || style.openMillis > 2000 ||
		    style.closeMillis > 2000) {
			*result = kSLSErrorIllegalArgument;
			return KERN_SUCCESS;
		}
	}
	WSWindow *was = w.sheetParent;
	if (was != nil && was.onScreen)
		WSDamageGlobalRect(withShadow(was.frame));
	w.sheetParent = p;
	w.sheetStyle = style;
	/* Made a sheet on the screen: shown as it is, its parent dimmed. */
	w.sheetMotion = (WSSheetMotion){ 1, 1, 0, 0 };
	if (p != nil && p.onScreen)
		WSDamageGlobalRect(withShadow(p.frame));
	*result = kSLSErrorSuccess;
	return KERN_SUCCESS;
}

kern_return_t
wss_window_image(mach_port_t server, audit_token_t token, uint32_t window, int32_t *result,
    uint32_t *width, uint32_t *height, uint32_t *rowBytes, ws_pixels_t *pixels,
    mach_msg_type_number_t *count)
{
	WSConnection *c = [WSConnection connectionForToken:token];
	WSWindow *w = windowWithID(window);
	WSSurface *s = w.surface;

	*width = *height = *rowBytes = 0;
	*pixels = NULL;
	*count = 0;
	if (c == nil) {
		*result = kSLSErrorInvalidConnection;
		return KERN_SUCCESS;
	}
	if (w == nil) {
		*result = kSLSErrorIllegalArgument;
		return KERN_SUCCESS;
	}
	/* SHORTCUT(M5): another app's window under the built-in policy of event
	 * taps (root or the console's user), until the privacy service's
	 * screen recording permission; taken in WS4a. */
	if (w.owner != c && !WSMayControlInput(c)) {
		*result = kSLSErrorCannotComplete;
		return KERN_SUCCESS;
	}
	if (s == nil || !s.committed) {
		*result = kSLSErrorCannotComplete;	/* nothing drawn yet */
		return KERN_SUCCESS;
	}
	vm_address_t copy = 0;
	vm_size_t size = (vm_size_t)s.rowBytes * s.height;
	if (vm_allocate(mach_task_self(), &copy, size, VM_FLAGS_ANYWHERE) != KERN_SUCCESS) {
		*result = kSLSErrorFailure;
		return KERN_SUCCESS;
	}
	NSArray *under = w.underLayers;
	if (under.count == 0) {
		memcpy((void *)copy, [s lockFront], size);
		[s unlock];
	} else {
		/* Its layers under its content first, which shows over them
		 * where it is clear (Firefox's tiles, OpenGL views), as on the
		 * screen. */
		memset((void *)copy, 0, size);
		pixman_image_t *to = pixman_image_create_bits(PIXMAN_a8r8g8b8, s.width, s.height,
		    (uint32_t *)copy, s.rowBytes);
		for (WSUnderLayer *u in under) {
			WSIOSurfaceBacking *b = u.surface;
			SLSIntRect c = u.clip;
			pixman_image_t *from = pixman_image_create_bits(PIXMAN_a8r8g8b8, b.width, b.height,
			    (uint32_t *)(uintptr_t)[b lockFront], b.rowBytes);
			pixman_region32_t clip;
			pixman_region32_init_rect(&clip, c.x, c.y, (unsigned)MAX(c.width, 0), (unsigned)MAX(c.height, 0));
			pixman_image_set_clip_region32(to, &clip);
			pixman_image_composite32(PIXMAN_OP_OVER, from, NULL, to, 0, 0, 0, 0, u.x, u.y, b.width,
			    b.height);
			pixman_image_set_clip_region32(to, NULL);
			pixman_region32_fini(&clip);
			pixman_image_unref(from);
			[b unlock];
		}
		pixman_image_t *content = pixman_image_create_bits(PIXMAN_a8r8g8b8, s.width, s.height,
		    (uint32_t *)(uintptr_t)[s lockFront], s.rowBytes);
		pixman_image_composite32(PIXMAN_OP_OVER, content, NULL, to, 0, 0, 0, 0, 0, 0, s.width,
		    s.height);
		pixman_image_unref(content);
		[s unlock];
		pixman_image_unref(to);
	}
	/* With its layer over it, as on the screen. */
	WSIOSurfaceBacking *layer = w.layerSurface;
	if (layer != nil) {
		SLSIntRect r = w.layerRect;
		pixman_image_t *to = pixman_image_create_bits(PIXMAN_a8r8g8b8, s.width, s.height,
		    (uint32_t *)copy, s.rowBytes);
		pixman_image_t *from = pixman_image_create_bits(PIXMAN_a8r8g8b8, layer.width,
		    layer.height, (uint32_t *)(uintptr_t)[layer lockFront], layer.rowBytes);
		pixman_image_composite32(PIXMAN_OP_OVER, from, NULL, to, 0, 0, 0, 0, r.x, r.y, r.width,
		    r.height);
		pixman_image_unref(from);
		pixman_image_unref(to);
		[layer unlock];
	}
	/* MIG sends it out of line and deallocates it here (dealloc). */
	*pixels = (ws_pixels_t)copy;
	*count = (mach_msg_type_number_t)size;
	*width = s.width;
	*height = s.height;
	*rowBytes = s.rowBytes;
	*result = kSLSErrorSuccess;
	return KERN_SUCCESS;
}

kern_return_t
wss_window_set_minimized(mach_port_t server, audit_token_t token, uint32_t window,
    int32_t minimized, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	/* The Dock restores the windows it keeps (a click on one's tile); the
	 * owner hears it from kSLSEventWindowRestored. */
	if (w == nil && !minimized && *result == kSLSErrorCannotComplete && WSIsDock(token)) {
		w = windowWithID(window);
		*result = kSLSErrorSuccess;
	}
	if (w == nil || (minimized != 0) == w.minimized)
		return KERN_SUCCESS;
	if (minimized) {
		WSWindowOrder(w, kSLSOrderOut, 0);
		w.minimized = YES;
		notifyMinimized(w);
	} else
		WSWindowOrder(w, kSLSOrderAbove, 0);	/* restores it */
	return KERN_SUCCESS;
}

kern_return_t
wss_window_notifications(mach_port_t server, audit_token_t token, int32_t on,
    int32_t *result)
{
	WSConnection *c = [WSConnection connectionForToken:token];

	if (c == nil)
		*result = kSLSErrorInvalidConnection;
	else {
		c.windowNotifications = on != 0;
		*result = kSLSErrorSuccess;
	}
	return KERN_SUCCESS;
}

kern_return_t
wss_window_set_level(mach_port_t server, audit_token_t token, uint32_t window,
    int32_t level, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	if (w != nil && w.level != level) {
		w.level = level;
		/* On screen, it moves to the front of its new level. */
		if (w.onScreen)
			WSWindowOrder(w, kSLSOrderAbove, 0);
	}
	return KERN_SUCCESS;
}

kern_return_t
wss_window_order(mach_port_t server, audit_token_t token, uint32_t window, int32_t place,
    uint32_t relative, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	if (w != nil)
		*result = WSWindowOrder(w, place, relative);
	return KERN_SUCCESS;
}

/* The list in CGWindowListCopyWindowInfo's order: on screen front to back,
 * then the others. */
static NSArray<WSWindow *> *
orderedWindows(void)
{
	NSMutableArray *list = [NSMutableArray arrayWithArray:stack];

	for (WSWindow *w in allWindows)
		if (!w.onScreen)
			[list addObject:w];
	return list;
}

kern_return_t
wss_window_list(mach_port_t server, uint32_t option, uint32_t relativeTo,
    ws_window_list_t windows, mach_msg_type_number_t *count)
{
	const uint32_t relativeOptions = kSLSWindowListOnScreenAboveWindow |
	    kSLSWindowListOnScreenBelowWindow;
	NSArray<WSWindow *> *list = orderedWindows();
	NSUInteger pivot = NSNotFound;

	*count = 0;
	if ((option & (relativeOptions | kSLSWindowListIncludingWindow)) && relativeTo != 0) {
		for (NSUInteger i = 0; i < list.count; i++)
			if (list[i].windowID == relativeTo)
				pivot = i;
		if (pivot == NSNotFound)
			return KERN_SUCCESS;	/* an unknown window: an empty list */
	}
	for (NSUInteger i = 0; i < list.count && *count < kSLSMaxWindowList; i++) {
		WSWindow *w = list[i];
		BOOL keep;

		if ((option & kSLSWindowListExcludeDesktopElements) &&
		    w.level <= kSLSDesktopIconWindowLevel)
			continue;
		if (option & relativeOptions) {
			if (pivot == NSNotFound)
				keep = w.onScreen;
			else if (i == pivot)
				keep = (option & kSLSWindowListIncludingWindow) != 0;
			else if (i < pivot)
				keep = (option & kSLSWindowListOnScreenAboveWindow) && w.onScreen;
			else
				keep = (option & kSLSWindowListOnScreenBelowWindow) && w.onScreen;
		} else if (option & kSLSWindowListIncludingWindow)
			keep = (pivot != NSNotFound && i == pivot);
		else if (option & kSLSWindowListOnScreenOnly)
			keep = w.onScreen;
		else
			keep = YES;
		if (keep)
			windows[(*count)++] = w.windowID;
	}
	return KERN_SUCCESS;
}

/*
 * A process's name, for any process: its executable's file name, else its
 * command name. Not proc_name, whose flavor (PROC_PIDTBSDINFO) the kernel
 * gives only for processes of the caller's own user, and the server runs
 * as _windowserver; the path and the short BSD info are for anyone.
 */
static void
ownerName(pid_t pid, char *name, size_t size)
{
	char path[PROC_PIDPATHINFO_MAXSIZE];
	struct proc_bsdshortinfo info;

	name[0] = '\0';
	if (proc_pidpath(pid, path, sizeof(path)) > 0) {
		const char *slash = strrchr(path, '/');
		strlcpy(name, slash != NULL ? slash + 1 : path, size);
	} else if (proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &info, sizeof(info)) ==
	    (int)sizeof(info))
		strlcpy(name, info.pbsi_comm, size);
}

kern_return_t
wss_window_info(mach_port_t server, uint32_t window, int32_t *result, SLSWindowInfo *info)
{
	WSWindow *w = windowWithID(window);

	memset(info, 0, sizeof(*info));
	if (w == nil) {
		*result = kSLSErrorIllegalArgument;
		return KERN_SUCCESS;
	}
	info->window = w.windowID;
	info->level = w.level;
	info->ownerPID = w.owner.pid;
	info->connection = w.owner.connectionID;
	info->x = w.frame.x;
	info->y = w.frame.y;
	info->width = w.frame.width;
	info->height = w.frame.height;
	info->alpha = w.alpha;
	info->flags = (w.onScreen ? kSLSWindowOnScreen : 0) |
	    (w.minimized ? kSLSWindowMinimized : 0) | (w.hasShadow ? kSLSWindowHasShadow : 0);
	info->sharingState = 1;		/* kCGWindowSharingReadOnly */
	ownerName(w.owner.pid, info->ownerName, sizeof(info->ownerName));
	*result = kSLSErrorSuccess;
	return KERN_SUCCESS;
}

kern_return_t
wss_window_set_alpha(mach_port_t server, audit_token_t token, uint32_t window, double alpha,
    int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	if (w == nil)
		return KERN_SUCCESS;
	if (!isfinite(alpha) || alpha < 0 || alpha > 1) {
		*result = kSLSErrorIllegalArgument;
		return KERN_SUCCESS;
	}
	w.alpha = alpha;
	damageWindow(w);
	return KERN_SUCCESS;
}

/* ---- Surfaces ---- */

kern_return_t
wss_window_surface(mach_port_t server, audit_token_t token, uint32_t window, int32_t *result,
    uint32_t *surfaceID, uint32_t *width, uint32_t *height, uint32_t *rowBytes,
    uint32_t *back, mach_port_t *memory)
{
	WSWindow *w = ownWindow(token, window, result);

	*surfaceID = *width = *height = *rowBytes = *back = 0;
	*memory = MACH_PORT_NULL;
	if (w == nil)
		return KERN_SUCCESS;
	double fw = ceil(w.frame.width), fh = ceil(w.frame.height);
	if (fw < 1 || fh < 1 || fw > kSLSMaxSurfaceSide || fh > kSLSMaxSurfaceSide) {
		*result = kSLSErrorIllegalArgument;
		return KERN_SUCCESS;
	}
	if ([w.surface isKindOfClass:[WSIOSurfaceBacking class]]) {
		*result = kSLSErrorCannotComplete;	/* it shows its app's IOSurface */
		return KERN_SUCCESS;
	}
	WSSurface *current = w.pendingSurface ? w.pendingSurface : w.surface;
	if (current == nil || current.width != fw || current.height != fh) {
		current = [[WSSurface alloc] initWithWidth:(uint32_t)fw height:(uint32_t)fh];
		if (current == nil) {
			*result = kSLSErrorFailure;
			return KERN_SUCCESS;
		}
		/* A shown surface stays until the new one is committed. */
		if (w.surface == nil || ![w.surface committed]) {
			w.surface = current;
			w.pendingSurface = nil;
		} else
			w.pendingSurface = current;
	}
	WSSurface *given = current;
	*surfaceID = given.surfaceID;
	*width = given.width;
	*height = given.height;
	*rowBytes = given.rowBytes;
	*back = given.backBuffer;
	*memory = given.memoryEntry;
	return KERN_SUCCESS;
}

kern_return_t
wss_window_commit(mach_port_t server, audit_token_t token, uint32_t window, uint32_t surfaceID,
    uint32_t buffer, ws_damage_t damage, mach_msg_type_number_t count, int32_t *result,
    uint32_t *back)
{
	WSWindow *w = ownWindow(token, window, result);
	WSSurface *surface;

	*back = 0;
	if (w == nil)
		return KERN_SUCCESS;
	surface = w.pendingSurface ? w.pendingSurface : w.surface;
	if (surface == nil || surface.surfaceID != surfaceID) {
		*result = kSLSErrorRangeCheck;	/* a surface the window no longer has */
		return KERN_SUCCESS;
	}
	BOOL first = !surface.committed;
	if (![surface commitBuffer:buffer]) {
		*result = kSLSErrorIllegalArgument;
		return KERN_SUCCESS;
	}
	BOOL swapped = w.pendingSurface != nil;
	if (swapped) {
		/* The new size shows from now: the old area and the new one change. */
		damageWindow(w);
		w.surface = w.pendingSurface;
		w.pendingSurface = nil;
		first = YES;
	}
	/* A new picture: the resize shows now, all at once (one after
	 * another while a window is resized by hand, each as it comes). */
	if (w.resizing && (swapped || (surface.width == (uint32_t)ceil(w.frame.width) &&
	    surface.height == (uint32_t)ceil(w.frame.height))))
		endResizing(w);
	if (first)
		damageWindow(w);
	else if (w.onScreen)
		for (mach_msg_type_number_t i = 0; i < count; i++)
			WSDamageGlobalRect((SLSRect){ w.frame.x + damage[i].x, w.frame.y + damage[i].y,
			    damage[i].width, damage[i].height });
	WSStatsCountCommit();
	w.sheetPictured = YES;
	*back = surface.backBuffer;
	return KERN_SUCCESS;
}

/* The window shows an IOSurface of its app, or again buffers of its own
 * (surface 0). */
/* An IOSurface of the window's app, of this size: one it showed lately
 * again (so what the compositor took of it is kept), else looked up.
 * listCount: the layers of the list it is for (0: not for one). */
static WSIOSurfaceBacking *
recentIOSurface(WSWindow *w, uint32_t surfaceID, uint32_t width, uint32_t height,
    NSUInteger listCount)
{
	WSIOSurfaceBacking *backing = nil;

	for (WSIOSurfaceBacking *b in w.recentIOSurfaces)
		if (b.surfaceID == surfaceID && b.width == width && b.height == height)
			backing = b;
	if (backing == nil)
		backing = [[WSIOSurfaceBacking alloc] initWithSurfaceID:surfaceID width:width
		    height:height];
	if (backing == nil)
		return nil;
	if (w.recentIOSurfaces == nil)
		w.recentIOSurfaces = [NSMutableArray array];
	[w.recentIOSurfaces removeObjectIdenticalTo:backing];
	[w.recentIOSurfaces addObject:backing];
	NSUInteger keep = MAX((NSUInteger)kRecentIOSurfaces, 2 * MAX(w.underLayers.count, listCount));
	while (w.recentIOSurfaces.count > keep)
		[w.recentIOSurfaces removeObjectAtIndex:0];
	return backing;
}

/* The window's layer, in global coordinates (for damage). */
static void
damageLayer(WSWindow *w)
{
	SLSIntRect r = w.layerRect;

	if (w.onScreen && w.layerSurface != nil)
		WSDamageGlobalRect((SLSRect){ w.frame.x + r.x, w.frame.y + r.y, r.width, r.height });
}

kern_return_t
wss_window_set_layer_iosurface(mach_port_t server, audit_token_t token, uint32_t window,
    uint32_t surfaceID, int32_t x, int32_t y, int32_t width, int32_t height, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	if (w == nil)
		return KERN_SUCCESS;
	if (surfaceID == 0) {
		damageLayer(w);
		w.layerSurface = nil;
		return KERN_SUCCESS;
	}
	/* Inside the window. */
	if (width <= 0 || height <= 0 || x < 0 || y < 0 || x + width > ceil(w.frame.width) ||
	    y + height > ceil(w.frame.height)) {
		*result = kSLSErrorIllegalArgument;
		return KERN_SUCCESS;
	}
	WSIOSurfaceBacking *backing = recentIOSurface(w, surfaceID, (uint32_t)width,
	    (uint32_t)height, 0);
	if (backing == nil) {
		*result = kSLSErrorIllegalArgument;	/* none, or not BGRA of that size */
		return KERN_SUCCESS;
	}
	damageLayer(w);		/* where it was */
	w.layerSurface = backing;
	w.layerRect = (SLSIntRect){ x, y, width, height };
	w.layerSerial++;
	damageLayer(w);
	return KERN_SUCCESS;
}

/* The window's layers under its content, in global coordinates (for
   damage): the parts seen. */
static void
damageUnderLayers(WSWindow *w)
{
	if (!w.onScreen)
		return;
	for (WSUnderLayer *under in w.underLayers) {
		SLSIntRect c = under.clip;
		WSDamageGlobalRect((SLSRect){ w.frame.x + c.x, w.frame.y + c.y, c.width, c.height });
	}
}

static BOOL
sameUnderLayer(WSUnderLayer *a, WSUnderLayer *b)
{
	SLSIntRect ca = a.clip, cb = b.clip;

	return [(WSIOSurfaceBacking *)a.surface surfaceID] == [(WSIOSurfaceBacking *)b.surface surfaceID] &&
	    a.x == b.x && a.y == b.y && ca.x == cb.x && ca.y == cb.y && ca.width == cb.width &&
	    ca.height == cb.height && a.drawWidth == b.drawWidth && a.drawHeight == b.drawHeight &&
	    a.flipped == b.flipped;
}

/* Every layer of one list the same, in order, as the other's. */
static BOOL
sameUnderLayers(NSArray *a, NSArray *b)
{
	if (a.count != b.count)
		return NO;
	for (NSUInteger i = 0; i < a.count; i++)
		if (!sameUnderLayer(a[i], b[i]))
			return NO;
	return YES;
}

/* The parts seen of the layers in list that other does not have. */
static void
damageUnderLayersNotIn(WSWindow *w, NSArray *list, NSArray *other)
{
	if (!w.onScreen)
		return;
	for (WSUnderLayer *under in list) {
		BOOL kept = NO;
		for (WSUnderLayer *o in other)
			if (sameUnderLayer(under, o)) {
				kept = YES;
				break;
			}
		if (kept)
			continue;
		SLSIntRect c = under.clip;
		WSDamageGlobalRect((SLSRect){ w.frame.x + c.x, w.frame.y + c.y, c.width, c.height });
	}
}

kern_return_t
wss_window_set_layers(mach_port_t server, audit_token_t token, uint32_t window,
    SLSWindowLayer *layers, mach_msg_type_number_t count, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	(void)server;
	if (w == nil)
		return KERN_SUCCESS;
	NSMutableArray *list = [NSMutableArray arrayWithCapacity:count];
	int32_t ww = (int32_t)ceil(w.frame.width), wh = (int32_t)ceil(w.frame.height);
	for (mach_msg_type_number_t i = 0; i < count; i++) {
		SLSWindowLayer l = layers[i];
		/* Drawn at its own size, or scaled to another (a video's frame). */
		uint32_t dw = l.drawWidth != 0 ? l.drawWidth : l.width;
		uint32_t dh = l.drawHeight != 0 ? l.drawHeight : l.height;
		if (dw > 16384 || dh > 16384)
			continue;
		/* The part seen: inside the clip, the drawn surface and the window. */
		int32_t x0 = MAX(MAX(l.clipX, l.x), 0), y0 = MAX(MAX(l.clipY, l.y), 0);
		int32_t x1 = MIN(MIN(l.clipX + l.clipWidth, l.x + (int32_t)dw), ww);
		int32_t y1 = MIN(MIN(l.clipY + l.clipHeight, l.y + (int32_t)dh), wh);
		if (l.surfaceID == 0 || l.width == 0 || l.height == 0 || x1 <= x0 || y1 <= y0)
			continue;
		WSIOSurfaceBacking *backing = recentIOSurface(w, l.surfaceID, l.width, l.height, count);
		if (backing == nil) {
			*result = kSLSErrorIllegalArgument;	/* none, or not BGRA or YCbCr of that size */
			return KERN_SUCCESS;
		}
		WSUnderLayer *under = [[WSUnderLayer alloc] init];
		under.surface = backing;
		under.x = l.x;
		under.y = l.y;
		under.drawWidth = dw;
		under.drawHeight = dh;
		under.flipped = (l.flags & kSLSWindowLayerFlipped) != 0;
		under.clip = (SLSIntRect){ x0, y0, x1 - x0, y1 - y0 };
		[list addObject:under];
	}
	NSArray *old = w.underLayers;
	if (!sameUnderLayers(old, list)) {
		/* Some changed (a tile given a new surface, moved or clipped
		   anew): only those, where they were and where they are. A
		   browser updates a few tiles of many; damaging them all made
		   the server compose the whole window for a blinking dot. */
		damageUnderLayersNotIn(w, old, list);
		w.underLayers = list.count > 0 ? list : nil;
		damageUnderLayersNotIn(w, list, old);
	} else {
		/* The same surfaces again: their pixels changed in place. */
		w.underLayers = list.count > 0 ? list : nil;
		damageUnderLayers(w);
	}
	*result = kSLSErrorSuccess;
	return KERN_SUCCESS;
}

kern_return_t
wss_window_set_layer_notify(mach_port_t server, audit_token_t token, uint32_t window,
    mach_port_t notify, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	if (w == nil) {
		if (notify != MACH_PORT_NULL)
			mach_port_deallocate(mach_task_self(), notify);
		return KERN_SUCCESS;
	}
	if (w.layerNotify != MACH_PORT_NULL)
		mach_port_deallocate(mach_task_self(), w.layerNotify);
	w.layerNotify = notify;
	return KERN_SUCCESS;
}

kern_return_t
wss_window_set_iosurface(mach_port_t server, audit_token_t token, uint32_t window,
    uint32_t surfaceID, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	if (w == nil)
		return KERN_SUCCESS;
	if (surfaceID == 0) {
		if ([w.surface isKindOfClass:[WSIOSurfaceBacking class]])
			w.surface = nil;
		w.recentIOSurfaces = nil;
		damageWindow(w);
		return KERN_SUCCESS;
	}
	WSIOSurfaceBacking *backing = recentIOSurface(w, surfaceID, (uint32_t)ceil(w.frame.width),
	    (uint32_t)ceil(w.frame.height), 0);
	if (backing == nil) {
		*result = kSLSErrorIllegalArgument;	/* none, or not BGRA of its size */
		return KERN_SUCCESS;
	}
	w.surface = (id)backing;
	w.pendingSurface = nil;
	w.sheetPictured = YES;
	damageWindow(w);
	return KERN_SUCCESS;
}

/* ---- Frames ---- */

/* A window's rounded shape: a titled window's (a shadow, a normal level,
 * not too small), as AppKit draws it. */
static BOOL
roundedFrame(BOOL shadow, int32_t level, SLSRect frame)
{
	return shadow && level >= 0 && level < 100 && frame.width >= 3 * kWSShadowCornerRadius &&
	    frame.height >= 3 * kWSShadowCornerRadius;
}

/* A window's area with its shadow, to draw again. */
static void
addMoving(NSMutableArray<NSValue *> *moving, SLSRect frame)
{
	SLSRect r = withShadow(frame);
	[moving addObject:[NSValue valueWithBytes:&r objCType:@encode(SLSRect)]];
}

/* Sheets: their openings start once they are drawn; finished closings
 * go. What moves is damaged for this frame and the next. */
static void
advanceSheets(uint64_t now, NSMutableArray<NSValue *> *moving)
{
	for (WSWindow *w in stack) {
		WSSheetMotion m = w.sheetMotion;
		if (w.sheetParent == nil || m.start != 0 || m.from == m.to)
			continue;
		WSSurface *surface = w.surface;
		if (surface == nil || !surface.committed)
			continue;
		if (w.sheetPictured || now - w.sheetShownAt >= kSheetPictureWaitNs) {
			m.start = now;
			w.sheetMotion = m;
		}
	}
	for (WSWindow *w in stack) {
		BOOL running = NO;
		WSWindow *parent = w.sheetParent;
		if (parent == nil)
			continue;
		(void)motionProgress(w.sheetMotion, now, &running);
		if (running && w.sheetMotion.start != 0) {
			addMoving(moving, w.frame);
			if (parent.onScreen)
				addMoving(moving, parent.frame);
		}
	}
	for (WSSheetGhost *g in [sheetGhosts copy]) {
		WSWindow *parent = g.parent;
		BOOL running = NO;
		(void)motionProgress(g.motion, now, &running);
		/* Where it is drawn: it may reach out of its parent (a sheet
		 * taller than its window). */
		if (parent == nil || !parent.onScreen || !running) {
			[sheetGhosts removeObject:g];
			if (parent != nil && parent.onScreen)
				WSDamageGlobalRect(withShadow(parent.frame));
			if (g.drawn.width > 0)
				WSDamageGlobalRect(withShadow(g.drawn));
			continue;
		}
		SLSRect o = g.offset;
		g.drawn = (SLSRect){ parent.frame.x + o.x, parent.frame.y + o.y, o.width, o.height };
		addMoving(moving, parent.frame);
		addMoving(moving, g.drawn);
	}
}

/* How dim a window is: as far as the sheets over it are shown. */
static uint32_t
dimOf(WSWindow *w, uint64_t now)
{
	double most = 0;
	uint32_t color = 0;
	BOOL running;

	for (WSWindow *child in w.children)
		if (child.sheetParent == w && child.onScreen) {
			double p = motionProgress(child.sheetMotion, now, &running);
			if (p >= most && child.sheetStyle.dimColor != 0) {
				most = p;
				color = child.sheetStyle.dimColor;
			}
		}
	for (WSSheetGhost *g in sheetGhosts)
		if (g.parent == w) {
			double p = motionProgress(g.motion, now, &running);
			if (p >= most && g.style.dimColor != 0) {
				most = p;
				color = g.style.dimColor;
			}
		}
	return fadeColor(color, most);
}

NSArray<WSFrameItem *> *
WSWindowSnapshot(void)
{
	NSMutableArray *items = [NSMutableArray arrayWithCapacity:stack.count];
	NSMutableArray<NSValue *> *moving = [NSMutableArray array];
	uint64_t now = WSNanoseconds();

	advanceSheets(now, moving);
	for (WSWindow *w in [stack reverseObjectEnumerator]) {
		WSFrameItem *item = [[WSFrameItem alloc] init];
		item.frame = w.resizing ? w.shownFrame : w.frame;
		item.alpha = w.alpha;
		item.surface = w.surface;
		/* A shielding window is opaque black until its app draws in it
		 * (CGDisplayGetDrawingContext). */
		WSSurface *surface = w.surface;
		item.solid = w.shield && !(surface != nil && surface.committed);
		item.shadow = w.hasShadow && !w.shield;
		item.rounded = roundedFrame(item.shadow, w.level, item.frame);
		/* A sheet fades and grows as it opens; its parent dims. */
		if (w.sheetParent != nil) {
			BOOL running;
			double p = motionProgress(w.sheetMotion, now, &running);
			item.alpha *= p;
			item.scale = sheetScale(w.sheetStyle, p);
		}
		if (w.children.count > 0 || sheetGhosts.count > 0)
			item.dimColor = dimOf(w, now);
		item.layerSurface = w.layerSurface;
		item.layerRect = w.layerRect;
		item.underLayers = w.underLayers;
		/* A layer set since the last frame: its app hears when this one
		 * is on the screen. */
		if (w.layerSurface != nil && w.layerNotify != MACH_PORT_NULL &&
		    w.layerSerial != w.layerSnapshotSerial &&
		    mach_port_mod_refs(mach_task_self(), w.layerNotify, MACH_PORT_RIGHT_SEND, 1) ==
		    KERN_SUCCESS) {
			item.layerFresh = YES;
			item.windowID = w.windowID;
			item.layerNotify = w.layerNotify;
			w.layerSnapshotSerial = w.layerSerial;
		}
		[items addObject:item];
		/* Its sheets closing after they left the screen, over it. */
		for (WSSheetGhost *g in sheetGhosts) {
			if (g.parent != w)
				continue;
			BOOL running;
			double p = motionProgress(g.motion, now, &running);
			WSFrameItem *ghost = [[WSFrameItem alloc] init];
			SLSRect o = g.offset;
			ghost.frame = (SLSRect){ w.frame.x + o.x, w.frame.y + o.y, o.width, o.height };
			ghost.surface = g.picture;
			ghost.alpha = p;
			ghost.scale = sheetScale(g.style, p);
			ghost.shadow = g.shadow;
			ghost.rounded = roundedFrame(g.shadow, w.level, ghost.frame);
			[items addObject:ghost];
		}
	}
	/* What moves: in this frame, and again for the next (this frame took
	 * the damage there was). */
	for (NSValue *v in moving) {
		SLSRect r;
		[v getValue:&r];
		WSDamageGlobalRect(r);
	}
	if (moving.count > 0)
		dispatch_async(WSIPCQueue, ^{
			for (NSValue *v in moving) {
				SLSRect r;
				[v getValue:&r];
				WSDamageGlobalRect(r);
			}
		});
	return items;
}

/* ---- Drags between applications ---- */

/* A drag event to a window's owner (SLSPostDragEvent): only drag events,
 * stamped with the window and the time here. */
kern_return_t
wss_drag_post(mach_port_t server, audit_token_t token, uint32_t window, SLSEvent event,
    int32_t *result)
{
	WSConnection *c = [WSConnection connectionForToken:token];
	WSWindow *w = windowWithID(window);

	(void)server;
	if (c == nil)
		*result = kSLSErrorInvalidConnection;
	else if (w == nil || w.owner == nil || event.type != kSLSEventDrag ||
	    event.clickCount < kSLSDragEntered || event.clickCount > kSLSDragReply)
		*result = kSLSErrorIllegalArgument;
	else {
		event.window = window;
		event.timestamp = WSNanoseconds();
		WSEventsEnqueue(w.owner, &event);
		*result = kSLSErrorSuccess;
	}
	return KERN_SUCCESS;
}

/* ---- Status items' places ---- */

kern_return_t
wss_status_item_set_position(mach_port_t server, audit_token_t token, uint32_t window,
    double position, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	(void)server;
	if (w == nil)
		return KERN_SUCCESS;
	if (!isStatusItem(w) || !(position > 0)) {
		*result = kSLSErrorIllegalArgument;
		return KERN_SUCCESS;
	}
	[statusPositions setObject:@(position) forKey:w];
	layoutStatusArea();
	return KERN_SUCCESS;
}

/* Moved to x: its position between those of the shown items it now sits
 * between (the average of theirs; past the last, or before the first, by
 * one), the others staying where their positions put them. */
kern_return_t
wss_status_item_move(mach_port_t server, audit_token_t token, uint32_t window, double x,
    int32_t *result, double *position)
{
	WSWindow *w = ownWindow(token, window, result);
	WSDisplay *d = WSDisplays.firstObject;

	(void)server;
	*position = 0;
	if (w == nil)
		return KERN_SUCCESS;
	if (!isStatusItem(w) || d == nil) {
		*result = kSLSErrorIllegalArgument;
		return KERN_SUCCESS;
	}
	sortStatusItems();
	/* The others, right to left, where they are now: it goes right of
	 * the first one whose middle its own middle is right of. */
	NSMutableArray<WSWindow *> *others = [NSMutableArray array];
	for (WSWindow *o in statusItems)
		if (o != w && o.onScreen)
			[others addObject:o];
	double middle = x + w.frame.width / 2, before = 0, after = 0;
	NSUInteger at = others.count;
	for (NSUInteger i = 0; i < others.count; i++)
		if (middle > others[i].frame.x + others[i].frame.width / 2) {
			at = i;
			break;
		}
	before = at > 0 ? statusPosition(others[at - 1]) : 0;
	after = at < others.count ? statusPosition(others[at]) : before + 2;
	double placed = (before + after) / 2;
	if (!(placed > before && placed < after))
		placed = before + 0.5;
	[statusPositions setObject:@(placed) forKey:w];
	layoutStatusArea();
	*position = placed;
	return KERN_SUCCESS;
}

kern_return_t
wss_status_item_get_position(mach_port_t server, audit_token_t token, uint32_t window,
    int32_t *result, double *position)
{
	WSWindow *w = ownWindow(token, window, result);

	(void)server;
	*position = 0;
	if (w != nil && !isStatusItem(w))
		*result = kSLSErrorIllegalArgument;
	else if (w != nil)
		*position = statusPosition(w);
	return KERN_SUCCESS;
}

kern_return_t
wss_window_set_title(mach_port_t server, audit_token_t token, uint32_t window, char *title,
    mach_msg_type_number_t length, int32_t *result)
{
	WSWindow *w = ownWindow(token, window, result);

	(void)server;
	if (w == nil)
		return KERN_SUCCESS;
	NSString *text = length > 0 ? [[NSString alloc] initWithBytes:title length:strnlen(title, length)
	    encoding:NSUTF8StringEncoding] : nil;
	w.title = text.length > 0 ? text : nil;
	*result = kSLSErrorSuccess;
	return KERN_SUCCESS;
}

kern_return_t
wss_window_get_title(mach_port_t server, uint32_t window, int32_t *result, char *title,
    mach_msg_type_number_t *length)
{
	WSWindow *w = windowWithID(window);
	const char *text = w.title.UTF8String;
	size_t n = text != NULL ? strlen(text) : 0;

	(void)server;
	*length = 0;
	if (w == nil) {
		*result = kSLSErrorIllegalArgument;
		return KERN_SUCCESS;
	}
	if (n > 255)
		n = 255;
	memcpy(title, text != NULL ? text : "", n);
	title[n] = 0;
	*length = (mach_msg_type_number_t)n + 1;
	*result = kSLSErrorSuccess;
	return KERN_SUCCESS;
}
