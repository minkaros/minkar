/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A kernel: a routine in the Core Image Kernel Language that gives the
 * colour of each destination pixel. Declared from the public CIKernel
 * reference (the names, the types and the macOS versions each came in);
 * group cr/cyberduck-skim-swift, 19 Dec 2026 (Skim imports the class).
 * Minkar runs kernels on the CPU; what the language takes is in
 * CIKernelLanguage.c, and a kernel it cannot run is refused (nil, with
 * the reason in the log), never drawn wrongly.
 */

#import <Foundation/NSArray.h>
#import <Foundation/NSString.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreImage/CoreImageDefines.h>
#include <os/availability.h>

NS_ASSUME_NONNULL_BEGIN

@class CIImage;

/* The rectangle of input image index that the destination rectangle
   needs. */
typedef CGRect (^CIKernelROICallback)(int index, CGRect destRect);

CORE_IMAGE_CLASS_EXPORT
@interface CIKernel : NSObject

/* Every kernel routine of the source, in its order; nil when the source
   is not a program Minkar can run. */
+ (nullable NSArray<CIKernel *> *)kernelsWithString:(NSString *)string
    API_DEPRECATED("Core Image Kernel Language API deprecated", macos(10.4, 10.14));

/* The source's first kernel routine. */
+ (nullable instancetype)kernelWithString:(NSString *)string
    API_DEPRECATED("Core Image Kernel Language API deprecated", macos(10.10, 10.14));

@property (atomic, readonly) NSString *name API_AVAILABLE(macos(10.4));

/* The method of the filter applying the kernel (-[CIFilter apply:...])
   that gives the region of interest of each input:
   - (CGRect)method:(int)samplerIndex destRect:(CGRect)r userInfo:obj; */
- (void)setROISelector:(SEL)method API_AVAILABLE(macos(10.4));

/* The image the kernel makes of the arguments (in the order of its
   parameters: a CISampler or CIImage for a sampler, an NSNumber for a
   float, a CIVector for a vector, a CIColor for a __color) over extent. */
- (nullable CIImage *)applyWithExtent:(CGRect)extent roiCallback:(CIKernelROICallback)callback
                            arguments:(nullable NSArray<id> *)args API_AVAILABLE(macos(10.11));

@end

NS_ASSUME_NONNULL_END
