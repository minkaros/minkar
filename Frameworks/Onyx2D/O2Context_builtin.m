/*
 * Copyright (c) 2007 The Khronos Group Inc.
 * Modifications Copyright (c) 2026 The Minkar contributors
 *
 * Permission is hereby granted, free of charge, to any person obtaining a
 * copy of this software and /or associated documentation files
 * (the "Materials "), to deal in the Materials without restriction,
 * including without limitation the rights to use, copy, modify, merge,
 * publish, distribute, sublicense, and/or sell copies of the Materials,
 * and to permit persons to whom the Materials are furnished to do so,
 * subject to the following conditions: 
 *
 * The above copyright notice and this permission notice shall be included 
 * in all copies or substantial portions of the Materials. 
 *
 * THE MATERIALS ARE PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
 * EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
 * MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
 * IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
 * DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
 * OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE MATERIALS OR
 * THE USE OR OTHER DEALINGS IN THE MATERIALS.
 */
#include <sys/param.h>
#import <Onyx2D/O2Context_builtin.h>
#import <Onyx2D/O2MutablePath.h>
#import <Onyx2D/O2Image.h>
#import <Onyx2D/O2Color.h>
#import <Onyx2D/O2Surface.h>
#import <Onyx2D/O2Exceptions.h>
#import <Onyx2D/O2GraphicsState.h>
#import "VGPath.h"
#import <Onyx2D/O2Paint_image.h>
#import <Onyx2D/O2Paint_color.h>
#import <Onyx2D/O2ColorMatching.h>
#import <Onyx2D/O2Paint_axialGradient.h>
#import <Onyx2D/O2Paint_radialGradient.h>
#import <Onyx2D/O2Paint_pattern.h>
#import "O2ClipState.h"
#import "O2ClipPhase.h"
#import <Onyx2D/O2Shading.h>

#define MAX_SAMPLES     COVERAGE_MULTIPLIER

void O2DContextClipAndFillEdges(O2Context_builtin *self,int fillRuleMask);

@implementation O2Context_builtin

+(BOOL)canInitBitmap {
   return YES;
}

+(BOOL)canInitBackingWithContext:(O2Context *)context deviceDictionary:(NSDictionary *)deviceDictionary {
   NSString *name=[deviceDictionary objectForKey:@"CGContext"];

   if(name==nil)
    return YES;
    
   return [name isEqual:@"Onyx"];
}

-(void)reallocateForSurface {
   size_t width=O2ImageGetWidth(_surface);
   
   if(self->_winding!=NULL)
    free(self->_winding);
    // +1 is so we can modify the the next winding value without a bounds check
    self->_winding=calloc((width*MAX_SAMPLES)+1,sizeof(int));
   if(self->_increase!=NULL)
    free(self->_increase);
    self->_increase=malloc(width*sizeof(int));
    int i;
    for(i=0;i<width;i++)
     self->_increase[i]=INT_MAX;
}


-initWithSurface:(O2Surface *)surface flipped:(BOOL)flipped {
   [super initWithSurface:surface flipped:flipped];
        
   _clipContext=nil;
   
   O2PaintRef paint=[[O2Paint_color alloc] initWithGray:0 alpha:1 surfaceToPaintTransform:O2AffineTransformIdentity];

   O2ContextSetupPaintAndBlendMode(self,paint,kO2BlendModeNormal);

   O2PaintRelease(paint);
   
   _vpwidth=self->_vpheight=0;
   
   _edgeCount=0;
   _edgeCapacity=256;
   _edges=NSZoneMalloc(NULL,self->_edgeCapacity*sizeof(Edge *));
   _sortCache=NSZoneMalloc(NULL,(self->_edgeCapacity/2 + 1)*sizeof(Edge *));
   
   sampleSizeShift=0;
   numSamples=0;
   samplesWeight=0;
   samplesX=NSZoneMalloc(NULL,MAX_SAMPLES*sizeof(O2Float));

   O2RasterizerSetViewport(self,0,0,O2ImageGetWidth(_surface),O2ImageGetHeight(_surface));
   [self reallocateForSurface];
   return self;
}

-initWithSize:(O2Size)size context:(O2Context *)context {
   O2Surface *surface=[context createSurfaceWithWidth:size.width height:size.height];
   
   if(surface==nil){
    [self dealloc];
    return nil;
   }
   
   [self initWithSurface:surface flipped:NO];
   
   [surface release];
   
   return self;
}

-(void)dealloc {
   [_clipContext release];
   [_spareMask release];
   [_clipMaskPhases release];
   [_paint release];
   
   if(_edges!=NULL){
    int i;
    for(i=0;i<_edgeCount;i++)
     NSZoneFree(NULL,_edges[i]);

    NSZoneFree(NULL,_edges);
   }
   if(_sortCache!=NULL)
    NSZoneFree(NULL,_sortCache);

   if(_winding!=NULL) 
    free(_winding);
   if(_increase!=NULL)
    free(_increase);
   if(samplesX!=NULL)
    NSZoneFree(NULL,samplesX);
   
   [super dealloc];
}

-(O2Surface *)surface {
   return _surface;
}

-(void)setWidth:(size_t)width height:(size_t)height reallocateOnlyIfRequired:(BOOL)roir {
   [_surface setWidth:width height:height reallocateOnlyIfRequired:roir];
   [self reallocateForSurface];
   O2RasterizerSetViewport(self,0,0,O2ImageGetWidth(_surface),O2ImageGetHeight(_surface));
   O2AffineTransform flip={1,0,0,-1,0,O2ImageGetHeight(_surface)};
   O2GStateSetDeviceSpaceCTM(O2ContextCurrentGState(self),flip);
}

-(O2Surface *)createSurfaceWithWidth:(size_t)width height:(size_t)height {
  return [[[self surfaceClass] alloc] initWithBytes:NULL width:width height:height bitsPerComponent:O2ImageGetBitsPerComponent(_surface) bytesPerRow:0 colorSpace:O2ImageGetColorSpace(_surface) bitmapInfo:O2ImageGetBitmapInfo(_surface)];
}

-(O2Size)size {
   return O2SizeMake(O2ImageGetWidth(_surface),O2ImageGetHeight(_surface));
}

/* Where drawing goes: the innermost open transparency layer, or the
   context's own surface. Fills went there, but text and images copied
   whole did not: they were under what the layer then drew (a menu's items
   lost their text when drawn again). */
O2Surface *O2ContextBuiltinTargetSurface(O2Context_builtin *self) {
   return [self->_layerStack count]>0?O2LayerGetSurface([self->_layerStack lastObject]):self->_surface;
}

-(void)beginTransparencyLayerWithInfo:(NSDictionary *)unused {
   O2LayerRef layer=O2LayerCreateWithContext(self,[self size],unused);
   
   [self->_layerStack addObject:layer];
   O2LayerRelease(layer);
   O2ContextSaveGState(self);
	
	/**
	 * From Cocoa doc :
	 * graphics state parameters remain unchanged except for alpha (which is set to 1), shadow (which is turned off), blend mode (which is set to normal), 
	 * and other parameters that affect the final composite.
	 */
	O2GStateSetBlendMode(O2ContextCurrentGState(self), kO2BlendModeNormal);
	[O2ContextCurrentGState(self) setShadowOffset:O2SizeZero blur:0. color:nil];
	O2GStateSetAlpha(O2ContextCurrentGState(self), 1.);
}

-(void)endTransparencyLayer {
   O2LayerRef layer=O2LayerRetain([self->_layerStack lastObject]);
   
   O2ContextRestoreGState(self);
   [self->_layerStack removeLastObject];

   O2Size size=[self size];

   if (O2ContextCurrentGState(self)->_shadowKernel) {
    O2Surface *shadow=[self createSurfaceWithWidth:O2ImageGetWidth(_surface) height:O2ImageGetHeight(_surface)];
   
    O2SurfaceGaussianBlur(shadow,O2LayerGetSurface(layer),O2ContextCurrentGState(self)->_shadowKernel,O2ContextCurrentGState(self)->_shadowColor);
    O2ContextDrawImage(self,O2RectMake(O2ContextCurrentGState(self)->_shadowOffset.width,O2ContextCurrentGState(self)->_shadowOffset.height,size.width,size.height),shadow);
   }
   
   /* Minkar: the layer's pixels go back where they were drawn: it is
      composited with the context's base transform, not through the
      current one too (a
      view's translation put it off where it belonged, so what was drawn
      in it, a disabled toolbar item's icon, did not show). The clip
      stays. */
   O2ContextSaveGState(self);
   O2ContextConcatCTM(self,O2AffineTransformInvert(O2ContextGetCTM(self)));
   O2ContextDrawLayerInRect(self,O2RectMake(0,0,size.width,size.height),layer);
   O2ContextRestoreGState(self);
   O2LayerRelease(layer);
}

void O2ContextDeviceClipReset_builtin(O2Context_builtin *self){
   O2RasterizerSetViewport(self,0,0,O2ImageGetWidth(self->_surface),O2ImageGetHeight(self->_surface));
}

/* Within this of a whole pixel, an edge is taken as on it. */
#define kPixelSnap (1.0/64)

ONYX2D_STATIC O2Float O2SnapToPixel(O2Float v){
   O2Float r=round(v);

   return fabs(v-r)<kPixelSnap ? r : v;
}

ONYX2D_STATIC O2Rect O2RectSnappedToPixels(O2Rect rect){
   O2Float minX=O2SnapToPixel(O2RectGetMinX(rect)),minY=O2SnapToPixel(O2RectGetMinY(rect));
   O2Float maxX=O2SnapToPixel(O2RectGetMaxX(rect)),maxY=O2SnapToPixel(O2RectGetMaxY(rect));

   return O2RectMake(minX,minY,maxX-minX,maxY-minY);
}

ONYX2D_STATIC void O2ContextClipViewportToPath(O2Context_builtin *self,O2Path *path) {
   O2Rect viewport=O2RectMake(self->_vpx,self->_vpy,self->_vpwidth,self->_vpheight);
   O2Rect rect=O2PathGetBoundingBox(path);
    
   /* Edges a rounding error off whole pixels (a view's rect through a
      fractional magnification) are on them. */
   rect=O2RectSnappedToPixels(rect);
   rect=O2RectIntegral(rect);
    
   viewport=O2RectIntersection(viewport,rect);

   self->_vpx=viewport.origin.x;
   self->_vpy=viewport.origin.y;
   self->_vpwidth=viewport.size.width;
   self->_vpheight=viewport.size.height;
}

void O2ContextDeviceClipToNonZeroPath_builtin(O2Context_builtin *self,O2Path *path){
   O2ContextClipViewportToPath(self,path);
}

void O2ContextDeviceClipToEvenOddPath_builtin(O2Context_builtin *self,O2Path *path){
   O2ContextClipViewportToPath(self,path);
}

/* A path in surface coordinates drawn opaque into a new surface the size
 * of this one, through the mask before it: the coverage mask of a clip
 * (+1). Each path of a clip is drawn through the ones before it, so the
 * last mask is their intersection. */
/* A mask surface the size of this context's for a new clip: the one kept
 * from the clip before (only what the new clip's viewport covers is
 * cleared: nothing is drawn outside it), else a new one (zeroed). Making
 * and zeroing a mask the size of the window for each small rounded clip
 * (a scroller's knob) took most of a scrolled frame. (+1) */
ONYX2D_STATIC O2Context_builtin *O2ContextMaskForClip_builtin(O2Context_builtin *self,O2Context_builtin *previous){
   size_t             width=O2ImageGetWidth(self->_surface),height=O2ImageGetHeight(self->_surface);
   O2Context_builtin *mask=self->_spareMask;

   if(mask!=nil && O2ImageGetWidth(mask->_surface)==width && O2ImageGetHeight(mask->_surface)==height &&
      O2SurfaceGetPixelBytes(mask->_surface)!=NULL){
    uint8_t *pixels=O2SurfaceGetPixelBytes(mask->_surface);
    size_t   rowBytes=O2ImageGetBytesPerRow(mask->_surface);
    size_t   pixelBytes=O2ImageGetBitsPerPixel(mask->_surface)/8;
    int      x0=MAX(self->_vpx,0),x1=MIN(self->_vpx+self->_vpwidth,(int)width);
    int      y0=MAX(self->_vpy,0),y1=MIN(self->_vpy+self->_vpheight,(int)height);

    self->_spareMask=nil;
    for(int y=y0;y<y1 && x1>x0;y++)
     memset(pixels+(size_t)y*rowBytes+(size_t)x0*pixelBytes,0,(size_t)(x1-x0)*pixelBytes);
    O2RasterizerSetViewport(mask,0,0,(int)width,(int)height);
   }
   else {
    O2Surface *surface=[self createSurfaceWithWidth:width height:height];

    if(surface==nil)
     return nil;
    mask=[[O2Context_builtin alloc] initWithSurface:surface flipped:NO];
    [surface release];
   }
   [mask->_clipContext release];
   mask->_clipContext=[previous retain];
   return mask;
}

ONYX2D_STATIC O2Context_builtin *O2ContextCreateClipMask_builtin(O2Context_builtin *self,O2Path *path,BOOL evenOdd,O2Context_builtin *previous){
   O2Context_builtin *mask=O2ContextMaskForClip_builtin(self,previous);
   O2Paint           *paint;
   VGPath            *vgPath;

   if(mask==nil)
    return nil;

   paint=[[O2Paint_color alloc] initWithGray:1 alpha:1 surfaceToPaintTransform:O2AffineTransformIdentity];
   O2ContextSetupPaintAndBlendMode(mask,paint,kO2BlendModeNormal);
   O2PaintRelease(paint);
   O2RasterizerSetShouldAntialias(mask,YES,O2ContextCurrentGState(self)->_antialiasingQuality);

   vgPath=[[VGPath alloc] initWithKGPath:path];
   VGPathFill(vgPath,O2AffineTransformIdentity,mask);
   O2DContextClipAndFillEdges(mask,evenOdd?VG_EVEN_ODD:VG_NON_ZERO);
   O2RasterizerClear(mask);
   [vgPath release];

   [mask->_clipContext release];
   mask->_clipContext=nil;
   O2ContextSetPaint(mask,nil);
   return mask;
}

/* A clip to an image (O2ContextClipToMask) as a coverage mask (+1): the
 * image drawn in its rectangle through the mask before it. An image with
 * alpha gives its alpha; an image mask, where it paints; a gray image
 * without alpha, its gray. */
ONYX2D_STATIC O2Context_builtin *O2ContextCreateClipMaskFromImage_builtin(O2Context_builtin *self,O2ClipPhase *phase,O2Context_builtin *previous){
   O2Image           *image=O2ClipPhaseObject(phase);
   size_t             width=O2ImageGetWidth(self->_surface),height=O2ImageGetHeight(self->_surface);
   O2Surface         *surface=[self createSurfaceWithWidth:width height:height];
   O2Context_builtin *mask;
   O2GState          *gState;
   O2ImageAlphaInfo   alphaInfo=O2ImageGetAlphaInfo(image);
   BOOL               grayAsAlpha=!O2ImageIsMask(image) &&
                         (alphaInfo==kO2ImageAlphaNone || alphaInfo==kO2ImageAlphaNoneSkipLast || alphaInfo==kO2ImageAlphaNoneSkipFirst);

   if(surface==nil)
    return nil;
   mask=[[O2Context_builtin alloc] initWithSurface:surface flipped:NO];
   [surface release];
   /* A new surface is zeroed already: no clear over all of it. */
   mask->_clipContext=[previous retain];

   gState=O2ContextCurrentGState(mask);
   O2GStateSetDeviceSpaceCTM(gState,O2ClipPhaseTransform(phase));
   O2GStateSetUserSpaceCTM(gState,O2AffineTransformIdentity);
   O2ContextSetGrayFillColor(mask,1,1);
   O2ContextDrawImage(mask,O2ClipPhaseRect(phase),image);

   if(grayAsAlpha){
    O2argb8u *span=NSZoneMalloc(NULL,width*sizeof(O2argb8u));
    size_t    x,y;

    for(y=0;y<height;y++){
     O2argb8u *row=mask->_surface->_read_argb8u(mask->_surface,0,y,span,width);

     if(row==NULL)
      row=span;
     for(x=0;x<width;x++)
      row[x].a=row[x].r;
     O2SurfaceWriteSpan_argb8u_PRE(mask->_surface,0,y,row,width);
    }
    NSZoneFree(NULL,span);
   }

   [mask->_clipContext release];
   mask->_clipContext=nil;
   return mask;
}

/* The bounding box of a rectangle through a transform. */
ONYX2D_STATIC O2Rect O2RectTransformedBounds(O2Rect rect,O2AffineTransform xform){
   O2Point corners[4]={
    O2PointApplyAffineTransform(O2PointMake(O2RectGetMinX(rect),O2RectGetMinY(rect)),xform),
    O2PointApplyAffineTransform(O2PointMake(O2RectGetMaxX(rect),O2RectGetMinY(rect)),xform),
    O2PointApplyAffineTransform(O2PointMake(O2RectGetMinX(rect),O2RectGetMaxY(rect)),xform),
    O2PointApplyAffineTransform(O2PointMake(O2RectGetMaxX(rect),O2RectGetMaxY(rect)),xform)};
   O2Float minX=corners[0].x,maxX=corners[0].x,minY=corners[0].y,maxY=corners[0].y;
   int     i;

   for(i=1;i<4;i++){
    minX=MIN(minX,corners[i].x);
    maxX=MAX(maxX,corners[i].x);
    minY=MIN(minY,corners[i].y);
    maxY=MAX(maxY,corners[i].y);
   }
   return O2RectMake(minX,minY,maxX-minX,maxY-minY);
}

/* A rectangle on whole pixels clips by the viewport alone. */
ONYX2D_STATIC BOOL O2PathIsPixelRect(O2Path *path){
   O2Rect rect;

   if(!O2PathIsRect(path,&rect))
    return NO;
   rect=O2RectSnappedToPixels(rect);
   return O2RectGetMinX(rect)==floor(O2RectGetMinX(rect)) && O2RectGetMinY(rect)==floor(O2RectGetMinY(rect)) &&
          O2RectGetMaxX(rect)==floor(O2RectGetMaxX(rect)) && O2RectGetMaxY(rect)==floor(O2RectGetMaxY(rect));
}

/* Whether the coverage mask made for one clip's phases serves another: the
 * same phases (a saved graphics state shares its clip's phase objects, so a
 * restore brings back the very ones the mask was made from). */
ONYX2D_STATIC BOOL O2ClipPhasesIdentical(NSArray *a,NSArray *b){
   NSUInteger i,count=[a count];

   if(a==nil || b==nil || [b count]!=count)
    return NO;
   for(i=0;i<count;i++)
    if([a objectAtIndex:i]!=[b objectAtIndex:i])
     return NO;
   return YES;
}

/* The viewport is the clip's bounding box (the rasterizer skips what is
 * outside); a clip that is not a rectangle on whole pixels also gets a
 * coverage mask, which every span writer applies. A mask is the size of
 * the surface, so one already made for the same clip is kept rather than
 * made again (each restore of the graphics state sets the clip anew). */
-(void)clipToState:(O2ClipState *)clipState {
   O2GState          *gState=O2ContextCurrentGState(self);
   NSArray           *phases=[O2GStateClipState(gState) clipPhases];
   int                i,count=[phases count];
   O2Context_builtin *mask=nil;
   BOOL               reuse=_clipContext!=nil && O2ClipPhasesIdentical(phases,_clipMaskPhases);

   O2ContextDeviceClipReset_builtin(self);

   for(i=0;i<count;i++){
    O2ClipPhase *phase=[phases objectAtIndex:i];
    O2Path       *path;
    BOOL          evenOdd=NO;

    switch(O2ClipPhasePhaseType(phase)){

     case O2ClipPhaseEOPath:
      evenOdd=YES;
      /* fall through */
     case O2ClipPhaseNonZeroPath:
      path=O2ClipPhaseObject(phase);
      if(evenOdd)
       O2ContextDeviceClipToEvenOddPath_builtin(self,path);
      else
       O2ContextDeviceClipToNonZeroPath_builtin(self,path);
      if(!reuse && !O2PathIsPixelRect(path)){
       O2Context_builtin *next=O2ContextCreateClipMask_builtin(self,path,evenOdd,mask);

       [mask release];
       mask=next;
      }
      break;

     case O2ClipPhaseMask:;
      O2Rect             bounds=O2RectTransformedBounds(O2ClipPhaseRect(phase),O2ClipPhaseTransform(phase));
      O2Rect             viewport=O2RectIntersection(O2RectMake(_vpx,_vpy,_vpwidth,_vpheight),O2RectIntegral(bounds));
      _vpx=viewport.origin.x;
      _vpy=viewport.origin.y;
      _vpwidth=viewport.size.width;
      _vpheight=viewport.size.height;
      if(!reuse){
       O2Context_builtin *next=O2ContextCreateClipMaskFromImage_builtin(self,phase,mask);

       [mask release];
       mask=next;
      }
      break;
    }
   }

   if(reuse)
    return;
   /* The mask given up kept to be used again, when nothing else holds it. */
   if(_clipContext!=nil && [_clipContext retainCount]==1){
    [_spareMask release];
    _spareMask=_clipContext;
   }
   else
    [_clipContext release];
   _clipContext=mask;
   [_clipMaskPhases release];
   _clipMaskPhases=mask!=nil ? [[NSArray alloc] initWithArray:phases] : nil;
}

ONYX2D_STATIC O2Paint *paintFromColor(O2Context_builtin *self,O2ColorRef color,O2AffineTransform surfaceToPaintMatrix){
   O2Paint      *result=nil;
   O2PatternRef pattern=O2ColorGetPattern(color);
   
   if(pattern!=NULL){
    O2GState        *gState=O2ContextCurrentGState(self);
    O2Size           size=[pattern bounds].size;
    O2Surface       *surface=[self createSurfaceWithWidth:size.width height:size.height];
    O2BitmapContext *context=[[object_getClass(self) alloc] initWithSurface:surface flipped:NO];

    O2ContextClearRect(context,O2RectMake(0,0,size.width,size.height));
// do save/restore? probably pointless
    [pattern drawInContext:context];
    
    result=[[O2Paint_pattern alloc] initWithImage:surface surfaceToPaintTransform:surfaceToPaintMatrix phase:O2GStatePatternPhase(gState)];
    
    O2ContextRelease(context);
    [surface release];
   }
   else {
    size_t    count=O2ColorGetNumberOfComponents(color);
    const O2Float *components=O2ColorGetComponents(color);
    NSString *profile=[O2ColorGetColorSpace(color) _matchingProfile];
    O2Float   matched[4];

    /* A color of another space than the device's (sRGB, as the reference
       matches its displays): matched to it first, as the reference draws
       Generic RGB colors, the calibrated ones among them. */
    if(profile!=nil && ((count==4 && ![profile isEqualToString:O2ColorProfileSRGB]) ||
                        (count==2 && ![profile isEqualToString:O2ColorProfileSRGBGray]))){
     double in[3]={0},out[3]={0};
     size_t i,n=count-1;

     for(i=0;i<n;i++)
      in[i]=components[i];
     if(O2ColorMatchComponents(profile,in,(n==3)?O2ColorProfileSRGB:O2ColorProfileSRGBGray,out)){
      for(i=0;i<n;i++)
       matched[i]=out[i];
      matched[n]=components[n];
      components=matched;
     }
    }

    if(count==2)
     result=[[O2Paint_color alloc] initWithGray:components[0]  alpha:components[1] surfaceToPaintTransform:surfaceToPaintMatrix];
    else if(count==4)
     result=[[O2Paint_color alloc] initWithRed:components[0] green:components[1] blue:components[2] alpha:components[3] surfaceToPaintTransform:surfaceToPaintMatrix];
    else
     result=[[O2Paint_color alloc] initWithGray:0 alpha:1 surfaceToPaintTransform:surfaceToPaintMatrix];
   }
    
   return result;
   }

-(void)drawPath:(O2PathDrawingMode)drawingMode {
   O2GState *gState=O2ContextCurrentGState(self);
   
   O2RasterizerSetShouldAntialias(self,gState->_shouldAntialias,gState->_antialiasingQuality);

/* Path construction is affected by the CTM, and the stroke pen is affected by the CTM , this means path points and the stroke can be affected by different transforms as the CTM can change during path construction and before stroking. For example, creation of transformed shapes which are drawn using an untransformed pen. The current tesselator expects everything to be in user coordinates and it tesselates from there into device space, but the path points are already in base coordinates. So, path points are brought from base coordinates into the active coordinate space using an inverted transform and then everything is tesselated using the CTM into device space.  */
 
   O2AffineTransform userToSurfaceMatrix=gState->_deviceSpaceTransform;

   O2PathApplyTransform(_path,O2AffineTransformInvert(gState->_userSpaceTransform));
   VGPath *vgPath=[[VGPath alloc] initWithKGPath:_path];

   if(drawingMode!=kO2PathStroke){
    O2AffineTransform surfaceToPaintMatrix =userToSurfaceMatrix;//context->m_pathUserToSurface * context->m_fillPaintToUser;
    
    surfaceToPaintMatrix=O2AffineTransformInvert(surfaceToPaintMatrix);

    O2Paint *paint=paintFromColor(self,gState->_fillColor,surfaceToPaintMatrix);

    O2ContextSetupPaintAndBlendMode(self,paint,gState->_blendMode);
    O2PaintRelease(paint);
    
     VGPathFill(vgPath,userToSurfaceMatrix,self);
                
     VGFillRuleMask fillRule=(drawingMode==kO2PathFill || drawingMode==kO2PathFillStroke)?VG_NON_ZERO:VG_EVEN_ODD;
                
     O2DContextClipAndFillEdges(self,fillRule);
   }

   if(drawingMode>=kO2PathStroke){
    if(gState->_lineWidth > 0.0f){
     O2AffineTransform surfaceToPaintMatrix=userToSurfaceMatrix;// = context->m_pathUserToSurface * context->m_strokePaintToUser;

     surfaceToPaintMatrix=O2AffineTransformInvert(surfaceToPaintMatrix);

     O2Paint *paint=paintFromColor(self,gState->_strokeColor,surfaceToPaintMatrix);
     O2ContextSetupPaintAndBlendMode(self,paint,gState->_blendMode);
     O2PaintRelease(paint);
     
      O2RasterizerClear(self);
                                 
      VGPathStroke(vgPath,userToSurfaceMatrix, self, gState->_dashLengths,gState->_dashLengthsCount, gState->_dashPhase, YES /* context->m_strokeDashPhaseReset ? YES : NO*/,
        gState->_lineWidth, gState->_lineCap,  gState->_lineJoin, RI_MAX(gState->_miterLimit, 1.0f));

      O2DContextClipAndFillEdges(self,VG_NON_ZERO);
    }
   }

   O2ContextSetPaint(self,nil);
   [vgPath release];
   O2RasterizerClear(self);
   O2PathReset(_path);
}

-(void)showGlyphs:(const O2Glyph *)glyphs advances:(const O2Size *)advances count:(unsigned)count {
#if 0
   O2FontRef font=O2ContextCurrentGState(self)->_font;
   int i;
   
   for(i=0;i<count;i++){
    O2Glyph    glyph=glyphs[i];
    O2ImageRef stencil;
   }
#endif
}

-(void)drawShading:(O2Shading *)shading {
   O2GState    *gState=O2ContextCurrentGState(self);
   O2ClipState *clipState=O2GStateClipState(gState);
   O2Paint         *paint;

   O2RasterizerSetShouldAntialias(self,gState->_shouldAntialias,gState->_antialiasingQuality);

   if([shading isAxial])
    paint=[[O2Paint_axialGradient alloc] initWithShading:shading deviceTransform:gState->_deviceSpaceTransform];
   else
    paint=[[O2Paint_radialGradient alloc] initWithShading:shading deviceTransform:gState->_deviceSpaceTransform];
  
   O2ContextSetupPaintAndBlendMode(self,paint,gState->_blendMode);
   O2PaintRelease(paint);
 
   switch(O2ClipStateGetType(clipState)){
   
    case O2ClipStateTypeOnePath:
    case O2ClipStateTypeOneRectOnePath:;
     VGPath *vgPath=[[VGPath alloc] initWithKGPath:O2ClipStateOnePath(clipState)];
     VGPathFill(vgPath,O2AffineTransformIdentity,self);
     break;
    
    default:
    case O2ClipStateTypeNone:     
    case O2ClipStateTypeOneRect:
    case O2ClipStateTypeOneRectManyPaths:
    case O2ClipStateTypeManyPaths:
    case O2ClipStateTypeManyPathsAndMasks:
   O2DContextAddEdge(self,O2PointMake(0,0), O2PointMake(0,O2ImageGetHeight(_surface)));
   O2DContextAddEdge(self,O2PointMake(O2ImageGetWidth(_surface),0), O2PointMake(O2ImageGetWidth(_surface),O2ImageGetHeight(_surface)));
     break;
   }

   O2DContextClipAndFillEdges(self,VG_NON_ZERO);
   O2ContextSetPaint(self,nil);
   O2RasterizerClear(self);
}

static inline O2AffineTransform createImageToSurfaceTransform(O2ImageRef image,O2Rect rect,O2AffineTransform deviceTransform){
   O2AffineTransform result=O2AffineTransformMakeTranslation(rect.origin.x,rect.origin.y);
   
   result=O2AffineTransformScale(result,rect.size.width/(O2Float)O2ImageGetWidth(image),rect.size.height/(O2Float)O2ImageGetHeight(image));
   result=O2AffineTransformConcat(result,deviceTransform);
   
   O2AffineTransform i2u=O2AffineTransformMakeTranslation(0,O2ImageGetHeight(image));
   i2u=O2AffineTransformScale(i2u,1,-1);

   result=O2AffineTransformConcat(i2u,result);

   return result;
}

/* Minkar: an image drawn unscaled at whole pixels, through a rectangular
   clip at most, opaque and with a normal blend, in the surface's own
   32-bit BGRA layout: its rows are copied (opaque) or blended whole, not
   read, converted and blended one span at a time by the rasterizer. The
   pixels are those the general path gives (same rows, same blend), which
   is most of what an app hosting IOSurface layers (Firefox) draws. YES
   when it drew. */
static BOOL drawImageRowsFast(O2Context_builtin *self,O2Image *image,O2AffineTransform imageToSurface) {
   O2GState     *gState=O2ContextCurrentGState(self);
   O2Surface    *surface=O2ContextBuiltinTargetSurface(self);
   O2BitmapInfo  info=O2ImageGetBitmapInfo(image);
   O2BitmapInfo  surfaceInfo=O2ImageGetBitmapInfo(surface);
   unsigned      alpha=info&kO2BitmapAlphaInfoMask;
   size_t        width=O2ImageGetWidth(image),height=O2ImageGetHeight(image);

   if(self->_clipContext!=nil || gState->_alpha!=1 || gState->_blendMode!=kO2BlendModeNormal ||
      O2ImageGetMask(image)!=NULL || O2ImageIsMask(image) || O2ImageGetDecode(image)!=NULL)
    return NO;
   if(O2ImageGetBitsPerPixel(image)!=32 || O2ImageGetBitsPerComponent(image)!=8 ||
      O2ImageGetBitsPerPixel(surface)!=32 || O2ImageGetBitsPerComponent(surface)!=8)
    return NO;
   if((info&kO2BitmapByteOrderMask)!=kO2BitmapByteOrder32Little ||
      surfaceInfo!=(kO2BitmapByteOrder32Little|kO2ImageAlphaPremultipliedFirst))
    return NO;
   if(alpha!=kO2ImageAlphaPremultipliedFirst && alpha!=kO2ImageAlphaNoneSkipFirst)
    return NO;

   /* Whole-pixel translation only, as the general path tells it (a
      rounding error off whole pixels, from a rect made to land on them
      through a fractional scale, counts as on them). */
   O2AffineTransform surfaceToImage=O2AffineTransformInvert(imageToSurface);
   const O2Float     near=1.0/1024;
   if(fabs(surfaceToImage.a-1)>near/width || fabs(surfaceToImage.b)>near/width ||
      fabs(surfaceToImage.c)>near/height || fabs(ABS(surfaceToImage.d)-1)>near/height ||
      fabs(surfaceToImage.tx-round(surfaceToImage.tx))>near || fabs(surfaceToImage.ty-round(surfaceToImage.ty))>near)
    return NO;
   surfaceToImage.a=1;
   surfaceToImage.b=surfaceToImage.c=0;
   surfaceToImage.d=surfaceToImage.d<0?-1:1;
   surfaceToImage.tx=round(surfaceToImage.tx);
   surfaceToImage.ty=round(surfaceToImage.ty);
   imageToSurface=O2AffineTransformInvert(surfaceToImage);

   const uint8_t *bytes=[image directBytes];
   size_t         length=[[image directData] length];
   size_t         rowBytes=O2ImageGetBytesPerRow(image);
   uint8_t       *pixels=O2SurfaceGetPixelBytes(surface);
   size_t         surfaceRowBytes=O2ImageGetBytesPerRow(surface);
   if(bytes==NULL || pixels==NULL || rowBytes<width*4 || length<rowBytes*height)
    return NO;

   /* The image's rectangle on the surface, cut to the clip (the viewport). */
   int x0=(int)-surfaceToImage.tx,x1=x0+(int)width;
   O2Point c0=O2PointApplyAffineTransform(O2PointMake(0,0),imageToSurface);
   O2Point c1=O2PointApplyAffineTransform(O2PointMake(0,(O2Float)height),imageToSurface);
   int y0=(int)floor(MIN(c0.y,c1.y)+0.5),y1=(int)floor(MAX(c0.y,c1.y)+0.5);

   x0=MAX(x0,self->_vpx);
   x1=MIN(x1,self->_vpx+self->_vpwidth);
   y0=MAX(y0,self->_vpy);
   y1=MIN(y1,self->_vpy+self->_vpheight);
   if(x1<=x0 || y1<=y0)
    return YES;

   int u0=x0+(int)surfaceToImage.tx;
   int count=x1-x0;
   for(int y=y0;y<y1;y++){
    /* The image row the general path reads for this surface row. */
    int v=(int)(((y+0.5)*surfaceToImage.d+surfaceToImage.ty)-0.5);
    v=MAX(0,MIN(v,(int)height-1));
    const uint8_t *src=bytes+(size_t)v*rowBytes+(size_t)u0*4;
    uint8_t       *dst=pixels+(size_t)y*surfaceRowBytes+(size_t)x0*4;

    if(alpha==kO2ImageAlphaNoneSkipFirst){
     memcpy(dst,src,(size_t)count*4);
     for(int i=0;i<count;i++)
      dst[i*4+3]=0xFF;
    }
    else
     O2argb8u_sover_by_coverage((O2argb8u *)src,(O2argb8u *)dst,256,count);
   }
   return YES;
}

-(void)drawImage:(O2Image *)image inRect:(O2Rect)rect {
   O2GState  *gState=O2ContextCurrentGState(self);
   O2ImageRef softMask=O2ImageGetMask(image);
        
   O2AffineTransform imageToSurface=createImageToSurfaceTransform(image,rect,gState->_deviceSpaceTransform);

   if(drawImageRowsFast(self,image,imageToSurface))
    return;
   O2AffineTransform maskToSurface;
   
   if(softMask==NULL)
    maskToSurface=O2AffineTransformIdentity;
   else
    maskToSurface=createImageToSurfaceTransform(softMask,rect,gState->_deviceSpaceTransform);

		//transform image corners into the surface space
   O2Point p0=O2PointMake(0, 0);
   O2Point p1=O2PointMake(0, (O2Float)O2ImageGetHeight(image));
   O2Point p2=O2PointMake((O2Float)O2ImageGetWidth(image), (O2Float)O2ImageGetHeight(image));
   O2Point p3=O2PointMake((O2Float)O2ImageGetWidth(image), 0);
   p0 = O2PointApplyAffineTransform(p0,imageToSurface);
   p1 = O2PointApplyAffineTransform(p1,imageToSurface);
   p2 = O2PointApplyAffineTransform(p2,imageToSurface);
   p3 = O2PointApplyAffineTransform(p3,imageToSurface);


   O2RasterizerSetShouldAntialias(self,gState->_shouldAntialias,gState->_antialiasingQuality);

 // FIX, adjustable, do we even need this ??
   O2AffineTransform fillPaintToUser=O2AffineTransformIdentity;

   O2AffineTransform surfaceToPaintMatrix = O2AffineTransformConcat(imageToSurface,fillPaintToUser);
        
   surfaceToPaintMatrix=O2AffineTransformInvert(surfaceToPaintMatrix);

   O2Paint *paint=paintFromColor(self,gState->_fillColor,surfaceToPaintMatrix);
   O2InterpolationQuality iq;
   if(gState->_interpolationQuality==kO2InterpolationDefault)
    iq=kO2InterpolationLow;
   else
    iq=gState->_interpolationQuality;

   O2Paint *imagePaint=[[O2Paint_image allocWithZone:NULL] initWithImage:image mask:softMask mode:VG_DRAW_IMAGE_NORMAL paint:paint interpolationQuality:iq surfaceToImage:O2AffineTransformInvert(imageToSurface) surfaceToMask:O2AffineTransformInvert(maskToSurface)];
        
   O2ContextSetupPaintAndBlendMode(self,imagePaint,gState->_blendMode);
   
   O2PaintRelease(paint);
   O2PaintRelease(imagePaint);


   O2DContextAddEdge(self,p0, p1);
   O2DContextAddEdge(self,p1, p2);
   O2DContextAddEdge(self,p2, p3);
   O2DContextAddEdge(self,p3, p0);
   O2DContextClipAndFillEdges(self,VG_EVEN_ODD);

   O2ContextSetPaint(self,nil);

   O2RasterizerClear(self);
}

-(void)drawLayer:(O2LayerRef)layer inRect:(O2Rect)rect {
   O2ImageRef image=O2LayerGetSurface(layer);
   
   [self drawImage:image inRect:rect];
}

void O2RasterizerSetViewport(O2Context_builtin *self,int x,int y,int width,int height) {
	RI_ASSERT(vpwidth >= 0 && vpheight >= 0);
    self->_vpx=x;
    self->_vpy=y;
    self->_vpwidth=width;
    self->_vpheight=height;
}

void O2RasterizerClear(O2Context_builtin *self) {
   int i;
   for(i=0;i<self->_edgeCount;i++)
    NSZoneFree(NULL,self->_edges[i]);
    
   self->_edgeCount=0;   
}

void O2DContextAddEdge(O2Context_builtin *self,const O2Point v0, const O2Point v1) {

	if(v0.y == v1.y)
		return;	//skip horizontal edges (they don't affect rasterization since we scan horizontally)

    if(v0.y<self->_vpy && v1.y<self->_vpy)  // ignore below miny
     return;
    
    int MaxY=self->_vpy+self->_vpheight;
    
    if(v0.y>=MaxY && v1.y>=MaxY) // ignore above maxy
     return;
         
	Edge *edge=NSZoneMalloc(NULL,sizeof(Edge));
    if(self->_edgeCount+1>=self->_edgeCapacity){
     self->_edgeCapacity*=2;
     self->_edges=NSZoneRealloc(NULL,self->_edges,self->_edgeCapacity*sizeof(Edge *));
     self->_sortCache=NSZoneRealloc(NULL,self->_sortCache,(self->_edgeCapacity/2 + 1)*sizeof(Edge *));
    }
    self->_edges[self->_edgeCount]=edge;
    self->_edgeCount++;
    
    if(v0.y < v1.y){	//edge is going upward
        edge->v0 = v0;
        edge->v1 = v1;
        edge->direction = 1;
    }
    else {	//edge is going downward
        edge->v0 = v1;
        edge->v1 = v0;
        edge->direction = -1;
    }

    edge->next=NULL;
}

// Returns a radical inverse of a given integer for Hammersley point set.
ONYX2D_STATIC double radicalInverseBase2(unsigned int i)
{
	if( i == 0 )
		return 0.0;
	double p = 0.0;
	double f = 0.5f;
	double ff = f;
    unsigned int j;
	for(j=0;j<32;j++)
	{
		if( i & (1<<j) )
			p += f;
		f *= ff;
	}
	return p;
}

void O2RasterizerSetShouldAntialias(O2Context_builtin *self,BOOL antialias,int quality) {
   quality=RI_INT_CLAMP(quality,1,MAX_SAMPLES);
   
   self->alias=(!antialias || quality==1)?YES:NO;
   
#if 0
   {
    self->numSamples=1;
			self->samplesX[0] = 0.5;
			self->samplesInitialY = 0.5;
			self->samplesDeltaY = 0;
			self->samplesWeight = MAX_SAMPLES;
   }
   else
#endif   
   
   if(self->numSamples==quality)
    return;
    
   int shift;
   int numberOfSamples=1;

   for(shift=0;numberOfSamples<quality;shift++)
    numberOfSamples<<=1;

// quality is a hint and may not match the number of samples, recheck for optimization
   if(self->numSamples==numberOfSamples)
    return;
    
   self->sampleSizeShift=shift;
   self->numSamples = numberOfSamples;

   self->samplesInitialY = ((O2Float)(0.5f)) / (O2Float)numberOfSamples;
   self->samplesDeltaY = ((O2Float)(1.0f)) / (O2Float)numberOfSamples;

   int i;
   for(i=0;i<numberOfSamples;i++){
    self->samplesX[i] = (O2Float)radicalInverseBase2(i);
    self->samplesWeight=MAX_SAMPLES/numberOfSamples;
   }
}

ONYX2D_STATIC void O2ApplyCoverageAndMaskToSpan_largb32f_PRE(O2argb32f *dst,int icoverage,O2Float *mask,O2argb32f *src,int length){
   int i;
   
   for(i=0;i<length;i++){
    O2argb32f r=src[i];
    O2argb32f d=dst[i];
    O2Float coverage=zeroToOneFromCoverage(icoverage);
    O2Float cov=mask[i]*coverage;
     
    dst[i]=O2argb32fAdd(O2argb32fMultiplyByFloat(r , cov) , O2argb32fMultiplyByFloat(d , (1.0f - cov)));
   }
}

ONYX2D_STATIC void O2ApplyCoverageToSpan_largb32f_PRE(O2argb32f *dst,int icoverage,O2argb32f *src,int length){
   int i;
   O2Float coverage=zeroToOneFromCoverage(icoverage);
   
   for(i=0;i<length;i++){
    O2argb32f r=src[i];
    O2argb32f d=dst[i];
     
    dst[i]=O2argb32fAdd(O2argb32fMultiplyByFloat(r , coverage) , O2argb32fMultiplyByFloat(d , (1.0f - coverage)));
   }
}
         
   
/* Paint functions can selectively paint or not paint at all, e.g. gradients with extend turned off, they do this by returning a negative chunk for a pixels which aren't generated and positive chunk for pixels that are. We need to make sure we cover the entire span so we loop until the span is complete.
 */
ONYX2D_STATIC_INLINE void O2RasterizeWriteCoverageSpan8888_Normal(O2Surface *surface,O2Surface *mask,O2Paint *paint,int x, int y,int coverage,int length,O2BlendSpan_argb8u blendFunction) {
    O2argb8u *dst=__builtin_alloca(length*sizeof(O2argb8u));
    O2argb8u *direct=surface->_read_argb8u(surface,x,y,dst,length);
   
    if(direct!=NULL)
     dst=direct;
     
    O2argb8u *src=__builtin_alloca(length*sizeof(O2argb8u));
    
    while(YES){
     int chunk=O2PaintReadSpan_argb8u_PRE(paint,x,y,src,length);
           
     if(chunk<0) // skip
      chunk=-chunk;
     else {
      if(mask==NULL)
       O2argb8u_sover_by_coverage(src,dst,coverage,chunk);
      else {
       uint8_t maskSpan[chunk];
       int     i;

       O2Image_read_a8u(mask,x,y,maskSpan,chunk);
       for(i=0;i<chunk;i++){
        unsigned cov=O2Image_16u_mul_8u_div_255(coverage,maskSpan[i]);

        if(cov!=0)
         O2argb8u_sover_by_coverage(src+i,dst+i,cov,1);
       }
      }

      if(direct==NULL){
   	 //write result to the destination surface
       O2SurfaceWriteSpan_argb8u_PRE(surface,x,y,dst,chunk);
      }
     }
     length-=chunk;
     if(length==0)
      break;
      
     x+=chunk;
     src+=chunk;
     dst+=chunk;
    }
}


ONYX2D_STATIC_INLINE void O2RasterizeWriteCoverageSpan8888_Copy(O2Surface *surface,O2Surface *mask,O2Paint *paint,int x, int y,int coverage,int length,O2BlendSpan_argb8u blendFunction) {
   O2argb8u *dst=__builtin_alloca(length*sizeof(O2argb8u));
   O2argb8u *direct=surface->_read_argb8u(surface,x,y,dst,length);
   
   if(direct!=NULL)
    dst=direct;
     
   O2argb8u *src=__builtin_alloca(length*sizeof(O2argb8u));
    
   while(YES){
    int chunk=O2PaintReadSpan_argb8u_PRE(paint,x,y,src,length);
           
    if(chunk<0) // skip
     chunk=-chunk;
    else {
     if(mask==NULL)
      O2argb8u_copy_by_coverage(src,dst,coverage,chunk);
     else {
      uint8_t maskSpan[chunk];
      int     i;

      O2Image_read_a8u(mask,x,y,maskSpan,chunk);
      for(i=0;i<chunk;i++){
       unsigned cov=O2Image_16u_mul_8u_div_255(coverage,maskSpan[i]);

       if(cov!=0)
        O2argb8u_copy_by_coverage(src+i,dst+i,cov,1);
      }
     }

     if(direct==NULL){
     //write result to the destination surface
      O2SurfaceWriteSpan_argb8u_PRE(surface,x,y,dst,chunk);
     }
    }
    
    length-=chunk;
    if(length==0)
     break;
      
    x+=chunk;
    src+=chunk;
    dst+=chunk;
   }
}

ONYX2D_STATIC_INLINE void O2RasterizeWriteCoverageSpan8888(O2Surface *surface,O2Surface *mask,O2Paint *paint,int x, int y,int coverage,int length,O2BlendSpan_argb8u blendFunction) {
   O2argb8u *dst=__builtin_alloca(length*sizeof(O2argb8u));
   O2argb8u *direct=surface->_read_argb8u(surface,x,y,dst,length);
   
   if(direct!=NULL)
    dst=direct;
     
   O2argb8u *src=__builtin_alloca(length*sizeof(O2argb8u));
   
   while(YES){
    int chunk=O2PaintReadSpan_argb8u_PRE(paint,x,y,src,length);

    if(chunk<0) // skip
     chunk=-chunk;
    else {
     blendFunction(src,dst,chunk);
    
     //apply masking
     if(mask==NULL)
      O2ApplyCoverageToSpan_largb8u_PRE(dst,coverage,src,chunk);
     else {
      uint8_t maskSpan[chunk];
     
      O2Image_read_a8u(mask,x,y,maskSpan,chunk);
      O2ApplyCoverageAndMaskToSpan_largb8u_PRE(dst,coverage,maskSpan,src,chunk);
     }

     if(direct==NULL){
      //write result to the destination surface
      O2SurfaceWriteSpan_argb8u_PRE(surface,x,y,dst,chunk);
     }
    }
    
    length-=chunk;
    if(length==0)
     break;
      
    x+=chunk;
    src+=chunk;
    dst+=chunk;
   }
}

ONYX2D_STATIC_INLINE void O2RasterizeWriteCoverageSpanffff(O2Surface *surface,O2Surface *mask,O2Paint *paint,int x, int y,int coverage,int length,O2BlendSpan_argb32f blendFunction) {
   O2argb32f *dst=__builtin_alloca(length*sizeof(O2argb32f));
   O2argb32f *direct=O2Image_read_argb32f(surface,x,y,dst,length);

   if(direct!=NULL)
    dst=direct;

   O2argb32f *src=__builtin_alloca(length*sizeof(O2argb32f));

   while(YES){
    int chunk=O2PaintReadSpan_largb32f_PRE(paint,x,y,src,length);
    
    if(chunk<0) // skip
     chunk=-chunk;
    else {
     blendFunction(src,dst,chunk);
    
     //apply masking
 	 if(mask==NULL)
      O2ApplyCoverageToSpan_largb32f_PRE(dst,coverage,src,chunk);
     else {
      O2Float maskSpan[length];
     
      O2ImageReadSpan_Af_MASK(mask,x,y,maskSpan,chunk);
      O2ApplyCoverageAndMaskToSpan_largb32f_PRE(dst,coverage,maskSpan,src,chunk);
     }
    
     if(direct==NULL){
  	 //write result to the destination surface
      O2SurfaceWriteSpan_largb32f_PRE(surface,x,y,dst,chunk);
     }
    }

    length-=chunk;
    if(length==0)
     break;
      
    x+=chunk;
    src+=chunk;
    dst+=chunk;
   }
}

ONYX2D_STATIC_INLINE void sortEdgesByMinY(Edge **edges,int count,Edge **B){
  int h, i, j, k, l, m, n = count;
  Edge  *A;

  for (h = 1; h < n; h += h)
  {
     for (m = n - 1 - h; m >= 0; m -= h + h)
     {
        l = m - h + 1;
        if (l < 0)
           l = 0;

        for (i = 0, j = l; j <= m; i++, j++)
           B[i] = edges[j];

        for (i = 0, k = l; k < j && j <= m + h; k++)
        {
           A = edges[j];
           if (A->v0.y>B[i]->v0.y)
              edges[k] = B[i++];
           else
           {
              edges[k] = A;
              j++;
           }
        }

        while (k < j)
           edges[k++] = B[i++];
     }
  }
}

ONYX2D_STATIC_INLINE void initEdgeForAET(O2Context_builtin *self,Edge *edge,int scany){
   //compute edge min and max x-coordinates for this scanline
   
   O2Point vd = Vector2Subtract(edge->v1,edge->v0);
   O2Float wl = 1.0f /vd.y;
   edge->vdxwl=vd.x*wl;

   if(edge->v0.x<edge->v1.x){
    edge->isVertical=0;
    edge->bminx=edge->v0.x;
    edge->bmaxx=edge->v1.x;
   }
   else {
    edge->isVertical=(edge->v0.x==edge->v1.x)?1:0;
    edge->bminx=edge->v1.x;
    edge->bmaxx=edge->v0.x;
   }
       
   edge->sxPre = edge->v0.x-(edge->v0.y*edge->vdxwl);
   edge->exPre=edge->sxPre;
   edge->sxPre+=(scany-1)*edge->vdxwl;
   edge->exPre+=(scany+1)*edge->vdxwl;

   O2Float autosx = RI_CLAMP(edge->sxPre, edge->bminx, edge->bmaxx);
   O2Float autoex  = RI_CLAMP(edge->exPre, edge->bminx, edge->bmaxx); 
   O2Float minx=RI_MIN(autosx,autoex);
      
   edge->minx = MAX(self->_vpx,minx);
   edge->samples=NSZoneMalloc(NULL,sizeof(O2Float)*self->numSamples);
   
   O2Float *pre=edge->samples;
   int      i,numberOfSamples=self->numSamples;
   O2Float  sampleY=self->samplesInitialY;
   O2Float  deltaY=self->samplesDeltaY;
   O2Float *samplesX=self->samplesX;
       
   O2Float  normalX=edge->v0.y-edge->v1.y;
   O2Float  normalY=edge->v0.x-edge->v1.x;
   O2Float min=0,max=0;
       
   for(i=0;i<numberOfSamples;sampleY+=deltaY,samplesX++,i++){
    O2Float value=sampleY*normalY-*samplesX*normalX;
        
    *pre++ = value;
        
    if(i==0)
     min=max=value;
    else {
     min=MIN(min,value);
     max=MAX(max,value);
    }
   }
   edge->minSample=min;
   edge->maxSample=max;
}

ONYX2D_STATIC_INLINE void incrementEdgeForAET(Edge *edge,int vpx){
   edge->sxPre+= edge->vdxwl;
   edge->exPre+= edge->vdxwl;
   
   O2Float autosx=RI_CLAMP(edge->sxPre, edge->bminx, edge->bmaxx);
   O2Float autoex=RI_CLAMP(edge->exPre, edge->bminx, edge->bmaxx); 
   O2Float minx=RI_MIN(autosx,autoex);
      
   edge->minx = MAX(vpx,minx);
}

ONYX2D_STATIC_INLINE void removeEdgeFromAET(Edge *edge){
   NSZoneFree(NULL,edge->samples);
}

typedef struct CoverageNode {
   struct CoverageNode *next;
   int scanx;
   int coverage;
   int length;
} CoverageNode;

void O2DContextFillEdgesOnSurface(O2Context_builtin *self,O2Surface *surface,O2Image *mask,O2Paint *paint,int fillRuleMask) {
   int    edgeCount=self->_edgeCount;
   Edge **edges=self->_edges;
      
   CoverageNode *freeCoverage=NULL;
   CoverageNode *currentCoverage=NULL;
   
   sortEdgesByMinY(edges,edgeCount,self->_sortCache);

   int ylimit=self->_vpy+self->_vpheight;
   int xlimit=self->_vpx+self->_vpwidth;

   Edge *activeRoot=NULL;
   int nextAvailableEdge=0;

   int scany;

   int *winding=self->_winding;
   int  numberOfSamples=self->numSamples;
   int  shiftNumberOfSamples=self->sampleSizeShift;
   int  totalActiveEdges=0;
   int  totalActiveVerticalEdgesFullCoverage=0;
   
   for(scany=self->_vpy;scany<ylimit;scany++){
    Edge *edge,*previous=NULL;
    int   unchangedActiveEdges=1;
    
    // increment and remove edges out of range
    for(edge=activeRoot;edge!=NULL;edge=edge->next){
     if(edge->v1.y>scany){
      incrementEdgeForAET(edge,self->_vpx);
      previous=edge;
      
      if(edge->isVertical){
       if(edge->v0.y<scany && edge->v1.y>=(scany+1)){
        if(!edge->isFullCoverage){
         edge->isFullCoverage=1;
         unchangedActiveEdges=0;
         totalActiveVerticalEdgesFullCoverage++;
        }
       }
       else {
        if(edge->isFullCoverage){
         edge->isFullCoverage=0;
         unchangedActiveEdges=0;
         totalActiveVerticalEdgesFullCoverage--;
        }
       }
      }
     }
     else {
      unchangedActiveEdges=0;
      
      totalActiveEdges--;
      if(edge->isVertical && edge->isFullCoverage)
       totalActiveVerticalEdgesFullCoverage--;
      
      removeEdgeFromAET(edge);
      if(previous==NULL)
       activeRoot=edge->next;
      else
       previous->next=edge->next;
     }
    }

     // load more available edges
    for(;nextAvailableEdge<edgeCount;nextAvailableEdge++){
     edge=edges[nextAvailableEdge];
        
     if(edge->v0.y>=(scany+1))
      break;
     
     unchangedActiveEdges=0;
     edge->next=activeRoot;
     activeRoot=edge;
     initEdgeForAET(self,edge,scany);
     totalActiveEdges++;
     
     if(edge->isVertical){
      if(edge->v0.y<scany && edge->v1.y>=(scany+1)){
       edge->isFullCoverage=1;
       totalActiveVerticalEdgesFullCoverage++;
      }
      else {
       edge->isFullCoverage=0;
      }
     }
    }

    if(unchangedActiveEdges){
     if(activeRoot==NULL && nextAvailableEdge==edgeCount)
      break;
      
     if(totalActiveVerticalEdgesFullCoverage==totalActiveEdges){
      CoverageNode *node;
      
      for(node=currentCoverage;node!=NULL;node=node->next){
#if 0
       if(node->scanx<self->_vpx || node->scanx+node->length>xlimit || scany>=ylimit || scany<self->_vpy){
        NSLog(@"drawing out of viewport, node %d %d %d",node->scanx,scany,node->length);
        NSLog(@"viewport=%d %d %d %d",self->_vpx,self->_vpy,self->_vpwidth,self->_vpheight);
        NSLog(@"xlimit=%d,ylimit=%d",xlimit,ylimit);
        }
#endif
       self->_writeCoverageFunction(surface,mask,paint,node->scanx,scany,node->coverage,node->length,self->_blendFunction);
      }
      continue;
     }
    }
    
    int minx=xlimit,maxx=0;
    int *increase=self->_increase;

    for(edge=activeRoot;edge!=NULL;edge=edge->next){
     if(edge->minx>=xlimit){
      maxx=MAX(maxx,xlimit);
      continue;
     }

     O2Float  deltaY=self->samplesDeltaY;
     O2Float  scanFloatY=scany+self->samplesInitialY;
     O2Float  v0y=edge->v0.y;
     O2Float  v1y=edge->v1.y;

     int      belowY=0;
     int      aboveY;
       
     for(;scanFloatY<v0y && belowY<numberOfSamples;scanFloatY+=deltaY)
      belowY++;

     if(scany+1<v1y)
      aboveY=numberOfSamples;
     else {
      aboveY=belowY;
      for(;scanFloatY<v1y && aboveY<numberOfSamples;scanFloatY+=deltaY)
       aboveY++;
     }
      
      // it is possible for the edge to be inside the scanline a tiny bit and below/above first/last sample, skip it
     if(aboveY-belowY==0)
      continue;

     int direction=edge->direction;
     int scanx=edge->minx;
       
     minx=MIN(minx,scanx);

     O2Float normalX=edge->v0.y-edge->v1.y;
     O2Float normalY=edge->v0.x-edge->v1.x;
     O2Float pcxnormal=(scanx-edge->v0.x)*normalX-(scany-edge->v0.y)*normalY;
        
     int *windptr=winding+(scanx<<shiftNumberOfSamples);
            
     O2Float *pre=edge->samples;
            
     for(;;pcxnormal+=normalX,windptr+=numberOfSamples){
      /*
        Some edges do have pcxnormal>edge->maxSample when the normalX is less than zero
        we should be able to eliminate that condition prior to the loop to avoid an iteration.
        
        For now they just end up in the general loop
       */
       
      if(increase[scanx]==INT_MAX)
       increase[scanx]=0;
                       
      if(pcxnormal<=edge->minSample){
        windptr[belowY]+=direction;
                                   
        if(aboveY!=numberOfSamples)
         windptr[aboveY]-=direction;
        else if(belowY==0){
         increase[scanx]+=direction;
         break;
        }
       }
       else {
        int idx=belowY;

         while(idx<aboveY){
          if(pcxnormal<=pre[idx]){
           windptr[idx]+=direction;
           windptr[idx+1]-=direction;
          }
                         
          idx++;
         }
          
        if(aboveY==numberOfSamples){
         // if we overwrote past the last value, undo it, this is cheaper than not writing it
         if(pcxnormal<=pre[idx-1])
          windptr[idx]+=direction;
        }
       }

      scanx++;
      if(scanx==xlimit)
       break;
     }

     maxx=MAX(maxx,scanx);

    }        
    minx=MAX(self->_vpx,minx);
    maxx=MIN(xlimit,maxx+1);
        
    int *maxAdvance=increase+maxx;

    increase+=minx;
    for(;increase<maxAdvance;increase++)               
     if(*increase!=INT_MAX){
      break;
     }
         
 	int accum=0;

    int *windptr=winding+((increase-self->_increase)<<shiftNumberOfSamples);
    int *windend=windptr+numberOfSamples;
    
    CoverageNode *node;
    for(node=currentCoverage;node!=NULL;){
     CoverageNode *next=node->next;
     node->next=freeCoverage;
     freeCoverage=node;
     node=next;
    }
    currentCoverage=NULL;    

    for(;increase<maxAdvance;){
     int total=accum;
     int coverage=0;

     if(fillRuleMask==1){
      do{       
       total+=*windptr;
       
       coverage+=(total&0x01);

       *windptr++=0;
      }while(windptr<windend);
     }
     else {
      do{
       total+=*windptr;
       
       coverage+=total?1:0;

       *windptr++=0;
      }while(windptr<windend);
     }

     int *advance=increase+1;
     for(;advance<maxAdvance;advance++)
      if(*advance!=INT_MAX){
       break;
      }

	    if(coverage>0){

      if(self->alias)
       coverage=256;
      else
       coverage*=self->samplesWeight;
      
      int scanx=increase-self->_increase;
      
      CoverageNode *node;
      
      if(freeCoverage==NULL)
       node=NSZoneMalloc(NULL,sizeof(CoverageNode));
      else {
       node=freeCoverage;
       freeCoverage=freeCoverage->next;
      }
      node->next=currentCoverage;
      currentCoverage=node;
      node->scanx=scanx;
      node->coverage=coverage;
      node->length=(advance-increase);
     }
     
     windend+=(advance-increase)<<shiftNumberOfSamples;
     windptr=windend-numberOfSamples;

     accum+=*increase;
     *increase=INT_MAX;
     increase=advance;
    }
    
    for(node=currentCoverage;node!=NULL;node=node->next){
#if 0
#warning viewport assert enabled
       if(node->scanx<self->_vpx || node->scanx+node->length>xlimit || scany>=ylimit || scany<self->_vpy){
        NSLog(@"drawing out of viewport, node %d %d %d",node->scanx,scany,node->length);
        NSLog(@"viewport=%d %d %d %d",self->_vpx,self->_vpy,self->_vpwidth,self->_vpheight);
        NSLog(@"xlimit=%d,ylimit=%d",xlimit,ylimit);
        }
#endif
     self->_writeCoverageFunction(surface,mask,paint,node->scanx,scany,node->coverage,node->length,self->_blendFunction);
    }
   }
      
   for(;activeRoot!=NULL;activeRoot=activeRoot->next)
    removeEdgeFromAET(activeRoot);

   CoverageNode *node,*next;
   for(node=freeCoverage;node!=NULL;node=next){
    next=node->next;
    NSZoneFree(NULL,node);
   }
   for(node=currentCoverage;node!=NULL;node=next){
    next=node->next;
    NSZoneFree(NULL,node);    
   }
}

void O2DContextClipAndFillEdges(O2Context_builtin *self,int fillRuleMask){
   O2Image *mask=(self->_clipContext!=nil)?self->_clipContext->_surface:nil;
   O2Surface *surface=O2ContextBuiltinTargetSurface(self);
    
   O2DContextFillEdgesOnSurface(self,surface,mask,self->_paint,fillRuleMask);
}

void O2ContextSetupPaintAndBlendMode(O2Context_builtin *self,O2PaintRef paint,O2BlendMode blendMode) {
   RI_ASSERT(blendMode >= kO2BlendModeNormal && blendMode <= kO2BlendModePlusLighter);
   
   self->_blend_argb8u_PRE=NULL;
   self->_writeCoverage_argb8u_PRE=NULL;
   
   O2ContextSetPaint(self,paint);

   if(O2PaintIsOpaque(self->_paint) && (blendMode==kO2BlendModeNormal))
    blendMode=kO2BlendModeCopy;
   
   switch(blendMode){
   
    case kO2BlendModeNormal:
     self->_blend_argb8u_PRE=O2BlendSpanNormal_8888;
     self->_blend_argb32f_PRE=O2BlendSpanNormal_ffff;
     self->_writeCoverage_argb8u_PRE=O2RasterizeWriteCoverageSpan8888_Normal;
     break;
     
	case kO2BlendModeMultiply:
     self->_blend_argb32f_PRE=O2BlendSpanMultiply_ffff;
     break;
     
	case kO2BlendModeScreen:
     self->_blend_argb32f_PRE=O2BlendSpanScreen_ffff;
	 break;

	case kO2BlendModeOverlay:
     self->_blend_argb32f_PRE=O2BlendSpanOverlay_ffff;
     break;
        
	case kO2BlendModeDarken:
     self->_blend_argb32f_PRE=O2BlendSpanDarken_ffff;
     break;

	case kO2BlendModeLighten:
     self->_blend_argb32f_PRE=O2BlendSpanLighten_ffff;
     break;

	case kO2BlendModeColorDodge:
     self->_blend_argb32f_PRE=O2BlendSpanColorDodge_ffff;
     break;
        
	case kO2BlendModeColorBurn:
     self->_blend_argb32f_PRE=O2BlendSpanColorBurn_ffff;
     break;
        
	case kO2BlendModeHardLight:
     self->_blend_argb32f_PRE=O2BlendSpanHardLight_ffff;
     break;
        
	case kO2BlendModeSoftLight:
     self->_blend_argb32f_PRE=O2BlendSpanSoftLight_ffff;
     break;
        
	case kO2BlendModeDifference:
     self->_blend_argb32f_PRE=O2BlendSpanDifference_ffff;
     break;
        
	case kO2BlendModeExclusion:
     self->_blend_argb32f_PRE=O2BlendSpanExclusion_ffff;
     break;
        
	case kO2BlendModeHue:
     self->_blend_argb32f_PRE=O2BlendSpanHue_ffff;
     break; 
        
	case kO2BlendModeSaturation:
     self->_blend_argb32f_PRE=O2BlendSpanSaturation_ffff;
     break;
        
	case kO2BlendModeColor:
     self->_blend_argb32f_PRE=O2BlendSpanColor_ffff;
     break;
        
	case kO2BlendModeLuminosity:
     self->_blend_argb32f_PRE=O2BlendSpanLuminosity_ffff;
     break;
        
	case kO2BlendModeClear:
     self->_blend_argb8u_PRE=O2BlendSpanClear_8888;
     self->_blend_argb32f_PRE=O2BlendSpanClear_ffff;
     break;

	case kO2BlendModeCopy:
     self->_blend_argb8u_PRE=O2BlendSpanCopy_8888;
     self->_blend_argb32f_PRE=O2BlendSpanCopy_ffff;
     self->_writeCoverage_argb8u_PRE=O2RasterizeWriteCoverageSpan8888_Copy;
     break;

	case kO2BlendModeSourceIn:
     self->_blend_argb8u_PRE=O2BlendSpanSourceIn_8888;
     self->_blend_argb32f_PRE=O2BlendSpanSourceIn_ffff;
     break;

	case kO2BlendModeSourceOut:
     self->_blend_argb32f_PRE=O2BlendSpanSourceOut_ffff;
     break;

	case kO2BlendModeSourceAtop:
     self->_blend_argb32f_PRE=O2BlendSpanSourceAtop_ffff;
     break;

	case kO2BlendModeDestinationOver:
     self->_blend_argb32f_PRE=O2BlendSpanDestinationOver_ffff;
     break;

	case kO2BlendModeDestinationIn:
     self->_blend_argb32f_PRE=O2BlendSpanDestinationIn_ffff;
     break;

	case kO2BlendModeDestinationOut:
     self->_blend_argb32f_PRE=O2BlendSpanDestinationOut_ffff;
     break;

	case kO2BlendModeDestinationAtop:
     self->_blend_argb32f_PRE=O2BlendSpanDestinationAtop_ffff;
     break;

	case kO2BlendModeXOR:
     self->_blend_argb8u_PRE=O2BlendSpanXOR_8888;
     self->_blend_argb32f_PRE=O2BlendSpanXOR_ffff;
     break;

	case kO2BlendModePlusDarker:
     self->_blend_argb32f_PRE=O2BlendSpanPlusDarker_ffff;
     break;

	case kO2BlendModePlusLighter:
     self->_blend_argb8u_PRE=O2BlendSpanPlusLighter_8888;
     self->_blend_argb32f_PRE=O2BlendSpanPlusLighter_ffff;
     break;
   }

   if(self->_writeCoverage_argb8u_PRE!=NULL){
    self->_blendFunction=NULL;
    self->_writeCoverageFunction=self->_writeCoverage_argb8u_PRE;
   }
   else {
    if(self->_blend_argb8u_PRE!=NULL){
     self->_blendFunction=self->_blend_argb8u_PRE;
     self->_writeCoverageFunction=O2RasterizeWriteCoverageSpan8888;
    }
    else {
     self->_blendFunction=self->_blend_argb32f_PRE;
     self->_writeCoverageFunction=O2RasterizeWriteCoverageSpanffff;
    }
   }
}

void O2ContextSetPaint(O2Context_builtin *self,O2PaintRef paint) {
   paint=O2PaintRetain(paint);
   O2PaintRelease(self->_paint);
   self->_paint=paint;
}


@end
