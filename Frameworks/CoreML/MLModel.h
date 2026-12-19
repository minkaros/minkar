/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A machine learning model. Minkar has no Core ML runtime: models cannot
 * be loaded, compiled, planned or run, and those requests fail.
 */

#import <Foundation/Foundation.h>
#import <CoreML/MLFeatureProvider.h>

NS_ASSUME_NONNULL_BEGIN

@class MLModelConfiguration, MLModelDescription, MLPredictionOptions;

@interface MLModel : NSObject
@property (readonly, nonatomic, nullable) MLModelDescription *modelDescription;
@property (readonly, nonatomic) MLModelConfiguration *configuration;
+ (nullable instancetype)modelWithContentsOfURL:(NSURL *)url error:(NSError **)error;
+ (nullable instancetype)modelWithContentsOfURL:(NSURL *)url configuration:(MLModelConfiguration *)configuration
                                          error:(NSError **)error;
+ (void)loadContentsOfURL:(NSURL *)url configuration:(MLModelConfiguration *)configuration
        completionHandler:(void (^)(MLModel *_Nullable model, NSError *_Nullable error))handler;
+ (nullable NSURL *)compileModelAtURL:(NSURL *)modelURL error:(NSError **)error;
+ (void)compileModelAtURL:(NSURL *)modelURL
        completionHandler:(void (^)(NSURL *_Nullable compiledModelURL, NSError *_Nullable error))handler;
- (nullable id<MLFeatureProvider>)predictionFromFeatures:(id<MLFeatureProvider>)input error:(NSError **)error;
- (nullable id<MLFeatureProvider>)predictionFromFeatures:(id<MLFeatureProvider>)input
                                                 options:(MLPredictionOptions *)options
                                                   error:(NSError **)error;
@end

@interface MLComputePlan : NSObject
+ (void)loadContentsOfURL:(NSURL *)url configuration:(MLModelConfiguration *)configuration
        completionHandler:(void (^)(MLComputePlan *_Nullable computePlan, NSError *_Nullable error))handler;
@end

NS_ASSUME_NONNULL_END
