/* Copyright (c) 2009 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Onyx2D/O2ImageSource_GIF.h>
#import <Onyx2D/O2DataProvider.h>
#import <Onyx2D/O2ColorSpace.h>
#import <Onyx2D/O2Image.h>
#import <Foundation/NSFileManager.h>
#include <stdlib.h>
#include <limits.h>
#include <stdint.h>

#define GIF_MOST_PIXELS_PER_BYTE (8*4096)

/* Minkar: the largest frame this reader kept before: DGifSlurp computed
   its size, width * height, in an int. */
static int frameSizeIsDecodable(int width,int height,uint64_t fileBytes) {
   if(!(width>0 && height>0 && (uint64_t)width*height<=INT_MAX))
    return 0;
   /* Minkar: and no larger than the file's bytes can give. A GIF raster is
      LZW codes of at least 1 bit (code size 0 is read as such), and each
      code gives at most one string of the 4096-entry table, so a byte gives
      at most 8 * 4096 pixels. A frame that says more holds mostly pixels
      the file does not have: it was reserved, read and converted whole
      (a 300-byte file asked for 2 GB of raster and 8 GB of image). */
   return (uint64_t)width*height<=fileBytes*GIF_MOST_PIXELS_PER_BYTE;
}

/* Minkar: the file's size; a provider reading a file it has not loaded
   gives it from the file system. Unknown, the frame size limit above is
   the only one. */
static uint64_t providerFileBytes(O2DataProvider *provider) {
   if([provider isDirectAccess])
    return [provider length];
   if([provider path]!=nil){
    NSDictionary *attributes=[[NSFileManager defaultManager] attributesOfItemAtPath:[provider path] error:NULL];
    if(attributes!=nil)
     return [attributes fileSize];
   }
   return UINT64_MAX/GIF_MOST_PIXELS_PER_BYTE;
}

/* Minkar: the frames, read with giflib's record functions (the library is
   not changed). DGifSlurp counted a frame before its raster was reserved
   or read: a failed reservation left a frame with no raster, and a failed
   read one with memory that had not been written. Here a frame is kept
   only with its raster, zeroed before it is read, so a file that breaks
   off gives the rows it has; a frame that may not be decoded is dropped
   and ends the reading. */
static void readFrames(GifFileType *gif,uint64_t fileBytes) {
   for(;;){
    GifRecordType type;

    if(DGifGetRecordType(gif,&type)==GIF_ERROR)
     return;

    if(type==IMAGE_DESC_RECORD_TYPE){
     SavedImage *frame;
     int         width,height;

     if(DGifGetImageDesc(gif)==GIF_ERROR)
      return;
     frame=gif->SavedImages+gif->ImageCount-1;
     width=frame->ImageDesc.Width;
     height=frame->ImageDesc.Height;
     if(frameSizeIsDecodable(width,height,fileBytes))
      frame->RasterBits=calloc((size_t)width*height,1);
     if(frame->RasterBits==NULL){
      if(frame->ImageDesc.ColorMap!=NULL)
       FreeMapObject(frame->ImageDesc.ColorMap);
      frame->ImageDesc.ColorMap=NULL;
      gif->ImageCount--;
      return;
     }
     if(DGifGetLine(gif,frame->RasterBits,width*height)==GIF_ERROR)
      return;
    }
    else if(type==EXTENSION_RECORD_TYPE){
     int      code;
     uint8_t *extension;

     if(DGifGetExtension(gif,&code,&extension)==GIF_ERROR)
      return;
     while(extension!=NULL)
      if(DGifGetExtensionNext(gif,&extension)==GIF_ERROR)
       return;
    }
    else if(type==TERMINATE_RECORD_TYPE)
     return;
   }
}

/* The row of the image that the file's row r is (GIF89a, appendix E:
   rows 0, 8, 16...; then 4, 12...; then 2, 6...; then 1, 3, 5...). */
static size_t imageRowOfFileRow(size_t r,size_t height,BOOL interlace) {
   static const size_t start[4]={ 0,4,2,1 },step[4]={ 8,8,4,2 };
   int pass;

   if(!interlace)
    return r;
   for(pass=0;pass<4;pass++){
    size_t rows=(height>start[pass])?(height-start[pass]+step[pass]-1)/step[pass]:0;

    if(r<rows)
     return start[pass]+r*step[pass];
    r-=rows;
   }
   return height;
}

@implementation O2ImageSource_GIF

+(BOOL)isPresentInDataProvider:(O2DataProvider *)provider {
   enum { signatureLength=4 };
   unsigned char signature[signatureLength] = { 'G','I','F','8' };
   unsigned char check[signatureLength];
   NSInteger     i,size=[provider getBytes:check range:NSMakeRange(0,signatureLength)];
   
   if(size!=signatureLength)
    return NO;
    
   for(i=0;i<signatureLength;i++)
    if(signature[i]!=check[i])
     return NO;
     
   return YES;
}

-initWithDataProvider:(O2DataProvider *)provider options:(NSDictionary *)options {
   [super initWithDataProvider:provider options:options];

   NSInputStream *stream=[_provider inputStream];
   if((_gif=DGifOpen(stream))==NULL){
    [self dealloc];
    return nil;
   }
   
   readFrames(_gif,providerFileBytes(_provider));
   return self;
}

-(void)dealloc {
   if(_gif!=NULL)
    DGifCloseFile(_gif);

   [super dealloc];
}

- (CFStringRef)type
{
    return (CFStringRef)@"com.compuserve.gif";
}

-(unsigned)count {
   return _gif->ImageCount;
}

-(CFDictionaryRef)copyPropertiesAtIndex:(unsigned)index options:(CFDictionaryRef)options {
   return nil;
}

-(O2Image *)createImageAtIndex:(unsigned)index options:(NSDictionary *)options {

   if(index>=_gif->ImageCount)
    return nil;
    
   SavedImage     *gifImage=_gif->SavedImages+index;
   ColorMapObject *colorMap=_gif->SColorMap;
   if(colorMap==NULL)
    colorMap=gifImage->ImageDesc.ColorMap;
   /* Minkar: a file with neither table has no colors to give, and a frame
      whose raster could not be reserved has no pixels. */
   if(colorMap==NULL || gifImage->RasterBits==NULL)
    return nil;
   int             bgColorIndex=(_gif->SColorMap==NULL)?-1:_gif->SBackGroundColor;
   int             colorCount=colorMap->ColorCount;
   GifColorType   *colorLUT=colorMap->Colors;
   unsigned char  *gifRaster=gifImage->RasterBits;
   size_t         width=gifImage->ImageDesc.Width;
   size_t         height=gifImage->ImageDesc.Height;
   size_t         bytesPerRow=width*sizeof(O2rgba8u_BE);
   size_t         bitsPerComponent=8;
   size_t         bitsPerPixel=32;
   O2rgba8u_BE    *pixels=NSZoneMalloc(NULL,bytesPerRow*height);
   BOOL           interlace=gifImage->ImageDesc.Interlace;

   if(pixels==NULL)
    return nil;

   O2ColorSpaceRef colorSpace=O2ColorSpaceCreateDeviceRGB();
   NSData        *bitmap=[[NSData alloc] initWithBytesNoCopy:pixels length:bytesPerRow*height];
  
   size_t r,c;
   
   /* Minkar: the rows of an interlaced image go where appendix E puts
      them; with fewer than five rows the second pass started at row 4,
      outside the image, and wrote there. */
   for(r=0;r<height;r++){
    O2rgba8u_BE *scanline=pixels+imageRowOfFileRow(r,height,interlace)*width;

    for(c=0;c<width;c++){
     unsigned char colorIndex=*gifRaster;
     
     if(colorIndex==bgColorIndex){
      scanline->a=0;
      scanline->r=0;
      scanline->g=0;
      scanline->b=0;
     }
     else if(colorIndex<colorCount){
      GifColorType *gifColor=colorLUT+colorIndex;

      scanline->a=255;
      scanline->r=gifColor->Red;
      scanline->g=gifColor->Green;
      scanline->b=gifColor->Blue;
     }
     else {
      scanline->a=0;
      scanline->r=0;
      scanline->g=0;
      scanline->b=0;
     }
     scanline++;
     gifRaster++;
    }
   }
  
    O2DataProvider *provider=O2DataProviderCreateWithCFData((CFDataRef)bitmap);
   O2BitmapInfo    info=kO2BitmapByteOrder32Big|kO2ImageAlphaPremultipliedLast;

   O2Image        *result=[[O2Image alloc] initWithWidth:width height:height bitsPerComponent:bitsPerComponent bitsPerPixel:bitsPerPixel bytesPerRow:bytesPerRow colorSpace:colorSpace bitmapInfo:info decoder:NULL provider:provider decode:NULL interpolate:NO renderingIntent:kO2RenderingIntentDefault];

   [colorSpace release];
   [provider release];
   [bitmap release];
   
   return result;
}

@end
