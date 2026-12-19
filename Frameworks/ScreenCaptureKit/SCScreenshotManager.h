/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreMedia/CoreMedia.h>
#import <ScreenCaptureKit/SCStream.h>

NS_ASSUME_NONNULL_BEGIN

/* One image of a filter's content, as a stream's frame would be. */
@interface SCScreenshotManager : NSObject
- (instancetype)init NS_UNAVAILABLE;
+ (void)captureImageWithFilter:(SCContentFilter *)contentFilter
                 configuration:(SCStreamConfiguration *)config
             completionHandler:(nullable void (^)(CGImageRef _Nullable image, NSError *_Nullable error))completionHandler;
+ (void)captureSampleBufferWithFilter:(SCContentFilter *)contentFilter
                        configuration:(SCStreamConfiguration *)config
                    completionHandler:(nullable void (^)(CMSampleBufferRef _Nullable sampleBuffer,
                                                         NSError *_Nullable error))completionHandler;
@end

NS_ASSUME_NONNULL_END
