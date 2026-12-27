#import <CoreImage/CIImage.h>
#import <CoreImage/CIFilter.h>
#import <CoreImage/CIColor.h>
#import "CIImagePrivate.h"
#import <Foundation/NSRaise.h>
#import <Foundation/NSString.h>
#import <objc/runtime.h>
#include <math.h>
#include <minkar/stub.h>

CIImage *CIImageWithFilter(CIFilter *filter) {
   CIImage *image=[[[CIImage alloc] initWithCGImage:NULL] autorelease];

   [image setFilter:filter];
   return image;
}

/* Minkar: the images CIImage's own operations make, and those read from a
   pixel buffer (see CIImagePrivate.h). */
@implementation _CIImageRecipe

-(void)dealloc {
   [_input release];
   [_background release];
   [_kernel release];
   [_arguments release];
   [_roiCallback release];
   [_color release];
   if(_pixelBuffer!=NULL)
    CVPixelBufferRelease(_pixelBuffer);
   [super dealloc];
}

@end

static char recipeKey;

static CIImage *imageWithRecipe(_CIImageRecipe *recipe) {
   CIImage *image=[[[CIImage alloc] initWithCGImage:NULL] autorelease];

   objc_setAssociatedObject(image,&recipeKey,recipe,OBJC_ASSOCIATION_RETAIN);
   return image;
}

static _CIImageRecipe *newRecipe(CIImageRecipeKind kind,CIImage *input) {
   _CIImageRecipe *recipe=[[_CIImageRecipe alloc] init];

   recipe->_kind=kind;
   recipe->_input=[input retain];
   recipe->_transform=CGAffineTransformIdentity;
   recipe->_rect=CGRectNull;
   return recipe;
}

CIImage *CIImageWithKernel(id kernel,NSArray *arguments,CGRect extent,id roiCallback) {
   _CIImageRecipe *recipe=newRecipe(CIImageRecipeKernel,nil);
   CIImage        *image;

   recipe->_kernel=[kernel retain];
   recipe->_arguments=[arguments copy];
   recipe->_roiCallback=[roiCallback copy];
   recipe->_rect=extent;
   image=imageWithRecipe(recipe);
   [recipe release];
   return image;
}

/* An image with nothing in it has an empty extent, as emptyImage's. */
static CGRect recipeExtent(_CIImageRecipe *recipe) {
   switch(recipe->_kind){

    case CIImageRecipeTransform:{
      CGRect input=[recipe->_input extent];

      if(CGRectIsInfinite(input))
       return CGRectInfinite;
      if(CGRectIsEmpty(input))
       return CGRectZero;
      return CGRectApplyAffineTransform(input,recipe->_transform);
     }

    case CIImageRecipeCrop:{
      CGRect input=[recipe->_input extent],rect=CGRectStandardize(recipe->_rect),result;

      if(CGRectIsInfinite(input))
       result=rect;
      else if(CGRectIsInfinite(recipe->_rect))
       result=input;
      else
       result=CGRectIntersection(input,rect);
      return (CGRectIsNull(result) || CGRectIsEmpty(result))?CGRectZero:result;
     }

    case CIImageRecipeClamp:
     return CGRectIsEmpty([recipe->_input extent])?CGRectZero:CGRectInfinite;

    case CIImageRecipeSourceOver:{
      CGRect over=[recipe->_input extent],under=[recipe->_background extent];

      if(CGRectIsInfinite(over) || CGRectIsInfinite(under))
       return CGRectInfinite;
      if(CGRectIsEmpty(over))
       return CGRectIsEmpty(under)?CGRectZero:under;
      if(CGRectIsEmpty(under))
       return over;
      return CGRectUnion(over,under);
     }

    case CIImageRecipePixelBuffer:
     return CGRectMake(0,0,CVPixelBufferGetWidth(recipe->_pixelBuffer),CVPixelBufferGetHeight(recipe->_pixelBuffer));

    case CIImageRecipeColor:
     return CGRectInfinite;

    case CIImageRecipeKernel:
     return CGRectIsInfinite(recipe->_rect)?CGRectInfinite:
      ((CGRectIsNull(recipe->_rect) || CGRectIsEmpty(recipe->_rect))?CGRectZero:CGRectStandardize(recipe->_rect));
   }
   return CGRectZero;
}

@implementation CIImage

+(CIImage *)emptyImage {
   return [[[self alloc] initWithCGImage:NULL] autorelease];
}

/* Minkar: as the documentation says, an image of one color, as far as
   the plane goes (its extent is infinite). */
+(CIImage *)imageWithColor:(CIColor *)color {
   _CIImageRecipe *recipe;
   CIImage        *image;

   if(color==nil)
    return [self emptyImage];
   recipe=newRecipe(CIImageRecipeColor,nil);
   recipe->_color=[color retain];
   image=imageWithRecipe(recipe);
   [recipe release];
   return image;
}

-initWithColor:(CIColor *)color {
   [self release];
   return [[CIImage imageWithColor:color] retain];
}

+(CIImage *)imageWithCGImage:(CGImageRef)cgImage {
   return [[[self alloc] initWithCGImage:cgImage] autorelease];
}

-initWithCGImage:(CGImageRef)cgImage {
   _cgImage=CGImageRetain(cgImage);
   _filter=nil;
   return self;
}

-(void)dealloc {
   CGImageRelease(_cgImage);
   [_filter release];
   [super dealloc];
}

/* Minkar: a filter's output covers what it draws: a gradient the whole
   plane, a blur its input and as far again as its radius. */
-(CGRect)extent {
   CGRect          result;
   _CIImageRecipe *recipe=[self _recipe];

   if(recipe!=nil)
    return recipeExtent(recipe);
   if(_filter!=nil){
    NSString *name=[_filter name];

    if([name isEqualToString:@"CILinearGradient"])
     return CGRectInfinite;
    if([name isEqualToString:@"CIBoxBlur"]){
     CIImage *input=[_filter valueForKey:@"inputImage"];
     CGFloat  radius=CIBoxBlurHalfWidth([[_filter valueForKey:@"inputRadius"] doubleValue]);

     return CGRectInset([input extent],-radius,-radius);
    }
   }
   if(_cgImage==NULL)
    return CGRectZero;
   
   result.origin.x=0;
   result.origin.y=0;
   result.size.width=CGImageGetWidth(_cgImage);
   result.size.height=CGImageGetHeight(_cgImage);

   return result;
}

-(CGImageRef)CGImage {
   return _cgImage;
}

-(CIFilter *)filter {
   return _filter;
}

-(void)setFilter:(CIFilter *)filter {
   filter=[filter retain];
   [_filter release];
   _filter=filter;
}

-(_CIImageRecipe *)_recipe {
   return objc_getAssociatedObject(self,&recipeKey);
}

-initWithMTLTexture:(id<MTLTexture>)texture options:(NSDictionary *)options {
   MINKAR_STUB();
   [self release];
   return nil;
}

/* Minkar: the buffer is kept, and read when the image is drawn. */
-initWithCVPixelBuffer:(CVPixelBufferRef)pixelBuffer {
   int             offsets[4];
   _CIImageRecipe *recipe;

   if(pixelBuffer==NULL){
    [self release];
    return nil;
   }
   if(CVPixelBufferIsPlanar(pixelBuffer) || !CIPixelBufferChannelOffsets(CVPixelBufferGetPixelFormatType(pixelBuffer),offsets)){
    OSType format=CVPixelBufferGetPixelFormatType(pixelBuffer);

    NSLog(@"-[CIImage initWithCVPixelBuffer:]: pixel format 0x%08x is not read by Minkar yet (only 32ARGB, 32BGRA, 32ABGR and 32RGBA)",(unsigned)format);
    [self release];
    return nil;
   }
   if((self=[self initWithCGImage:NULL])==nil)
    return nil;
   recipe=newRecipe(CIImageRecipePixelBuffer,nil);
   recipe->_pixelBuffer=CVPixelBufferRetain(pixelBuffer);
   objc_setAssociatedObject(self,&recipeKey,recipe,OBJC_ASSOCIATION_RETAIN);
   [recipe release];
   return self;
}

-(CIImage *)imageByApplyingTransform:(CGAffineTransform)matrix {
   _CIImageRecipe *recipe;

   if(CGAffineTransformIsIdentity(matrix))
    return self;
   recipe=newRecipe(CIImageRecipeTransform,self);
   recipe->_transform=matrix;
   return imageWithRecipe([recipe autorelease]);
}

-(CIImage *)imageByCroppingToRect:(CGRect)rect {
   _CIImageRecipe *recipe=newRecipe(CIImageRecipeCrop,self);

   recipe->_rect=rect;
   return imageWithRecipe([recipe autorelease]);
}

-(CIImage *)imageByClampingToExtent {
   return imageWithRecipe([newRecipe(CIImageRecipeClamp,self) autorelease]);
}

-(CIImage *)imageByCompositingOverImage:(CIImage *)dest {
   _CIImageRecipe *recipe;

   if(dest==nil)
    return self;
   recipe=newRecipe(CIImageRecipeSourceOver,self);
   recipe->_background=[dest retain];
   return imageWithRecipe([recipe autorelease]);
}

@end
