/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Minkar: the time of a timed object (CAMediaTiming) and the value an
 * animation gives a layer at a time. Private to QuartzCore (not installed):
 * CALayer builds its presentation layer with it, the renderer draws that.
 *
 * The rules are those of the CAMediaTiming protocol's documentation (its
 * beginTime, timeOffset, speed, duration, repeatCount, repeatDuration,
 * autoreverses and fillMode pages) and of the Core Animation Programming
 * Guide's chapter on timing: an object's local time is its parent's time
 * less its begin time, times its speed, plus its time offset; its active
 * duration is its duration, twice that when it autoreverses, repeated
 * repeatCount times or for repeatDuration seconds; before and after it the
 * fill mode says whether it holds its first and last values or has no
 * effect.
 */

#import <Foundation/NSObject.h>
#import <QuartzCore/CAMediaTiming.h>
#import <CoreGraphics/CoreGraphics.h>

@class CALayer, CAAnimation, CAMediaTimingFunction, NSString;

typedef struct {
   CFTimeInterval beginTime;
   CFTimeInterval timeOffset;
   CFTimeInterval duration;
   CFTimeInterval repeatDuration;
   double         speed;
   double         repeatCount;
   BOOL           autoreverses;
   BOOL           fillsBackwards;
   BOOL           fillsForwards;
} CATimingValues;

/* The timing of an object that answers CAMediaTiming's getters. */
void CATimingValuesOf(id<CAMediaTiming> object, CATimingValues *values);

/* The local time at a parent's time, and back (NO when the speed is 0:
   every parent time gives the same local time). */
CFTimeInterval CATimingLocalTime(const CATimingValues *values, CFTimeInterval parentTime);
BOOL CATimingParentTime(const CATimingValues *values, CFTimeInterval localTime, CFTimeInterval *parentTime);

/* The active duration for a basic duration (INFINITY with an infinite
   repeat count or repeat duration). */
CFTimeInterval CATimingActiveDuration(const CATimingValues *values, CFTimeInterval basicDuration);

/* The time within one pass (0 to the basic duration) at a parent's time,
   and which pass it is; NO when the object has no effect then (outside
   its active duration, without the fill mode that holds it). A basic
   duration of 0 or less has no passes: the local time is given as it is. */
BOOL CATimingSimpleTime(const CATimingValues *values, CFTimeInterval basicDuration, CFTimeInterval parentTime,
                        CFTimeInterval *simpleTime, double *iteration);

/* The basic duration of an animation: its duration, or a quarter of a
   second without one (CAAnimation's duration page). */
CFTimeInterval CAAnimationBasicDuration(CAAnimation *animation);

/* Where a timing function takes a fraction of the time (0 to 1): the y of
   its cubic Bezier curve at that x. */
double CAMediaTimingFunctionValueAt(CAMediaTimingFunction *function, double x);

/* An animation's effect on a presentation layer at a time of its layer
   (the layer's local time): the value it gives its key path written into
   the presentation. model is the layer the animation was added to. */
void CAAnimationApplyToPresentation(CAAnimation *animation, CALayer *presentation, CALayer *model,
                                    CFTimeInterval layerTime);

/* The angle a key frame animation along a path with a rotation mode turns
   the layer to at a time of its layer; NO when it turns it to none. */
BOOL CAAnimationHeadingAtTime(CAAnimation *animation, CFTimeInterval layerTime, CGFloat *angle);

/* A layer's value for a key path ("position", "position.x",
   "bounds.size", "transform.rotation.z"...), boxed (NSNumber, NSValue, a
   CGColorRef or an object), and writing one. */
id CALayerValueForKeyPath(CALayer *layer, NSString *keyPath);
void CALayerSetValueForKeyPath(CALayer *layer, NSString *keyPath, id value);
