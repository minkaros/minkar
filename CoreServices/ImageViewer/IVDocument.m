/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "IVDocument.h"
#import "IVWindowController.h"
#import <ImageIO/ImageIO.h>

@implementation IVDocument {
    CGImageRef _image;
}

- (void)dealloc
{
    if (_image != NULL)
        CGImageRelease(_image);
}

- (void)makeWindowControllers
{
    [self addWindowController:[IVWindowController new]];
}

/* A viewer: nothing is ever saved over the file. */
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
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    CGImageRef image = source != NULL ? CGImageSourceCreateImageAtIndex(source, 0, NULL) : NULL;

    if (image == NULL) {
        if (source != NULL)
            CFRelease(source);
        if (error != NULL)
            *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError
                userInfo:@{ NSLocalizedDescriptionKey: NSLocalizedString(@"The file is not an image Image Viewer can open.", nil) }];
        return NO;
    }
    if (_image != NULL)
        CGImageRelease(_image);
    _image = image;
    _properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
    _imageType = [(__bridge NSString *)CGImageSourceGetType(source) copy];
    _frameCount = CGImageSourceGetCount(source);
    _fileSize = [data length];
    _quarterTurns = 0;
    _flippedHorizontally = _flippedVertically = NO;
    CFRelease(source);
    return YES;
}

- (BOOL)showContentsOfURL:(NSURL *)url error:(NSError **)error
{
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:error];

    if (data == nil || ![self readFromData:data ofType:[self fileType] error:error])
        return NO;
    [self setFileURL:url];
    [[NSDocumentController sharedDocumentController] noteNewRecentDocumentURL:url];
    for (NSWindowController *wc in [self windowControllers])
        [wc synchronizeWindowTitleWithDocumentName];
    return YES;
}

- (CGImageRef)image
{
    return _image;
}

- (NSSize)shownSize
{
    NSSize size = NSMakeSize(CGImageGetWidth(_image), CGImageGetHeight(_image));

    return _quarterTurns % 2 ? NSMakeSize(size.height, size.width) : size;
}

- (void)setQuarterTurns:(int)turns
{
    _quarterTurns = ((turns % 4) + 4) % 4;
}

/* The drawing that puts the image, turned and flipped, in a rectangle of
 * its shown size at the origin (y up). */
- (void)applyTransformTo:(CGContextRef)context
{
    NSSize shown = [self shownSize];
    CGFloat w = CGImageGetWidth(_image), h = CGImageGetHeight(_image);

    CGContextTranslateCTM(context, shown.width / 2, shown.height / 2);
    if (_flippedHorizontally)
        CGContextScaleCTM(context, -1, 1);
    if (_flippedVertically)
        CGContextScaleCTM(context, 1, -1);
    /* Clockwise on the screen is negative with y up. */
    CGContextRotateCTM(context, -_quarterTurns * M_PI_2);
    CGContextTranslateCTM(context, -w / 2, -h / 2);
}

- (void)drawInContext:(CGContextRef)context
{
    CGContextSaveGState(context);
    [self applyTransformTo:context];
    CGContextDrawImage(context, CGRectMake(0, 0, CGImageGetWidth(_image), CGImageGetHeight(_image)), _image);
    CGContextRestoreGState(context);
}

- (CGImageRef)createShownImage
{
    NSSize shown = [self shownSize];
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, (size_t)shown.width, (size_t)shown.height, 8,
        (size_t)shown.width * 4, rgb, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGImageRef result = NULL;

    CGColorSpaceRelease(rgb);
    if (context == NULL)
        return NULL;
    [self drawInContext:context];
    result = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    return result;
}

- (NSArray<NSURL *> *)imagesInFolder
{
    NSURL *folder = [[self fileURL] URLByDeletingLastPathComponent];
    NSArray *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:[folder path] error:NULL];
    NSSet *extensions = [NSSet setWithArray:@[ @"png", @"jpg", @"jpeg", @"tif", @"tiff", @"gif", @"bmp", @"webp",
        @"icns" ]];
    NSMutableArray *images = [NSMutableArray new];

    for (NSString *name in [names sortedArrayUsingSelector:@selector(localizedStandardCompare:)])
        if (![name hasPrefix:@"."] && [extensions containsObject:[[name pathExtension] lowercaseString]])
            [images addObject:[folder URLByAppendingPathComponent:name]];
    return images;
}

@end
