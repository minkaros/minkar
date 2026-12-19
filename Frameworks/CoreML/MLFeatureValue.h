/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A model's input or output value.
 */

#import <Foundation/Foundation.h>
#import <CoreVideo/CoreVideo.h>

NS_ASSUME_NONNULL_BEGIN

@class MLMultiArray;

typedef NS_ENUM(NSInteger, MLFeatureType) {
    MLFeatureTypeInvalid = 0,
    MLFeatureTypeInt64 = 1,
    MLFeatureTypeDouble = 2,
    MLFeatureTypeString = 3,
    MLFeatureTypeImage = 4,
    MLFeatureTypeMultiArray = 5,
    MLFeatureTypeDictionary = 6,
    MLFeatureTypeSequence = 7,
};

@interface MLFeatureValue : NSObject <NSCopying, NSSecureCoding>
@property (readonly, nonatomic) MLFeatureType type;
@property (readonly, nonatomic, getter=isUndefined) BOOL undefined;
@property (readonly, nonatomic) int64_t int64Value;
@property (readonly, nonatomic) double doubleValue;
@property (readonly, nonatomic) NSString *stringValue;
@property (readonly, nonatomic, nullable) MLMultiArray *multiArrayValue;
@property (readonly, nonatomic) NSDictionary<id, NSNumber *> *dictionaryValue;
@property (readonly, nonatomic, nullable) CVPixelBufferRef imageBufferValue;
+ (instancetype)featureValueWithInt64:(int64_t)value;
+ (instancetype)featureValueWithDouble:(double)value;
+ (instancetype)featureValueWithString:(NSString *)value;
+ (instancetype)featureValueWithMultiArray:(MLMultiArray *)value;
+ (instancetype)featureValueWithPixelBuffer:(CVPixelBufferRef)value;
+ (nullable instancetype)featureValueWithDictionary:(NSDictionary<id, NSNumber *> *)value error:(NSError **)error;
+ (instancetype)undefinedFeatureValueWithType:(MLFeatureType)type;
- (BOOL)isEqualToFeatureValue:(MLFeatureValue *)value;
@end

NS_ASSUME_NONNULL_END
