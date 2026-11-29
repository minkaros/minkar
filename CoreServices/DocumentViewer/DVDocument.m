/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "DVDocument.h"
#import "DVWindowController.h"

@implementation DVDocument

- (void)makeWindowControllers
{
    [self addWindowController:[DVWindowController new]];
}

- (BOOL)isDocumentEdited
{
    return NO;
}

+ (BOOL)autosavesInPlace
{
    return NO;
}

- (BOOL)readFromData:(NSData *)data ofType:(NSString *)type error:(NSError **)error
{
    PDFDocument *pdf = [[PDFDocument alloc] initWithData:data];

    if (pdf == nil || [pdf pageCount] == 0) {
        if (error != NULL)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError
                userInfo:@{ NSLocalizedDescriptionKey:
                    NSLocalizedString(@"The file is not a PDF document Document Viewer can open.", nil) }];
        return NO;
    }
    _pdf = pdf;
    return YES;
}

@end
