/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <CoreImage/CIImage.h>
#import <CoreVideo/CVPixelBuffer.h>

@class CIFilter;

/* An image that is a filter's output: a context draws what the filter
   makes of its inputs. */
CIImage *CIImageWithFilter(CIFilter *filter);

/* A box blur's half width for its radius: its box is about the radius
   wide (5 -> 2), as the reference's. */
static inline int CIBoxBlurHalfWidth(double radius) {
    return radius > 0 ? (int)(radius / 2) : 0;
}

@interface CIImage (CIFilterOutput)
- (CIFilter *)filter;
- (void)setFilter:(CIFilter *)filter;
@end

/* Minkar: an image made by one of CIImage's own operations from other
   images, or read from a pixel buffer. It is kept with the image outside
   its instance variables (whose layout stays as it is); the context draws
   it from its inputs when asked for pixels. */
typedef enum {
    CIImageRecipeTransform = 1,
    CIImageRecipeCrop,
    CIImageRecipeClamp,
    CIImageRecipeSourceOver,
    CIImageRecipePixelBuffer,
    CIImageRecipeKernel,        /* a CIKernel applied to its arguments (CIKernel.m) */
    CIImageRecipeColor,         /* one color over the whole plane */
} CIImageRecipeKind;

@interface _CIImageRecipe : NSObject {
@public
    CIImageRecipeKind _kind;
    CIImage *_input;            /* transform, crop, clamp; the foreground of source over */
    CIImage *_background;       /* source over */
    CGAffineTransform _transform;
    CGRect _rect;               /* crop; a kernel's extent */
    CVPixelBufferRef _pixelBuffer;
    id _kernel;                 /* kernel: the CIKernel, */
    NSArray *_arguments;        /* its arguments (CISampler for the images), */
    id _roiCallback;            /* and a CIKernelROICallback, or nil */
    id _color;                  /* color: the CIColor */
}
@end

/* The image a kernel makes of its arguments over the extent. */
CIImage *CIImageWithKernel(id kernel, NSArray *arguments, CGRect extent, id roiCallback);

@interface CIImage (CIImageRecipe)
- (_CIImageRecipe *)_recipe;
@end

#import <CoreImage/CIContext.h>

@interface CIContext (CIContextPixels)
/* The image's pixels over the rectangle, in a bitmap of its own (RGBA,
   premultiplied, eight bits a channel, the top row first); NULL when
   the rectangle is empty. */
- (CGContextRef)_createBitmap:(CIImage *)image rect:(CGRect)rect;
@end

/* Draws a kernel recipe's pixels over rect into the bitmap (CIKernel.m). */
void CIKernelDrawRecipe(CIContext *context, _CIImageRecipe *recipe, CGContextRef bitmap, CGRect rect);

/* Where red, green, blue and alpha are in a pixel of the 32-bit formats
   Minkar reads and writes; NO for any other format. The pixels are taken
   as premultiplied by their alpha. */
static inline BOOL CIPixelBufferChannelOffsets(OSType format, int offsets[4]) {
    switch (format) {
    case kCVPixelFormatType_32ARGB:
        offsets[0] = 1; offsets[1] = 2; offsets[2] = 3; offsets[3] = 0;
        return YES;
    case kCVPixelFormatType_32BGRA:
        offsets[0] = 2; offsets[1] = 1; offsets[2] = 0; offsets[3] = 3;
        return YES;
    case kCVPixelFormatType_32ABGR:
        offsets[0] = 3; offsets[1] = 2; offsets[2] = 1; offsets[3] = 0;
        return YES;
    case kCVPixelFormatType_32RGBA:
        offsets[0] = 0; offsets[1] = 1; offsets[2] = 2; offsets[3] = 3;
        return YES;
    default:
        return NO;
    }
}
