#import <Foundation/NSObject.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreImage/CoreImageDefines.h>
#import <CoreVideo/CVPixelBuffer.h>
#include <os/availability.h>

@protocol MTLTexture;

@class NSString;

/* A pixel format of an image's data. */
typedef int CIFormat;

/* Pixel formats. */
CORE_IMAGE_EXPORT const CIFormat kCIFormatARGB8;
CORE_IMAGE_EXPORT const CIFormat kCIFormatBGRA8;
CORE_IMAGE_EXPORT const CIFormat kCIFormatRGBA8;
CORE_IMAGE_EXPORT const CIFormat kCIFormatABGR8;
CORE_IMAGE_EXPORT const CIFormat kCIFormatRGBAh;
CORE_IMAGE_EXPORT const CIFormat kCIFormatRGBA16;
CORE_IMAGE_EXPORT const CIFormat kCIFormatRGBAf;
CORE_IMAGE_EXPORT const CIFormat kCIFormatA8;
CORE_IMAGE_EXPORT const CIFormat kCIFormatA16;
CORE_IMAGE_EXPORT const CIFormat kCIFormatAh;
CORE_IMAGE_EXPORT const CIFormat kCIFormatAf;
CORE_IMAGE_EXPORT const CIFormat kCIFormatR8;
CORE_IMAGE_EXPORT const CIFormat kCIFormatR16;
CORE_IMAGE_EXPORT const CIFormat kCIFormatRh;
CORE_IMAGE_EXPORT const CIFormat kCIFormatRf;
CORE_IMAGE_EXPORT const CIFormat kCIFormatRG8;
CORE_IMAGE_EXPORT const CIFormat kCIFormatRG16;
CORE_IMAGE_EXPORT const CIFormat kCIFormatRGh;
CORE_IMAGE_EXPORT const CIFormat kCIFormatRGf;
CORE_IMAGE_EXPORT const CIFormat kCIFormatL8;
CORE_IMAGE_EXPORT const CIFormat kCIFormatL16;
CORE_IMAGE_EXPORT const CIFormat kCIFormatLh;
CORE_IMAGE_EXPORT const CIFormat kCIFormatLf;
CORE_IMAGE_EXPORT const CIFormat kCIFormatLA8;
CORE_IMAGE_EXPORT const CIFormat kCIFormatLA16;
CORE_IMAGE_EXPORT const CIFormat kCIFormatLAh;
CORE_IMAGE_EXPORT const CIFormat kCIFormatLAf;

/* Options of an image. */
CORE_IMAGE_EXPORT NSString *const kCIImageColorSpace;
CORE_IMAGE_EXPORT NSString *const kCIImageNearestSampling;
CORE_IMAGE_EXPORT NSString *const kCIImageProperties;
CORE_IMAGE_EXPORT NSString *const kCIImageApplyOrientationProperty;
CORE_IMAGE_EXPORT NSString *const kCIImageTextureTarget;
CORE_IMAGE_EXPORT NSString *const kCIImageTextureFormat;
CORE_IMAGE_EXPORT NSString *const kCIImageAuxiliaryDepth;
CORE_IMAGE_EXPORT NSString *const kCIImageAuxiliaryDisparity;
CORE_IMAGE_EXPORT NSString *const kCIImageAuxiliaryPortraitEffectsMatte;
CORE_IMAGE_EXPORT NSString *const kCIImageAuxiliarySemanticSegmentationSkinMatte;
CORE_IMAGE_EXPORT NSString *const kCIImageAuxiliarySemanticSegmentationHairMatte;
CORE_IMAGE_EXPORT NSString *const kCIImageAuxiliarySemanticSegmentationTeethMatte;

/* Options of -autoAdjustmentFiltersWithOptions:. */
CORE_IMAGE_EXPORT NSString *const kCIImageAutoAdjustEnhance;
CORE_IMAGE_EXPORT NSString *const kCIImageAutoAdjustRedEye;
CORE_IMAGE_EXPORT NSString *const kCIImageAutoAdjustFeatures;
CORE_IMAGE_EXPORT NSString *const kCIImageAutoAdjustCrop;
CORE_IMAGE_EXPORT NSString *const kCIImageAutoAdjustLevel;

/* Options of an image provider. */
CORE_IMAGE_EXPORT NSString *const kCIImageProviderTileSize;
CORE_IMAGE_EXPORT NSString *const kCIImageProviderUserInfo;


@class CIFilter, CIColor;

@interface CIImage : NSObject {
    CGImageRef _cgImage;
    CIFilter *_filter;
}

+ (CIImage *)emptyImage;
+ (CIImage *)imageWithCGImage:(CGImageRef)cgImage;
/* An image of one color over the whole plane. */
+ (CIImage *)imageWithColor:(CIColor *)color;
- initWithColor:(CIColor *)color;

- initWithCGImage:(CGImageRef)cgImage;
- (CGRect)extent;
- (CGImageRef)CGImage;

/* Minkar: from the CIImage reference documentation (its pages for these
   methods), written from the session's knowledge of those pages, without
   network access to fetch them; to be checked by the audit. */

/* The pixel buffer's pixels, read when the image is drawn; its extent is
   the buffer's size at the origin. Minkar reads the 32-bit RGB formats
   (32ARGB, 32BGRA, 32ABGR, 32RGBA), premultiplied, as sRGB; for any other
   format it says so in the log and gives nil. */
- (instancetype)initWithCVPixelBuffer:(CVPixelBufferRef)pixelBuffer API_AVAILABLE(macos(10.11));

/* The pixels of a Metal texture. No device makes textures in Minkar yet:
   nil, and the log says so. */
- (instancetype)initWithMTLTexture:(id<MTLTexture>)texture options:(NSDictionary *)options API_AVAILABLE(macos(10.11));

/* The image moved by the transform; its extent the transformed extent's
   bounding box. Sampled linearly. */
- (CIImage *)imageByApplyingTransform:(CGAffineTransform)matrix API_AVAILABLE(macos(10.4));

/* The part of the image inside the rectangle (the intersection of the
   two); clear outside. */
- (CIImage *)imageByCroppingToRect:(CGRect)rect API_AVAILABLE(macos(10.10));

/* The image with its edge pixels extended without end: its extent is
   infinite. */
- (CIImage *)imageByClampingToExtent API_AVAILABLE(macos(10.10));

/* The image over the destination (source over, in linear light); the
   extent is the union of the two. */
- (CIImage *)imageByCompositingOverImage:(CIImage *)dest API_AVAILABLE(macos(10.10));

@end
