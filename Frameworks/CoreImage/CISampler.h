/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A sampler: how a kernel reads an image (its transform, what lies
 * outside its extent, how it is interpolated). Declared from the public
 * CISampler reference; group cr/cyberduck-skim-swift, 19 Dec 2026 (Skim
 * imports the class).
 */

#import <Foundation/NSObject.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreImage/CoreImageDefines.h>
#include <os/availability.h>

NS_ASSUME_NONNULL_BEGIN

@class CIImage, NSDictionary, NSString;

CORE_IMAGE_CLASS_EXPORT
@interface CISampler : NSObject <NSCopying>

+ (instancetype)samplerWithImage:(CIImage *)im;
+ (instancetype)samplerWithImage:(CIImage *)im keysAndValues:(nullable id)key0, ... NS_REQUIRES_NIL_TERMINATION;
+ (instancetype)samplerWithImage:(CIImage *)im options:(nullable NSDictionary *)dict;

- (instancetype)initWithImage:(CIImage *)im;
- (instancetype)initWithImage:(CIImage *)im keysAndValues:(nullable id)key0, ... NS_REQUIRES_NIL_TERMINATION;
- (instancetype)initWithImage:(CIImage *)im options:(nullable NSDictionary *)dict;

/* The image as the kernel sees it (through the sampler's transform). */
@property (readonly) CIImage *definition;
/* The definition's extent. */
@property (readonly) CGRect extent;

@end

/* Options: an NSArray [a b c d tx ty] (or an NSAffineTransform) the image
   is transformed by; kCISamplerWrapBlack (the default) or
   kCISamplerWrapClamp; kCISamplerFilterLinear (the default) or
   kCISamplerFilterNearest; a colour space. */
CORE_IMAGE_EXPORT NSString *const kCISamplerAffineMatrix;
CORE_IMAGE_EXPORT NSString *const kCISamplerWrapMode;
CORE_IMAGE_EXPORT NSString *const kCISamplerFilterMode;
CORE_IMAGE_EXPORT NSString *const kCISamplerWrapBlack;
CORE_IMAGE_EXPORT NSString *const kCISamplerWrapClamp;
CORE_IMAGE_EXPORT NSString *const kCISamplerFilterNearest;
CORE_IMAGE_EXPORT NSString *const kCISamplerFilterLinear;
CORE_IMAGE_EXPORT NSString *const kCISamplerColorSpace API_AVAILABLE(macos(10.4));

NS_ASSUME_NONNULL_END
