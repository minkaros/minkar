/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See MLFeatureValue.h and MLFeatureProvider.h.
 */

#import <CoreML/CoreML.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the string; the documentation gives the
   name, not the string. It holds its own name (decided 16 Dec 2026).
   Searched for in group cr/unsourced-11 (21 Dec 2026) without a source; not
   searched again (Docs/Licensing.md). */
NSString *const MLModelErrorDomain = @"MLModelErrorDomain";

@implementation MLFeatureValue {
    id _object;
    int64_t _int64;
    double _double;
    CVPixelBufferRef _pixelBuffer;
}

+ (BOOL)supportsSecureCoding {
    return YES;
}

- (instancetype)initWithType:(MLFeatureType)type {
    if ((self = [super init]) != nil)
        _type = type;
    return self;
}

+ (instancetype)featureValueWithInt64:(int64_t)value {
    MLFeatureValue *v = [[self alloc] initWithType:MLFeatureTypeInt64];
    v->_int64 = value;
    return v;
}

+ (instancetype)featureValueWithDouble:(double)value {
    MLFeatureValue *v = [[self alloc] initWithType:MLFeatureTypeDouble];
    v->_double = value;
    return v;
}

+ (instancetype)featureValueWithString:(NSString *)value {
    MLFeatureValue *v = [[self alloc] initWithType:MLFeatureTypeString];
    v->_object = [value copy];
    return v;
}

+ (instancetype)featureValueWithMultiArray:(MLMultiArray *)value {
    MLFeatureValue *v = [[self alloc] initWithType:MLFeatureTypeMultiArray];
    v->_object = value;
    return v;
}

+ (instancetype)featureValueWithPixelBuffer:(CVPixelBufferRef)value {
    MLFeatureValue *v = [[self alloc] initWithType:MLFeatureTypeImage];
    v->_pixelBuffer = value != NULL ? CVPixelBufferRetain(value) : NULL;
    return v;
}

/* Keys all strings or all integers; values numbers. */
+ (instancetype)featureValueWithDictionary:(NSDictionary<id, NSNumber *> *)value error:(NSError **)error {
    __block BOOL strings = NO, integers = NO, numbers = YES;
    [value enumerateKeysAndObjectsUsingBlock:^(id key, id object, BOOL *stop) {
        if ([key isKindOfClass:[NSString class]])
            strings = YES;
        else if ([key isKindOfClass:[NSNumber class]])
            integers = YES;
        else
            strings = integers = YES;
        if (![object isKindOfClass:[NSNumber class]])
            numbers = NO;
    }];
    if ((strings && integers) || !numbers) {
        if (error != NULL)
            *error = [NSError errorWithDomain:MLModelErrorDomain code:MLModelErrorFeatureType
                                     userInfo:@{NSLocalizedDescriptionKey : @"A dictionary feature needs string or "
                                                                            @"integer keys and number values"}];
        return nil;
    }
    MLFeatureValue *v = [[self alloc] initWithType:MLFeatureTypeDictionary];
    v->_object = [value copy];
    return v;
}

+ (instancetype)undefinedFeatureValueWithType:(MLFeatureType)type {
    MLFeatureValue *v = [[self alloc] initWithType:type];
    v->_undefined = YES;
    return v;
}

- (void)dealloc {
    if (_pixelBuffer != NULL)
        CVPixelBufferRelease(_pixelBuffer);
}

- (int64_t)int64Value {
    return _type == MLFeatureTypeInt64 ? _int64 : _type == MLFeatureTypeDouble ? (int64_t)_double : 0;
}

- (double)doubleValue {
    return _type == MLFeatureTypeDouble ? _double : _type == MLFeatureTypeInt64 ? (double)_int64 : 0;
}

- (NSString *)stringValue {
    return _type == MLFeatureTypeString && _object != nil ? _object : @"";
}

- (MLMultiArray *)multiArrayValue {
    return _type == MLFeatureTypeMultiArray ? _object : nil;
}

- (NSDictionary<id, NSNumber *> *)dictionaryValue {
    return _type == MLFeatureTypeDictionary && _object != nil ? _object : @{};
}

- (CVPixelBufferRef)imageBufferValue {
    return _pixelBuffer;
}

- (BOOL)isEqualToFeatureValue:(MLFeatureValue *)value {
    if (value == nil || value.type != _type || value.isUndefined != _undefined)
        return NO;
    switch (_type) {
    case MLFeatureTypeInt64: return value.int64Value == _int64;
    case MLFeatureTypeDouble: return value.doubleValue == _double;
    case MLFeatureTypeImage: return value.imageBufferValue == _pixelBuffer;
    default: return value->_object == _object || [value->_object isEqual:_object];
    }
}

- (BOOL)isEqual:(id)object {
    return [object isKindOfClass:[MLFeatureValue class]] && [self isEqualToFeatureValue:object];
}

- (NSUInteger)hash {
    return (NSUInteger)_type ^ (NSUInteger)_int64 ^ [_object hash];
}

- (id)copyWithZone:(NSZone *)zone {
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeInteger:_type forKey:@"type"];
    [coder encodeBool:_undefined forKey:@"undefined"];
    [coder encodeInt64:_int64 forKey:@"int64"];
    [coder encodeDouble:_double forKey:@"double"];
    if (_type != MLFeatureTypeImage)
        [coder encodeObject:_object forKey:@"object"];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [self initWithType:[coder decodeIntegerForKey:@"type"]]) == nil)
        return nil;
    _undefined = [coder decodeBoolForKey:@"undefined"];
    _int64 = [coder decodeInt64ForKey:@"int64"];
    _double = [coder decodeDoubleForKey:@"double"];
    _object = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSString class], [NSNumber class], [NSDictionary class],
                                                                 [MLMultiArray class], nil]
                                    forKey:@"object"];
    return self;
}

- (NSString *)description {
    switch (_type) {
    case MLFeatureTypeInt64: return [NSString stringWithFormat:@"%lld : Int64", (long long)_int64];
    case MLFeatureTypeDouble: return [NSString stringWithFormat:@"%g : Double", _double];
    default: return [NSString stringWithFormat:@"%@ : type %ld", _object, (long)_type];
    }
}

@end

@implementation MLDictionaryFeatureProvider

+ (BOOL)supportsSecureCoding {
    return YES;
}

/* Each value as a feature value: numbers (integers as Int64, the others
   as Double), strings, multi-arrays and dictionaries are converted. */
static MLFeatureValue *featureValueOf(id value, NSError **error) {
    if ([value isKindOfClass:[MLFeatureValue class]])
        return value;
    if ([value isKindOfClass:[NSNumber class]]) {
        const char *type = [value objCType];
        if (strcmp(type, @encode(float)) == 0 || strcmp(type, @encode(double)) == 0)
            return [MLFeatureValue featureValueWithDouble:[value doubleValue]];
        return [MLFeatureValue featureValueWithInt64:[value longLongValue]];
    }
    if ([value isKindOfClass:[NSString class]])
        return [MLFeatureValue featureValueWithString:value];
    if ([value isKindOfClass:[MLMultiArray class]])
        return [MLFeatureValue featureValueWithMultiArray:value];
    if ([value isKindOfClass:[NSDictionary class]])
        return [MLFeatureValue featureValueWithDictionary:value error:error];
    if (error != NULL)
        *error = [NSError errorWithDomain:MLModelErrorDomain code:MLModelErrorFeatureType
                                 userInfo:@{NSLocalizedDescriptionKey : @"A value cannot be a feature value"}];
    return nil;
}

- (instancetype)initWithDictionary:(NSDictionary<NSString *, id> *)dictionary error:(NSError **)error {
    if ((self = [super init]) == nil)
        return nil;
    NSMutableDictionary *features = [NSMutableDictionary dictionaryWithCapacity:dictionary.count];
    for (NSString *name in dictionary) {
        MLFeatureValue *value = featureValueOf(dictionary[name], error);
        if (value == nil)
            return nil;
        features[name] = value;
    }
    _dictionary = [features copy];
    return self;
}

- (NSSet<NSString *> *)featureNames {
    return [NSSet setWithArray:_dictionary.allKeys];
}

- (MLFeatureValue *)featureValueForName:(NSString *)featureName {
    return _dictionary[featureName];
}

- (MLFeatureValue *)objectForKeyedSubscript:(NSString *)featureName {
    return _dictionary[featureName];
}

- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id *)buffer
                                    count:(NSUInteger)len {
    return [_dictionary countByEnumeratingWithState:state objects:buffer count:len];
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_dictionary forKey:@"dictionary"];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    NSDictionary *d = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSDictionary class], [NSString class],
                                                                         [MLFeatureValue class], nil]
                                            forKey:@"dictionary"];
    return [self initWithDictionary:d ?: @{} error:NULL];
}

@end
