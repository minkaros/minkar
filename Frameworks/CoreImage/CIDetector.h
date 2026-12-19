/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreImage/CoreImageDefines.h>

@class CIImage, CIContext;

NS_ASSUME_NONNULL_BEGIN

/* A feature found in an image: its type and bounds. */
@interface CIFeature : NSObject
@property (readonly, retain) NSString *type;
@property (readonly, assign) CGRect bounds;
@end

@interface CIFaceFeature : CIFeature
@end

@interface CITextFeature : CIFeature
@property (readonly) CGPoint topLeft;
@property (readonly) CGPoint topRight;
@property (readonly) CGPoint bottomLeft;
@property (readonly) CGPoint bottomRight;
@property (nullable, readonly) NSArray *subFeatures;
@end

/*
 * Finding faces and text in images. Minkar has no detector models: a
 * detector of a known type is made, and looking for features is a noisy
 * stub that finds none. An unknown type gives nil, as documented.
 */
@interface CIDetector : NSObject
+ (nullable CIDetector *)detectorOfType:(NSString *)type
                                context:(nullable CIContext *)context
                                options:(nullable NSDictionary<NSString *, id> *)options;
- (NSArray<CIFeature *> *)featuresInImage:(CIImage *)image;
- (NSArray<CIFeature *> *)featuresInImage:(CIImage *)image options:(nullable NSDictionary<NSString *, id> *)options;
@end

CORE_IMAGE_EXPORT NSString *const CIDetectorTypeFace;
CORE_IMAGE_EXPORT NSString *const CIDetectorTypeText;
CORE_IMAGE_EXPORT NSString *const CIDetectorAccuracy;
CORE_IMAGE_EXPORT NSString *const CIDetectorAccuracyLow;
CORE_IMAGE_EXPORT NSString *const CIDetectorAccuracyHigh;

NS_ASSUME_NONNULL_END
