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

#import <QuickLookThumbnailing/QLThumbnailRepresentation.h>
#import <AppKit/AppKit.h>
#import "QLThumbnailInternal.h"

/* An image and its kind; only the generator makes one. The NSImage is
   made with the CGImage, at its size in points. */
@implementation QLThumbnailRepresentation

- (instancetype)initWithMinkarType:(QLThumbnailRepresentationType)type image:(CGImageRef)image
                              scale:(CGFloat)scale contentRect:(CGRect)contentRect {
    if ((self = [super init]) != nil) {
        NSSize points = NSMakeSize(CGImageGetWidth(image) / scale, CGImageGetHeight(image) / scale);

        _type = type;
        _CGImage = CGImageRetain(image);
        _NSImage = [[NSImage alloc] initWithCGImage:image size:points];
        _contentRect = contentRect;
    }
    return self;
}

- (void)dealloc {
    CGImageRelease(_CGImage);
}

@end
