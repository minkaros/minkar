/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See CHHapticPattern.h.
 */

#import <CoreHaptics/CoreHaptics.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the strings; the documentation gives the
   names, not the strings. Each holds its own name (decided 16 Dec 2026).
   Searched for in group cr/unsourced-11 (21 Dec 2026) without a source; not
   searched again (Docs/Licensing.md). */
CHHapticEventType const CHHapticEventTypeHapticContinuous = @"CHHapticEventTypeHapticContinuous";
CHHapticEventParameterID const CHHapticEventParameterIDHapticIntensity = @"CHHapticEventParameterIDHapticIntensity";
CHHapticEventParameterID const CHHapticEventParameterIDHapticSharpness = @"CHHapticEventParameterIDHapticSharpness";
CHHapticDynamicParameterID const CHHapticDynamicParameterIDHapticIntensityControl =
    @"CHHapticDynamicParameterIDHapticIntensityControl";
CHHapticDynamicParameterID const CHHapticDynamicParameterIDHapticSharpnessControl =
    @"CHHapticDynamicParameterIDHapticSharpnessControl";

@implementation CHHapticEventParameter

- (instancetype)initWithParameterID:(CHHapticEventParameterID)parameterID value:(float)value {
    if ((self = [super init]) != nil) {
        _parameterID = [parameterID copy];
        _value = value;
    }
    return self;
}

@end

@implementation CHHapticDynamicParameter

- (instancetype)initWithParameterID:(CHHapticDynamicParameterID)parameterID value:(float)value
                       relativeTime:(NSTimeInterval)time {
    if ((self = [super init]) != nil) {
        _parameterID = [parameterID copy];
        _value = value;
        _relativeTime = time;
    }
    return self;
}

@end

@implementation CHHapticEvent

/* A continuous event without a duration lasts until something stops it;
   the others have none of their own. */
- (instancetype)initWithEventType:(CHHapticEventType)type parameters:(NSArray<CHHapticEventParameter *> *)eventParams
                     relativeTime:(NSTimeInterval)time {
    return [self initWithEventType:type parameters:eventParams relativeTime:time duration:0];
}

- (instancetype)initWithEventType:(CHHapticEventType)type parameters:(NSArray<CHHapticEventParameter *> *)eventParams
                     relativeTime:(NSTimeInterval)time duration:(NSTimeInterval)duration {
    if ((self = [super init]) != nil) {
        _type = [type copy];
        _eventParameters = [eventParams copy] ?: @[];
        _relativeTime = time;
        _duration = duration;
    }
    return self;
}

@end

@implementation CHHapticPattern {
    NSArray<CHHapticEvent *> *_events;
    NSArray<CHHapticDynamicParameter *> *_parameters;
}

- (instancetype)initWithEvents:(NSArray<CHHapticEvent *> *)events
                    parameters:(NSArray<CHHapticDynamicParameter *> *)parameters
                         error:(NSError **)outError {
    if ((self = [super init]) == nil)
        return nil;
    for (CHHapticEvent *event in events)
        if (event.relativeTime < 0 || event.duration < 0) {
            if (outError != NULL)
                *outError = [NSError errorWithDomain:NSCocoaErrorDomain code:NSKeyValueValidationError
                                            userInfo:@{NSLocalizedDescriptionKey : @"A haptic event has a negative time"}];
            return nil;
        }
    _events = [events copy] ?: @[];
    _parameters = [parameters copy] ?: @[];
    return self;
}

/* Until the end of the last event or dynamic parameter. */
- (NSTimeInterval)duration {
    NSTimeInterval end = 0;
    for (CHHapticEvent *event in _events)
        end = MAX(end, event.relativeTime + event.duration);
    for (CHHapticDynamicParameter *parameter in _parameters)
        end = MAX(end, parameter.relativeTime);
    return end;
}

@end
