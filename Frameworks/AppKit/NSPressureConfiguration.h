// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// How a pressure-sensitive (Force Touch) trackpad responds (API 19 has
// it). Written in a clean room (group cr/iina-utm-libs, 19 Dec 2026) from
// the public documentation of NSPressureConfiguration
// (initWithPressureBehavior:, pressureBehavior, set) and NSPressureBehavior;
// UTM imports the class.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/* MINKAR-INTERFACE-UNSOURCED: the values of NSPressureBehavior's
   constants (NSPressureBehaviorUnknown, NSPressureBehaviorPrimaryDefault,
   ...): the documentation gives their names, not their numbers. The type
   is declared and the constants are not; a configuration keeps whatever
   number it is made with. */
typedef NSInteger NSPressureBehavior;

@interface NSPressureConfiguration : NSObject

- (instancetype)initWithPressureBehavior:(NSPressureBehavior)pressureBehavior NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (readonly) NSPressureBehavior pressureBehavior;

/* Makes it the current pressure event's configuration: Minkar drives no
   pressure-sensitive trackpad, so it does nothing (a noisy stub). */
- (void)set;

@end

NS_ASSUME_NONNULL_END
