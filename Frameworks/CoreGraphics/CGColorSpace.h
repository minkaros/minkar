/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <CoreGraphics/CGGeometry.h>
#import <CoreFoundation/CFData.h>
#import <CoreGraphics/CGDataProvider.h>

/* CF's naming rules for what the functions return (Create, Copy). */
CF_IMPLICIT_BRIDGING_ENABLED
CF_ASSUME_NONNULL_BEGIN

typedef struct O2ColorSpace *CGColorSpaceRef;

typedef CF_ENUM(int32_t, CGColorRenderingIntent) {
    kCGRenderingIntentDefault,
    kCGRenderingIntentAbsoluteColorimetric,
    kCGRenderingIntentRelativeColorimetric,
    kCGRenderingIntentSaturation,
    kCGRenderingIntentPerceptual,
};

typedef CF_ENUM(int32_t, CGColorSpaceModel) {
    kCGColorSpaceModelUnknown = -1,
    kCGColorSpaceModelMonochrome,
    kCGColorSpaceModelRGB,
    kCGColorSpaceModelCMYK,
    kCGColorSpaceModelLab,
    kCGColorSpaceModelDeviceN,
    kCGColorSpaceModelIndexed,
    kCGColorSpaceModelPattern,
};

COREGRAPHICS_EXPORT CFTypeID CGColorSpaceGetTypeID(void);
COREGRAPHICS_EXPORT CGColorSpaceRef _Nullable CGColorSpaceRetain(CGColorSpaceRef _Nullable colorSpace);
COREGRAPHICS_EXPORT void CGColorSpaceRelease(CGColorSpaceRef _Nullable colorSpace);

COREGRAPHICS_EXPORT CGColorSpaceRef CGColorSpaceCreateDeviceRGB(void);
COREGRAPHICS_EXPORT CGColorSpaceRef CGColorSpaceCreateDeviceGray(void);
COREGRAPHICS_EXPORT CGColorSpaceRef CGColorSpaceCreateDeviceCMYK(void);
/* A CIE L*a*b* space (whitePoint and blackPoint in CIE XYZ, range the
   minimum and maximum of a* and b*); its colors are not matched yet. */
COREGRAPHICS_EXPORT CGColorSpaceRef _Nullable CGColorSpaceCreateLab(const CGFloat *whitePoint, const CGFloat *_Nullable blackPoint,
    const CGFloat *_Nullable range);
COREGRAPHICS_EXPORT CGColorSpaceRef _Nullable CGColorSpaceCreatePattern(CGColorSpaceRef _Nullable baseSpace);
COREGRAPHICS_EXPORT CGColorSpaceRef _Nullable CGColorSpaceCreateICCBased(size_t nComponents, const CGFloat *_Nullable range,
                                                                CGDataProviderRef _Nullable profile,
                                                                CGColorSpaceRef _Nullable alternate);

COREGRAPHICS_EXPORT CGColorSpaceModel CGColorSpaceGetModel(CGColorSpaceRef self)
    CF_SWIFT_NAME(getter:CGColorSpace.model(self:));
/* An indexed or pattern space's base space; NULL for the others. */
COREGRAPHICS_EXPORT CGColorSpaceRef _Nullable CGColorSpaceGetBaseColorSpace(CGColorSpaceRef space)
    CF_SWIFT_NAME(getter:CGColorSpace.baseColorSpace(self:));
/* An indexed space's colors: how many, and their bytes (count times the
 * base space's components). */
COREGRAPHICS_EXPORT size_t CGColorSpaceGetColorTableCount(CGColorSpaceRef space);
COREGRAPHICS_EXPORT void CGColorSpaceGetColorTable(CGColorSpaceRef space, uint8_t *table);
COREGRAPHICS_EXPORT size_t CGColorSpaceGetNumberOfComponents(CGColorSpaceRef self)
    CF_SWIFT_NAME(getter:CGColorSpace.numberOfComponents(self:));
/* The space's ICC profile: sRGB's for an RGB space, a gray one with
   sRGB's curve for a gray space (how Minkar draws them); NULL others. */
COREGRAPHICS_EXPORT CFDataRef _Nullable CGColorSpaceCopyICCData(CGColorSpaceRef _Nullable space);
/* A space from an ICC profile (a CFData or a CGDataProvider); NULL if it
   is not one. Its ICC data is the profile. */
COREGRAPHICS_EXPORT CGColorSpaceRef _Nullable CGColorSpaceCreateWithICCData(CFTypeRef _Nullable data);
/* The space as a property list (its name, or its ICC profile), and back. */
COREGRAPHICS_EXPORT CFPropertyListRef _Nullable CGColorSpaceCopyPropertyList(CGColorSpaceRef space);
COREGRAPHICS_EXPORT CGColorSpaceRef _Nullable CGColorSpaceCreateWithPropertyList(CFPropertyListRef plist);



/* Color spaces by name. Minkar has no color management yet: a named
   space draws as the device space of its model, and keeps its name. */
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceSRGB;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceGenericRGB;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceGenericRGBLinear;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceAdobeRGB1998;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceDisplayP3;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceExtendedSRGB;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceLinearSRGB;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceExtendedLinearSRGB;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceITUR_709;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceITUR_2020;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceROMMRGB;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceDCIP3;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceACESCGLinear;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceGenericXYZ;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceDisplayP3_HLG;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceDisplayP3_PQ_EOTF;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceITUR_2020_HLG;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceITUR_2020_PQ_EOTF;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceITUR_2100_HLG;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceITUR_2100_PQ;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceExtendedLinearDisplayP3;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceExtendedDisplayP3;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceExtendedLinearITUR_2020;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceDisplayP3_PQ;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceITUR_2020_sRGBGamma;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceGenericGray;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceGenericGrayGamma2_2;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceExtendedGray;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceLinearGray;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceExtendedLinearGray;
COREGRAPHICS_EXPORT const CFStringRef kCGColorSpaceGenericCMYK;

COREGRAPHICS_EXPORT CGColorSpaceRef _Nullable CGColorSpaceCreateWithName(CFStringRef name);
/* The extended range space of a named one (sRGB's is extended sRGB), itself
   if it is one already; NULL for a space that has none (API 11.0). */
COREGRAPHICS_EXPORT CGColorSpaceRef _Nullable CGColorSpaceCreateExtended(CGColorSpaceRef space);
COREGRAPHICS_EXPORT CFStringRef _Nullable CGColorSpaceCopyName(CGColorSpaceRef space);
COREGRAPHICS_EXPORT CFStringRef _Nullable CGColorSpaceGetName(CGColorSpaceRef space) CF_RETURNS_NOT_RETAINED;

CF_ASSUME_NONNULL_END
CF_IMPLICIT_BRIDGING_DISABLED
