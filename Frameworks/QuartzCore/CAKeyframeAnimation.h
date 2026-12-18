/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <QuartzCore/CAPropertyAnimation.h>
#import <CoreGraphics/CGPath.h>

CA_EXPORT NSString *const kCAAnimationLinear;

/* An animation through a list of values. The renderer interpolates the
   values linearly between key times (spread evenly when keyTimes is nil),
   each segment through its timing function when there are some. Other
   calculation modes are interpolated linearly too; a path is kept but not
   followed. */
@interface CAKeyframeAnimation : CAPropertyAnimation {
    NSArray *_values;
    CGPathRef _path;
    NSArray *_keyTimes;
    NSArray *_timingFunctions;
    NSString *_calculationMode;
    NSArray *_tensionValues;
    NSArray *_continuityValues;
    NSArray *_biasValues;
    NSString *_rotationMode;
}

@property(copy) NSArray *values;
@property CGPathRef path;
@property(copy) NSArray *keyTimes;
@property(copy) NSArray *timingFunctions;
@property(copy) NSString *calculationMode;
@property(copy) NSArray *tensionValues;
@property(copy) NSArray *continuityValues;
@property(copy) NSArray *biasValues;
@property(copy) NSString *rotationMode;

@end
