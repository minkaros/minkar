/* Copyright (c) 2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <CoreGraphics/CGColor.h>
#import <Onyx2D/O2ColorMatching.h>
#import <Onyx2D/O2Color.h>
#import <Onyx2D/O2ColorSpace.h>
#include <dispatch/dispatch.h>

CGColorRef CGColorRetain(CGColorRef self) {
   return O2ColorRetain(self);
}

void CGColorRelease(CGColorRef self) {
   O2ColorRelease(self);
}

CGColorRef CGColorCreate(CGColorSpaceRef colorSpace,const CGFloat *components) {
   return O2ColorCreate(colorSpace,components);
}

CGColorRef CGColorCreateGenericGray(CGFloat gray,CGFloat a) {
   return O2ColorCreateGenericGray(gray,a);
}

CGColorRef CGColorCreateGenericRGB(CGFloat r,CGFloat g,CGFloat b,CGFloat a) {
    return O2ColorCreateGenericRGB(r,g,b,a);
}

CGColorRef CGColorCreateSRGB(CGFloat red,CGFloat green,CGFloat blue,CGFloat alpha) {
   CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
   CGFloat         components[4]={ red,green,blue,alpha };
   CGColorRef      color=CGColorCreate(space,components);

   CGColorSpaceRelease(space);
   return color;
}

CGColorRef CGColorCreateGenericCMYK(CGFloat c,CGFloat m,CGFloat y,CGFloat k,CGFloat a) {
   return O2ColorCreateGenericCMYK(c,m,y,k,a);
}

CGColorRef CGColorCreateWithPattern(CGColorSpaceRef colorSpace,CGPatternRef pattern,const CGFloat *components) {
   return O2ColorCreateWithPattern(colorSpace,pattern,components);
}

CGColorRef CGColorCreateCopy(CGColorRef self) {
   return O2ColorCreateCopy(self);
}

#include <math.h>

NSString *_CGColorSpaceGetMatchingProfile(CGColorSpaceRef space);
BOOL _CGColorSpaceGetLabWhitePoint(CGColorSpaceRef space,CGFloat *whitePoint);

/* CIE L*a*b* to and from sRGB: the sRGB transfer function and its D65
   matrix (IEC 61966-2-1), then CIE 1976 L*a*b* against the Lab space's
   white point, the D65 XYZ scaled to it (von Kries). */
static const double sRGBToXYZ[3][3]={
   {0.4124564,0.3575761,0.1804375},
   {0.2126729,0.7151522,0.0721750},
   {0.0193339,0.1191920,0.9503041},
};
static const double XYZToSRGB[3][3]={
   { 3.2404542,-1.5371385,-0.4985314},
   {-0.9692660, 1.8760108, 0.0415560},
   { 0.0556434,-0.2040259, 1.0572252},
};
static const double D65[3]={0.95047,1.0,1.08883};

static double sRGBToLinear(double c){
   return c<=0.04045?c/12.92:pow((c+0.055)/1.055,2.4);
}

static double linearToSRGB(double c){
   c=c<=0.0031308?c*12.92:1.055*pow(c,1/2.4)-0.055;
   return c<0?0:(c>1?1:c);
}

static double labF(double t){
   const double d=6.0/29.0;
   return t>d*d*d?cbrt(t):t/(3*d*d)+4.0/29.0;
}

static double labFInverse(double t){
   const double d=6.0/29.0;
   return t>d?t*t*t:3*d*d*(t-4.0/29.0);
}

static void sRGBToLab(const double *rgb,const CGFloat *white,double *lab){
   double linear[3],xyz[3];
   int    i;

   for(i=0;i<3;i++)
    linear[i]=sRGBToLinear(rgb[i]);
   for(i=0;i<3;i++)
    xyz[i]=(sRGBToXYZ[i][0]*linear[0]+sRGBToXYZ[i][1]*linear[1]+sRGBToXYZ[i][2]*linear[2])*white[i]/D65[i];
   lab[0]=116*labF(xyz[1]/white[1])-16;
   lab[1]=500*(labF(xyz[0]/white[0])-labF(xyz[1]/white[1]));
   lab[2]=200*(labF(xyz[1]/white[1])-labF(xyz[2]/white[2]));
}

static void labToSRGB(const double *lab,const CGFloat *white,double *rgb){
   double fy=(lab[0]+16)/116,xyz[3],linear[3];
   int    i;

   xyz[0]=white[0]*labFInverse(fy+lab[1]/500)*D65[0]/white[0];
   xyz[1]=white[1]*labFInverse(fy)*D65[1]/white[1];
   xyz[2]=white[2]*labFInverse(fy-lab[2]/200)*D65[2]/white[2];
   for(i=0;i<3;i++)
    linear[i]=XYZToSRGB[i][0]*xyz[0]+XYZToSRGB[i][1]*xyz[1]+XYZToSRGB[i][2]*xyz[2];
   for(i=0;i<3;i++)
    rgb[i]=linearToSRGB(linear[i]);
}

/* A color to or from a Lab space, through sRGB; NULL when neither space is
   Lab, or the color cannot be had in sRGB. */
static CGColorRef matchLab(CGColorSpaceRef space,CGColorRef color){
   CGColorSpaceRef from=CGColorGetColorSpace(color),srgb;
   CGFloat         white[3],out[4];
   double          rgb[3],lab[3];
   CGColorRef      result=NULL;
   int             i;

   if(_CGColorSpaceGetLabWhitePoint(space,white)){
    /* To Lab: the color in sRGB, then its L*a*b*. */
    CGColorRef inSRGB;

    if(_CGColorSpaceGetLabWhitePoint(from,out)){
     CGFloat fromWhite[3]={out[0],out[1],out[2]};
     const CGFloat *c=CGColorGetComponents(color);

     for(i=0;i<3;i++)
      lab[i]=c[i];
     labToSRGB(lab,fromWhite,rgb);
    }
    else {
     srgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
     inSRGB=CGColorCreateCopyByMatchingToColorSpace(srgb,kCGRenderingIntentDefault,color,NULL);
     CGColorSpaceRelease(srgb);
     if(inSRGB==NULL)
      return NULL;
     for(i=0;i<3;i++)
      rgb[i]=CGColorGetComponents(inSRGB)[i];
     CGColorRelease(inSRGB);
    }
    sRGBToLab(rgb,white,lab);
    for(i=0;i<3;i++)
     out[i]=lab[i];
    out[3]=CGColorGetAlpha(color);
    return CGColorCreate(space,out);
   }
   if(_CGColorSpaceGetLabWhitePoint(from,white)){
    /* From Lab: its sRGB, then matched to the space asked for. */
    const CGFloat *c=CGColorGetComponents(color);
    CGColorRef     inSRGB;

    for(i=0;i<3;i++)
     lab[i]=c[i];
    labToSRGB(lab,white,rgb);
    for(i=0;i<3;i++)
     out[i]=rgb[i];
    out[3]=CGColorGetAlpha(color);
    srgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    inSRGB=CGColorCreate(srgb,out);
    CGColorSpaceRelease(srgb);
    if(inSRGB==NULL)
     return NULL;
    result=CGColorCreateCopyByMatchingToColorSpace(space,kCGRenderingIntentDefault,inSRGB,NULL);
    CGColorRelease(inSRGB);
   }
   return result;
}

/* The color in another space, matched by the spaces' profiles (Little CMS
   in Onyx2D); a space of the same model that is not matched takes the
   components as they are. */
CGColorRef CGColorCreateCopyByMatchingToColorSpace(CGColorSpaceRef space,CGColorRenderingIntent intent,CGColorRef color,CFDictionaryRef options) {
   CGColorSpaceRef from;
   NSString       *fromProfile,*toProfile;
   size_t          inCount,outCount,i;
   const CGFloat  *in;
   double          din[4]={0},dout[4]={0};
   CGFloat         out[5];

   if(space==NULL || color==NULL || CGColorGetPattern(color)!=NULL)
    return NULL;
   from=CGColorGetColorSpace(color);
   if(CGColorSpaceGetModel(space)==kCGColorSpaceModelLab || CGColorSpaceGetModel(from)==kCGColorSpaceModelLab)
    return matchLab(space,color);
   inCount=CGColorSpaceGetNumberOfComponents(from);
   outCount=CGColorSpaceGetNumberOfComponents(space);
   in=CGColorGetComponents(color);
   fromProfile=_CGColorSpaceGetMatchingProfile(from);
   toProfile=_CGColorSpaceGetMatchingProfile(space);
   if(fromProfile!=nil && toProfile!=nil && inCount<=3 && outCount<=3){
    for(i=0;i<inCount;i++)
     din[i]=in[i];
    if(!O2ColorMatchComponents(fromProfile,din,toProfile,dout))
     return NULL;
    for(i=0;i<outCount;i++)
     out[i]=dout[i];
   }
   else if(inCount==outCount && CGColorSpaceGetModel(from)==CGColorSpaceGetModel(space)){
    for(i=0;i<outCount;i++)
     out[i]=in[i];
   }
   else
    return NULL;
   out[outCount]=CGColorGetAlpha(color);
   return CGColorCreate(space,out);
}

CGColorRef CGColorCreateCopyWithAlpha(CGColorRef self,CGFloat a) {
   return O2ColorCreateCopyWithAlpha(self,a);
}

bool CGColorEqualToColor(CGColorRef self,CGColorRef other) {
   return O2ColorEqualToColor(self,other);
}

CGColorSpaceRef CGColorGetColorSpace(CGColorRef self) {
   return O2ColorGetColorSpace(self);
}

size_t CGColorGetNumberOfComponents(CGColorRef self) {
   return O2ColorGetNumberOfComponents(self);
}

const CGFloat *CGColorGetComponents(CGColorRef self) {
   return O2ColorGetComponents(self);
}

CGFloat CGColorGetAlpha(CGColorRef self) {
   return O2ColorGetAlpha(self);
}

CGPatternRef CGColorGetPattern(CGColorRef self) {
   return O2ColorGetPattern(self);
}

const CFStringRef kCGColorWhite = CFSTR("kCGColorWhite");
const CFStringRef kCGColorBlack = CFSTR("kCGColorBlack");
const CFStringRef kCGColorClear = CFSTR("kCGColorClear");

CGColorRef CGColorGetConstantColor(CFStringRef colorName) {
    static CGColorRef white, black, clear;
    static dispatch_once_t once;

    dispatch_once(&once, ^{
        white = CGColorCreateGenericGray(1, 1);
        black = CGColorCreateGenericGray(0, 1);
        clear = CGColorCreateGenericGray(0, 0);
    });
    if (colorName == NULL)
        return NULL;
    if (CFEqual(colorName, kCGColorWhite))
        return white;
    if (CFEqual(colorName, kCGColorBlack))
        return black;
    if (CFEqual(colorName, kCGColorClear))
        return clear;
    return NULL;
}
