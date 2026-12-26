/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The texture loader: textures made from images. Minkar has no Metal
 * device yet (MTLCreateSystemDefaultDevice returns nil), so no texture
 * can be made: newTextureWithCGImage: gives nil with the loader's error
 * (MTKTextureLoaderErrorDomain); the other methods say so once in the
 * system log and give nil with an NSFeatureUnsupportedError.
 */

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <Metal/Metal.h>
#import <MetalKit/MTKDefines.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSString *MTKTextureLoaderOption NS_STRING_ENUM;
/* An NSNumber of MTLStorageMode: where the texture's memory lives. */
MTK_EXTERN MTKTextureLoaderOption const MTKTextureLoaderOptionTextureStorageMode;
/* An NSNumber of a BOOL: whether the image's data is sRGB. */
MTK_EXTERN MTKTextureLoaderOption const MTKTextureLoaderOptionSRGB;
/* An MTKTextureLoaderOrigin: where the texture's first row comes from. */
MTK_EXTERN MTKTextureLoaderOption const MTKTextureLoaderOptionOrigin;

typedef NSString *MTKTextureLoaderOrigin NS_STRING_ENUM;
/* The image's bottom row becomes the texture's first. */
MTK_EXTERN MTKTextureLoaderOrigin const MTKTextureLoaderOriginBottomLeft;

typedef NSString *MTKTextureLoaderError NS_STRING_ENUM;
/* The domain of the texture loader's errors. */
MTK_EXTERN MTKTextureLoaderError const MTKTextureLoaderErrorDomain;
/* In an error's user info: an NSString that describes the error. */
MTK_EXTERN MTKTextureLoaderError const MTKTextureLoaderErrorKey;

typedef void (^MTKTextureLoaderCallback)(id<MTLTexture> _Nullable texture, NSError * _Nullable error);

MTK_EXPORT
@interface MTKTextureLoader : NSObject
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithDevice:(id<MTLDevice>)device;
@property (nonatomic, readonly) id<MTLDevice> device;

- (nullable id<MTLTexture>)newTextureWithContentsOfURL:(NSURL *)URL
    options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options error:(NSError **)error;
- (nullable id<MTLTexture>)newTextureWithData:(NSData *)data
    options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options error:(NSError **)error;
- (nullable id<MTLTexture>)newTextureWithCGImage:(CGImageRef)cgImage
    options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options error:(NSError **)error;
- (void)newTextureWithContentsOfURL:(NSURL *)URL options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options
    completionHandler:(MTKTextureLoaderCallback)completionHandler;
@end

NS_ASSUME_NONNULL_END
