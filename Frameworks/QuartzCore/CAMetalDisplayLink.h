/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <QuartzCore/CABase.h>
#import <QuartzCore/CAMetalLayer.h>

@class CAMetalDisplayLink;

/* One frame to draw: the layer's next drawable and when it will be shown. */
@interface CAMetalDisplayLinkUpdate : NSObject
@property (readonly) id<CAMetalDrawable> drawable;
@property (readonly) CFTimeInterval targetTimestamp;
@property (readonly) CFTimeInterval targetPresentationTimestamp;
@end

@protocol CAMetalDisplayLinkDelegate
- (void)metalDisplayLink:(CAMetalDisplayLink *)link needsUpdate:(CAMetalDisplayLinkUpdate *)update;
@end

/*
 * A display link that hands a Metal layer's drawables to its delegate at
 * the display's rate. Minkar has no Metal device yet, so a layer has no
 * drawable to hand out: adding the link to a run loop is a noisy stub and
 * the delegate is never called. The settings are kept.
 */
@interface CAMetalDisplayLink : NSObject
- (instancetype)initWithMetalLayer:(CAMetalLayer *)layer;
- (instancetype)init NS_UNAVAILABLE;
- (void)addToRunLoop:(NSRunLoop *)runloop forMode:(NSRunLoopMode)mode;
- (void)removeFromRunLoop:(NSRunLoop *)runloop forMode:(NSRunLoopMode)mode;
- (void)invalidate;
@property (assign) id<CAMetalDisplayLinkDelegate> delegate;
@property CFTimeInterval preferredFrameLatency;
@property CAFrameRateRange preferredFrameRateRange;
@property (getter=isPaused) BOOL paused;
@end
