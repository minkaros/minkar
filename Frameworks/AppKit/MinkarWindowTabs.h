/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

/* Minkar's own interface, not part of the Cocoa API: where a window shows
 * its tabs. AppKit draws them, the same in every app. AppKit.h does not
 * import this header: an app that uses it says so. */

#import <AppKit/NSWindow.h>
#import <AppKit/NSColor.h>

typedef NS_ENUM(NSInteger, MinkarWindowTabPlacement) {
    /* A strip under the title bar and the toolbar, with two tabs or more. */
    MinkarWindowTabPlacementStrip = 0,
    /* In the title bar, in the title's place, with one tab too. The title
     * bar is 39 points high; contentLayoutRect says what is left. */
    MinkarWindowTabPlacementTitleBar = 1,
};

@interface NSWindow (MinkarWindowTabs)
/* MinkarWindowTabPlacementStrip unless set. Set it before the window is
 * shown. The + sends newWindowForTab:, as the strip's does. */
@property MinkarWindowTabPlacement minkarTabPlacement;
@end

@interface NSColor (MinkarWindowTabs)
/* The selected tab's color, for the bar an app puts under its tabs, so
 * that the two look like one piece. */
@property (class, readonly, strong) NSColor *minkarSelectedTabColor;
@end
