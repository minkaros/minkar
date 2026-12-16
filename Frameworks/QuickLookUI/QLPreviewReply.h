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
 * QLPreviewReply and QLPreviewReplyAttachment: what a preview extension
 * answers a request with (a drawing, a file, data of a type, or a PDF
 * document). Minkar does not run .appex extensions, so every method is a
 * noisy stub.
 */

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

@class UTType, PDFDocument, QLPreviewReply;

API_AVAILABLE(macos(12.0))
@interface QLPreviewReplyAttachment : NSObject
@property (readonly) NSData *data;
@property (readonly) UTType *contentType;
- (instancetype)initWithData:(NSData *)data contentType:(UTType *)contentType;
@end

API_AVAILABLE(macos(12.0))
@interface QLPreviewReply : NSObject
@property NSStringEncoding stringEncoding;
@property (copy) NSDictionary<NSString *, QLPreviewReplyAttachment *> *attachments;
@property (copy) NSString *title;
- (instancetype)initWithContextSize:(CGSize)contextSize isBitmap:(BOOL)isBitmap
                       drawingBlock:(BOOL (^)(CGContextRef context, QLPreviewReply *reply, NSError **error))drawingBlock;
- (instancetype)initWithFileURL:(NSURL *)fileURL;
- (instancetype)initWithDataOfContentType:(UTType *)contentType contentSize:(CGSize)contentSize
                        dataCreationBlock:(NSData *_Nullable (^)(QLPreviewReply *replyToUpdate, NSError **error))dataCreationBlock;
- (instancetype)initForPDFWithPageSize:(CGSize)defaultPageSize
                 documentCreationBlock:(PDFDocument *_Nullable (^)(QLPreviewReply *replyToUpdate, NSError **error))documentCreationBlock;
@end

NS_ASSUME_NONNULL_END
