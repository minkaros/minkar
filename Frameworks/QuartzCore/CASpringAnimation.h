/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <QuartzCore/CAAnimation.h>
#import <CoreGraphics/CGGeometry.h>

/* A basic animation whose progress is that of a damped spring: a mass on
   a spring of the given stiffness, slowed by the damping, starting from
   fromValue at initialVelocity towards toValue. */
@interface CASpringAnimation : CABasicAnimation {
    CGFloat _mass;
    CGFloat _stiffness;
    CGFloat _damping;
    CGFloat _initialVelocity;
}

@property CGFloat mass;
@property CGFloat stiffness;
@property CGFloat damping;
@property CGFloat initialVelocity;
@property(readonly) CFTimeInterval settlingDuration;

@end

/* Minkar: the spring's progress (0 at the start, 1 at rest) at a time
   since it began, for the renderer. */
@interface CASpringAnimation (MinkarRenderer)
- (double)_progressAtTime:(CFTimeInterval)time;
@end
