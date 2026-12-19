/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The colour sampler (KeePassXC 2.8.0 links NSColorSampler). Each screen's
 * image is taken (CGDisplayCreateImage) and shown in a borderless window
 * over it, at the screen saver's level, with a crosshair cursor; a click
 * gives the colour of the pixel under it, Escape gives nil. The image is
 * the screen at the moment the sampler opens: what moves under it after
 * that is not seen. The handler is called once, on the main thread.
 */

#import <AppKit/NSColorSampler.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSBitmapImageRep.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSCursor.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSScreen.h>
#import <AppKit/NSView.h>
#import <AppKit/NSWindow.h>
#import <CoreGraphics/CGDirectDisplay.h>

@class _NSColorSamplerSession;

@interface _NSColorSamplerView : NSView {
    NSBitmapImageRep *_rep;
    _NSColorSamplerSession *_session;   /* not retained: it keeps the views */
}
- initWithFrame:(NSRect)frame rep:(NSBitmapImageRep *)rep session:(_NSColorSamplerSession *)session;
@end

@interface _NSColorSamplerWindow : NSWindow
@end

@interface _NSColorSamplerSession : NSObject {
    NSMutableArray *_windows;
    void (^_handler)(NSColor *);
}
- initWithHandler:(void (^)(NSColor *))handler;
- (void)show;
- (void)finishWithColor:(NSColor *)color;
@end

@implementation _NSColorSamplerWindow
- (BOOL)canBecomeKeyWindow {
    return YES;
}
@end

@implementation _NSColorSamplerView

- initWithFrame:(NSRect)frame rep:(NSBitmapImageRep *)rep session:(_NSColorSamplerSession *)session {
    if ((self = [super initWithFrame:frame]) != nil) {
        _rep = [rep retain];
        _session = session;
    }
    return self;
}

- (void)dealloc {
    [_rep release];
    [super dealloc];
}

- (BOOL)acceptsFirstResponder {
    return YES;
}

- (void)drawRect:(NSRect)rect {
    [_rep drawInRect:[self bounds]];
}

- (void)resetCursorRects {
    [self addCursorRect:[self bounds] cursor:[NSCursor crosshairCursor]];
}

/* The pixel under the point: the image fills the view, its rows from
   the top. */
- (void)mouseDown:(NSEvent *)event {
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    NSRect b = [self bounds];
    NSInteger x = (NSInteger)(p.x * [_rep pixelsWide] / b.size.width);
    NSInteger y = (NSInteger)((b.size.height - p.y) * [_rep pixelsHigh] / b.size.height);
    [_session finishWithColor:[_rep colorAtX:x y:y]];
}

- (void)keyDown:(NSEvent *)event {
    if ([[event charactersIgnoringModifiers] isEqualToString:@"\e"])
        [_session finishWithColor:nil];
}

- (void)cancelOperation:(id)sender {
    [_session finishWithColor:nil];
}

@end

@implementation _NSColorSamplerSession

- initWithHandler:(void (^)(NSColor *))handler {
    if ((self = [super init]) != nil) {
        _windows = [[NSMutableArray alloc] init];
        _handler = [handler copy];
    }
    return self;
}

- (void)dealloc {
    [_windows release];
    [_handler release];
    [super dealloc];
}

- (void)show {
    [self retain];      /* until a colour, or none, is chosen */
    for (NSScreen *screen in [NSScreen screens]) {
        CGDirectDisplayID display = [[[screen deviceDescription] objectForKey:@"NSScreenNumber"] unsignedIntValue];
        CGImageRef image = CGDisplayCreateImage(display);
        if (image == NULL)
            continue;
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:image];
        CGImageRelease(image);
        if (rep == nil)
            continue;
        NSRect frame = [screen frame];
        _NSColorSamplerWindow *window = [[_NSColorSamplerWindow alloc] initWithContentRect:frame
            styleMask:NSBorderlessWindowMask backing:NSBackingStoreBuffered defer:NO];
        _NSColorSamplerView *view = [[_NSColorSamplerView alloc]
            initWithFrame:NSMakeRect(0, 0, frame.size.width, frame.size.height) rep:rep session:self];
        [rep release];
        [window setReleasedWhenClosed:NO];
        [window setLevel:NSScreenSaverWindowLevel];
        [window setContentView:view];
        [view release];
        [_windows addObject:window];
        [window release];
    }
    if ([_windows count] == 0) {
        /* No screen could be shown: nothing is chosen. */
        [self finishWithColor:nil];
        return;
    }
    [NSApp activateIgnoringOtherApps:YES];
    for (NSWindow *window in _windows)
        [window orderFront:nil];
    NSWindow *key = [_windows objectAtIndex:0];
    [key makeKeyAndOrderFront:nil];
    [key makeFirstResponder:[key contentView]];
}

- (void)finishWithColor:(NSColor *)color {
    if (_handler == nil)
        return;
    for (NSWindow *window in _windows)
        [window orderOut:nil];
    void (^handler)(NSColor *) = _handler;
    _handler = nil;
    handler(color);
    [handler release];
    [self autorelease];     /* the retain of -show */
}

@end

@implementation NSColorSampler

- (void)showSamplerWithSelectionHandler:(void (^)(NSColor *))selectionHandler {
    if (selectionHandler == nil)
        return;
    _NSColorSamplerSession *session = [[_NSColorSamplerSession alloc] initWithHandler:selectionHandler];
    [session show];
    [session release];
}

@end
