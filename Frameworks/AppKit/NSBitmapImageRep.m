/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#include <string.h>
#import <sys/param.h>
#import <AppKit/NSBitmapImageRep-Private.h>
#import <AppKit/NSGraphicsContextFunctions.h>
#import <AppKit/NSView.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSPasteboard.h>
#import <objc/runtime.h>
#include <limits.h>
#import "NSAppKitSecureDecoding.h"

NSString* NSImageCompressionFactor = @"NSImageCompressionFactor";

/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause):
   the frames of animated images, after AppKit's documentation of
   NSBitmapImageRep's properties: NSImageFrameCount, the number of frames
   of an animated image; NSImageCurrentFrame, the frame the rep holds,
   which setting changes; NSImageCurrentFrameDuration, the duration in
   seconds of the current frame. The rep keeps the image source while it
   has more than one frame. */
/* MINKAR-INTERFACE-UNSOURCED: the strings of these three keys; the
   documentation gives the names, not the strings. Each holds its own
   name. See Docs/Licensing.md. */
NSString *const NSImageFrameCount=@"NSImageFrameCount";
NSString *const NSImageCurrentFrame=@"NSImageCurrentFrame";
NSString *const NSImageCurrentFrameDuration=@"NSImageCurrentFrameDuration";

static char frameSourceKey;

/* The frame's delay as its image source gives it (GIF), or nil. */
static NSNumber *frameDuration(CGImageSourceRef source,size_t index) {
   CFDictionaryRef properties=CGImageSourceCopyPropertiesAtIndex(source,index,NULL);
   NSNumber       *result=nil;

   if(properties!=NULL){
    NSDictionary *gif=[(NSDictionary *)properties objectForKey:(NSString *)kCGImagePropertyGIFDictionary];

    result=[gif objectForKey:(NSString *)kCGImagePropertyGIFUnclampedDelayTime];
    if(result==nil)
     result=[gif objectForKey:(NSString *)kCGImagePropertyGIFDelayTime];
    [[result retain] autorelease];
    CFRelease(properties);
   }
   return result;
}

@implementation NSBitmapImageRep

+(NSArray *)imageUnfilteredFileTypes {
    return [NSArray arrayWithObjects:
            // Try to order them so the most used ones are at the top of the list
            @"png",
            @"tiff",
            @"tif",
            @"jpg",
            @"jpeg",
            @"icns",
            @"gif",
            @"bmp",
            @"PNG",
            @"TIFF",
            @"TIF",
            @"JPG",
            @"JPEG",
            @"ICNS",
            @"jpe",
            @"JPE",
            @"GIF",
            @"BMP",
            nil];
}

+(NSArray *)imageRepsWithContentsOfFile:(NSString *)path {
   NSData *data=[NSData dataWithContentsOfFile:path];

   if(data==nil)
    return nil;

   if([self canInitWithData:data])
    return [self imageRepsWithData:data];

   return nil;
}

+(void)getTIFFCompressionTypes:(const NSTIFFCompression **)types count:(NSInteger *)count {
   NSUnimplementedMethod();
}

+(NSString *)localizedNameForTIFFCompressionType:(NSTIFFCompression)type {
   NSUnimplementedMethod();
   return nil;
}

+(NSData *)TIFFRepresentationOfImageRepsInArray:(NSArray *)array {
   return [self TIFFRepresentationOfImageRepsInArray:array usingCompression:NSTIFFCompressionNone factor:0.0];
}

+(NSData *)TIFFRepresentationOfImageRepsInArray:(NSArray *)array usingCompression:(NSTIFFCompression)compression factor:(CGFloat)factor {
   NSMutableData        *result=[NSMutableData data];
   CGImageDestinationRef dest=CGImageDestinationCreateWithData((CFMutableDataRef)result,(CFStringRef)@"public.tiff",[array count],NULL);

   for(NSBitmapImageRep *bitmap in array){
    CGImageDestinationAddImage(dest,[bitmap CGImage],NULL);
   }

   CGImageDestinationFinalize(dest);
   CFRelease(dest);

   return result;
}

+(NSData *)representationOfImageRepsInArray:(NSArray *)array usingType:(NSBitmapImageFileType)type properties:(NSDictionary *)properties {
   NSUnimplementedMethod();
   return nil;
}

+(NSArray *)imageUnfilteredPasteboardTypes {
    return [NSArray arrayWithObjects:
            NSTIFFPboardType,
            nil];
}

+(BOOL)canInitWithData:(NSData *)data {
   CGImageSourceRef imageSource=CGImageSourceCreateWithData((CFDataRef)data,nil);
   BOOL result=(imageSource!=NULL)?YES:NO;
   CFRelease(imageSource);
   return result;
}

+(NSArray *)imageRepsWithData:(NSData *)data {
   NSMutableArray *result=[NSMutableArray array];
   CGImageSourceRef imageSource=CGImageSourceCreateWithData((CFDataRef)data,nil);

   if(imageSource==nil)
    return nil;

   size_t i,count=CGImageSourceGetCount(imageSource);

   for(i=0;i<count;i++){
    CGImageRef cgImage=CGImageSourceCreateImageAtIndex(imageSource,i,nil);

    if(cgImage==nil)
     break;

    CFDictionaryRef properties=CGImageSourceCopyPropertiesAtIndex(imageSource,i,nil);
    NSNumber        *xres=nil,*yres=nil;

    /* Some sources (PNG) have no properties. */
    if(properties!=NULL){
     xres=[[(id)CFDictionaryGetValue(properties,kCGImagePropertyDPIWidth) copy] autorelease];
     yres=[[(id)CFDictionaryGetValue(properties,kCGImagePropertyDPIHeight) copy] autorelease];
     CFRelease(properties);
    }

    NSBitmapImageRep *imageRep=[[self alloc] initWithCGImage:cgImage];
    NSSize size={ CGImageGetWidth(cgImage),CGImageGetHeight(cgImage) };

    CGImageRelease(cgImage);

    if(xres!=nil && [xres doubleValue]>0)
     size.width*=72.0/[xres doubleValue];

    if(yres!=nil && [yres doubleValue]>0)
     size.height*=72.0/[yres doubleValue];

    [imageRep setSize:size];

    if(imageRep!=nil)
     [result addObject:imageRep];

       [imageRep release];
}

   CFRelease(imageSource);

   return result;
}

+imageRepWithData:(NSData *)data {
   return [[[self alloc] initWithData:data] autorelease];
}

-initWithBitmapDataPlanes:(unsigned char **)planes pixelsWide:(NSInteger)width pixelsHigh:(NSInteger)height bitsPerSample:(NSInteger)bitsPerSample samplesPerPixel:(NSInteger)samplesPerPixel hasAlpha:(BOOL)hasAlpha isPlanar:(BOOL)isPlanar colorSpaceName:(NSString *)colorSpaceName bitmapFormat:(NSBitmapFormat)bitmapFormat bytesPerRow:(NSInteger)bytesPerRow bitsPerPixel:(NSInteger)bitsPerPixel {
   int i,numberOfPlanes=isPlanar?samplesPerPixel:1;

   _size=NSMakeSize(width,height);
   _colorSpaceName=[colorSpaceName copy];
   _bitsPerSample=bitsPerSample;
   _pixelsWide=width;
   _pixelsHigh=height;
   _hasAlpha=hasAlpha;

   _samplesPerPixel=samplesPerPixel;
   _isPlanar=isPlanar;
   _bitmapFormat=bitmapFormat;

   if(bitsPerPixel!=0)
    _bitsPerPixel=bitsPerPixel;
   else
    _bitsPerPixel=_bitsPerSample*_samplesPerPixel;

   if(bytesPerRow!=0)
    _bytesPerRow=bytesPerRow;
   else
    _bytesPerRow=(_bitsPerPixel*_pixelsWide+7)/8;

   _freeWhenDone=NO;
   if(planes==NULL)
    _freeWhenDone=YES;
   else {
    int i;

    for(i=0;i<numberOfPlanes;i++)
     if(planes[i]!=NULL)
      break;

    if(i==numberOfPlanes)
     _freeWhenDone=YES;
   }

   _bitmapPlanes=NSZoneCalloc(NULL,numberOfPlanes,sizeof(unsigned char *));
   for(i=0;i<numberOfPlanes;i++){
    if(!_freeWhenDone)
     _bitmapPlanes[i]=planes[i];
    else
     _bitmapPlanes[i]=NSZoneCalloc(NULL,_bytesPerRow*_pixelsHigh,1);
   }

   return self;
}

-initWithBitmapDataPlanes:(unsigned char **)planes pixelsWide:(NSInteger)width pixelsHigh:(NSInteger)height bitsPerSample:(NSInteger)bitsPerSample samplesPerPixel:(NSInteger)samplesPerPixel hasAlpha:(BOOL)hasAlpha isPlanar:(BOOL)isPlanar colorSpaceName:(NSString *)colorSpaceName bytesPerRow:(NSInteger)bytesPerRow bitsPerPixel:(NSInteger)bitsPerPixel {
   return [self initWithBitmapDataPlanes:planes pixelsWide:width pixelsHigh:height bitsPerSample:bitsPerSample samplesPerPixel:samplesPerPixel hasAlpha:hasAlpha isPlanar:isPlanar colorSpaceName:colorSpaceName bitmapFormat:0 bytesPerRow:bytesPerRow bitsPerPixel:bitsPerPixel];
}

-initForIncrementalLoad {
   NSUnimplementedMethod();
   return nil;
}

-initWithFocusedViewRect:(NSRect)rect {
   CGContextRef graphicsPort=NSCurrentGraphicsPort();

   if(graphicsPort==NULL){
    [self dealloc];
    return nil;
   }

   [self initWithData:(NSData *)CGContextCaptureBitmap(graphicsPort,rect)];

   return self;
}


-initWithData:(NSData *)data {
   CGImageSourceRef imageSource=CGImageSourceCreateWithData((CFDataRef)data,nil);

   if(imageSource==nil){
    [self dealloc];
    return nil;
   }

   CGImageRef       cgImage=CGImageSourceCreateImageAtIndex(imageSource,0,nil);

   if(cgImage==nil){
    CFRelease(imageSource);
    [self dealloc];
    return nil;
   }

   // An image without properties (no resolution) gives NULL.
   CFDictionaryRef properties=CGImageSourceCopyPropertiesAtIndex(imageSource,0,nil);
   NSNumber        *xres=nil;
   NSNumber        *yres=nil;

   if(properties!=NULL){
    xres=[[(id)CFDictionaryGetValue(properties,kCGImagePropertyDPIWidth) copy] autorelease];
    yres=[[(id)CFDictionaryGetValue(properties,kCGImagePropertyDPIHeight) copy] autorelease];
    CFRelease(properties);
   }
   if(cgImage==nil){
    CFRelease(imageSource);
    [self dealloc];
    return nil;
   }

   if((self=[self initWithCGImage:cgImage])==nil){
    CFRelease(imageSource);
    return nil;
   }

   CGImageRelease(cgImage);

   size_t frames=CGImageSourceGetCount(imageSource);

   if(frames>1){
    NSNumber *duration=frameDuration(imageSource,0);

    objc_setAssociatedObject(self,&frameSourceKey,(id)imageSource,OBJC_ASSOCIATION_RETAIN);
    [self setProperty:NSImageFrameCount withValue:[NSNumber numberWithUnsignedLong:frames]];
    [self setProperty:NSImageCurrentFrame withValue:[NSNumber numberWithInt:0]];
    if(duration!=nil)
     [self setProperty:NSImageCurrentFrameDuration withValue:duration];
   }
   CFRelease(imageSource);

   if(xres!=nil && [xres doubleValue]>0)
    _size.width*=72.0/[xres doubleValue];

   if(yres!=nil && [yres doubleValue]>0)
    _size.height*=72.0/[yres doubleValue];

   return self;
}

-initWithContentsOfFile:(NSString *)path {
   NSData *data=[NSData dataWithContentsOfFile:path];

   if(data==nil){
    [self dealloc];
    return nil;
   }

   return [self initWithData:data];
}

-(void)createBitmapIfNeeded {
   if(_bitmapPlanes==NULL){
    _freeWhenDone=YES;
    _bitmapPlanes=NSZoneCalloc(NULL,1,sizeof(unsigned char *));
    _bitmapPlanes[0]=NSZoneCalloc(NULL,_bytesPerRow*_pixelsHigh,1);

    if(_cgImage!=NULL){
     CGBitmapInfo         bitmapInfo=CGImageGetBitmapInfo(_cgImage);
     CGDataProviderRef    provider=CGImageGetDataProvider(_cgImage);
// FIXME: inefficient but there is no API to get mutable bytes out of an image or image source
     CFDataRef            bitmapData=CGDataProviderCopyData(provider);
     const unsigned char *bytes=CFDataGetBytePtr(bitmapData);
     int                  i,length=_bytesPerRow*_pixelsHigh;

     /* The rep keeps the image's components in their order in memory
        (its format says where alpha is): a little-endian image's
        pixels are reversed, others copied. */
     CGBitmapInfo order=bitmapInfo&kCGBitmapByteOrderMask;

     if(_bitsPerPixel==32 && _bitsPerSample==8 && (order==kCGBitmapByteOrder32Little || order==kCGBitmapByteOrder16Little)){
      for(i=0;i+3<length;i+=4){
       _bitmapPlanes[0][i+0]=bytes[i+3];
       _bitmapPlanes[0][i+1]=bytes[i+2];
       _bitmapPlanes[0][i+2]=bytes[i+1];
       _bitmapPlanes[0][i+3]=bytes[i+0];
      }
     }
     else
      memcpy(_bitmapPlanes[0],bytes,MIN((CFIndex)length,CFDataGetLength(bitmapData)));
     CFRelease(bitmapData);
    }
   }
}

-initWithCGImage:(CGImageRef)cgImage {
   _cgImage=CGImageRetain(cgImage);
   _size.width=CGImageGetWidth(_cgImage);
   _size.height=CGImageGetHeight(_cgImage);

   CGColorSpaceRef colorSpace=CGImageGetColorSpace(_cgImage);

   // FIXME:
   _colorSpaceName=NSDeviceRGBColorSpace;
   _bitsPerSample=CGImageGetBitsPerComponent(_cgImage);
   _pixelsWide=CGImageGetWidth(_cgImage);
   _pixelsHigh=CGImageGetHeight(_cgImage);

   switch(CGImageGetAlphaInfo(_cgImage)){
    case kCGImageAlphaPremultipliedLast:
    case kCGImageAlphaPremultipliedFirst:
    case kCGImageAlphaLast:
    case kCGImageAlphaFirst:
     _hasAlpha=YES;
     break;
    default:
     _hasAlpha=NO;
     break;
   }

   _samplesPerPixel=CGColorSpaceGetNumberOfComponents(colorSpace);
   if(_hasAlpha)
    _samplesPerPixel++;
   _isPlanar=NO;
   _bitmapFormat=0;
   if(CGImageGetBitmapInfo(_cgImage)&kCGBitmapFloatComponents){
    _bitmapFormat|=NSFloatingPointSamplesBitmapFormat;
   }
   switch(CGImageGetAlphaInfo(_cgImage)){
    case kCGImageAlphaNone:
     break;
    case kCGImageAlphaPremultipliedLast:
     break;
    case kCGImageAlphaPremultipliedFirst:
     _bitmapFormat|=NSAlphaFirstBitmapFormat;
     break;
    case kCGImageAlphaLast:
     _bitmapFormat|=NSAlphaNonpremultipliedBitmapFormat;
     break;
    case kCGImageAlphaFirst:
     _bitmapFormat|=NSAlphaFirstBitmapFormat;
     _bitmapFormat|=NSAlphaNonpremultipliedBitmapFormat;
     break;
    case kCGImageAlphaNoneSkipLast:
    case kCGImageAlphaNoneSkipFirst:
     break;
    case kCGImageAlphaOnly:
     break;
   }

   _bitsPerPixel=CGImageGetBitsPerPixel(_cgImage);
   _bytesPerRow=CGImageGetBytesPerRow(_cgImage);
   _freeWhenDone=NO;

//   [self createBitmapIfNeeded];

   return self;
}


-(void)dealloc {
   if(_freeWhenDone){
    if(_bitmapPlanes!=NULL){
     int i,numberOfPlanes=[self numberOfPlanes];

     for(i=0;i<numberOfPlanes;i++)
      if(_bitmapPlanes[i]!=NULL)
       NSZoneFree(NULL,_bitmapPlanes[i]);

}
   }
    if(_bitmapPlanes!=NULL){
    NSZoneFree(NULL,_bitmapPlanes);
    }
   CGImageRelease(_cgImage);
   [_properties release];
   [super dealloc];
}


-(NSInteger)incrementalLoadFromData:(NSData *)data complete:(BOOL)complete {
   NSUnimplementedMethod();
   return 0;
}


-(NSInteger)bitsPerPixel {
   return _bitsPerPixel;
}

-(NSInteger)samplesPerPixel {
   return _samplesPerPixel;
}

-(NSInteger)bytesPerRow {
   return _bytesPerRow;
}

-(BOOL)isPlanar {
   return _isPlanar;
}

-(NSInteger)numberOfPlanes {
   return _isPlanar?_samplesPerPixel:1;
}

-(NSInteger)bytesPerPlane {
   return _bytesPerPlane;
}

-(NSBitmapFormat)bitmapFormat {
   return _bitmapFormat;
}

-(unsigned char *)bitmapData {
   [self createBitmapIfNeeded];

   return _bitmapPlanes[0];
}

-(void)getBitmapDataPlanes:(unsigned char **)planes {
   [self createBitmapIfNeeded];

   int i,numberOfPlanes=[self numberOfPlanes];

   for(i=0;i<numberOfPlanes;i++)
    planes[i]=_bitmapPlanes[i];

   for(;i<5;i++)
    planes[i]=NULL;
}

-(void)getPixel:(NSUInteger[])pixel atX:(NSInteger)x y:(NSInteger)y
{
   NSAssert(x>=0 && x<[self pixelsWide],@"x out of bounds");
   NSAssert(y>=0 && y<[self pixelsHigh],@"y out of bounds");

   [self createBitmapIfNeeded];
   /* Minkar: samples of any integer size (the documentation of getPixel:
      gives each sample as an integer of the rep's bits per sample): those
      under 8 bits packed from each byte's high bit down, as TIFF and the
      bitmap formats store them; 16 and 32 bits in the machine's byte order,
      as a program that fills the planes with such integers writes them. In
      planar data each plane holds one sample; the others are interleaved
      after one another. Floating-point samples are no integers to give and
      stay a noisy stub. */
   if(_bitmapFormat&NSFloatingPointSamplesBitmapFormat){
    NSUnimplementedMethod();
    return;
   }
   for(NSInteger i=0;i<_samplesPerPixel;i++){
    unsigned char *row=_bitmapPlanes[_isPlanar?i:0]+_bytesPerRow*y;
    NSUInteger     bit=_isPlanar?(NSUInteger)x*_bitsPerSample:(NSUInteger)x*_bitsPerPixel+(NSUInteger)i*_bitsPerSample;
    unsigned char *at=row+bit/8;

    switch(_bitsPerSample){
     case 8:
      pixel[i]=*at;
      break;
     case 16: {
      uint16_t value;

      memcpy(&value,at,sizeof(value));
      pixel[i]=value;
      break;
     }
     case 32: {
      uint32_t value;

      memcpy(&value,at,sizeof(value));
      pixel[i]=value;
      break;
     }
     case 1:
     case 2:
     case 4:
      pixel[i]=(*at>>(8-_bitsPerSample-(bit%8)))&((1<<_bitsPerSample)-1);
      break;
     default:
      NSUnimplementedMethod();
      pixel[i]=0;
      break;
    }
   }
}

-(void)setPixel:(NSUInteger[])pixel atX:(NSInteger)x y:(NSInteger)y
{
   NSAssert(x>=0 && x<[self pixelsWide],@"x out of bounds");
   NSAssert(y>=0 && y<[self pixelsHigh],@"y out of bounds");

   [self createBitmapIfNeeded];

    if(_isPlanar) {
        NSUnimplementedMethod();
    } else {
        if(_bitsPerPixel/_samplesPerPixel!=8) {
            NSUnimplementedMethod();
        }
        unsigned char *bits=_bitmapPlanes[0]+_bytesPerRow*y+(x*_bitsPerPixel)/8;

        int i;

        for( i = 0; i < _samplesPerPixel; i++) {
            bits[i]=pixel[i];
        }
    }
}

/* The pixel's color, in the rep's color space, alpha unpremultiplied. */
-(NSColor *)colorAtX:(NSInteger)x y:(NSInteger)y {
   NSUInteger pixel[8]={ 0 };
   CGFloat    components[8];
   NSInteger  count=MIN(_samplesPerPixel,8),i;
   CGFloat    maxValue=(_bitmapFormat&NSFloatingPointSamplesBitmapFormat)?1:(CGFloat)((1<<_bitsPerSample)-1);
   CGFloat    alpha=1;

   if(x<0 || x>=[self pixelsWide] || y<0 || y>=[self pixelsHigh] || _bitsPerSample!=8)
    return nil;
   [self getPixel:pixel atX:x y:y];
   for(i=0;i<count;i++)
    components[i]=pixel[i]/maxValue;
   if(_hasAlpha){
    if(_bitmapFormat&NSAlphaFirstBitmapFormat){
     alpha=components[0];
     for(i=0;i<count-1;i++)
      components[i]=components[i+1];
    }
    else
     alpha=components[count-1];
    if(!(_bitmapFormat&NSAlphaNonpremultipliedBitmapFormat) && alpha>0)
     for(i=0;i<count-1;i++)
      components[i]=MIN(1,components[i]/alpha);
   }
   NSInteger colors=_hasAlpha?count-1:count;

   if(colors>=3){
    if([_colorSpaceName isEqualToString:NSCalibratedRGBColorSpace])
     return [NSColor colorWithCalibratedRed:components[0] green:components[1] blue:components[2] alpha:alpha];
    return [NSColor colorWithDeviceRed:components[0] green:components[1] blue:components[2] alpha:alpha];
   }
   if([_colorSpaceName isEqualToString:NSCalibratedWhiteColorSpace])
    return [NSColor colorWithCalibratedWhite:components[0] alpha:alpha];
   return [NSColor colorWithDeviceWhite:components[0] alpha:alpha];
}

-(void)setColor:(NSColor *)color atX:(NSInteger)x y:(NSInteger)y
{
    // Convert the color to a compatible format
   color=[color colorUsingColorSpaceName:[self colorSpaceName]];

   NSInteger i,numberOfComponents=[color numberOfComponents];
   CGFloat   components[numberOfComponents];
   NSUInteger pixels[numberOfComponents];

    // Extract the RGBA components
   [color getComponents:components];

    if(!_hasAlpha) {
        // No alpha - then drop the component count
        numberOfComponents--;
    } else {
        // Deal with the alpha component
        if((_bitmapFormat & NSAlphaNonpremultipliedBitmapFormat) == NO) { // premultiplied
            CGFloat alpha=components[numberOfComponents-1];

            // Multiply through the alpha
            for(i=0;i<numberOfComponents-1;i++) {
                components[i]*=alpha;
            }
        }

        if(_bitmapFormat&NSAlphaFirstBitmapFormat) {
            // Swap the location of the alpha component
            CGFloat alpha=components[numberOfComponents-1];

            for(i=numberOfComponents;--i>=1;) {
                components[i]=components[i-1];
            }
            components[0]=alpha;
        }
    }

    if(_bitmapFormat&NSFloatingPointSamplesBitmapFormat){
        for(i=0;i<numberOfComponents;i++) {
            ((float *)pixels)[i]=MAX(0.0f,MIN(1.0f,components[i])); // clamp just in case
        }
    } else {
        int maxValue=(1<<[self bitsPerSample])-1;

        for(i=0;i<numberOfComponents;i++){
            /* The samples in the rep's order (as setPixel: takes them). */
            pixels[i]=MAX(0,MIN(maxValue,(int)(components[i]*maxValue+0.5)));
        }
   }

   [self setPixel:pixels atX:x y:y];
}

-valueForProperty:(NSString *)property {
   return [_properties objectForKey:property];
}

/* Makes the rep hold frame index of its image source. */
-(void)_selectFrame:(NSInteger)index {
   CGImageSourceRef source=(CGImageSourceRef)objc_getAssociatedObject(self,&frameSourceKey);
   CGImageRef       image;
   NSSize           size=_size;

   if(source==NULL || index<0 || (size_t)index>=CGImageSourceGetCount(source))
    return;
   if((image=CGImageSourceCreateImageAtIndex(source,index,NULL))==NULL)
    return;
   if(_freeWhenDone && _bitmapPlanes!=NULL){
    int i,numberOfPlanes=[self numberOfPlanes];

    for(i=0;i<numberOfPlanes;i++)
     if(_bitmapPlanes[i]!=NULL)
      NSZoneFree(NULL,_bitmapPlanes[i]);
   }
   if(_bitmapPlanes!=NULL)
    NSZoneFree(NULL,_bitmapPlanes);
   _bitmapPlanes=NULL;
   CGImageRelease(_cgImage);
   _cgImage=NULL;
   [self initWithCGImage:image];
   CGImageRelease(image);
   /* The frames share the first one's size in points. */
   _size=size;

   NSNumber *duration=frameDuration(source,index);

   if(duration!=nil)
    [_properties setObject:duration forKey:NSImageCurrentFrameDuration];
   else
    [_properties removeObjectForKey:NSImageCurrentFrameDuration];
}

-(void)setProperty:(NSString *)property withValue:value {
   if(_properties==nil)
    _properties=[[NSMutableDictionary alloc] init];
   if(value==nil){
    [_properties removeObjectForKey:property];
    return;
   }
   [_properties setObject:value forKey:property];
   if([property isEqualToString:NSImageCurrentFrame])
    [self _selectFrame:[value integerValue]];
}

-(void)colorizeByMappingGray:(CGFloat)gray toColor:(NSColor *)color blackMapping:(NSColor *)blackMapping whiteMapping:(NSColor *)whiteMapping {
   NSUnimplementedMethod();
}

-(void)getCompression:(NSTIFFCompression *)compression factor:(CGFloat *)factor {
   NSUnimplementedMethod();
}

-(void)setCompression:(NSTIFFCompression)compression factor:(CGFloat)factor {
   NSUnimplementedMethod();
}

-(BOOL)canBeCompressedUsing:(NSTIFFCompression)compression {
   NSUnimplementedMethod();
   return NO;
}

-(NSData *)representationUsingType:(NSBitmapImageFileType)type properties:(NSDictionary *)properties {
   CFStringRef uti;

   switch(type){

    case NSBitmapImageFileTypeTIFF:
     uti=(CFStringRef)@"public.tiff";
     break;

    case NSBitmapImageFileTypeBMP:
     uti=(CFStringRef)@"com.microsoft.bmp";
     break;

    case NSBitmapImageFileTypeGIF:
     uti=(CFStringRef)@"com.compuserve.gif";
     break;

    case NSBitmapImageFileTypeJPEG:
     uti=(CFStringRef)@"public.jpeg";
     break;

    case NSBitmapImageFileTypePNG:
     uti=(CFStringRef)@"public.png";
     break;

    case NSBitmapImageFileTypeJPEG2000:
     uti=(CFStringRef)@"public.jpeg-2000";
     break;

    default:
     return nil;
   }

    int dpi = 72;
    if (_size.width > 0) {
        dpi = ceilf(72 * _pixelsWide / _size.width);
    }
   NSMutableData        *result=[NSMutableData data];
    // Convert the NS options to CG options - just NSImageCompressionFactor for now
    NSDictionary *CGProperties = [NSMutableDictionary dictionary];

    [CGProperties setValue: [NSNumber numberWithInt: dpi] forKey: (id)kCGImageDestinationDPI];

    if ([properties count]) {
        id compressionFactor = [properties valueForKey:NSImageCompressionFactor];
        if (compressionFactor) {
            [CGProperties setValue:compressionFactor forKey:(id)kCGImageDestinationLossyCompressionQuality];
        }
    }
   CGImageDestinationRef dest=CGImageDestinationCreateWithData((CFMutableDataRef)result,uti,1,(CFDictionaryRef)CGProperties);

   /* A format there is no encoder for: nil. */
   if(dest==NULL)
    return nil;
   CGImageDestinationAddImage(dest,[self CGImage],(CFDictionaryRef)CGProperties);

   CGImageDestinationFinalize(dest);
   CFRelease(dest);

   return result;
}

-(NSData *)TIFFRepresentation {
   return [self TIFFRepresentationUsingCompression:NSTIFFCompressionNone factor:0.0];
}

-(NSData *)TIFFRepresentationUsingCompression:(NSTIFFCompression)compression factor:(CGFloat)factor {
   return [[self class] TIFFRepresentationOfImageRepsInArray:[NSArray arrayWithObject:self]
                                            usingCompression:compression
                                                      factor:factor];
}

-(CGImageRef)createCGImageIfNeeded {
   if(_cgImage!=NULL)
    return CGImageRetain(_cgImage);

   if(_isPlanar)
    NSUnimplementedMethod();

  CGDataProviderRef provider=CGDataProviderCreateWithData(NULL,_bitmapPlanes[0],_bytesPerRow*_pixelsHigh,NULL);

  CGImageRef image=CGImageCreate(_pixelsWide,_pixelsHigh,_bitsPerPixel/_samplesPerPixel,_bitsPerPixel,_bytesPerRow,[self CGColorSpace],
     [self CGBitmapInfo],provider,NULL,NO,kCGRenderingIntentDefault);

   CGDataProviderRelease(provider);

  return image;
}

-(CGImageRef)CGImage {
   if(_cgImage!=NULL)
    return _cgImage;

   return (CGImageRef)[(id)[self createCGImageIfNeeded] autorelease];
}

-(BOOL)draw {
   CGContextRef context=NSCurrentGraphicsPort();
   NSSize size=[self size];
   CGImageRef image=[self createCGImageIfNeeded];

   CGContextDrawImage(context,NSMakeRect(0,0,size.width,size.height),image);

   CGImageRelease(image);

   return YES;
}

-(CGColorSpaceRef)CGColorSpace {
   if([_colorSpaceName isEqualToString:NSDeviceRGBColorSpace])
    return (CGColorSpaceRef)[(id)CGColorSpaceCreateDeviceRGB() autorelease];
   if([_colorSpaceName isEqualToString:NSCalibratedRGBColorSpace])
    return (CGColorSpaceRef)[(id)CGColorSpaceCreateDeviceRGB() autorelease];

   return NULL;
}

-(CGBitmapInfo)CGBitmapInfo {
   CGBitmapInfo result=kCGBitmapByteOrderDefault;

   if(![self hasAlpha])
    result|=kCGImageAlphaNone;
   else {
    if(_bitmapFormat&NSAlphaFirstBitmapFormat){
     if(_bitmapFormat&NSAlphaNonpremultipliedBitmapFormat)
      result|=kCGImageAlphaFirst;
     else
      result|=kCGImageAlphaPremultipliedFirst;
    }
    else {
     if(_bitmapFormat&NSAlphaNonpremultipliedBitmapFormat)
      result|=kCGImageAlphaLast;
     else
      result|=kCGImageAlphaPremultipliedLast;
    }
   }
   if(_bitmapFormat&NSFloatingPointSamplesBitmapFormat)
    result|=kCGBitmapFloatComponents;
   /* The samples are in memory in their order (R, G, B, A), as the
      reference platform's bitmap reps keep them: say so, since Onyx2D
      takes the default byte order as the host's (B, G, R, A here), and
      red and blue were swapped in the images made from a rep (written
      PNGs, drawn bitmaps). */
   else if(_bitsPerSample==8 && _bitsPerPixel==32)
    result|=kCGBitmapByteOrder32Big;

   return result;
}

/* Minkar: its color space: the image it was made from's, or the one its
   color space name names. No image is made for it (making one keeps the
   pixels as they are then). */
-(NSColorSpace *)colorSpace {
   CGColorSpaceRef space=(_cgImage!=NULL)?CGImageGetColorSpace(_cgImage):NULL;

   if(space!=NULL)
    return [[[NSColorSpace alloc] initWithCGColorSpace:space] autorelease];
   if([_colorSpaceName isEqualToString:NSCalibratedWhiteColorSpace])
    return [NSColorSpace genericGrayColorSpace];
   if([_colorSpaceName isEqualToString:NSDeviceWhiteColorSpace])
    return [NSColorSpace deviceGrayColorSpace];
   if([_colorSpaceName isEqualToString:NSDeviceRGBColorSpace])
    return [NSColorSpace deviceRGBColorSpace];
   if([_colorSpaceName isEqualToString:NSDeviceCMYKColorSpace])
    return [NSColorSpace deviceCMYKColorSpace];
   return [NSColorSpace sRGBColorSpace];
}

/* The same pixels in another color space of as many components (nil
   otherwise), as on the reference. */
-(NSBitmapImageRep *)bitmapImageRepByRetaggingWithColorSpace:(NSColorSpace *)newSpace {
   CGImageRef image=[self CGImage],copy;
   NSBitmapImageRep *result;

   if(newSpace==nil || image==NULL || [newSpace numberOfColorComponents]!=CGColorSpaceGetNumberOfComponents(CGImageGetColorSpace(image)))
    return nil;
   if(CFEqual([newSpace CGColorSpace],CGImageGetColorSpace(image)))
    return self;
   copy=CGImageCreateCopyWithColorSpace(image,[newSpace CGColorSpace]);
   if(copy==NULL)
    return nil;
   result=[[[NSBitmapImageRep alloc] initWithCGImage:copy] autorelease];
   CGImageRelease(copy);
   [result setSize:[self size]];
   return result;
}

/* The pixels drawn into the other color space, as many components as
   it has. */
-(NSBitmapImageRep *)bitmapImageRepByConvertingToColorSpace:(NSColorSpace *)targetSpace renderingIntent:(NSColorRenderingIntent)intent {
   CGImageRef image=[self CGImage];
   size_t width=CGImageGetWidth(image),height=CGImageGetHeight(image);
   CGContextRef context;
   CGImageRef converted;
   NSBitmapImageRep *result;
   BOOL rgb=[targetSpace numberOfColorComponents]>=3;

   if(targetSpace==nil || image==NULL)
    return nil;
   context=CGBitmapContextCreate(NULL,width,height,8,0,[targetSpace CGColorSpace],rgb?kCGImageAlphaPremultipliedLast:kCGImageAlphaNone);
   if(context==NULL)
    return nil;
   CGContextDrawImage(context,CGRectMake(0,0,width,height),image);
   converted=CGBitmapContextCreateImage(context);
   CGContextRelease(context);
   result=(converted!=NULL)?[[[NSBitmapImageRep alloc] initWithCGImage:converted] autorelease]:nil;
   CGImageRelease(converted);
   [result setSize:[self size]];
   return result;
}

/* ---- Archiving (the documentation of NSSecureCoding) --------------------

   A bitmap is archived as its TIFF representation, as NSImage's is
   (NSTIFFRepresentation, the tree's key for NSImage). MINKAR-INTERFACE-UNSOURCED:
   the key a bitmap image rep is archived under; the tree did not archive
   bitmap reps and no public source gives the reference's, so it holds the
   name NSImage's has.

   Before the TIFF is decoded, its every image is bounded from its header:
   the decoder makes the bitmap from the width and height it reads, in
   32-bit arithmetic, so a header with large ones would make a bitmap
   smaller than what it writes. Each image is at most MAX_DECODED_PIXELS
   wide and high and its 32-bit pixels fit in INT_MAX bytes; at most
   MAX_DECODED_FRAMES images; a resolution, when given, from 1 to 100000
   dots per inch. These bounds are Minkar's own. */

#define MAX_DECODED_PIXELS 32768
#define MAX_DECODED_FRAMES 4096

static BOOL isTIFF(NSData *data){
   const unsigned char *bytes=[data bytes];

   if([data length]<8)
    return NO;
   return (bytes[0]=='I' && bytes[1]=='I' && bytes[2]==42 && bytes[3]==0) ||
          (bytes[0]=='M' && bytes[1]=='M' && bytes[2]==0 && bytes[3]==42);
}

static BOOL propertyIsBounded(CFDictionaryRef properties,CFStringRef key,double min,double max,BOOL required){
   id value=(id)CFDictionaryGetValue(properties,key);

   if(value==nil)
    return !required;
   if(![value isKindOfClass:[NSNumber class]])
    return NO;
   return NSAppKitDecodedNumberIsValid([value doubleValue],min,max);
}

NSBitmapImageRep *_NSBitmapImageRepFromArchivedTIFF(NSData *data) {
   CGImageSourceRef source;
   size_t           i,count;
   BOOL             bounded=YES;

   if(data==nil || !isTIFF(data))
    return nil;
   if((source=CGImageSourceCreateWithData((CFDataRef)data,nil))==NULL)
    return nil;
   count=CGImageSourceGetCount(source);
   if(count==0 || count>MAX_DECODED_FRAMES)
    bounded=NO;
   for(i=0;bounded && i<count;i++){
    CFDictionaryRef properties=CGImageSourceCopyPropertiesAtIndex(source,i,nil);

    if(properties==NULL){
     bounded=NO;
     break;
    }
    if(!propertyIsBounded(properties,kCGImagePropertyPixelWidth,1,MAX_DECODED_PIXELS,YES) ||
       !propertyIsBounded(properties,kCGImagePropertyPixelHeight,1,MAX_DECODED_PIXELS,YES))
     bounded=NO;
    else {
     double width=[(id)CFDictionaryGetValue(properties,kCGImagePropertyPixelWidth) doubleValue];
     double height=[(id)CFDictionaryGetValue(properties,kCGImagePropertyPixelHeight) doubleValue];
     id     xres=(id)CFDictionaryGetValue(properties,kCGImagePropertyDPIWidth);
     id     yres=(id)CFDictionaryGetValue(properties,kCGImagePropertyDPIHeight);

     if(width*height*4>(double)INT_MAX)
      bounded=NO;
     /* 0 is no resolution given. */
     if((xres!=nil && [xres doubleValue]!=0 && !propertyIsBounded(properties,kCGImagePropertyDPIWidth,1,100000,NO)) ||
        (yres!=nil && [yres doubleValue]!=0 && !propertyIsBounded(properties,kCGImagePropertyDPIHeight,1,100000,NO)))
      bounded=NO;
    }
    CFRelease(properties);
   }
   CFRelease(source);
   if(!bounded)
    return nil;
   return [[[NSBitmapImageRep alloc] initWithData:data] autorelease];
}

+(BOOL)supportsSecureCoding {
   return YES;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   NSData *data;

   if(![coder allowsKeyedCoding])
    [NSException raise:NSInvalidArgumentException format:@"%@ can not encodeWithCoder:%@",[self class],[coder class]];
   data=[self TIFFRepresentation];
   [coder encodeBytes:[data bytes] length:[data length] forKey:@"NSTIFFRepresentation"];
}

-initWithCoder:(NSCoder *)coder {
   NSUInteger           length=0;
   const unsigned char *bytes;
   NSBitmapImageRep    *rep=nil;

   if(![coder allowsKeyedCoding]){
    [self release];
    [NSException raise:NSInvalidArgumentException format:@"NSBitmapImageRep can not initWithCoder:%@",[coder class]];
    return nil;
   }
   bytes=[coder decodeBytesForKey:@"NSTIFFRepresentation" returnedLength:&length];
   if(bytes!=NULL && !NSAppKitDecodingHasFailed(coder))
    rep=_NSBitmapImageRepFromArchivedTIFF([NSData dataWithBytes:bytes length:length]);
   /* This one was only allocated: the rep is the one the data makes. */
   [self dealloc];
   if(rep==nil){
    NSAppKitDecodingFailed(coder,@"The bitmap image rep could not be read");
    return nil;
   }
   return [rep retain];
}

@end
