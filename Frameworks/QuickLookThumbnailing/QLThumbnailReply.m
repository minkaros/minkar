/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */
// Built with ARC.

#import <QuickLookThumbnailing/QLThumbnailReply.h>
#import "QLThumbnailInternal.h"
#import <AppKit/AppKit.h>

/* A thumbnail extension's answer, as the documentation of QLThumbnailReply
   describes it: a drawing in a context of the size given (by a block that
   draws in a CGContext, or in the current NSGraphicsContext), or an image
   file. The reply keeps what it is made with and its badge;
   minkar_newImageWithScale: makes the thumbnail from it, as the host that
   asked for it does. Minkar starts no thumbnail extension yet
   (NSExtensionMain), so only a host in the process asks. */
@implementation QLThumbnailReply {
    CGSize _contextSize;
    BOOL (^_drawingBlock)(CGContextRef);
    BOOL (^_currentContextDrawingBlock)(void);
    NSURL *_imageFileURL;
    NSString *_extensionBadge;
}

+ (instancetype)replyWithContextSize:(CGSize)contextSize drawingBlock:(BOOL (^)(CGContextRef))drawingBlock {
    QLThumbnailReply *reply = [[self alloc] initForMinkarReply];
    reply->_contextSize = contextSize;
    reply->_drawingBlock = [drawingBlock copy];
    return reply;
}

+ (instancetype)replyWithContextSize:(CGSize)contextSize currentContextDrawingBlock:(BOOL (^)(void))drawingBlock {
    QLThumbnailReply *reply = [[self alloc] initForMinkarReply];
    reply->_contextSize = contextSize;
    reply->_currentContextDrawingBlock = [drawingBlock copy];
    return reply;
}

+ (instancetype)replyWithImageFileURL:(NSURL *)fileURL {
    QLThumbnailReply *reply = [[self alloc] initForMinkarReply];
    reply->_imageFileURL = [fileURL copy];
    return reply;
}

- (instancetype)initForMinkarReply {
    return [super init];
}

- (NSString *)extensionBadge {
    return _extensionBadge;
}

- (void)setExtensionBadge:(NSString *)extensionBadge {
    _extensionBadge = [extensionBadge copy];
}

- (CGSize)minkar_contextSize {
    return _contextSize;
}

- (NSURL *)minkar_imageFileURL {
    return _imageFileURL;
}

/* The thumbnail: the image file's first image, or the block's drawing in a
   bitmap of the context size times the scale (the scale already set on the
   context, as a point is scale pixels); NULL when the block says it did not
   draw, when the size is empty or unreasonably large, or when the file is no
   image. */
- (CGImageRef)minkar_newImageWithScale:(CGFloat)scale {
    if (_imageFileURL != nil) {
        NSImage *image = [[NSImage alloc] initWithContentsOfURL:_imageFileURL];
        CGImageRef cg = [image CGImageForProposedRect:NULL context:nil hints:nil];
        return cg != NULL ? CGImageRetain(cg) : NULL;
    }
    if (scale <= 0)
        scale = 1;
    size_t width = (size_t)ceil(_contextSize.width * scale), height = (size_t)ceil(_contextSize.height * scale);
    if (width == 0 || height == 0 || width > 16384 || height > 16384 || (_drawingBlock == nil && _currentContextDrawingBlock == nil))
        return NULL;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, 0, space, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (context == NULL)
        return NULL;
    CGContextScaleCTM(context, scale, scale);
    BOOL drawn;
    if (_drawingBlock != nil)
        drawn = _drawingBlock(context);
    else {
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:context flipped:NO]];
        drawn = _currentContextDrawingBlock();
        [NSGraphicsContext restoreGraphicsState];
    }
    CGImageRef image = drawn ? CGBitmapContextCreateImage(context) : NULL;
    CGContextRelease(context);
    return image;
}

@end
