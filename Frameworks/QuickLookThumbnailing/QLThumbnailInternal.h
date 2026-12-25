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

/*
 * What the framework's classes tell each other; not installed. The names
 * are Minkar's own.
 */

#import <QuickLookThumbnailing/QLThumbnailGenerationRequest.h>
#import <QuickLookThumbnailing/QLThumbnailRepresentation.h>
#import <QuickLookThumbnailing/QLThumbnailReply.h>

NS_ASSUME_NONNULL_BEGIN

@interface QLThumbnailGenerationRequest (MinkarInternal)
/* The file the request is for. */
@property (nonatomic, readonly) NSURL *minkar_fileURL;
@end

@interface QLThumbnailRepresentation (MinkarInternal)
/* image is retained; its size in points is its size in pixels over
   scale. */
- (instancetype)initWithMinkarType:(QLThumbnailRepresentationType)type image:(CGImageRef)image
                              scale:(CGFloat)scale contentRect:(CGRect)contentRect;
@end


@interface QLThumbnailReply (MinkarInternal)
@property (nonatomic, readonly) CGSize minkar_contextSize;
@property (nonatomic, readonly, nullable) NSURL *minkar_imageFileURL;
/* The thumbnail the reply describes, a new image (release it), or NULL. */
- (nullable CGImageRef)minkar_newImageWithScale:(CGFloat)scale CF_RETURNS_RETAINED;
@end

NS_ASSUME_NONNULL_END
