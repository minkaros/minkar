/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CAMetalDisplayLink (VSCodium imports it, 19 Dec 2026): see the header.
 */

#import <QuartzCore/CAMetalDisplayLink.h>
#import <Foundation/NSRaise.h>

@implementation CAMetalDisplayLinkUpdate

- (id<CAMetalDrawable>)drawable {
    return nil;
}

- (CFTimeInterval)targetTimestamp {
    return 0;
}

- (CFTimeInterval)targetPresentationTimestamp {
    return 0;
}

@end

@implementation CAMetalDisplayLink {
    CAMetalLayer *_layer;
}

@synthesize delegate = _delegate;
@synthesize preferredFrameLatency = _preferredFrameLatency;
@synthesize preferredFrameRateRange = _preferredFrameRateRange;
@synthesize paused = _paused;

- (instancetype)initWithMetalLayer:(CAMetalLayer *)layer {
    if ((self = [super init]) != nil) {
        _layer = [layer retain];
    }
    return self;
}

- (void)dealloc {
    [_layer release];
    [super dealloc];
}

- (void)addToRunLoop:(NSRunLoop *)runloop forMode:(NSRunLoopMode)mode {
    NSUnimplementedMethod();
}

- (void)removeFromRunLoop:(NSRunLoop *)runloop forMode:(NSRunLoopMode)mode {
}

- (void)invalidate {
    _delegate = nil;
}

@end
