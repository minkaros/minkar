/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * An image read through ImageIO (PNG, JPEG, TIFF, GIF, BMP, WebP...),
 * with how it is shown: turned by quarter turns and flipped. The file is
 * never changed; Export writes what is shown.
 */

#import <Cocoa/Cocoa.h>

@interface IVDocument : NSDocument

@property (nonatomic, readonly) CGImageRef image;
/* Quarter turns clockwise (0 to 3), and the flips, applied after. */
@property (nonatomic) int quarterTurns;
@property (nonatomic) BOOL flippedHorizontally;
@property (nonatomic) BOOL flippedVertically;
/* Its size in pixels as shown (turned a quarter: width and height swap). */
@property (nonatomic, readonly) NSSize shownSize;
/* ImageIO's properties of its first image (DPI, colour model...). */
@property (nonatomic, readonly) NSDictionary *properties;
@property (nonatomic, readonly) NSString *imageType;
@property (nonatomic, readonly) unsigned long long fileSize;
@property (nonatomic, readonly) NSUInteger frameCount;

/* Draws it, turned and flipped, in its shown size at the origin (y up). */
- (void)drawInContext:(CGContextRef)context;
/* The image as shown, drawn into a new bitmap. */
- (CGImageRef)createShownImage CF_RETURNS_RETAINED;
/* Reads another file into this document (the next image in its folder). */
- (BOOL)showContentsOfURL:(NSURL *)url error:(NSError **)error;
/* The images beside it in its folder, sorted as Files sorts names. */
- (NSArray<NSURL *> *)imagesInFolder;

@end
