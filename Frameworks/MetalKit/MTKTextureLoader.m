/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See MTKTextureLoader.h.
 */

#import <MetalKit/MTKTextureLoader.h>
#import <Foundation/NSRaise.h>

/* MINKAR-INTERFACE-UNSOURCED: the string; the documentation gives the
   name, not the string. It holds its own name (decided 16 Dec 2026). */
MTKTextureLoaderOption const MTKTextureLoaderOptionTextureStorageMode = @"MTKTextureLoaderOptionTextureStorageMode";

/* MINKAR-INTERFACE-UNSOURCED: the strings; the documentation gives the
   names, not the strings. Each holds its own name (decided 16 Dec 2026;
   19 Dec 2026, group cr/iina-utm-libs: UTM imports them). */
MTKTextureLoaderOption const MTKTextureLoaderOptionSRGB = @"MTKTextureLoaderOptionSRGB";
MTKTextureLoaderOption const MTKTextureLoaderOptionOrigin = @"MTKTextureLoaderOptionOrigin";
MTKTextureLoaderOrigin const MTKTextureLoaderOriginBottomLeft = @"MTKTextureLoaderOriginBottomLeft";

/* MINKAR-INTERFACE-UNSOURCED: the strings; the documentation gives the
   names (the texture loader's error domain, and the key of the error's
   description in its user info), not the strings. Each holds its own
   name. */
MTKTextureLoaderError const MTKTextureLoaderErrorDomain = @"MTKTextureLoaderErrorDomain";
MTKTextureLoaderError const MTKTextureLoaderErrorKey = @"MTKTextureLoaderErrorKey";

static NSError *unsupported(void) {
    return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil];
}

/* The texture loader's own error, as the documentation describes its
   errors: the domain, and the description under MTKTextureLoaderErrorKey.
   The documentation gives no codes; the code is 0 (Minkar's own). */
static NSError *loaderError(NSString *description) {
    return [NSError errorWithDomain:MTKTextureLoaderErrorDomain code:0
                           userInfo:@{ MTKTextureLoaderErrorKey: description, NSLocalizedDescriptionKey: description }];
}

@implementation MTKTextureLoader {
    id<MTLDevice> _device;
}

- (instancetype)initWithDevice:(id<MTLDevice>)device {
    if ((self = [super init]) != nil)
        _device = device;
    return self;
}

- (id<MTLDevice>)device {
    return _device;
}

- (id<MTLTexture>)newTextureWithContentsOfURL:(NSURL *)URL options:(NSDictionary *)options error:(NSError **)error {
    NSUnimplementedMethod();
    if (error != NULL)
        *error = unsupported();
    return nil;
}

- (id<MTLTexture>)newTextureWithData:(NSData *)data options:(NSDictionary *)options error:(NSError **)error {
    NSUnimplementedMethod();
    if (error != NULL)
        *error = unsupported();
    return nil;
}

/* Without a Metal device (Minkar has none: MTLCreateSystemDefaultDevice
   gives nil, and says so) or without an image there is nothing to make the
   texture with: nil and the loader's error, as a failed load gives, and
   nothing more to report. With a device, making textures is still to come:
   a noisy stub. */
- (id<MTLTexture>)newTextureWithCGImage:(CGImageRef)cgImage options:(NSDictionary *)options error:(NSError **)error {
    NSError *failure;

    if (_device == nil)
        failure = loaderError(@"There is no Metal device to make the texture on.");
    else if (cgImage == NULL)
        failure = loaderError(@"There is no image to make the texture from.");
    else {
        NSUnimplementedMethod();
        failure = unsupported();
    }
    if (error != NULL)
        *error = failure;
    return nil;
}

- (void)newTextureWithContentsOfURL:(NSURL *)URL options:(NSDictionary *)options
                  completionHandler:(MTKTextureLoaderCallback)completionHandler {
    NSUnimplementedMethod();
    if (completionHandler != nil)
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ completionHandler(nil, unsupported()); });
}

@end
