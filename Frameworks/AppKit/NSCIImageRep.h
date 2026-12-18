#import <AppKit/NSImageRep.h>
#import <CoreImage/CIImage.h>

@class NSBitmapImageRep;

/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause):
   NSCIImageRep, after AppKit's documentation of the class: an image rep
   that draws a Core Image image. */
@interface NSCIImageRep : NSImageRep {
    CIImage *_CIImage;
}

+ (instancetype)imageRepWithCIImage:(CIImage *)image;
- (instancetype)initWithCIImage:(CIImage *)image;
@property (readonly, strong) CIImage *CIImage;

@end

@interface CIImage (CIImageRepAdditions)
- initWithBitmapImageRep:(NSBitmapImageRep *)bitmapImageRep;
@end
