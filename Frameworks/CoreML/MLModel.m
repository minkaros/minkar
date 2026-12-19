/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See MLModel.h. Minkar has no Core ML runtime: what needs one is a noisy
 * stub (NSUnimplementedMethod) that fails with MLModelErrorGeneric. A
 * model file that does not exist fails with MLModelErrorIO first.
 */

#import <CoreML/CoreML.h>
#import <Foundation/NSRaise.h>

static NSError *modelError(MLModelError code, NSString *description) {
    return [NSError errorWithDomain:MLModelErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey : description}];
}

static NSError *noRuntime(void) {
    return modelError(MLModelErrorGeneric, @"Core ML models cannot be loaded or run on this system");
}

static NSError *checkFile(NSURL *url) {
    if (url == nil || !url.isFileURL || ![[NSFileManager defaultManager] fileExistsAtPath:url.path])
        return modelError(MLModelErrorIO, [NSString stringWithFormat:@"No model at %@", url]);
    return nil;
}

@implementation MLModelConfiguration

+ (BOOL)supportsSecureCoding {
    return YES;
}

- (instancetype)init {
    if ((self = [super init]) != nil)
        _computeUnits = MLComputeUnitsAll;
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    MLModelConfiguration *copy = [[MLModelConfiguration alloc] init];
    copy.modelDisplayName = _modelDisplayName;
    copy.computeUnits = _computeUnits;
    copy.allowLowPrecisionAccumulationOnGPU = _allowLowPrecisionAccumulationOnGPU;
    copy.preferredMetalDevice = _preferredMetalDevice;
    return copy;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_modelDisplayName forKey:@"modelDisplayName"];
    [coder encodeInteger:_computeUnits forKey:@"computeUnits"];
    [coder encodeBool:_allowLowPrecisionAccumulationOnGPU forKey:@"allowLowPrecisionAccumulationOnGPU"];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [self init]) != nil) {
        _modelDisplayName = [coder decodeObjectOfClass:[NSString class] forKey:@"modelDisplayName"];
        _computeUnits = [coder decodeIntegerForKey:@"computeUnits"];
        _allowLowPrecisionAccumulationOnGPU = [coder decodeBoolForKey:@"allowLowPrecisionAccumulationOnGPU"];
    }
    return self;
}

@end

@implementation MLPredictionOptions

- (instancetype)init {
    if ((self = [super init]) != nil)
        _outputBackings = @{};
    return self;
}

@end

@implementation MLCPUComputeDevice
@end

@implementation MLGPUComputeDevice
@end

@implementation MLNeuralEngineComputeDevice
@end

@implementation MLModel

+ (instancetype)modelWithContentsOfURL:(NSURL *)url error:(NSError **)error {
    return [self modelWithContentsOfURL:url configuration:[[MLModelConfiguration alloc] init] error:error];
}

+ (instancetype)modelWithContentsOfURL:(NSURL *)url configuration:(MLModelConfiguration *)configuration
                                 error:(NSError **)error {
    NSError *failure = checkFile(url);
    if (failure == nil) {
        NSUnimplementedMethod();
        failure = noRuntime();
    }
    if (error != NULL)
        *error = failure;
    return nil;
}

+ (void)loadContentsOfURL:(NSURL *)url configuration:(MLModelConfiguration *)configuration
        completionHandler:(void (^)(MLModel *, NSError *))handler {
    NSError *error = nil;
    [self modelWithContentsOfURL:url configuration:configuration error:&error];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ handler(nil, error); });
}

+ (NSURL *)compileModelAtURL:(NSURL *)modelURL error:(NSError **)error {
    NSError *failure = checkFile(modelURL);
    if (failure == nil) {
        NSUnimplementedMethod();
        failure = noRuntime();
    }
    if (error != NULL)
        *error = failure;
    return nil;
}

+ (void)compileModelAtURL:(NSURL *)modelURL completionHandler:(void (^)(NSURL *, NSError *))handler {
    NSError *error = nil;
    [self compileModelAtURL:modelURL error:&error];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ handler(nil, error); });
}

/* No model object is ever made, so these are never reached through
   one; they fail all the same. */
- (id<MLFeatureProvider>)predictionFromFeatures:(id<MLFeatureProvider>)input error:(NSError **)error {
    return [self predictionFromFeatures:input options:[[MLPredictionOptions alloc] init] error:error];
}

- (id<MLFeatureProvider>)predictionFromFeatures:(id<MLFeatureProvider>)input options:(MLPredictionOptions *)options
                                          error:(NSError **)error {
    NSUnimplementedMethod();
    if (error != NULL)
        *error = noRuntime();
    return nil;
}

@end

@implementation MLComputePlan

+ (void)loadContentsOfURL:(NSURL *)url configuration:(MLModelConfiguration *)configuration
        completionHandler:(void (^)(MLComputePlan *, NSError *))handler {
    NSError *error = checkFile(url);
    if (error == nil) {
        NSUnimplementedMethod();
        error = noRuntime();
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ handler(nil, error); });
}

@end
