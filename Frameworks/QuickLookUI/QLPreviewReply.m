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
#import <AppKit/AppKit.h>

/* A preview extension's answer, as the documentation of QLPreviewReply
   describes it: a drawing in a context of the size given, a file, data of
   a content type (with attachments its HTML refers to by name, in the
   string encoding), or a PDF document, each made by a block when the host
   asks. The reply keeps what it is made with, its title, encoding and
   attachments; the minkar_ methods below make its content, as the host that
   asked for it does. Minkar starts no preview extension yet
   (NSExtensionMain), so only a host in the process asks. */

@implementation QLPreviewReplyAttachment {
    NSData *_data;
    UTType *_contentType;
}

- (instancetype)initWithData:(NSData *)data contentType:(UTType *)contentType {
    if ((self = [super init]) != nil) {
        _data = [data copy];
        _contentType = contentType;
    }
    return self;
}

- (NSData *)data {
    return _data;
}

- (UTType *)contentType {
    return _contentType;
}

@end

typedef NS_ENUM(NSInteger, MinkarPreviewKind) {
    MinkarPreviewDrawing,
    MinkarPreviewFile,
    MinkarPreviewData,
    MinkarPreviewPDF,
};

@implementation QLPreviewReply {
    MinkarPreviewKind _kind;
    CGSize _size;
    BOOL _isBitmap;
    BOOL (^_drawingBlock)(CGContextRef, QLPreviewReply *, NSError **);
    NSURL *_fileURL;
    UTType *_contentType;
    NSData *(^_dataCreationBlock)(QLPreviewReply *, NSError **);
    PDFDocument *(^_documentCreationBlock)(QLPreviewReply *, NSError **);
    NSStringEncoding _stringEncoding;
    NSDictionary<NSString *, QLPreviewReplyAttachment *> *_attachments;
    NSString *_title;
}

- (instancetype)initWithMinkarKind:(MinkarPreviewKind)kind size:(CGSize)size {
    if ((self = [super init]) != nil) {
        _kind = kind;
        _size = size;
        _stringEncoding = NSUTF8StringEncoding;
        _attachments = @{};
        _title = @"";
    }
    return self;
}

- (instancetype)initWithContextSize:(CGSize)contextSize isBitmap:(BOOL)isBitmap
                       drawingBlock:(BOOL (^)(CGContextRef, QLPreviewReply *, NSError **))drawingBlock {
    if ((self = [self initWithMinkarKind:MinkarPreviewDrawing size:contextSize]) != nil) {
        _isBitmap = isBitmap;
        _drawingBlock = [drawingBlock copy];
    }
    return self;
}

- (instancetype)initWithFileURL:(NSURL *)fileURL {
    if ((self = [self initWithMinkarKind:MinkarPreviewFile size:CGSizeZero]) != nil)
        _fileURL = [fileURL copy];
    return self;
}

- (instancetype)initWithDataOfContentType:(UTType *)contentType contentSize:(CGSize)contentSize
                        dataCreationBlock:(NSData *(^)(QLPreviewReply *, NSError **))dataCreationBlock {
    if ((self = [self initWithMinkarKind:MinkarPreviewData size:contentSize]) != nil) {
        _contentType = contentType;
        _dataCreationBlock = [dataCreationBlock copy];
    }
    return self;
}

- (instancetype)initForPDFWithPageSize:(CGSize)defaultPageSize
                 documentCreationBlock:(PDFDocument *(^)(QLPreviewReply *, NSError **))documentCreationBlock {
    if ((self = [self initWithMinkarKind:MinkarPreviewPDF size:defaultPageSize]) != nil)
        _documentCreationBlock = [documentCreationBlock copy];
    return self;
}

- (NSStringEncoding)stringEncoding {
    return _stringEncoding;
}

- (void)setStringEncoding:(NSStringEncoding)stringEncoding {
    _stringEncoding = stringEncoding;
}

- (NSDictionary<NSString *, QLPreviewReplyAttachment *> *)attachments {
    return _attachments;
}

- (void)setAttachments:(NSDictionary<NSString *, QLPreviewReplyAttachment *> *)attachments {
    _attachments = [attachments copy] ?: @{};
}

- (NSString *)title {
    return _title;
}

- (void)setTitle:(NSString *)title {
    _title = [title copy] ?: @"";
}

/* What the host reads: the reply's size and kind, its file, its content
   type. */
- (CGSize)minkar_contentSize { return _size; }
- (BOOL)minkar_isBitmap { return _isBitmap; }
- (NSURL *)minkar_fileURL { return _fileURL; }
- (UTType *)minkar_contentType { return _contentType; }

/* The drawing, in a bitmap of the context size times the scale; NULL with
   the block's error when it says it did not draw, or when the size is
   empty or unreasonably large. */
- (CGImageRef)minkar_newImageWithScale:(CGFloat)scale error:(NSError **)error CF_RETURNS_RETAINED {
    if (_kind != MinkarPreviewDrawing || _drawingBlock == nil)
        return NULL;
    if (scale <= 0)
        scale = 1;
    size_t width = (size_t)ceil(_size.width * scale), height = (size_t)ceil(_size.height * scale);
    if (width == 0 || height == 0 || width > 16384 || height > 16384) {
        if (error != NULL)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError userInfo:nil];
        return NULL;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, 0, space, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (context == NULL)
        return NULL;
    CGContextScaleCTM(context, scale, scale);
    NSError *failure = nil;
    BOOL drawn = _drawingBlock(context, self, &failure);
    CGImageRef image = drawn ? CGBitmapContextCreateImage(context) : NULL;
    CGContextRelease(context);
    if (image == NULL && error != NULL)
        *error = failure ?: [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError userInfo:nil];
    return image;
}

/* The data of a data reply, from its block; nil with the block's error. */
- (NSData *)minkar_dataWithError:(NSError **)error {
    if (_kind != MinkarPreviewData || _dataCreationBlock == nil)
        return nil;
    NSError *failure = nil;
    NSData *data = _dataCreationBlock(self, &failure);
    if (data == nil && error != NULL)
        *error = failure ?: [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError userInfo:nil];
    return data;
}

/* The document of a PDF reply, from its block; nil with the block's error. */
- (PDFDocument *)minkar_documentWithError:(NSError **)error {
    if (_kind != MinkarPreviewPDF || _documentCreationBlock == nil)
        return nil;
    NSError *failure = nil;
    PDFDocument *document = _documentCreationBlock(self, &failure);
    if (document == nil && error != NULL)
        *error = failure ?: [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError userInfo:nil];
    return document;
}

@end
