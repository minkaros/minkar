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
 * screencapture's interactive selection (-i, -s, -w, -W), as the
 * reference's: a clear layer over each display with the crosshair; a drag
 * draws the region, its size beside it; Space turns to choosing a window
 * (the one under the pointer shaded) and back; a click takes the window;
 * Escape gives up. The layer goes before the capture.
 */

#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#include "interactive.h"

@interface SCOverlayWindow : NSWindow
@end

@implementation SCOverlayWindow
- (BOOL)canBecomeKeyWindow
{
	return YES;
}
@end

@interface SCOverlayView : NSView
@end

/* The selection shared by the displays' layers. */
static int sMode;			/* SCSelectRegion... */
static BOOL sWindows;			/* choosing a window now */
static BOOL sDragging;
static NSPoint sStart, sEnd;		/* screen points (AppKit, y up) */
static CGWindowID sWindow;
static CGRect sWindowBounds;		/* CG, y down */
static int sResult;			/* 0 waiting, 1 done, -1 cancelled */
static NSMutableArray *sOverlays;

/* The main display's height: CG's y runs down from its top. */
static CGFloat mainHeight(void)
{
	return NSHeight([[[NSScreen screens] objectAtIndex:0] frame]);
}

static CGRect toCG(NSRect r)
{
	return CGRectMake(NSMinX(r), mainHeight() - NSMaxY(r), NSWidth(r), NSHeight(r));
}

static NSRect fromCG(CGRect r)
{
	return NSMakeRect(r.origin.x, mainHeight() - r.origin.y - r.size.height, r.size.width, r.size.height);
}

/* The topmost ordinary window under a point (CG), not ours. */
static CGWindowID windowAt(CGPoint p, CGRect *bounds)
{
	CFArrayRef list = CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly |
	    kCGWindowListExcludeDesktopElements, kCGNullWindowID);
	CGWindowID found = kCGNullWindowID;
	pid_t me = getpid();

	for (CFIndex i = 0; list != NULL && i < CFArrayGetCount(list) && found == kCGNullWindowID; i++) {
		NSDictionary *info = (NSDictionary *)CFArrayGetValueAtIndex(list, i);
		CGRect r;
		if ([[info objectForKey:(id)kCGWindowOwnerPID] intValue] == me ||
		    [[info objectForKey:(id)kCGWindowLayer] intValue] != 0)
			continue;
		if (!CGRectMakeWithDictionaryRepresentation(
		    (CFDictionaryRef)[info objectForKey:(id)kCGWindowBounds], &r) || !CGRectContainsPoint(r, p))
			continue;
		found = (CGWindowID)[[info objectForKey:(id)kCGWindowNumber] unsignedIntValue];
		*bounds = r;
	}
	if (list != NULL)
		CFRelease(list);
	return found;
}

static void redrawAll(void)
{
	for (NSWindow *w in sOverlays)
		[[w contentView] setNeedsDisplay:YES];
}

static NSRect selection(void)
{
	return NSMakeRect(MIN(sStart.x, sEnd.x), MIN(sStart.y, sEnd.y), fabs(sEnd.x - sStart.x),
	    fabs(sEnd.y - sStart.y));
}

@implementation SCOverlayView

- (BOOL)acceptsFirstResponder
{
	return YES;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event
{
	return YES;
}

- (void)resetCursorRects
{
	[self addCursorRect:[self bounds] cursor:sWindows ? [NSCursor arrowCursor] : [NSCursor crosshairCursor]];
}

- (NSPoint)screenPoint:(NSEvent *)event
{
	NSPoint p = [event locationInWindow];
	NSRect f = [[self window] frame];
	return NSMakePoint(NSMinX(f) + p.x, NSMinY(f) + p.y);
}

- (void)drawRect:(NSRect)dirty
{
	NSRect frame = [[self window] frame];

	[[NSColor clearColor] setFill];
	NSRectFillUsingOperation(dirty, NSCompositeCopy);
	if (sWindows && sWindow != kCGNullWindowID) {
		NSRect r = NSOffsetRect(fromCG(sWindowBounds), -NSMinX(frame), -NSMinY(frame));
		[[NSColor colorWithCalibratedRed:0.19 green:0.40 blue:0.62 alpha:0.35] setFill];
		NSRectFillUsingOperation(r, NSCompositeSourceOver);
		return;
	}
	if (!sDragging)
		return;
	NSRect r = NSOffsetRect(selection(), -NSMinX(frame), -NSMinY(frame));
	[[NSColor colorWithCalibratedWhite:0.5 alpha:0.25] setFill];
	NSRectFillUsingOperation(r, NSCompositeSourceOver);
	[[NSColor whiteColor] setStroke];
	NSFrameRectWithWidth(r, 1);
	/* Its size beside the pointer, as the reference shows it. */
	NSString *size = [NSString stringWithFormat:@"%.0f × %.0f", NSWidth(r), NSHeight(r)];
	NSDictionary *attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize:11],
	    NSForegroundColorAttributeName: [NSColor whiteColor] };
	NSSize s = [size sizeWithAttributes:attrs];
	NSPoint at = NSMakePoint(sEnd.x - NSMinX(frame) + 10, sEnd.y - NSMinY(frame) - s.height - 6);
	[[NSColor colorWithCalibratedWhite:0 alpha:0.6] setFill];
	NSRectFillUsingOperation(NSMakeRect(at.x - 3, at.y - 1, s.width + 6, s.height + 2), NSCompositeSourceOver);
	[size drawAtPoint:at withAttributes:attrs];
}

- (void)mouseMoved:(NSEvent *)event
{
	if (!sWindows)
		return;
	NSPoint p = [self screenPoint:event];
	CGRect bounds = CGRectNull;
	CGWindowID w = windowAt(CGPointMake(p.x, mainHeight() - p.y), &bounds);
	if (w != sWindow) {
		sWindow = w;
		sWindowBounds = bounds;
		redrawAll();
	}
}

- (void)mouseDown:(NSEvent *)event
{
	if (sWindows) {
		[self mouseMoved:event];
		if (sWindow != kCGNullWindowID)
			sResult = 1;
		return;
	}
	sStart = sEnd = [self screenPoint:event];
	sDragging = YES;
	redrawAll();
}

- (void)mouseDragged:(NSEvent *)event
{
	if (!sDragging)
		return;
	sEnd = [self screenPoint:event];
	redrawAll();
}

- (void)mouseUp:(NSEvent *)event
{
	if (!sDragging)
		return;
	sEnd = [self screenPoint:event];
	sDragging = NO;
	/* A click without a drag selects nothing: the selection goes on. */
	if (NSWidth(selection()) >= 2 && NSHeight(selection()) >= 2)
		sResult = 1;
	redrawAll();
}

- (void)keyDown:(NSEvent *)event
{
	NSString *c = [event charactersIgnoringModifiers];
	unichar k = [c length] ? [c characterAtIndex:0] : 0;

	if (k == 27) {
		sResult = -1;
	} else if (k == ' ' && (sMode == SCSelectRegion || sMode == SCSelectWindowFirst) && !sDragging) {
		sWindows = !sWindows;
		sWindow = kCGNullWindowID;
		for (NSWindow *w in sOverlays)
			[w invalidateCursorRectsForView:[w contentView]];
		[self mouseMoved:[NSApp currentEvent]];
		redrawAll();
	}
}

@end

int SCSelectInteractively(int mode, CGRect *rect, CGWindowID *window)
{
	NSApplication *app = [NSApplication sharedApplication];

	sMode = mode;
	sWindows = mode == SCSelectWindowOnly || mode == SCSelectWindowFirst;
	sResult = 0;
	sDragging = NO;
	sWindow = kCGNullWindowID;
	sOverlays = [NSMutableArray array];
	[app setActivationPolicy:NSApplicationActivationPolicyAccessory];
	[app finishLaunching];
	for (NSScreen *screen in [NSScreen screens]) {
		SCOverlayWindow *w = [[SCOverlayWindow alloc] initWithContentRect:[screen frame]
		    styleMask:NSBorderlessWindowMask backing:NSBackingStoreBuffered defer:NO];
		[w setOpaque:NO];
		[w setBackgroundColor:[NSColor clearColor]];
		[w setLevel:NSScreenSaverWindowLevel];
		[w setAcceptsMouseMovedEvents:YES];
		[w setReleasedWhenClosed:NO];
		SCOverlayView *v = [[SCOverlayView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth([screen frame]),
		    NSHeight([screen frame]))];
		[w setContentView:v];
		[v release];
		[w orderFront:nil];
		[sOverlays addObject:w];
		[w release];
	}
	[app activateIgnoringOtherApps:YES];
	[[sOverlays objectAtIndex:0] makeKeyAndOrderFront:nil];
	[[sOverlays objectAtIndex:0] makeFirstResponder:[[sOverlays objectAtIndex:0] contentView]];
	if (!sWindows)
		[[NSCursor crosshairCursor] set];

	while (sResult == 0) {
		NSEvent *e = [app nextEventMatchingMask:NSAnyEventMask untilDate:[NSDate distantFuture]
		    inMode:NSDefaultRunLoopMode dequeue:YES];
		if (e == nil)
			continue;
		/* The keys go to the layer whichever display has the pointer. */
		if ([e type] == NSKeyDown) {
			[(SCOverlayView *)[[sOverlays objectAtIndex:0] contentView] keyDown:e];
			continue;
		}
		[app sendEvent:e];
	}
	for (NSWindow *w in sOverlays)
		[w orderOut:nil];
	[[NSCursor arrowCursor] set];
	/* The layer gone from the screen before it is captured. */
	[[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
	if (sResult < 0)
		return -1;
	if (sWindows) {
		*window = sWindow;
		*rect = CGRectNull;
	} else {
		*window = kCGNullWindowID;
		*rect = toCG(selection());
	}
	return 0;
}
