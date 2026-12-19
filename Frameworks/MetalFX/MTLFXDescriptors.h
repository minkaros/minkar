/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * MetalFX's descriptors: the spatial and temporal scalers, the temporal
 * denoised scaler and the frame interpolator. Each holds the settings of
 * the effect it makes, says whether a device supports it, and makes it on
 * a device.
 *
 * Minkar has no Metal device, so no device is supported: +supportsDevice:
 * answers NO and each maker gives nil (as for a device that does not
 * support the effect), saying so once in the system log. The scale
 * factors a device supports are 1 (no scaling) for the same reason.
 */
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
NS_ASSUME_NONNULL_BEGIN

@protocol MTLFXSpatialScaler;
@protocol MTLFXTemporalScaler;
@protocol MTLFXTemporalDenoisedScaler;
@protocol MTLFXFrameInterpolator;
@protocol MTLFXFrameInterpolatableScaler;

/* Types only: no allowed input at hand gives the numbers of their cases. */
typedef NSInteger MTLFXSpatialScalerColorProcessingMode;

@interface MTLFXSpatialScalerDescriptor : NSObject
@property (nonatomic) MTLPixelFormat colorTextureFormat;
@property (nonatomic) MTLPixelFormat outputTextureFormat;
@property (nonatomic) NSUInteger inputWidth;
@property (nonatomic) NSUInteger inputHeight;
@property (nonatomic) NSUInteger outputWidth;
@property (nonatomic) NSUInteger outputHeight;
@property (nonatomic) MTLFXSpatialScalerColorProcessingMode colorProcessingMode;
- (nullable id<MTLFXSpatialScaler>)newSpatialScalerWithDevice:(id<MTLDevice>)device;
+ (BOOL)supportsDevice:(id<MTLDevice>)device;
@end

@interface MTLFXTemporalScalerDescriptor : NSObject
@property (nonatomic) MTLPixelFormat colorTextureFormat;
@property (nonatomic) MTLPixelFormat depthTextureFormat;
@property (nonatomic) MTLPixelFormat motionTextureFormat;
@property (nonatomic) MTLPixelFormat outputTextureFormat;
@property (nonatomic) NSUInteger inputWidth;
@property (nonatomic) NSUInteger inputHeight;
@property (nonatomic) NSUInteger outputWidth;
@property (nonatomic) NSUInteger outputHeight;
@property (nonatomic, getter=isAutoExposureEnabled) BOOL autoExposureEnabled;
@property (nonatomic) BOOL requiresSynchronousInitialization;
@property (nonatomic, getter=isInputContentPropertiesEnabled) BOOL inputContentPropertiesEnabled;
@property (nonatomic) float inputContentMinScale;
@property (nonatomic) float inputContentMaxScale;
@property (nonatomic, getter=isReactiveMaskTextureEnabled) BOOL reactiveMaskTextureEnabled;
@property (nonatomic) MTLPixelFormat reactiveMaskTextureFormat;
- (nullable id<MTLFXTemporalScaler>)newTemporalScalerWithDevice:(id<MTLDevice>)device;
+ (BOOL)supportsDevice:(id<MTLDevice>)device;
+ (float)supportedInputContentMinScaleForDevice:(id<MTLDevice>)device;
+ (float)supportedInputContentMaxScaleForDevice:(id<MTLDevice>)device;
@end

@interface MTLFXTemporalDenoisedScalerDescriptor : NSObject
@property (nonatomic) MTLPixelFormat colorTextureFormat;
@property (nonatomic) MTLPixelFormat depthTextureFormat;
@property (nonatomic) MTLPixelFormat motionTextureFormat;
@property (nonatomic) MTLPixelFormat diffuseAlbedoTextureFormat;
@property (nonatomic) MTLPixelFormat specularAlbedoTextureFormat;
@property (nonatomic) MTLPixelFormat normalTextureFormat;
@property (nonatomic) MTLPixelFormat roughnessTextureFormat;
@property (nonatomic) MTLPixelFormat specularHitDistanceTextureFormat;
@property (nonatomic) MTLPixelFormat denoiseStrengthMaskTextureFormat;
@property (nonatomic) MTLPixelFormat transparencyOverlayTextureFormat;
@property (nonatomic) MTLPixelFormat reactiveMaskTextureFormat;
@property (nonatomic) MTLPixelFormat outputTextureFormat;
@property (nonatomic) NSUInteger inputWidth;
@property (nonatomic) NSUInteger inputHeight;
@property (nonatomic) NSUInteger outputWidth;
@property (nonatomic) NSUInteger outputHeight;
@property (nonatomic) BOOL requiresSynchronousInitialization;
@property (nonatomic, getter=isAutoExposureEnabled) BOOL autoExposureEnabled;
@property (nonatomic, getter=isReactiveMaskTextureEnabled) BOOL reactiveMaskTextureEnabled;
@property (nonatomic, getter=isSpecularHitDistanceTextureEnabled) BOOL specularHitDistanceTextureEnabled;
@property (nonatomic, getter=isDenoiseStrengthMaskTextureEnabled) BOOL denoiseStrengthMaskTextureEnabled;
@property (nonatomic, getter=isTransparencyOverlayTextureEnabled) BOOL transparencyOverlayTextureEnabled;
- (nullable id<MTLFXTemporalDenoisedScaler>)newTemporalDenoisedScalerWithDevice:(id<MTLDevice>)device;
+ (BOOL)supportsDevice:(id<MTLDevice>)device;
+ (float)supportedInputContentMinScaleForDevice:(id<MTLDevice>)device;
+ (float)supportedInputContentMaxScaleForDevice:(id<MTLDevice>)device;
@end

@interface MTLFXFrameInterpolatorDescriptor : NSObject
@property (nonatomic) MTLPixelFormat colorTextureFormat;
@property (nonatomic) MTLPixelFormat outputTextureFormat;
@property (nonatomic) MTLPixelFormat depthTextureFormat;
@property (nonatomic) MTLPixelFormat motionTextureFormat;
@property (nonatomic) MTLPixelFormat uiTextureFormat;
@property (nullable, strong, nonatomic) id<MTLFXFrameInterpolatableScaler> scaler;
@property (nonatomic) NSUInteger inputWidth;
@property (nonatomic) NSUInteger inputHeight;
@property (nonatomic) NSUInteger outputWidth;
@property (nonatomic) NSUInteger outputHeight;
- (nullable id<MTLFXFrameInterpolator>)newFrameInterpolatorWithDevice:(id<MTLDevice>)device;
+ (BOOL)supportsDevice:(id<MTLDevice>)device;
@end

NS_ASSUME_NONNULL_END
