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

#import <QuickLookUI/QLPreviewReply.h>
#import <Foundation/NSRaise.h>

/* Minkar does not run .appex extensions, so nothing reads a reply: each
 * method says so once in the system log. The initializers return nil,
 * as no reply is made; the getters return nothing and the setters keep
 * nothing. */

@implementation QLPreviewReplyAttachment

- (instancetype)initWithData:(NSData *)data contentType:(UTType *)contentType {
    NSUnimplementedMethod();
    return nil;
}

- (NSData *)data {
    NSUnimplementedMethod();
    return nil;
}

- (UTType *)contentType {
    NSUnimplementedMethod();
    return nil;
}

@end

@implementation QLPreviewReply

- (instancetype)initWithContextSize:(CGSize)contextSize isBitmap:(BOOL)isBitmap
                       drawingBlock:(BOOL (^)(CGContextRef, QLPreviewReply *, NSError **))drawingBlock {
    NSUnimplementedMethod();
    return nil;
}

- (instancetype)initWithFileURL:(NSURL *)fileURL {
    NSUnimplementedMethod();
    return nil;
}

- (instancetype)initWithDataOfContentType:(UTType *)contentType contentSize:(CGSize)contentSize
                        dataCreationBlock:(NSData *(^)(QLPreviewReply *, NSError **))dataCreationBlock {
    NSUnimplementedMethod();
    return nil;
}

- (instancetype)initForPDFWithPageSize:(CGSize)defaultPageSize
                 documentCreationBlock:(PDFDocument *(^)(QLPreviewReply *, NSError **))documentCreationBlock {
    NSUnimplementedMethod();
    return nil;
}

- (NSStringEncoding)stringEncoding {
    NSUnimplementedMethod();
    return 0;
}

- (void)setStringEncoding:(NSStringEncoding)stringEncoding {
    NSUnimplementedMethod();
}

- (NSDictionary<NSString *, QLPreviewReplyAttachment *> *)attachments {
    NSUnimplementedMethod();
    return nil;
}

- (void)setAttachments:(NSDictionary<NSString *, QLPreviewReplyAttachment *> *)attachments {
    NSUnimplementedMethod();
}

- (NSString *)title {
    NSUnimplementedMethod();
    return nil;
}

- (void)setTitle:(NSString *)title {
    NSUnimplementedMethod();
}

@end
