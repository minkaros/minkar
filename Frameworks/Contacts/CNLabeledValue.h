/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A value with a label (a contact's phone number, address...), with an
 * identifier of its own that copies with changed parts keep.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/* Not archived: the archive's keys have no source. */
@interface CNLabeledValue<ValueType> : NSObject <NSCopying>
+ (instancetype)labeledValueWithLabel:(nullable NSString *)label value:(ValueType)value;
- (instancetype)initWithLabel:(nullable NSString *)label value:(ValueType)value;
- (instancetype)labeledValueBySettingLabel:(nullable NSString *)label;
- (instancetype)labeledValueBySettingValue:(ValueType)value;
- (instancetype)labeledValueBySettingLabel:(nullable NSString *)label value:(ValueType)value;
/* The label as given: Minkar has no localized labels yet. */
+ (NSString *)localizedStringForLabel:(NSString *)label;
@property (readonly, copy) NSString *identifier;
@property (nullable, readonly, copy) NSString *label;
@property (readonly, copy) ValueType value;
@end

NS_ASSUME_NONNULL_END
