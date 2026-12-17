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

#import <QuickLookThumbnailing/QLThumbnailGenerationRequest.h>
#import "QLThumbnailInternal.h"

/* What the request was made with, kept as it was given; the generator
   checks it when it is used. */
@implementation QLThumbnailGenerationRequest {
    NSURL *_fileURL;
}

- (instancetype)initWithFileAtURL:(NSURL *)url size:(CGSize)size scale:(CGFloat)scale
              representationTypes:(QLThumbnailGenerationRequestRepresentationTypes)representationTypes {
    if ((self = [super init]) != nil) {
        _fileURL = [url copy];
        _size = size;
        _scale = scale;
        _representationTypes = representationTypes;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    QLThumbnailGenerationRequest *copy =
        [[[self class] allocWithZone:zone] initWithFileAtURL:_fileURL size:_size scale:_scale
                                         representationTypes:_representationTypes];
    copy.minimumDimension = _minimumDimension;
    copy.iconMode = _iconMode;
    copy.contentType = _contentType;
    return copy;
}

- (NSURL *)minkar_fileURL {
    return _fileURL;
}

@end
