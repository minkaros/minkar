/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The devices a model can run on. Minkar has no Core ML runtime, so it
 * never gives one.
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@protocol MTLDevice;

@protocol MLComputeDeviceProtocol
@end

@interface MLCPUComputeDevice : NSObject <MLComputeDeviceProtocol>
- (instancetype)init NS_UNAVAILABLE;
@end

@interface MLGPUComputeDevice : NSObject <MLComputeDeviceProtocol>
@property (readonly, nonatomic) id<MTLDevice> metalDevice;
- (instancetype)init NS_UNAVAILABLE;
@end

@interface MLNeuralEngineComputeDevice : NSObject <MLComputeDeviceProtocol>
@property (readonly, nonatomic) NSInteger totalCoreCount;
- (instancetype)init NS_UNAVAILABLE;
@end

NS_ASSUME_NONNULL_END
