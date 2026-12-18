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

static NSError *unsupported(void) {
    return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil];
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

- (id<MTLTexture>)newTextureWithCGImage:(CGImageRef)cgImage options:(NSDictionary *)options error:(NSError **)error {
    NSUnimplementedMethod();
    if (error != NULL)
        *error = unsupported();
    return nil;
}

- (void)newTextureWithContentsOfURL:(NSURL *)URL options:(NSDictionary *)options
                  completionHandler:(MTKTextureLoaderCallback)completionHandler {
    NSUnimplementedMethod();
    if (completionHandler != nil)
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ completionHandler(nil, unsupported()); });
}

@end
