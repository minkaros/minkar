/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <CoreGraphics/CGColorSpace.h>
#include <string.h>
#import <Onyx2D/O2ColorSpace.h>
#import <Onyx2D/O2ColorMatching.h>
#import <CoreGraphics/CGDataProvider.h>
#include <minkar/stub.h>

CGColorSpaceRef CGColorSpaceRetain(CGColorSpaceRef colorSpace) {
   return O2ColorSpaceRetain(colorSpace);
}

void CGColorSpaceRelease(CGColorSpaceRef colorSpace) {
   O2ColorSpaceRelease(colorSpace);
}

CGColorSpaceRef CGColorSpaceCreateDeviceRGB() {
   return O2ColorSpaceCreateDeviceRGB();
}

CGColorSpaceRef CGColorSpaceCreateDeviceGray() {
   return O2ColorSpaceCreateDeviceGray();
}

CGColorSpaceRef CGColorSpaceCreateDeviceCMYK() {
   return O2ColorSpaceCreateDeviceCMYK();
}

CGColorSpaceRef CGColorSpaceCreatePattern(CGColorSpaceRef baseSpace) {
   return O2ColorSpaceCreatePattern(baseSpace);
}

/* An ICC-based space: a space of the profile's number of components, as
   the PDF reader makes one for an ICCBased stream (color matching uses
   sRGB's profile for it, as for the device spaces); the alternate space
   for another number of components. */
CGColorSpaceRef CGColorSpaceCreateICCBased(size_t nComponents, const CGFloat *range, CGDataProviderRef profile, CGColorSpaceRef alternate) {
   (void)range;
   if(profile==NULL)
    return NULL;
   switch(nComponents){
    case 1: return O2ColorSpaceCreateDeviceGray();
    case 3: return O2ColorSpaceCreateDeviceRGB();
    case 4: return O2ColorSpaceCreateDeviceCMYK();
   }
   return alternate!=NULL ? CGColorSpaceRetain(alternate) : NULL;
}

/* Minkar: a CIE L*a*b* space, with its white and black points (CIE XYZ)
   and the range of a* and b*. Colors are matched to and from it by
   CGColorCreateCopyByMatchingToColorSpace (CIE formulas, through sRGB). */
@interface CGLabColorSpace : O2ColorSpace {
@public
    CGFloat _whitePoint[3];
    CGFloat _blackPoint[3];
    CGFloat _range[4];
}
@end

@implementation CGLabColorSpace
-initWithWhitePoint:(const CGFloat *)whitePoint blackPoint:(const CGFloat *)blackPoint range:(const CGFloat *)range {
   _type=kO2ColorSpaceModelLab;
   _isPlatformRGB=NO;
   for(int i=0;i<3;i++){
    _whitePoint[i]=whitePoint[i];
    _blackPoint[i]=blackPoint!=NULL?blackPoint[i]:0;
   }
   for(int i=0;i<4;i++)
    _range[i]=range!=NULL?range[i]:(i%2==0?-100:100);
   return self;
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}
@end

CGColorSpaceRef CGColorSpaceCreateLab(const CGFloat *whitePoint, const CGFloat *blackPoint, const CGFloat *range) {
   /* The white point's Y is 1 and its X and Z positive (as PDF's Lab). */
   if(whitePoint==NULL || whitePoint[0]<=0 || whitePoint[1]!=1 || whitePoint[2]<=0)
    return NULL;
   return (CGColorSpaceRef)[[CGLabColorSpace alloc] initWithWhitePoint:whitePoint blackPoint:blackPoint range:range];
}

/* The white point of a Lab space, for matching (CGColor.m); NO for any
   other space. */
BOOL _CGColorSpaceGetLabWhitePoint(CGColorSpaceRef space,CGFloat *whitePoint) {
   if(space==NULL || ![(id)space isKindOfClass:[CGLabColorSpace class]])
    return NO;
   for(int i=0;i<3;i++)
    whitePoint[i]=((CGLabColorSpace *)space)->_whitePoint[i];
   return YES;
}

CGColorSpaceModel CGColorSpaceGetModel(CGColorSpaceRef self) {
   return O2ColorSpaceGetModel(self);
}

size_t CGColorSpaceGetNumberOfComponents(CGColorSpaceRef self) {
   if(self!=NULL && O2ColorSpaceGetModel(self)==kO2ColorSpaceModelLab)
    return 3;
   return O2ColorSpaceGetNumberOfComponents(self);
}

static O2ColorSpace_indexed *indexedSpace(CGColorSpaceRef space) {
    O2ColorSpace *s = (O2ColorSpace *)space;

    return [s isKindOfClass:[O2ColorSpace_indexed class]] ? (O2ColorSpace_indexed *)s : nil;
}

CGColorSpaceRef CGColorSpaceGetBaseColorSpace(CGColorSpaceRef space) {
    O2ColorSpace_indexed *indexed = indexedSpace(space);

    return indexed ? (CGColorSpaceRef)[indexed baseColorSpace] : NULL;
}

size_t CGColorSpaceGetColorTableCount(CGColorSpaceRef space) {
    O2ColorSpace_indexed *indexed = indexedSpace(space);

    return indexed ? (size_t)[indexed hival] + 1 : 0;
}

void CGColorSpaceGetColorTable(CGColorSpaceRef space, uint8_t *table) {
    O2ColorSpace_indexed *indexed = indexedSpace(space);

    if (indexed == nil || table == NULL)
        return;
    size_t perColor = O2ColorSpaceGetNumberOfComponents([indexed baseColorSpace]);
    memcpy(table, [indexed paletteBytes], ((size_t)[indexed hival] + 1) * perColor);
}

const CFStringRef kCGColorSpaceSRGB=CFSTR("kCGColorSpaceSRGB");
const CFStringRef kCGColorSpaceGenericRGB=CFSTR("kCGColorSpaceGenericRGB");
const CFStringRef kCGColorSpaceGenericRGBLinear=CFSTR("kCGColorSpaceGenericRGBLinear");
const CFStringRef kCGColorSpaceAdobeRGB1998=CFSTR("kCGColorSpaceAdobeRGB1998");
const CFStringRef kCGColorSpaceDisplayP3=CFSTR("kCGColorSpaceDisplayP3");
const CFStringRef kCGColorSpaceExtendedSRGB=CFSTR("kCGColorSpaceExtendedSRGB");
const CFStringRef kCGColorSpaceLinearSRGB=CFSTR("kCGColorSpaceLinearSRGB");
const CFStringRef kCGColorSpaceExtendedLinearSRGB=CFSTR("kCGColorSpaceExtendedLinearSRGB");
const CFStringRef kCGColorSpaceITUR_709=CFSTR("kCGColorSpaceITUR_709");
const CFStringRef kCGColorSpaceITUR_2020=CFSTR("kCGColorSpaceITUR_2020");
const CFStringRef kCGColorSpaceROMMRGB=CFSTR("kCGColorSpaceROMMRGB");
const CFStringRef kCGColorSpaceDCIP3=CFSTR("kCGColorSpaceDCIP3");
const CFStringRef kCGColorSpaceACESCGLinear=CFSTR("kCGColorSpaceACESCGLinear");
const CFStringRef kCGColorSpaceGenericXYZ=CFSTR("kCGColorSpaceGenericXYZ");
const CFStringRef kCGColorSpaceDisplayP3_HLG=CFSTR("kCGColorSpaceDisplayP3_HLG");
const CFStringRef kCGColorSpaceDisplayP3_PQ_EOTF=CFSTR("kCGColorSpaceDisplayP3_PQ_EOTF");
const CFStringRef kCGColorSpaceITUR_2020_HLG=CFSTR("kCGColorSpaceITUR_2020_HLG");
const CFStringRef kCGColorSpaceITUR_2020_PQ_EOTF=CFSTR("kCGColorSpaceITUR_2020_PQ_EOTF");
/* BT.2100: BT.2020 primaries with the HLG or PQ transfer. */
const CFStringRef kCGColorSpaceITUR_2100_HLG=CFSTR("kCGColorSpaceITUR_2100_HLG");
const CFStringRef kCGColorSpaceITUR_2100_PQ=CFSTR("kCGColorSpaceITUR_2100_PQ");
const CFStringRef kCGColorSpaceExtendedLinearDisplayP3=CFSTR("kCGColorSpaceExtendedLinearDisplayP3");
/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause).
   MINKAR-INTERFACE-UNSOURCED-WAITING: the string, which holds its own name as the
   other names here do. Matched by Display P3's profile; values outside
   0 to 1 are not kept apart. Searched for in group cr/unsourced-9 (20 Dec
   2026) without a source; not searched again (Docs/Licensing.md). */
const CFStringRef kCGColorSpaceExtendedDisplayP3=CFSTR("kCGColorSpaceExtendedDisplayP3");
const CFStringRef kCGColorSpaceExtendedLinearITUR_2020=CFSTR("kCGColorSpaceExtendedLinearITUR_2020");
/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause).
   MINKAR-INTERFACE-UNSOURCED-WAITING: the strings of kCGColorSpaceDisplayP3_PQ
   (Display P3's primaries with the PQ transfer) and
   kCGColorSpaceITUR_2020_sRGBGamma (BT.2020's primaries with sRGB's
   transfer), which hold their own names as the other names here do
   (group cr/iina-utm-libs, 19 Dec 2026). Neither is matched by a profile:
   like the other HDR names, they draw as the device's RGB. Searched for in
   group cr/unsourced-9 (20 Dec 2026) without a source; not searched again
   (Docs/Licensing.md). */
const CFStringRef kCGColorSpaceDisplayP3_PQ=CFSTR("kCGColorSpaceDisplayP3_PQ");
const CFStringRef kCGColorSpaceITUR_2020_sRGBGamma=CFSTR("kCGColorSpaceITUR_2020_sRGBGamma");
const CFStringRef kCGColorSpaceGenericGray=CFSTR("kCGColorSpaceGenericGray");
const CFStringRef kCGColorSpaceGenericGrayGamma2_2=CFSTR("kCGColorSpaceGenericGrayGamma2_2");
const CFStringRef kCGColorSpaceExtendedGray=CFSTR("kCGColorSpaceExtendedGray");
const CFStringRef kCGColorSpaceLinearGray=CFSTR("kCGColorSpaceLinearGray");
const CFStringRef kCGColorSpaceExtendedLinearGray=CFSTR("kCGColorSpaceExtendedLinearGray");
const CFStringRef kCGColorSpaceGenericCMYK=CFSTR("kCGColorSpaceGenericCMYK");

/* A device space that keeps the name it was made with; it equals the
   device space of its model when drawn; colors are matched between them
   by their profiles (_CGColorSpaceGetMatchingProfile). */
@interface CGNamedColorSpace : O2ColorSpace {
    CFStringRef _name;
}
@end

@implementation CGNamedColorSpace

-initWithModel:(O2ColorSpaceModel)model name:(CFStringRef)name {
   _type=model;
   _isPlatformRGB=NO;
   _name=CFStringCreateCopy(NULL,name);
   return self;
}

-(void)dealloc {
   CFRelease(_name);
   [super dealloc];
}

-(CFStringRef)_name {
   return _name;
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

/* Its name's profile; nil for a space that is not matched. */
-(NSString *)_matchingProfile {
   static const struct { const CFStringRef *name; NSString *const *profile; } names[]={
    { &kCGColorSpaceSRGB, &O2ColorProfileSRGB },
    { &kCGColorSpaceExtendedSRGB, &O2ColorProfileSRGB },
    { &kCGColorSpaceGenericRGB, &O2ColorProfileGenericRGB },
    { &kCGColorSpaceGenericRGBLinear, &O2ColorProfileGenericRGBLinear },
    { &kCGColorSpaceDisplayP3, &O2ColorProfileDisplayP3 },
    { &kCGColorSpaceExtendedDisplayP3, &O2ColorProfileDisplayP3 },
    { &kCGColorSpaceAdobeRGB1998, &O2ColorProfileAdobeRGB1998 },
    { &kCGColorSpaceLinearSRGB, &O2ColorProfileLinearSRGB },
    { &kCGColorSpaceExtendedLinearSRGB, &O2ColorProfileLinearSRGB },
    { &kCGColorSpaceITUR_709, &O2ColorProfileITUR709 },
    { &kCGColorSpaceITUR_2020, &O2ColorProfileITUR2020 },
    { &kCGColorSpaceGenericGray, &O2ColorProfileGenericGray },
    { &kCGColorSpaceGenericGrayGamma2_2, &O2ColorProfileGenericGrayGamma22 },
    { &kCGColorSpaceExtendedGray, &O2ColorProfileGenericGrayGamma22 },
    { &kCGColorSpaceLinearGray, &O2ColorProfileLinearGray },
    { &kCGColorSpaceExtendedLinearGray, &O2ColorProfileLinearGray },
   };
   size_t i;

   for(i=0;i<sizeof(names)/sizeof(names[0]);i++)
    if(CFEqual(_name,*names[i].name))
     return *names[i].profile;
   return nil;
}

@end

static O2ColorSpaceModel modelOfName(CFStringRef name) {
   static const CFStringRef *gray[]={&kCGColorSpaceGenericGray,&kCGColorSpaceGenericGrayGamma2_2,&kCGColorSpaceExtendedGray,&kCGColorSpaceLinearGray,&kCGColorSpaceExtendedLinearGray};
   static const CFStringRef *rgb[]={&kCGColorSpaceSRGB,&kCGColorSpaceGenericRGB,&kCGColorSpaceGenericRGBLinear,&kCGColorSpaceAdobeRGB1998,&kCGColorSpaceDisplayP3,&kCGColorSpaceExtendedSRGB,&kCGColorSpaceLinearSRGB,&kCGColorSpaceExtendedLinearSRGB,&kCGColorSpaceITUR_709,&kCGColorSpaceITUR_2020,&kCGColorSpaceROMMRGB,&kCGColorSpaceDCIP3,&kCGColorSpaceACESCGLinear,&kCGColorSpaceGenericXYZ,&kCGColorSpaceDisplayP3_HLG,&kCGColorSpaceDisplayP3_PQ_EOTF,&kCGColorSpaceITUR_2020_HLG,&kCGColorSpaceITUR_2020_PQ_EOTF,&kCGColorSpaceITUR_2100_HLG,&kCGColorSpaceITUR_2100_PQ,&kCGColorSpaceExtendedLinearDisplayP3,&kCGColorSpaceExtendedLinearITUR_2020,&kCGColorSpaceExtendedDisplayP3,&kCGColorSpaceDisplayP3_PQ,&kCGColorSpaceITUR_2020_sRGBGamma};
   size_t i;

   if(name==NULL)
    return (O2ColorSpaceModel)-1;
   for(i=0;i<sizeof(gray)/sizeof(gray[0]);i++)
    if(CFEqual(name,*gray[i]))
     return kO2ColorSpaceModelMonochrome;
   for(i=0;i<sizeof(rgb)/sizeof(rgb[0]);i++)
    if(CFEqual(name,*rgb[i]))
     return kO2ColorSpaceModelRGB;
   if(CFEqual(name,kCGColorSpaceGenericCMYK))
    return kO2ColorSpaceModelCMYK;
   return (O2ColorSpaceModel)-1;
}

CGColorSpaceRef CGColorSpaceCreateWithName(CFStringRef name) {
   O2ColorSpaceModel model=modelOfName(name);

   if((int)model<0)
    return NULL;
   return (CGColorSpaceRef)[[CGNamedColorSpace alloc] initWithModel:model name:name];
}

/* API 11.0. The spaces that have an extended range one by name; device
   spaces and those made from a profile have none here: NULL, which iTerm2
   (it brightens text with it on a screen with headroom) takes as no boost. */
CGColorSpaceRef CGColorSpaceCreateExtended(CGColorSpaceRef space) {
   static const struct { const CFStringRef *base; const CFStringRef *extended; } pairs[]={
    { &kCGColorSpaceSRGB, &kCGColorSpaceExtendedSRGB },
    { &kCGColorSpaceLinearSRGB, &kCGColorSpaceExtendedLinearSRGB },
    { &kCGColorSpaceDisplayP3, &kCGColorSpaceExtendedDisplayP3 },
    { &kCGColorSpaceGenericGrayGamma2_2, &kCGColorSpaceExtendedGray },
    { &kCGColorSpaceLinearGray, &kCGColorSpaceExtendedLinearGray },
    { &kCGColorSpaceExtendedLinearDisplayP3, &kCGColorSpaceExtendedLinearDisplayP3 },
    { &kCGColorSpaceExtendedLinearITUR_2020, &kCGColorSpaceExtendedLinearITUR_2020 },
   };
   size_t i;

   if(space==NULL || ![(O2ColorSpace *)space isKindOfClass:[CGNamedColorSpace class]])
    return NULL;

   CFStringRef name=[(CGNamedColorSpace *)space _name];

   for(i=0;i<sizeof(pairs)/sizeof(pairs[0]);i++)
    if(CFEqual(name,*pairs[i].base) || CFEqual(name,*pairs[i].extended))
     return CGColorSpaceCreateWithName(*pairs[i].extended);
   return NULL;
}

/* The color matching profile of a space (O2ColorSpace's _matchingProfile:
   sRGB's for the device spaces, as the reference matches them). */
NSString *_CGColorSpaceGetMatchingProfile(CGColorSpaceRef space) {
   return [(O2ColorSpace *)space _matchingProfile];
}

CFStringRef CGColorSpaceGetName(CGColorSpaceRef space) {
   O2ColorSpace *s=(O2ColorSpace *)space;

   if(s==nil)
    return NULL;
   if([s isKindOfClass:[CGNamedColorSpace class]])
    return [(CGNamedColorSpace *)s _name];
   switch([s type]){
    case kO2ColorSpaceModelMonochrome: return CFSTR("kCGColorSpaceDeviceGray");
    case kO2ColorSpaceModelRGB:        return CFSTR("kCGColorSpaceDeviceRGB");
    case kO2ColorSpaceModelCMYK:       return CFSTR("kCGColorSpaceDeviceCMYK");
    default:                           return NULL;
   }
}

CFStringRef CGColorSpaceCopyName(CGColorSpaceRef space) {
   CFStringRef name=CGColorSpaceGetName(space);

   return (name!=NULL)?CFRetain(name):NULL;
}

/* ---- Spaces made from ICC profiles ---- */

/*
 * A space made from an ICC profile keeps the profile, which
 * CGColorSpaceCopyICCData gives back. Its model is the profile's data
 * colour space (the header's bytes 16 to 19, ICC.1 section 7.2.6); colors
 * are matched as for the device space of that model, as for
 * CGColorSpaceCreateICCBased.
 */
@interface CGICCColorSpace : O2ColorSpace {
    CFDataRef _icc;
}
@end

@implementation CGICCColorSpace

-initWithModel:(O2ColorSpaceModel)model data:(CFDataRef)data {
   _type=model;
   _isPlatformRGB=NO;
   _icc=CFDataCreateCopy(NULL,data);
   return self;
}

-(void)dealloc {
   CFRelease(_icc);
   [super dealloc];
}

-(CFDataRef)_iccData {
   return _icc;
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

@end

static uint32_t bigEndian32(const UInt8 *p) {
   return ((uint32_t)p[0]<<24)|((uint32_t)p[1]<<16)|((uint32_t)p[2]<<8)|p[3];
}

/* The profile's model, from its header (ICC.1: the size at 0, the data
   colour space at 16, the file signature 'acsp' at 36); -1 if it is not a
   profile or of a model the spaces here cannot be. */
static int modelOfProfile(CFDataRef data) {
   CFIndex length=CFDataGetLength(data);
   const UInt8 *bytes=CFDataGetBytePtr(data);

   if(length<128 || bytes==NULL || bigEndian32(bytes+36)!='acsp' || bigEndian32(bytes)>(uint32_t)length)
    return -1;
   switch(bigEndian32(bytes+16)){
    case 'RGB ': return kO2ColorSpaceModelRGB;
    case 'GRAY': return kO2ColorSpaceModelMonochrome;
    case 'CMYK': return kO2ColorSpaceModelCMYK;
   }
   MINKAR_STUB();   /* a profile of another colour space (Lab, XYZ, ...) */
   return -1;
}

/* The documentation: the data is a CFData or a CGDataProvider. */
CGColorSpaceRef CGColorSpaceCreateWithICCData(CFTypeRef data) {
   CFDataRef bytes;
   int model;

   if(data==NULL)
    return NULL;
   if(CFGetTypeID(data)==CGDataProviderGetTypeID())
    bytes=CGDataProviderCopyData((CGDataProviderRef)data);
   else if(CFGetTypeID(data)==CFDataGetTypeID())
    bytes=CFRetain(data);
   else
    return NULL;
   if(bytes==NULL)
    return NULL;
   model=modelOfProfile(bytes);
   CGColorSpaceRef space=model<0?NULL:(CGColorSpaceRef)[[CGICCColorSpace alloc] initWithModel:(O2ColorSpaceModel)model data:bytes];
   CFRelease(bytes);
   return space;
}

/* For CGColorSpaceCopyICCData: the profile a space was made from. */
CFDataRef _CGColorSpaceCopyOwnICCData(CGColorSpaceRef space) {
   if(space!=NULL && [(O2ColorSpace *)space isKindOfClass:[CGICCColorSpace class]])
    return CFRetain([(CGICCColorSpace *)space _iccData]);
   return NULL;
}

/* The documentation: a named space's name, or else its ICC profile;
   CGColorSpaceCreateWithPropertyList makes the space again from either. */
CFPropertyListRef CGColorSpaceCopyPropertyList(CGColorSpaceRef space) {
   if(space==NULL)
    return NULL;
   if([(O2ColorSpace *)space isKindOfClass:[CGNamedColorSpace class]])
    return CFRetain([(CGNamedColorSpace *)space _name]);
   return CGColorSpaceCopyICCData(space);
}

CGColorSpaceRef CGColorSpaceCreateWithPropertyList(CFPropertyListRef plist) {
   if(plist==NULL)
    return NULL;
   if(CFGetTypeID(plist)==CFStringGetTypeID())
    return CGColorSpaceCreateWithName((CFStringRef)plist);
   if(CFGetTypeID(plist)==CFDataGetTypeID())
    return CGColorSpaceCreateWithICCData(plist);
   return NULL;
}
