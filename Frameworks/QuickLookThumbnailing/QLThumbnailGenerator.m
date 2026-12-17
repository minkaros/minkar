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

/*
 * The generator answers each request on a serial queue of its own (never
 * the main one), in the order they were given, and calls the handler
 * there, once.
 *
 * The best representation of those asked for: a thumbnail (or a
 * low-quality one, when only that is asked for) from QuickLook's
 * QLThumbnailImageCreate, else the file's icon from NSWorkspace, drawn at
 * the request's size and scale. Errors are in NSCocoaErrorDomain
 * (QLThumbnailErrors.h says why): NSFileReadNoSuchFileError for a file
 * that does not exist, NSFileReadUnsupportedSchemeError for a URL that is
 * not a file's, NSUserCancelledError for a cancelled request, and
 * NSFileReadUnknownError when no representation asked for could be made.
 */

#import <QuickLookThumbnailing/QLThumbnailGenerator.h>
#import <QuickLook/QuickLook.h>
#import <AppKit/AppKit.h>
#import "QLThumbnailInternal.h"

static NSError *errorFor(NSInteger code, NSURL *url) {
    NSMutableDictionary *info = [NSMutableDictionary dictionary];

    if (url != nil) {
        [info setObject:url forKey:NSURLErrorKey];
        if ([url isFileURL])
            [info setObject:[url path] forKey:NSFilePathErrorKey];
    }
    return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:info];
}

/* icon drawn in a square of side points at scale, on a transparent
   background; NULL if it could not be. */
static CGImageRef drawIcon(NSImage *icon, CGFloat side, CGFloat scale) {
    size_t pixels = (size_t)ceil(side * scale);
    CGColorSpaceRef space;
    CGContextRef context;
    CGImageRef image;

    if (pixels == 0)
        return NULL;
    space = CGColorSpaceCreateDeviceRGB();
    context = CGBitmapContextCreate(NULL, pixels, pixels, 8, 0, space, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (context == NULL)
        return NULL;
    CGContextClearRect(context, CGRectMake(0, 0, pixels, pixels));
    CGContextScaleCTM(context, scale, scale);

    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:context flipped:NO]];
    [icon drawInRect:NSMakeRect(0, 0, side, side) fromRect:NSZeroRect operation:NSCompositeSourceOver
            fraction:1.0];
    [NSGraphicsContext restoreGraphicsState];

    image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    return image;
}

@implementation QLThumbnailGenerator {
    dispatch_queue_t _queue;
    NSMutableSet *_pending;   /* given and not answered yet */
    NSMutableSet *_cancelled; /* of those, the ones cancelled */
}

+ (QLThumbnailGenerator *)sharedGenerator {
    static QLThumbnailGenerator *shared;
    static dispatch_once_t once;

    dispatch_once(&once, ^{
        shared = [[QLThumbnailGenerator alloc] init];
    });
    return shared;
}

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _queue = dispatch_queue_create("org.minkar.QuickLookThumbnailing.generator", DISPATCH_QUEUE_SERIAL);
        _pending = [NSMutableSet set];
        _cancelled = [NSMutableSet set];
    }
    return self;
}

/* The best representation request asks for, or nil and *error. */
- (QLThumbnailRepresentation *)representationFor:(QLThumbnailGenerationRequest *)request
                                           error:(NSError **)error {
    NSURL *url = request.minkar_fileURL;
    QLThumbnailGenerationRequestRepresentationTypes types = request.representationTypes;
    CGSize size = request.size;
    CGFloat scale = request.scale;
    CGFloat minimum = request.minimumDimension;
    NSString *path;

    if (url == nil || ![url isFileURL]) {
        *error = errorFor(NSFileReadUnsupportedSchemeError, url);
        return nil;
    }
    path = [url path];
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        *error = errorFor(NSFileReadNoSuchFileError, url);
        return nil;
    }
    if (size.width <= 0 || size.height <= 0 || scale <= 0) {
        *error = errorFor(NSFileReadUnknownError, url);
        return nil;
    }

    if (types & (QLThumbnailGenerationRequestRepresentationTypeThumbnail |
                 QLThumbnailGenerationRequestRepresentationTypeLowQualityThumbnail)) {
        NSDictionary *options = @{
            (__bridge NSString *)kQLThumbnailOptionScaleFactorKey : @(scale),
            (__bridge NSString *)kQLThumbnailOptionIconModeKey : @(request.iconMode),
        };
        CGImageRef image = QLThumbnailImageCreate(kCFAllocatorDefault, (__bridge CFURLRef)url, size,
                                                  (__bridge CFDictionaryRef)options);

        if (image != NULL) {
            CGRect content = CGRectMake(0, 0, CGImageGetWidth(image) / scale, CGImageGetHeight(image) / scale);
            QLThumbnailRepresentation *representation = nil;

            if (MAX(content.size.width, content.size.height) >= minimum) {
                QLThumbnailRepresentationType type =
                    (types & QLThumbnailGenerationRequestRepresentationTypeThumbnail)
                        ? QLThumbnailRepresentationTypeThumbnail
                        : QLThumbnailRepresentationTypeLowQualityThumbnail;

                representation = [[QLThumbnailRepresentation alloc] initWithMinkarType:type image:image
                                                                                  scale:scale contentRect:content];
            }
            CGImageRelease(image);
            if (representation != nil)
                return representation;
        }
    }

    if (types & QLThumbnailGenerationRequestRepresentationTypeIcon) {
        CGFloat side = MIN(size.width, size.height);
        NSImage *icon = [[NSWorkspace sharedWorkspace] iconForFile:path];

        if (icon != nil && [[icon representations] count] > 0 && side >= minimum) {
            CGImageRef image = drawIcon(icon, side, scale);

            if (image != NULL) {
                QLThumbnailRepresentation *representation =
                    [[QLThumbnailRepresentation alloc] initWithMinkarType:QLThumbnailRepresentationTypeIcon
                                                                     image:image scale:scale
                                                               contentRect:CGRectMake(0, 0, side, side)];

                CGImageRelease(image);
                return representation;
            }
        }
    }

    *error = errorFor(NSFileReadUnknownError, url);
    return nil;
}

- (void)generateBestRepresentationForRequest:(QLThumbnailGenerationRequest *)request
                           completionHandler:(void (^)(QLThumbnailRepresentation *, NSError *))completionHandler {
    void (^handler)(QLThumbnailRepresentation *, NSError *) = [completionHandler copy];

    if (handler == nil)
        return;
    if (request != nil) {
        @synchronized(self) {
            [_pending addObject:request];
        }
    }
    dispatch_async(_queue, ^{
        @autoreleasepool {
            QLThumbnailRepresentation *representation = nil;
            NSError *error = nil;
            BOOL cancelled;

            if (request == nil) {
                handler(nil, errorFor(NSFileReadUnknownError, nil));
                return;
            }
            @synchronized(self) {
                cancelled = [self->_cancelled containsObject:request];
            }
            if (!cancelled)
                representation = [self representationFor:request error:&error];
            @synchronized(self) {
                cancelled = [self->_cancelled containsObject:request];
                [self->_pending removeObject:request];
                [self->_cancelled removeObject:request];
            }
            if (cancelled) {
                representation = nil;
                error = errorFor(NSUserCancelledError, request.minkar_fileURL);
            }
            handler(representation, error);
        }
    });
}

- (void)cancelRequest:(QLThumbnailGenerationRequest *)request {
    if (request == nil)
        return;
    @synchronized(self) {
        if ([_pending containsObject:request])
            [_cancelled addObject:request];
    }
}

@end
