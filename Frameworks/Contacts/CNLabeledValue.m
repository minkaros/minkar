/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Not archived: the archive's keys have no source.
 */

#import <Contacts/CNLabeledValue.h>

@implementation CNLabeledValue {
    NSString *_identifier;
    NSString *_label;
    id _value;
}

+ (instancetype)labeledValueWithLabel:(NSString *)label value:(id)value {
    return [[self alloc] initWithLabel:label value:value];
}

- (instancetype)_initWithIdentifier:(NSString *)identifier label:(NSString *)label value:(id)value {
    if ((self = [super init]) != nil) {
        _identifier = [identifier copy];
        _label = [label copy];
        _value = [value copy];
    }
    return self;
}

- (instancetype)initWithLabel:(NSString *)label value:(id)value {
    return [self _initWithIdentifier:[[NSUUID UUID] UUIDString] label:label value:value];
}

- (instancetype)labeledValueBySettingLabel:(NSString *)label {
    return [[[self class] alloc] _initWithIdentifier:_identifier label:label value:_value];
}

- (instancetype)labeledValueBySettingValue:(id)value {
    return [[[self class] alloc] _initWithIdentifier:_identifier label:_label value:value];
}

- (instancetype)labeledValueBySettingLabel:(NSString *)label value:(id)value {
    return [[[self class] alloc] _initWithIdentifier:_identifier label:label value:value];
}

+ (NSString *)localizedStringForLabel:(NSString *)label {
    return label;
}

- (NSString *)identifier { return _identifier; }
- (NSString *)label { return _label; }
- (id)value { return _value; }

- (id)copyWithZone:(NSZone *)zone {
    return self;
}

- (BOOL)isEqual:(id)other {
    if (![other isKindOfClass:[CNLabeledValue class]])
        return NO;
    CNLabeledValue *o = other;
    return [_identifier isEqual:o->_identifier] && (_label == o->_label || [_label isEqual:o->_label]) &&
           (_value == o->_value || [_value isEqual:o->_value]);
}

- (NSUInteger)hash {
    return [_identifier hash];
}

@end
