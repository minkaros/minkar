/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See MTLFXDescriptors.h. The settings start at 0 (no format, no size,
 * every option off).
 */
#import <MetalFX/MetalFX.h>
#import <Foundation/NSRaise.h>

@implementation MTLFXSpatialScalerDescriptor

- (id<MTLFXSpatialScaler>)newSpatialScalerWithDevice:(id<MTLDevice>)device {
    NSUnimplementedMethod();
    return nil;
}

+ (BOOL)supportsDevice:(id<MTLDevice>)device {
    return NO;
}

@end

@implementation MTLFXTemporalScalerDescriptor

- (id<MTLFXTemporalScaler>)newTemporalScalerWithDevice:(id<MTLDevice>)device {
    NSUnimplementedMethod();
    return nil;
}

+ (BOOL)supportsDevice:(id<MTLDevice>)device {
    return NO;
}

+ (float)supportedInputContentMinScaleForDevice:(id<MTLDevice>)device {
    return 1.0f;
}

+ (float)supportedInputContentMaxScaleForDevice:(id<MTLDevice>)device {
    return 1.0f;
}

@end

@implementation MTLFXTemporalDenoisedScalerDescriptor

- (id<MTLFXTemporalDenoisedScaler>)newTemporalDenoisedScalerWithDevice:(id<MTLDevice>)device {
    NSUnimplementedMethod();
    return nil;
}

+ (BOOL)supportsDevice:(id<MTLDevice>)device {
    return NO;
}

+ (float)supportedInputContentMinScaleForDevice:(id<MTLDevice>)device {
    return 1.0f;
}

+ (float)supportedInputContentMaxScaleForDevice:(id<MTLDevice>)device {
    return 1.0f;
}

@end

@implementation MTLFXFrameInterpolatorDescriptor

- (id<MTLFXFrameInterpolator>)newFrameInterpolatorWithDevice:(id<MTLDevice>)device {
    NSUnimplementedMethod();
    return nil;
}

+ (BOOL)supportsDevice:(id<MTLDevice>)device {
    return NO;
}

@end
