/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@protocol MTLDevice;

typedef NS_ENUM(NSInteger, MLComputeUnits) {
    MLComputeUnitsCPUOnly = 0,
    MLComputeUnitsCPUAndGPU = 1,
    MLComputeUnitsAll = 2,
    MLComputeUnitsCPUAndNeuralEngine = 3,
};

@interface MLModelConfiguration : NSObject <NSCopying, NSSecureCoding>
@property (readwrite, nonatomic, copy, nullable) NSString *modelDisplayName;
@property (readwrite, nonatomic) MLComputeUnits computeUnits;
@property (readwrite, nonatomic) BOOL allowLowPrecisionAccumulationOnGPU;
@property (readwrite, nonatomic, nullable) id<MTLDevice> preferredMetalDevice;
@end

@interface MLPredictionOptions : NSObject
@property (readwrite, nonatomic) BOOL usesCPUOnly;
@property (readwrite, nonatomic, copy) NSDictionary<NSString *, id> *outputBackings;
@end

NS_ASSUME_NONNULL_END
