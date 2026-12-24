/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <QuartzCore/CABase.h>

/*
 * A timer at the refresh rate of a display (API 23 on this platform):
 * once added to a run loop, it sends its selector to its target, with the
 * link as the argument, at each frame. Apps get one from NSView, NSWindow
 * or NSScreen (displayLinkWithTarget:selector:); it follows that view,
 * window or screen, and stays silent while the view or window is not on
 * screen. The link retains its target until it is invalidated.
 */
API_AVAILABLE(macos(14.0))
@interface CADisplayLink : NSObject

- (instancetype)init NS_UNAVAILABLE;

- (void)addToRunLoop:(NSRunLoop *)runloop forMode:(NSRunLoopMode)mode;
- (void)removeFromRunLoop:(NSRunLoop *)runloop forMode:(NSRunLoopMode)mode;
- (void)invalidate;

/* The time of the frame just shown, the length of a frame, and the time
   of the next one, on the CACurrentMediaTime() clock. */
@property (readonly, nonatomic) CFTimeInterval timestamp;
@property (readonly, nonatomic) CFTimeInterval duration;
@property (readonly, nonatomic) CFTimeInterval targetTimestamp;

@property (getter=isPaused, nonatomic) BOOL paused;

/* How often the target is called: at most the display's rate. 0 or a
   range of zeros is the display's own rate. */
@property (nonatomic) CAFrameRateRange preferredFrameRateRange;
@property (nonatomic) NSInteger preferredFramesPerSecond;

@end
