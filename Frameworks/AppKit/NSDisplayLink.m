/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * displayLinkWithTarget:selector: of NSView, NSWindow and NSScreen (API
 * 23; UTM and VSCodium call them, group cr/appkit-selectors-4). Written
 * from the public documentation: each gives a CADisplayLink that follows
 * the display of its view, window or screen. Minkar's link of a view or a
 * window does not call its target while what it follows is not on screen
 * (a hidden view, a window ordered out or miniaturized), so a hidden view
 * draws nothing in the background.
 */

#import <AppKit/NSView.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSScreen.h>
#import <QuartzCore/CADisplayLinkPrivate.h>

/* objc4's weak references: a link does not keep its view or window. */
OBJC_EXPORT id objc_loadWeak(id *location);
OBJC_EXPORT id objc_storeWeak(id *location, id obj);

/* What a link follows, held weakly. */
@interface _NSDisplayLinkSource : NSObject {
    id _object;
}
- (id)initWithObject:(id)object;
- (id)object;
@end

@implementation _NSDisplayLinkSource

- (id)initWithObject:(id)object {
    if ((self = [super init]) != nil)
        objc_storeWeak(&_object, object);
    return self;
}

- (id)object {
    return objc_loadWeak(&_object);
}

- (void)dealloc {
    objc_storeWeak(&_object, nil);
    [super dealloc];
}

@end

/* The frame length of a screen, the main screen's when it is nil. */
static CFTimeInterval screenInterval(NSScreen *screen) {
    if (screen == nil)
        screen = [NSScreen mainScreen];
    return screen != nil ? [screen minimumRefreshInterval] : 0;
}

static BOOL windowOnScreen(NSWindow *window) {
    return window != nil && [window isVisible] && ![window isMiniaturized];
}

@implementation NSView (NSDisplayLink)

- (CADisplayLink *)displayLinkWithTarget:(id)target selector:(SEL)selector {
    _NSDisplayLinkSource *source = [[[_NSDisplayLinkSource alloc] initWithObject:self] autorelease];

    return [[[CADisplayLink alloc] _initWithTarget:target selector:selector
        refreshInterval:^CFTimeInterval(void) {
            return screenInterval([[[source object] window] screen]);
        }
        shouldFire:^BOOL(void) {
            NSView *view = [source object];

            return view != nil && ![view isHiddenOrHasHiddenAncestor] && windowOnScreen([view window]);
        }] autorelease];
}

@end

@implementation NSWindow (NSDisplayLink)

- (CADisplayLink *)displayLinkWithTarget:(id)target selector:(SEL)selector {
    _NSDisplayLinkSource *source = [[[_NSDisplayLinkSource alloc] initWithObject:self] autorelease];

    return [[[CADisplayLink alloc] _initWithTarget:target selector:selector
        refreshInterval:^CFTimeInterval(void) {
            return screenInterval([[source object] screen]);
        }
        shouldFire:^BOOL(void) {
            return windowOnScreen([source object]);
        }] autorelease];
}

@end

@implementation NSScreen (NSDisplayLink)

- (CADisplayLink *)displayLinkWithTarget:(id)target selector:(SEL)selector {
    _NSDisplayLinkSource *source = [[[_NSDisplayLinkSource alloc] initWithObject:self] autorelease];

    return [[[CADisplayLink alloc] _initWithTarget:target selector:selector
        refreshInterval:^CFTimeInterval(void) {
            return screenInterval([source object]);
        }
        shouldFire:nil] autorelease];
}

@end
