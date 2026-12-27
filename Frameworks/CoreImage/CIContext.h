#import <Foundation/NSObject.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreImage/CoreImageDefines.h>
#import <CoreVideo/CVPixelBuffer.h>
#include <os/availability.h>

@class NSString;

/* Options of a context. */
CORE_IMAGE_EXPORT NSString *const kCIContextOutputColorSpace;
CORE_IMAGE_EXPORT NSString *const kCIContextWorkingColorSpace;
CORE_IMAGE_EXPORT NSString *const kCIContextWorkingFormat;
CORE_IMAGE_EXPORT NSString *const kCIContextHighQualityDownsample;
CORE_IMAGE_EXPORT NSString *const kCIContextOutputPremultiplied;
CORE_IMAGE_EXPORT NSString *const kCIContextCacheIntermediates;
CORE_IMAGE_EXPORT NSString *const kCIContextUseSoftwareRenderer;
CORE_IMAGE_EXPORT NSString *const kCIContextPriorityRequestLow;
CORE_IMAGE_EXPORT NSString *const kCIContextAllowLowPower;
CORE_IMAGE_EXPORT NSString *const kCIContextName;

/* Image representation options. */
CORE_IMAGE_EXPORT NSString *const kCIImageRepresentationAVDepthData;
CORE_IMAGE_EXPORT NSString *const kCIImageRepresentationDepthImage;
CORE_IMAGE_EXPORT NSString *const kCIImageRepresentationDisparityImage;
CORE_IMAGE_EXPORT NSString *const kCIImageRepresentationAVPortraitEffectsMatte;
CORE_IMAGE_EXPORT NSString *const kCIImageRepresentationPortraitEffectsMatteImage;
CORE_IMAGE_EXPORT NSString *const kCIImageRepresentationAVSemanticSegmentationMattes;
CORE_IMAGE_EXPORT NSString *const kCIImageRepresentationSemanticSegmentationSkinMatteImage;
CORE_IMAGE_EXPORT NSString *const kCIImageRepresentationSemanticSegmentationHairMatteImage;
CORE_IMAGE_EXPORT NSString *const kCIImageRepresentationSemanticSegmentationTeethMatteImage;


@class CIImage, NSDictionary;
@protocol MTLDevice;

/* OpenGL's context and pixel format (OpenGL's CGLTypes.h). */
typedef struct _CGLContextObject *CGLContextObj;
typedef struct _CGLPixelFormatObject *CGLPixelFormatObj;

@interface CIContext : NSObject {
    CGContextRef _cgContext;
}

+ (CIContext *)contextWithCGContext:(CGContextRef)cgContext options:(NSDictionary *)options;
/* Minkar: contexts for an OpenGL context and for a Metal device. They
   make images into pixels (createCGImage:fromRect:,
   render:toCVPixelBuffer:) as any context does, on the processor;
   drawing into the OpenGL context or with the device is not done, and
   drawImage: says so in the log. */
+ (CIContext *)contextWithCGLContext:(CGLContextObj)cglContext pixelFormat:(CGLPixelFormatObj)pixelFormat colorSpace:(CGColorSpaceRef)colorSpace options:(NSDictionary *)options API_DEPRECATED("OpenGL", macos(10.6, 10.14));
+ (CIContext *)contextWithMTLDevice:(id<MTLDevice>)device API_AVAILABLE(macos(10.11));
+ (CIContext *)contextWithMTLDevice:(id<MTLDevice>)device options:(NSDictionary *)options API_AVAILABLE(macos(10.11));

- (void)drawImage:(CIImage *)image atPoint:(CGPoint)atPoint fromRect:(CGRect)fromRect;
- (void)drawImage:(CIImage *)image inRect:(CGRect)inRect fromRect:(CGRect)fromRect;
- (CGImageRef)createCGImage:(CIImage *)image fromRect:(CGRect)fromRect CF_RETURNS_RETAINED;

/* Minkar: from the CIContext reference documentation, written from the
   session's knowledge of that page, without network access to fetch it;
   to be checked by the audit. Renders the image's rectangle from the
   origin, the buffer's size, into the buffer (premultiplied, sRGB; clear
   where the image has nothing). Minkar writes the 32-bit RGB formats
   (32ARGB, 32BGRA, 32ABGR, 32RGBA); for any other it says so in the log
   and leaves the buffer as it was. */
- (void)render:(CIImage *)image toCVPixelBuffer:(CVPixelBufferRef)buffer API_AVAILABLE(macos(10.11));

@end
