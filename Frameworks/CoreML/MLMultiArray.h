/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A multidimensional array of numbers.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MLMultiArrayDataType) {
    MLMultiArrayDataTypeDouble = 0x10000 | 64,
    MLMultiArrayDataTypeFloat64 = 0x10000 | 64,
    MLMultiArrayDataTypeFloat32 = 0x10000 | 32,
    MLMultiArrayDataTypeFloat16 = 0x10000 | 16,
    MLMultiArrayDataTypeFloat = 0x10000 | 32,
    MLMultiArrayDataTypeInt32 = 0x20000 | 32,
};

@interface MLMultiArray : NSObject <NSSecureCoding>
@property (readonly, nonatomic) void *dataPointer;
@property (readonly, nonatomic) MLMultiArrayDataType dataType;
@property (readonly, nonatomic) NSArray<NSNumber *> *shape;
@property (readonly, nonatomic) NSArray<NSNumber *> *strides;
@property (readonly, nonatomic) NSInteger count;
- (nullable instancetype)initWithShape:(NSArray<NSNumber *> *)shape dataType:(MLMultiArrayDataType)dataType
                                 error:(NSError **)error;
- (nullable instancetype)initWithDataPointer:(void *)dataPointer shape:(NSArray<NSNumber *> *)shape
                                    dataType:(MLMultiArrayDataType)dataType strides:(NSArray<NSNumber *> *)strides
                                 deallocator:(void (^_Nullable)(void *bytes))deallocator
                                       error:(NSError **)error;
- (NSNumber *)objectAtIndexedSubscript:(NSInteger)idx;
- (NSNumber *)objectForKeyedSubscript:(NSArray<NSNumber *> *)key;
- (void)setObject:(NSNumber *)obj atIndexedSubscript:(NSInteger)idx;
- (void)setObject:(NSNumber *)obj forKeyedSubscript:(NSArray<NSNumber *> *)key;
- (void)getBytesWithHandler:(void (NS_NOESCAPE ^)(const void *bytes, NSInteger size))handler;
- (void)getMutableBytesWithHandler:(void (NS_NOESCAPE ^)(void *mutableBytes, NSInteger size,
                                                         NSArray<NSNumber *> *strides))handler;
@end

NS_ASSUME_NONNULL_END
