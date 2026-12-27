#import <CoreImage/CIContext.h>
#import <CoreImage/CIImage.h>
#import <CoreImage/CIFilter.h>
#import <CoreImage/CIColor.h>
#import <CoreImage/CIVector.h>
#import <Foundation/NSRaise.h>
#import <Foundation/NSNumber.h>

#import "CIImagePrivate.h"
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <minkar/stub.h>

@interface CIContext ()
-(CGImageRef)_createPixels:(CIImage *)image rect:(CGRect)rect;
-(CGContextRef)_createBitmap:(CIImage *)image rect:(CGRect)rect;
-(void)_drawRecipe:(_CIImageRecipe *)recipe bitmap:(CGContextRef)bitmap rect:(CGRect)rect;
@end

@implementation CIContext

-initWithCGContext:(CGContextRef)cgContext options:(NSDictionary *)options {
   _cgContext=CGContextRetain(cgContext);
   return self;
}

-(void)dealloc {
   CGContextRelease(_cgContext);
   [super dealloc];
}

+(CIContext *)contextWithCGContext:(CGContextRef)cgContext options:(NSDictionary *)options {
   return [[[self alloc] initWithCGContext:cgContext options:options] autorelease];
}

/* Minkar: a context with no CGContext to draw into: it makes pixels, and
   drawing (into the OpenGL context, or with the Metal device) is the
   noisy stub in drawImage:inRect:fromRect:. */
+(CIContext *)contextWithCGLContext:(CGLContextObj)cglContext pixelFormat:(CGLPixelFormatObj)pixelFormat colorSpace:(CGColorSpaceRef)colorSpace options:(NSDictionary *)options {
   return [[[self alloc] initWithCGContext:NULL options:options] autorelease];
}

+(CIContext *)contextWithMTLDevice:(id<MTLDevice>)device {
   return [self contextWithMTLDevice:device options:nil];
}

+(CIContext *)contextWithMTLDevice:(id<MTLDevice>)device options:(NSDictionary *)options {
   return [[[self alloc] initWithCGContext:NULL options:options] autorelease];
}

-(void)drawImage:(CIImage *)image atPoint:(CGPoint)atPoint fromRect:(CGRect)fromRect {
   CGRect inRect={{atPoint.x,atPoint.y},{fromRect.size.width,fromRect.size.height}};
   
   [self drawImage:image inRect:inRect fromRect:fromRect];
}

/* Minkar: an image is made into pixels (its own, or what its filter makes
   of its inputs) and drawn; image coordinates have their origin at the
   bottom left, as a context's. */
-(void)drawImage:(CIImage *)image inRect:(CGRect)inRect fromRect:(CGRect)fromRect {
   CGImageRef pixels;

   if(_cgContext==NULL){
    /* An OpenGL or Metal context: nothing to draw into. */
    MINKAR_STUB();
    return;
   }
   pixels=[self createCGImage:image fromRect:fromRect];
   if(pixels==NULL)
    return;
   CGContextDrawImage(_cgContext,inRect,pixels);
   CGImageRelease(pixels);
}

static CGContextRef createBitmap(size_t width,size_t height) {
   CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
   CGContextRef    bitmap=CGBitmapContextCreate(NULL,width,height,8,width*4,space,kCGImageAlphaPremultipliedLast);

   CGColorSpaceRelease(space);
   return bitmap;
}

typedef struct {
 CGFloat _C0[4];
 CGFloat _C1[4];
} CIGradientColors;

/* Core Image works in linear light: colors are mixed there and given back
   in sRGB, as on the reference. */
static CGFloat linearFromSRGB(CGFloat v) {
   return (v<=0.04045)?v/12.92:pow((v+0.055)/1.055,2.4);
}

static CGFloat sRGBFromLinear(CGFloat v) {
   if(v<=0)
    return 0;
   if(v>=1)
    return 1;
   return (v<=0.0031308)?v*12.92:1.055*pow(v,1/2.4)-0.055;
}

static void evaluate(void *info,const CGFloat *in,CGFloat *output) {
   CGFloat           x=in[0];
   CIGradientColors *colors=info;
   int               i;

   for(i=0;i<3;i++)
    output[i]=sRGBFromLinear(linearFromSRGB(colors->_C0[i])+x*(linearFromSRGB(colors->_C1[i])-linearFromSRGB(colors->_C0[i])));
   output[3]=colors->_C0[3]+x*(colors->_C1[3]-colors->_C0[3]);
}

static void colorComponents(CIColor *color,CGFloat *rgba) {
   rgba[0]=[color red];
   rgba[1]=[color green];
   rgba[2]=[color blue];
   rgba[3]=[color alpha];
}

/* The gradient over the rectangle, extended both ways. */
static void drawLinearGradient(CIFilter *filter,CGContextRef bitmap,CGRect rect) {
   CIVector           *start=[filter valueForKey:@"inputPoint0"];
   CIVector           *end=[filter valueForKey:@"inputPoint1"];
   CGFloat             domain[2]={0,1};
   CGFloat             range[8]={0,1,0,1,0,1,0,1};
   CGFunctionCallbacks callbacks={0,evaluate,NULL};
   CIGradientColors    colors;

   colorComponents([filter valueForKey:@"inputColor0"],colors._C0);
   colorComponents([filter valueForKey:@"inputColor1"],colors._C1);

   CGFunctionRef   function=CGFunctionCreate(&colors,1,domain,4,range,&callbacks);
   CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
   CGShadingRef    shading=CGShadingCreateAxial(space,CGPointMake([start X],[start Y]),CGPointMake([end X],[end Y]),function,YES,YES);

   CGContextTranslateCTM(bitmap,-rect.origin.x,-rect.origin.y);
   CGContextDrawShading(bitmap,shading);
   CGShadingRelease(shading);
   CGColorSpaceRelease(space);
   CGFunctionRelease(function);
}

/* One pass of a box blur along rows (or columns) of linear-light values:
   each pixel the mean of the 2r+1 around it, those outside the image
   clear. */
static void boxBlurPass(const float *src,float *dst,size_t width,size_t height,int radius,BOOL vertical) {
   size_t lines=vertical?width:height,length=vertical?height:width;
   size_t step=vertical?width*4:4,lineStep=vertical?4:width*4;
   int    window=2*radius+1;

   for(size_t line=0;line<lines;line++){
    const float *in=src+line*lineStep;
    float       *out=dst+line*lineStep;
    float        sum[4]={0,0,0,0};

    for(int i=-radius;i<=radius;i++)
     if(i>=0 && (size_t)i<length)
      for(int c=0;c<4;c++)
       sum[c]+=in[i*step+c];
    for(size_t i=0;i<length;i++){
     for(int c=0;c<4;c++)
      out[i*step+c]=sum[c]/window;
     long leaving=(long)i-radius,entering=(long)i+radius+1;

     if(leaving>=0)
      for(int c=0;c<4;c++)
       sum[c]-=in[leaving*step+c];
     if(entering<(long)length)
      for(int c=0;c<4;c++)
       sum[c]+=in[entering*step+c];
    }
   }
}

/* Minkar: the images CIImage's own operations make (see CIImagePrivate.h).
   rect is in the image's coordinates, which have their origin at the
   bottom left as the bitmap's. */

/* A component of a premultiplied pixel in linear light, still
   premultiplied. */
static float premultipliedLinear(uint8_t value,uint8_t alpha) {
   double straight;

   if(alpha==0)
    return 0;
   straight=fmin((double)value/alpha,1);
   return (float)(linearFromSRGB(straight)*(alpha/255.0));
}

/* The pixel buffer's pixels as an image, the top row first. */
static CGImageRef createImageOfPixelBuffer(CVPixelBufferRef buffer) {
   size_t       width=CVPixelBufferGetWidth(buffer),height=CVPixelBufferGetHeight(buffer);
   int          offsets[4];
   CGContextRef bitmap;
   CGImageRef   result;

   if(width==0 || height==0 || !CIPixelBufferChannelOffsets(CVPixelBufferGetPixelFormatType(buffer),offsets))
    return NULL;
   if((bitmap=createBitmap(width,height))==NULL)
    return NULL;
   if(CVPixelBufferLockBaseAddress(buffer,kCVPixelBufferLock_ReadOnly)==kCVReturnSuccess){
    const uint8_t *source=CVPixelBufferGetBaseAddress(buffer);
    size_t         sourceRow=CVPixelBufferGetBytesPerRow(buffer);
    uint8_t       *pixels=CGBitmapContextGetData(bitmap);
    size_t         row=CGBitmapContextGetBytesPerRow(bitmap);

    if(source!=NULL && pixels!=NULL)
     for(size_t y=0;y<height;y++)
      for(size_t x=0;x<width;x++){
       const uint8_t *in=source+y*sourceRow+x*4;
       uint8_t       *out=pixels+y*row+x*4;

       for(int c=0;c<4;c++)
        out[c]=in[offsets[c]];
      }
    CVPixelBufferUnlockBaseAddress(buffer,kCVPixelBufferLock_ReadOnly);
   }
   result=CGBitmapContextCreateImage(bitmap);
   CGContextRelease(bitmap);
   return result;
}

/* The input, moved: the part of the input that lands in rect (and a pixel
   more, for the sampling at its edges) is drawn through the transform. */
-(void)_drawTransform:(_CIImageRecipe *)recipe bitmap:(CGContextRef)bitmap rect:(CGRect)rect {
   CGAffineTransform t=recipe->_transform;
   CGRect            input=[recipe->_input extent],source;
   CGImageRef        pixels;

   if(fabs(t.a*t.d-t.b*t.c)<1e-12)
    return;
   source=CGRectInset(CGRectApplyAffineTransform(rect,CGAffineTransformInvert(t)),-1,-1);
   if(!CGRectIsInfinite(input))
    source=CGRectIntersection(source,input);
   if(CGRectIsNull(source) || CGRectIsEmpty(source))
    return;
   source=CGRectIntegral(source);
   if((pixels=[self _createPixels:recipe->_input rect:source])==NULL)
    return;
   CGContextSaveGState(bitmap);
   CGContextTranslateCTM(bitmap,-rect.origin.x,-rect.origin.y);
   CGContextConcatCTM(bitmap,t);
   CGContextDrawImage(bitmap,source,pixels);
   CGContextRestoreGState(bitmap);
   CGImageRelease(pixels);
}

/* The input inside the crop rectangle; clear outside it. */
-(void)_drawCrop:(_CIImageRecipe *)recipe bitmap:(CGContextRef)bitmap rect:(CGRect)rect {
   CGRect     crop=CGRectIsInfinite(recipe->_rect)?rect:CGRectIntersection(rect,CGRectStandardize(recipe->_rect));
   CGRect     source;
   CGImageRef pixels;

   if(CGRectIsNull(crop) || CGRectIsEmpty(crop))
    return;
   source=CGRectIntegral(crop);
   if((pixels=[self _createPixels:recipe->_input rect:source])==NULL)
    return;
   CGContextSaveGState(bitmap);
   CGContextTranslateCTM(bitmap,-rect.origin.x,-rect.origin.y);
   CGContextClipToRect(bitmap,crop);
   CGContextDrawImage(bitmap,source,pixels);
   CGContextRestoreGState(bitmap);
   CGImageRelease(pixels);
}

/* Each pixel the input's nearest pixel: those of its edges go on without
   end. */
-(void)_drawClamp:(_CIImageRecipe *)recipe bitmap:(CGContextRef)bitmap rect:(CGRect)rect {
   CGRect       input=[recipe->_input extent],source;
   size_t       width=(size_t)ceil(rect.size.width),height=(size_t)ceil(rect.size.height);
   CGContextRef inside;

   if(CGRectIsEmpty(input))
    return;
   if(CGRectIsInfinite(input)){
    CGImageRef pixels=[self _createPixels:recipe->_input rect:rect];

    if(pixels!=NULL){
     CGContextDrawImage(bitmap,CGRectMake(0,0,width,height),pixels);
     CGImageRelease(pixels);
    }
    return;
   }
   input=CGRectIntegral(input);

   /* Only the part of the input the clamped pixels read. */
   CGFloat x0=floor(rect.origin.x),x1=ceil(CGRectGetMaxX(rect));
   CGFloat y0=floor(rect.origin.y),y1=ceil(CGRectGetMaxY(rect));

   x0=fmin(fmax(x0,CGRectGetMinX(input)),CGRectGetMaxX(input)-1);
   x1=fmax(fmin(x1,CGRectGetMaxX(input)),x0+1);
   y0=fmin(fmax(y0,CGRectGetMinY(input)),CGRectGetMaxY(input)-1);
   y1=fmax(fmin(y1,CGRectGetMaxY(input)),y0+1);
   source=CGRectMake(x0,y0,x1-x0,y1-y0);

   if((inside=[self _createBitmap:recipe->_input rect:source])==NULL)
    return;

   const uint8_t *in=CGBitmapContextGetData(inside);
   uint8_t       *out=CGBitmapContextGetData(bitmap);
   size_t         inRow=CGBitmapContextGetBytesPerRow(inside),outRow=CGBitmapContextGetBytesPerRow(bitmap);
   long           sourceWidth=(long)source.size.width,sourceHeight=(long)source.size.height;

   if(in!=NULL && out!=NULL)
    for(size_t j=0;j<height;j++){
     /* Rows are kept top first; y grows upwards. */
     long yi=(long)floor(rect.origin.y+(height-1-j)+0.5)-(long)y0;

     yi=yi<0?0:(yi>=sourceHeight?sourceHeight-1:yi);
     for(size_t i=0;i<width;i++){
      long xi=(long)floor(rect.origin.x+i+0.5)-(long)x0;

      xi=xi<0?0:(xi>=sourceWidth?sourceWidth-1:xi);
      memcpy(out+j*outRow+i*4,in+(sourceHeight-1-yi)*inRow+xi*4,4);
     }
    }
   CGContextRelease(inside);
}

/* The input over the background, mixed in linear light as Core Image
   does. */
-(void)_drawSourceOver:(_CIImageRecipe *)recipe bitmap:(CGContextRef)bitmap rect:(CGRect)rect {
   size_t       width=(size_t)ceil(rect.size.width),height=(size_t)ceil(rect.size.height);
   CGContextRef over=[self _createBitmap:recipe->_input rect:rect];
   CGContextRef under=[self _createBitmap:recipe->_background rect:rect];
   uint8_t     *out=CGBitmapContextGetData(bitmap);
   size_t       outRow=CGBitmapContextGetBytesPerRow(bitmap);

   if(over!=NULL && under!=NULL && out!=NULL){
    const uint8_t *fg=CGBitmapContextGetData(over),*bg=CGBitmapContextGetData(under);
    size_t         fgRow=CGBitmapContextGetBytesPerRow(over),bgRow=CGBitmapContextGetBytesPerRow(under);

    for(size_t j=0;j<height;j++)
     for(size_t i=0;i<width;i++){
      const uint8_t *f=fg+j*fgRow+i*4,*b=bg+j*bgRow+i*4;
      uint8_t       *o=out+j*outRow+i*4;
      double         fa=f[3]/255.0,ba=b[3]/255.0,alpha=fa+ba*(1-fa);

      if(f[3]==255){
       memcpy(o,f,4);
       continue;
      }
      if(f[3]==0 && f[0]==0 && f[1]==0 && f[2]==0){
       memcpy(o,b,4);
       continue;
      }
      for(int c=0;c<3;c++){
       double value=premultipliedLinear(f[c],f[3])+premultipliedLinear(b[c],b[3])*(1-fa);

       o[c]=(alpha>0)?(uint8_t)lround(sRGBFromLinear(value/alpha)*alpha*255):0;
      }
      o[3]=(uint8_t)lround(fmin(alpha,1)*255);
     }
   }
   else if(over!=NULL && out!=NULL){
    CGImageRef pixels=CGBitmapContextCreateImage(over);

    CGContextDrawImage(bitmap,CGRectMake(0,0,width,height),pixels);
    CGImageRelease(pixels);
   }
   else if(under!=NULL && out!=NULL){
    CGImageRef pixels=CGBitmapContextCreateImage(under);

    CGContextDrawImage(bitmap,CGRectMake(0,0,width,height),pixels);
    CGImageRelease(pixels);
   }
   if(over!=NULL)
    CGContextRelease(over);
   if(under!=NULL)
    CGContextRelease(under);
}

-(void)_drawRecipe:(_CIImageRecipe *)recipe bitmap:(CGContextRef)bitmap rect:(CGRect)rect {
   switch(recipe->_kind){

    case CIImageRecipeTransform:
     [self _drawTransform:recipe bitmap:bitmap rect:rect];
     break;

    case CIImageRecipeCrop:
     [self _drawCrop:recipe bitmap:bitmap rect:rect];
     break;

    case CIImageRecipeClamp:
     [self _drawClamp:recipe bitmap:bitmap rect:rect];
     break;

    case CIImageRecipeSourceOver:
     [self _drawSourceOver:recipe bitmap:bitmap rect:rect];
     break;

    case CIImageRecipeKernel:
     CIKernelDrawRecipe(self,recipe,bitmap,rect);
     break;

    case CIImageRecipeColor:{
      CIColor   *color=recipe->_color;
      CGColorRef fill=CGColorCreate([color colorSpace],[color components]);

      if(fill!=NULL){
       CGContextSetFillColorWithColor(bitmap,fill);
       CGContextFillRect(bitmap,CGRectMake(0,0,CGBitmapContextGetWidth(bitmap),CGBitmapContextGetHeight(bitmap)));
       CGColorRelease(fill);
      }
     }
     break;

    case CIImageRecipePixelBuffer:{
      CGImageRef pixels=createImageOfPixelBuffer(recipe->_pixelBuffer);

      if(pixels!=NULL){
       CGContextDrawImage(bitmap,CGRectMake(-rect.origin.x,-rect.origin.y,CGImageGetWidth(pixels),CGImageGetHeight(pixels)),pixels);
       CGImageRelease(pixels);
      }
     }
     break;
   }
}

-(CGImageRef)_createPixels:(CIImage *)image rect:(CGRect)rect {
   CGContextRef bitmap=[self _createBitmap:image rect:rect];
   CGImageRef   result;

   if(bitmap==NULL)
    return NULL;
   result=CGBitmapContextCreateImage(bitmap);
   CGContextRelease(bitmap);
   return result;
}

/* The image's pixels over the rectangle, in a bitmap of its own (RGBA,
   premultiplied, eight bits a channel, the top row first). */
-(CGContextRef)_createBitmap:(CIImage *)image rect:(CGRect)rect {
   size_t          width=(size_t)ceil(rect.size.width),height=(size_t)ceil(rect.size.height);
   CIFilter       *filter=[image filter];
   NSString       *name=[filter name];
   _CIImageRecipe *recipe=[image _recipe];
   CGContextRef    bitmap;

   if(width==0 || height==0)
    return NULL;
   if((bitmap=createBitmap(width,height))==NULL)
    return NULL;

   if(recipe!=nil)
    [self _drawRecipe:recipe bitmap:bitmap rect:rect];
   else if(filter==nil){
    CGImageRef own=[image CGImage];

    if(own!=NULL)
     CGContextDrawImage(bitmap,CGRectMake(-rect.origin.x,-rect.origin.y,CGImageGetWidth(own),CGImageGetHeight(own)),own);
   }
   else if([name isEqualToString:@"CILinearGradient"])
    drawLinearGradient(filter,bitmap,rect);
   else if([name isEqualToString:@"CIBoxBlur"]){
    int        radius=CIBoxBlurHalfWidth([[filter valueForKey:@"inputRadius"] doubleValue]);
    CGImageRef input=[self _createPixels:[filter valueForKey:@"inputImage"] rect:rect];

    if(input!=NULL){
     CGContextDrawImage(bitmap,CGRectMake(0,0,width,height),input);
     CGImageRelease(input);
     if(radius>0){
      uint8_t *pixels=CGBitmapContextGetData(bitmap);
      size_t   count=width*height*4;
      float   *values=malloc(count*sizeof(float)),*buffer=malloc(count*sizeof(float));
      float    toLinear[256];

      for(int v=0;v<256;v++)
       toLinear[v]=(float)linearFromSRGB(v/255.0);
      for(size_t i=0;i<count;i++)
       values[i]=((i&3)==3)?pixels[i]/255.0f:toLinear[pixels[i]];
      boxBlurPass(values,buffer,width,height,radius,NO);
      boxBlurPass(buffer,values,width,height,radius,YES);
      for(size_t i=0;i<count;i++){
       CGFloat v=((i&3)==3)?values[i]:sRGBFromLinear(values[i]);

       pixels[i]=(uint8_t)lround(fmin(fmax(v,0),1)*255);
      }
      free(values);
      free(buffer);
     }
    }
   }

   return bitmap;
}

-(CGImageRef)createCGImage:(CIImage *)image fromRect:(CGRect)fromRect {
   if(image==nil || CGRectIsEmpty(fromRect) || CGRectIsInfinite(fromRect))
    return NULL;
   return [self _createPixels:image rect:fromRect];
}

/* Minkar: the image's rectangle from the origin, the buffer's size, every
   pixel of the buffer written (clear where the image has nothing). */
-(void)render:(CIImage *)image toCVPixelBuffer:(CVPixelBufferRef)buffer {
   int          offsets[4];
   size_t       width,height;
   CGContextRef bitmap;

   if(image==nil || buffer==NULL)
    return;
   if(CVPixelBufferIsPlanar(buffer) || !CIPixelBufferChannelOffsets(CVPixelBufferGetPixelFormatType(buffer),offsets)){
    NSLog(@"-[CIContext render:toCVPixelBuffer:]: pixel format 0x%08x is not written by Minkar yet (only 32ARGB, 32BGRA, 32ABGR and 32RGBA)",(unsigned)CVPixelBufferGetPixelFormatType(buffer));
    return;
   }
   width=CVPixelBufferGetWidth(buffer);
   height=CVPixelBufferGetHeight(buffer);
   if((bitmap=[self _createBitmap:image rect:CGRectMake(0,0,width,height)])==NULL)
    return;
   if(CVPixelBufferLockBaseAddress(buffer,0)==kCVReturnSuccess){
    uint8_t       *destination=CVPixelBufferGetBaseAddress(buffer);
    size_t         destinationRow=CVPixelBufferGetBytesPerRow(buffer);
    const uint8_t *pixels=CGBitmapContextGetData(bitmap);
    size_t         row=CGBitmapContextGetBytesPerRow(bitmap);

    if(destination!=NULL && pixels!=NULL)
     for(size_t y=0;y<height;y++)
      for(size_t x=0;x<width;x++){
       const uint8_t *in=pixels+y*row+x*4;
       uint8_t       *out=destination+y*destinationRow+x*4;

       for(int c=0;c<4;c++)
        out[offsets[c]]=in[c];
      }
    CVPixelBufferUnlockBaseAddress(buffer,0);
   }
   CGContextRelease(bitmap);
}

@end
