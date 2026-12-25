/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <QuartzCore/CAAnimation.h>
#import <CoreGraphics/CGPath.h>

CA_EXPORT NSString *const kCAAnimationLinear;
CA_EXPORT NSString *const kCAAnimationDiscrete;
CA_EXPORT NSString *const kCAAnimationPaced;
CA_EXPORT NSString *const kCAAnimationCubic;
CA_EXPORT NSString *const kCAAnimationCubicPaced;
CA_EXPORT NSString *const kCAAnimationRotateAuto;
CA_EXPORT NSString *const kCAAnimationRotateAutoReverse;

/* An animation through a list of values. The renderer interpolates the
   values linearly between key times (spread evenly when keyTimes is nil),
   each segment through its timing function when there are some; other
   calculation modes are interpolated linearly too. A path, for a point
   property, is followed instead of the values: its points are the key
   frames, the time spread over them by the calculation mode (discrete
   jumps from one to the next, paced and cubic paced keep one speed along
   the whole path, linear and cubic follow the key times), and with a
   rotation mode the layer turns to the path's direction. */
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
