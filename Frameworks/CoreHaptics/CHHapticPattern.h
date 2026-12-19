/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A haptic pattern: events in time, each with its parameters, and
 * dynamic parameters that change them while the pattern plays. Minkar
 * has no haptic engine to play one.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSString *CHHapticEventType NS_TYPED_EXTENSIBLE_ENUM;
FOUNDATION_EXPORT CHHapticEventType const CHHapticEventTypeHapticContinuous;

typedef NSString *CHHapticEventParameterID NS_TYPED_EXTENSIBLE_ENUM;
FOUNDATION_EXPORT CHHapticEventParameterID const CHHapticEventParameterIDHapticIntensity;
FOUNDATION_EXPORT CHHapticEventParameterID const CHHapticEventParameterIDHapticSharpness;

typedef NSString *CHHapticDynamicParameterID NS_TYPED_EXTENSIBLE_ENUM;
FOUNDATION_EXPORT CHHapticDynamicParameterID const CHHapticDynamicParameterIDHapticIntensityControl;
FOUNDATION_EXPORT CHHapticDynamicParameterID const CHHapticDynamicParameterIDHapticSharpnessControl;

@interface CHHapticEventParameter : NSObject
@property (readonly) CHHapticEventParameterID parameterID;
@property (readwrite) float value;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithParameterID:(CHHapticEventParameterID)parameterID value:(float)value NS_DESIGNATED_INITIALIZER;
@end

@interface CHHapticDynamicParameter : NSObject
@property (readonly) CHHapticDynamicParameterID parameterID;
@property (readwrite) float value;
@property (readwrite) NSTimeInterval relativeTime;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithParameterID:(CHHapticDynamicParameterID)parameterID value:(float)value
                       relativeTime:(NSTimeInterval)time NS_DESIGNATED_INITIALIZER;
@end

@interface CHHapticEvent : NSObject
@property (readonly) CHHapticEventType type;
@property (readonly) NSArray<CHHapticEventParameter *> *eventParameters;
@property (readwrite) NSTimeInterval relativeTime;
@property (readwrite) NSTimeInterval duration;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithEventType:(CHHapticEventType)type parameters:(NSArray<CHHapticEventParameter *> *)eventParams
                     relativeTime:(NSTimeInterval)time;
- (instancetype)initWithEventType:(CHHapticEventType)type parameters:(NSArray<CHHapticEventParameter *> *)eventParams
                     relativeTime:(NSTimeInterval)time duration:(NSTimeInterval)duration NS_DESIGNATED_INITIALIZER;
@end

@interface CHHapticPattern : NSObject
@property (readonly) NSTimeInterval duration;
- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithEvents:(NSArray<CHHapticEvent *> *)events
                             parameters:(NSArray<CHHapticDynamicParameter *> *)parameters
                                  error:(NSError **)outError NS_DESIGNATED_INITIALIZER;
@end

NS_ASSUME_NONNULL_END
