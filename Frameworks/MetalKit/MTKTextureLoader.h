/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The texture loader: textures made from images. Minkar has no Metal
 * device yet (MTLCreateSystemDefaultDevice returns nil), so no texture
 * can be made: each method says so once in the system log and gives nil
 * with an NSFeatureUnsupportedError.
 */

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <Metal/Metal.h>
#import <MetalKit/MTKDefines.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSString *MTKTextureLoaderOption NS_STRING_ENUM;
/* An NSNumber of MTLStorageMode: where the texture's memory lives. */
MTK_EXTERN MTKTextureLoaderOption const MTKTextureLoaderOptionTextureStorageMode;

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
