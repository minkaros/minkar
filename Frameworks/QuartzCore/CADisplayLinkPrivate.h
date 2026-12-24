/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Minkar's own, for AppKit: only the tree's AppKit calls it, to make the
 * links of NSView, NSWindow and NSScreen.
 */

#import <QuartzCore/CADisplayLink.h>

@interface CADisplayLink (MinkarPrivate)
/* A link for target and selector. refreshInterval gives the display's
   frame length at each frame (the window may have moved to another
   screen); shouldFire, when given, says whether the target is called at
   this frame (NO while the view is hidden or off screen). */
- (instancetype)_initWithTarget:(id)target selector:(SEL)selector
                refreshInterval:(CFTimeInterval (^)(void))refreshInterval
                     shouldFire:(BOOL (^)(void))shouldFire;
@end
