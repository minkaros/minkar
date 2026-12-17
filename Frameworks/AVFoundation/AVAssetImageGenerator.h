/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The image generator: a still image of an asset's video at a time,
 * decoded by the asset reader. No aperture modes and no video
 * composition yet: the encoded pixels, whole.
 */

#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

@class AVAsset;

typedef NS_ENUM(NSInteger, AVAssetImageGeneratorResult) {
    AVAssetImageGeneratorSucceeded = 0,
    AVAssetImageGeneratorFailed = 1,
    AVAssetImageGeneratorCancelled = 2,
};

typedef void (^AVAssetImageGeneratorCompletionHandler)(CMTime requestedTime, CGImageRef _Nullable image,
                                                       CMTime actualTime, AVAssetImageGeneratorResult result,
                                                       NSError *_Nullable error);

@interface AVAssetImageGenerator : NSObject
+ (instancetype)assetImageGeneratorWithAsset:(AVAsset *)asset;
- (instancetype)initWithAsset:(AVAsset *)asset NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@property (readonly) AVAsset *asset;
@property BOOL appliesPreferredTrackTransform;
@property CGSize maximumSize;
@property CMTime requestedTimeToleranceBefore;
@property CMTime requestedTimeToleranceAfter;
- (nullable CGImageRef)copyCGImageAtTime:(CMTime)requestedTime actualTime:(nullable CMTime *)actualTime
                                   error:(NSError *_Nullable *_Nullable)outError CF_RETURNS_RETAINED;
- (void)generateCGImagesAsynchronouslyForTimes:(NSArray<NSValue *> *)requestedTimes
                             completionHandler:(AVAssetImageGeneratorCompletionHandler)handler;
- (void)generateCGImageAsynchronouslyForTime:(CMTime)requestedTime
                           completionHandler:(void (^)(CGImageRef _Nullable image, CMTime actualTime,
                                                       NSError *_Nullable error))handler;
- (void)cancelAllCGImageGeneration;
@end

NS_ASSUME_NONNULL_END
