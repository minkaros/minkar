#import <Onyx2D/O2Image+PDF.h>
#import <Onyx2D/O2ColorSpace+PDF.h>
#import <Onyx2D/O2DataProvider.h>
#import <Onyx2D/O2PDFArray.h>
#import <Onyx2D/O2PDFDictionary.h>
#import <Onyx2D/O2PDFStream.h>
#import <Onyx2D/O2PDFContext.h>

#ifdef __APPLE__
#else
#import "O2Defines_zlib.h"
#endif

#if ZLIB_PRESENT
#import <zlib.h>
#endif

@implementation O2Image(PDF)

O2ColorRenderingIntent O2ImageRenderingIntentWithName(const char *name) {
   if(name==NULL)
    return kO2RenderingIntentDefault;
    
   if(strcmp(name,"AbsoluteColorimetric")==0)
    return kO2RenderingIntentAbsoluteColorimetric;
   else if(strcmp(name,"RelativeColorimetric")==0)
    return kO2RenderingIntentRelativeColorimetric;
   else if(strcmp(name,"Saturation")==0)
    return kO2RenderingIntentSaturation;
   else if(strcmp(name,"Perceptual")==0)
    return kO2RenderingIntentPerceptual;
   else
    return kO2RenderingIntentDefault; // unknown
}

const char *O2ImageNameWithIntent(O2ColorRenderingIntent intent){
   switch(intent){
   
    case kO2RenderingIntentAbsoluteColorimetric:
     return "AbsoluteColorimetric";

    case kO2RenderingIntentRelativeColorimetric:
     return "RelativeColorimetric";

    case kO2RenderingIntentSaturation:
     return "Saturation";
     
    default:
    case kO2RenderingIntentDefault:
    case kO2RenderingIntentPerceptual:
     return "Perceptual";
   } 
}

-(O2PDFObject *)encodeReferenceWithContext:(O2PDFContext *)context {
	O2PDFStream     *result=[O2PDFStream pdfStream];
   O2PDFDictionary *dictionary=[result dictionary];

   [dictionary setNameForKey:"Type" value:"XObject"];
   [dictionary setNameForKey:"Subtype" value:"Image"];
   [dictionary setIntegerForKey:"Width" value:_width];
   [dictionary setIntegerForKey:"Height" value:_height];
   if(_colorSpace!=nil)
    [dictionary setObjectForKey:"ColorSpace" value:[_colorSpace encodeReferenceWithContext:context]];
   [dictionary setIntegerForKey:"BitsPerComponent" value:_bitsPerComponent];
   [dictionary setNameForKey:"Intent" value:O2ImageNameWithIntent(_renderingIntent)];
   [dictionary setBooleanForKey:"ImageMask" value:_isMask];
   if(_mask!=nil)
    [dictionary setObjectForKey:"Mask" value:[_mask encodeReferenceWithContext:context]];
   if(_decode!=NULL)
    [dictionary setObjectForKey:"Decode" value:[O2PDFArray pdfArrayWithNumbers:_decode count:O2ColorSpaceGetNumberOfComponents(_colorSpace)*2]];
	[dictionary setBooleanForKey:"Interpolate" value:_interpolate];

    if(O2ImageDecoderGetCompressionType(_decoder)==O2ImageCompressionJPEG) {
        // If the image is JPEG compressed, we can put the JPEG data in the PDF, using a DCTDecode filter
        O2DataProviderRef dataProvider=O2ImageDecoderGetDataProvider(_decoder);
        CFDataRef dctData=O2DataProviderCopyData(dataProvider);
        
        [dictionary setNameForKey:"Filter" value:"DCTDecode"];
        
        [[result mutableData] appendData:(NSData *)dctData];
        CFRelease(dctData);
    } else {
        /* Minkar: the samples as the image has them when they are already
           as a PDF image's are (components of the colour space, no alpha):
           its rows copied. Otherwise only pixels of three or four bytes
           are converted to RGB, as they were, and the image is written
           as DeviceRGB of 8 bits. The conversion read three bytes at each
           pixel whatever its size: a grey image's last row was read two
           bytes past its end, and its RGB was written as grey. Nothing
           is read past the image's bytes. */
        const uint8_t *bytes = [self directBytes];
        NSUInteger     available = (bytes != NULL) ? _directLength : 0;
        NSMutableData *samples = [NSMutableData data];
        int alphaInfo = _bitmapInfo & kO2BitmapAlphaInfoMask;
        BOOL hasAlpha = alphaInfo != kO2ImageAlphaNone;
        BOOL alphaFirst = alphaInfo == kO2ImageAlphaPremultipliedFirst || alphaInfo == kO2ImageAlphaFirst || alphaInfo == kO2ImageAlphaNoneSkipFirst;
        BOOL alphaLast = hasAlpha && (alphaFirst == NO);
        BOOL bigEndian = _bitmapInfo & kO2BitmapByteOrder32Big;
        BOOL littleEndian = bigEndian == NO;
        size_t components = (_isMask || _colorSpace == nil) ? 1 : O2ColorSpaceGetNumberOfComponents(_colorSpace);
        size_t rowLength = ((size_t)_width * _bitsPerPixel + 7) / 8;

        if (!hasAlpha && _bitsPerPixel == _bitsPerComponent * components) {
            for (size_t i = 0; i < _height && (size_t)i * _bytesPerRow + rowLength <= available; i++)
                [samples appendBytes:bytes + i * _bytesPerRow length:rowLength];
        } else if (_bitsPerPixel == 24 || _bitsPerPixel == 32) {
            int bytesPerPixel = _bitsPerPixel / 8;
            uint8_t rgb[3];

            O2Float identity[6] = { 0, 1, 0, 1, 0, 1 };

            [dictionary setNameForKey:"ColorSpace" value:"DeviceRGB"];
            [dictionary setIntegerForKey:"BitsPerComponent" value:8];
            if (_decode != NULL)
                [dictionary setObjectForKey:"Decode" value:[O2PDFArray pdfArrayWithNumbers:identity count:6]];
            for (size_t i = 0; i < _height && (size_t)i * _bytesPerRow + rowLength <= available; i++) {
                const uint8_t *linePtr = bytes + i * _bytesPerRow;

                for (size_t j = 0; j < _width; j++, linePtr += bytesPerPixel) {
                    const uint8_t *pixelPtr = linePtr;

                    if (bytesPerPixel == 4 && ((alphaFirst && bigEndian) || (alphaLast && littleEndian)))
                        ++pixelPtr; // Skip the alpha, which three bytes have no room for
                    if (bigEndian) {
                        rgb[0] = pixelPtr[0]; rgb[1] = pixelPtr[1]; rgb[2] = pixelPtr[2];
                    } else {
                        rgb[2] = pixelPtr[0]; rgb[1] = pixelPtr[1]; rgb[0] = pixelPtr[2];
                    }
                    [samples appendBytes:rgb length:3];
                }
            }
        }
#if ZLIB_PRESENT
        uLongf length = compressBound([samples length]);
        NSMutableData *compressed = [NSMutableData dataWithLength:length];

        if (compress2([compressed mutableBytes], &length, [samples bytes], [samples length], 9) == Z_OK) {
            [dictionary setNameForKey:"Filter" value:"FlateDecode"];
            [[result mutableData] appendBytes:[compressed bytes] length:length];
        } else
            [[result mutableData] appendData:samples];
#else
        [[result mutableData] appendData:samples];
#endif
    }
	return [context encodeIndirectPDFObject:result];
}



/* Minkar: a soft mask is a grayscale image that masks another (ISO
   32000-1, 11.6.5.3); its own SMask has no meaning there and is not read.
   An SMask naming its own image, or a chain of them, recursed without end
   and ran out of stack. */
static O2Image *O2ImageCreateWithPDFStream(O2PDFStream *stream,BOOL readSoftMask);

+(O2Image *)imageWithPDFObject:(O2PDFObject *)object {
   return O2ImageCreateWithPDFStream((O2PDFStream *)object,YES);
}

static O2Image *O2ImageCreateWithPDFStream(O2PDFStream *stream,BOOL readSoftMask) {
   O2PDFDictionary *dictionary=[stream dictionary];
   O2PDFInteger width;
   O2PDFInteger height;
   O2PDFObject *colorSpaceObject=NULL;
   O2PDFInteger bitsPerComponent;
   const char  *intent;
   O2PDFBoolean isImageMask=NO;
   O2PDFObject *imageMaskObject=NULL;
   O2ColorSpaceRef colorSpace=NULL;
    int               componentsPerPixel;
   O2PDFArray     *decodeArray;
   O2Float          *decode=NULL;
   BOOL              interpolate;
   O2PDFStream *softMaskStream=nil;
   O2Image *softMask=NULL;
    
   if(![dictionary getIntegerForKey:"Width" value:&width]){
    O2PDFError(__FILE__,__LINE__,@"Image has no Width");
    return NULL;
   }
   if(![dictionary getIntegerForKey:"Height" value:&height]){
    O2PDFError(__FILE__,__LINE__,@"Image has no Height");
    return NULL;
   }
    
   if(![dictionary getIntegerForKey:"BitsPerComponent" value:&bitsPerComponent]){
    O2PDFError(__FILE__,__LINE__,@"Image has no BitsPerComponent");
    return NULL;
   }
          
   /* Before anything is allocated: what a PDF image can have (8.9.5.1). */
   if(width<1 || height<1 || (bitsPerComponent!=1 && bitsPerComponent!=2 && bitsPerComponent!=4 && bitsPerComponent!=8 && bitsPerComponent!=16)){
    O2PDFError(__FILE__,__LINE__,@"Invalid image, %d x %d of %d bits",width,height,bitsPerComponent);
    return NULL;
   }

   if(![dictionary getNameForKey:"Intent" value:&intent])
    intent=NULL;
     
   [dictionary getBooleanForKey:"ImageMask" value:&isImageMask];
    
   if(isImageMask)
    O2PDFFix(__FILE__,__LINE__,@"ImageMask present");
    
   if([dictionary getObjectForKey:"Mask" value:&imageMaskObject]){
    O2PDFFix(__FILE__,__LINE__,@"Mask present");
   }

   if([dictionary getObjectForKey:"ColorSpace" value:&colorSpaceObject]){
    if((colorSpace=[O2ColorSpace createColorSpaceFromPDFObject:colorSpaceObject])==NULL){
     O2PDFError(__FILE__,__LINE__,@"Unable to create ColorSpace %@",colorSpaceObject);
     return NULL;
    }
   }
   
   if(!isImageMask && colorSpace==NULL){
    O2PDFError(__FILE__,__LINE__,@"Image has no ColorSpace %@",dictionary);
    return NULL;
   }
  
   if(colorSpace==NULL)
    componentsPerPixel=1;
   else
    componentsPerPixel=O2ColorSpaceGetNumberOfComponents(colorSpace);

   if(![dictionary getArrayForKey:"Decode" value:&decodeArray])
    decode=NULL;
   else {
    unsigned count;
     
    if(![decodeArray getNumbers:&decode count:&count]){
     O2PDFError(__FILE__,__LINE__,@"Unable to read decode array %@",decodeArray);
     return NULL;
    }
    
    if(count!=componentsPerPixel*2){
     O2PDFError(__FILE__,__LINE__,@"Invalid decode array, count=%d, should be %d",count,componentsPerPixel*2);
      return NULL;
     }
    }
    
   if(![dictionary getBooleanForKey:"Interpolate" value:&interpolate])
    interpolate=NO;
    
   if(readSoftMask && [dictionary getStreamForKey:"SMask" value:&softMaskStream]){
    softMask=O2ImageCreateWithPDFStream(softMaskStream,NO);
   }
    
    int               bitsPerPixel=componentsPerPixel*bitsPerComponent;
    size_t            rowLength=((size_t)width*bitsPerPixel+7)/8;

   /* At most 2^28 pixels and 256 MiB of samples, as a stream decodes to at
      most (O2zlib.m): an image with less data than its size was given a
      block of its size, 65535 x 65535 in RGB being 12 GiB. A mask has one
      bit a pixel (ISO 32000-1, 8.9.6.2). */
   if(rowLength>(size_t)256*1024*1024/height || (int64_t)width*height>(1<<28) || (isImageMask && bitsPerComponent!=1)){
    O2PDFError(__FILE__,__LINE__,@"Image too large, %d x %d of %d bits a pixel",width,height,bitsPerPixel);
    if(decode!=NULL)
     NSZoneFree(NULL,decode);
    [softMask release];
    O2ColorSpaceRelease(colorSpace);
    return NULL;
   }

    int               bytesPerRow=(int)rowLength;
    NSData           *data=[stream data];
    O2DataProvider * provider;
    O2Image *image=NULL;
       
//     NSLog(@"width=%d,height=%d,bpc=%d,bpp=%d,bpr=%d,cpp=%d",width,height,bitsPerComponent,bitsPerPixel,bytesPerRow,componentsPerPixel);
     
    if(height*bytesPerRow!=[data length]){
    O2PDFError(__FILE__,__LINE__,@"Invalid data length=%d,should be %d=%d",[data length],height*bytesPerRow,[data length]-height*bytesPerRow);
   }
   
   if(height*bytesPerRow>[data length]){
    // provide some gray data
     NSMutableData *mutable=[NSMutableData dataWithLength:height*bytesPerRow];
     char *mbytes=[mutable mutableBytes];
      int i;
      for(i=0;i<height*bytesPerRow;i++)
     mbytes[i]=i;
       
     data=mutable;
    }
        
    provider=O2DataProviderCreateWithCFData((CFDataRef)data);
    if(isImageMask){      
     image=[[O2Image alloc] initMaskWithWidth:width height:height bitsPerComponent:bitsPerComponent bitsPerPixel:bitsPerPixel bytesPerRow:bytesPerRow provider:provider decode:decode interpolate:interpolate];
    }
    else {
        image=[[O2Image alloc] initWithWidth:width height:height bitsPerComponent:bitsPerComponent bitsPerPixel:bitsPerPixel bytesPerRow:bytesPerRow colorSpace:colorSpace bitmapInfo:0 decoder:NULL provider:provider decode:decode interpolate:interpolate renderingIntent:O2ImageRenderingIntentWithName(intent)];

     if(softMask!=NULL)
     [image setMask:softMask];
    }

   if(decode!=NULL)
    NSZoneFree(NULL,decode);
    
   O2DataProviderRelease(provider);
   O2ColorSpaceRelease(colorSpace);
   
	return image;
   }

@end

