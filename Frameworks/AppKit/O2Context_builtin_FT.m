/* Modifications Copyright (c) 2026 The Minkar contributors */
#import "O2Context_builtin_FT.h"
#import <Onyx2D/O2GraphicsState.h>
#import "O2Font_FT.h"
#import <Onyx2D/O2Paint_color.h>

@implementation O2Context_builtin_FT

+(BOOL)canInitBackingWithContext:(O2Context *)context deviceDictionary:(NSDictionary *)deviceDictionary {
   return YES;
}

-initWithSurface:(O2Surface *)surface flipped:(BOOL)flipped {
   if([super initWithSurface:surface flipped:flipped]==nil)
    return nil;

   return self;
}

-(void)establishFontStateInDeviceIfDirty {
   O2GState *gState=O2ContextCurrentGState(self);
   
   if(gState->_fontIsDirty){
    O2GStateClearFontIsDirty(gState);
   }
}

static O2Paint *paintFromColor(O2ColorRef color) {
   size_t count = O2ColorGetNumberOfComponents(color);
   const O2Float *components = O2ColorGetComponents(color);

   if(count==2)
       return [[O2Paint_color alloc] initWithGray:components[0] alpha:components[1] surfaceToPaintTransform:O2AffineTransformIdentity];
   if(count==4)
       return [[O2Paint_color alloc] initWithRed:components[0] green:components[1] blue:components[2] alpha:components[3] surfaceToPaintTransform:O2AffineTransformIdentity];
    
   return [[O2Paint_color alloc] initWithGray:0 alpha:1 surfaceToPaintTransform:O2AffineTransformIdentity];
}

static void applyCoverageToSpan_lRGBA8888_PRE(O2argb8u *dst,unsigned char *coverageSpan,O2argb8u *src,int length){
   int i;
   
   for(i=0;i<length;i++,src++,dst++){
    int coverage=coverageSpan[i];
    int oneMinusCoverage=inverseCoverage(coverage);
    O2argb8u r=*src;
    O2argb8u d=*dst;
    
    *dst=O2argb8uAdd(O2argb8uMultiplyByCoverage(r , coverage) , O2argb8uMultiplyByCoverage(d , oneMinusCoverage));
   }
}


/* The blend mode onto a span (the result in src): in bytes when the mode
   has a byte version, else in floats (most modes have only that, as the
   rasterizer's fills use them). */
static void blendSpan(O2Context_builtin_FT *self,O2argb8u *src,O2argb8u *dst,int length){
   if(self->_blend_argb8u_PRE!=NULL){
    self->_blend_argb8u_PRE(src,dst,length);
    return;
   }
   if(self->_blend_argb32f_PRE==NULL)
    return;

   /* In pieces of a fixed size: two alloca()s as long as the span (a
      glyph tens of thousands of pixels wide, which a text matrix gives)
      ran past a thread's stack. A blend mode works pixel by pixel, so
      the result is the same. */
   enum { kBlendPiece=256 };
   O2argb32f fsrc[kBlendPiece];
   O2argb32f fdst[kBlendPiece];

   for(int start=0;start<length;start+=kBlendPiece){
    int i,n=MIN(kBlendPiece,length-start);

    for(i=0;i<n;i++){
     fsrc[i]=O2argb32fInit(O2Float32FromByte(src[start+i].r),O2Float32FromByte(src[start+i].g),O2Float32FromByte(src[start+i].b),O2Float32FromByte(src[start+i].a));
     fdst[i]=O2argb32fInit(O2Float32FromByte(dst[start+i].r),O2Float32FromByte(dst[start+i].g),O2Float32FromByte(dst[start+i].b),O2Float32FromByte(dst[start+i].a));
    }
    self->_blend_argb32f_PRE(fsrc,fdst,n);
    for(i=0;i<n;i++)
     src[start+i]=O2argb8uFromO2argb32f(fsrc[i]);
   }
}

/* A glyph's coverage, in the fill color, onto the surface: only what is
   inside the clip's rectangle (the context's viewport, in the surface's
   coordinates, as fills use it). Clipping paths beyond that rectangle are
   not applied to text. */
static void drawFreeTypeBitmap(O2Context_builtin_FT *self,O2Surface *surface,FT_Bitmap *bitmap,int x,int y,O2Paint *paint){
   int            width=bitmap->width;
   int            row,height=bitmap->rows;
   int            left=MAX(x,self->_vpx),right=MIN(x+width,self->_vpx+self->_vpwidth);
   int            top=self->_vpy,bottom=self->_vpy+self->_vpheight;
   /* Each row in pieces of a fixed size: two alloca()s as wide as the
      glyph's bitmap (tens of thousands of pixels with a text matrix), made
      before it was known to fall inside, ran past a thread's stack. The
      surface, the paint and the coverage are read by pixel, so the result
      is the same. */
   enum { kRowPiece=256 };
   O2argb8u       dstBuffer[kRowPiece];
   O2argb8u       srcBuffer[kRowPiece];

   if(left>=right)
    return;

   for(row=0;row<height;row++,y++){
    if(y<top || y>=bottom)
     continue;

    for(int start=left;start<right;start+=kRowPiece){
     unsigned char *coverage=bitmap->buffer+row*bitmap->pitch+(start-x);
     int            length=MIN(kRowPiece,right-start);
     int            column=start;
     O2argb8u      *dst=dstBuffer;
     O2argb8u      *src=srcBuffer;
     O2argb8u      *direct;

     direct=surface->_read_argb8u(surface,column,y,dst,length);
     if(direct!=NULL)
      dst=direct;

     while(length>0){
      int chunk=O2PaintReadSpan_argb8u_PRE(paint,column,y,src,length);

      if(chunk<0)
       chunk=-chunk;
      else {
       blendSpan(self,src,dst,chunk);
       applyCoverageToSpan_lRGBA8888_PRE(dst,coverage,src,chunk);
       if(direct==NULL)
        O2SurfaceWriteSpan_argb8u_PRE(surface,column,y,dst,chunk);
      }
      coverage+=chunk;
      length-=chunk;
      column+=chunk;
      src+=chunk;
      dst+=chunk;
     }
    }
   }
}

/* Each glyph at the pen, the pen moved by its advance: the one given
   (text space, as CGContextShowGlyphsWithAdvances takes them) or else the
   font's; the text position moves as far. */
-(void)showGlyphs:(const O2Glyph *)glyphs advances:(const O2Size *)advances count:(unsigned)count {
   /* Minkar: no glyphs, nothing drawn and the pen where it was; they
      were read from address 0. (No advances is the font's, below.) */
   if(glyphs==NULL)
    return;

   O2AffineTransform transform=O2ContextGetUserSpaceToDeviceSpaceTransform(self);
   O2GState         *gState=O2ContextCurrentGState(self);
   O2Paint          *paint=paintFromColor(gState->_fillColor);
   // FIXME: _textTransform no longer exists--is this line still needed?
   //transform = O2AffineTransformConcat(gState->_textTransform, transform);
   O2Point           point=O2PointApplyAffineTransform(
   	NSMakePoint(_textMatrix.tx,_textMatrix.ty),transform);

   [self establishFontStateInDeviceIfDirty];

   O2Font_FT *font=(O2Font_FT *)gState->_font;
   FT_Face    face=[font face];

   unsigned   i;
   FT_Error   ftError;
   O2Surface *surface=O2ContextBuiltinTargetSurface(self);
   
   if(face==NULL){
    NSLog(@"face is NULL");
    /* Minkar: the paint made above is let go here too: each text drawn
       with no font kept one. */
    O2PaintRelease(paint);
    return;
   }

   FT_GlyphSlot slot=face->glyph;

   /* Minkar: the face is this thread's until its glyphs are drawn: its
      size, transform and glyph slot are the face's, and a font made from
      data is drawn on several threads at once (WebRender's). */
   [font lockFace];
   [font setPixelSize:gState->_pointSize];

   /* Minkar: the glyphs drawn as the text matrix and the CTM make them
    * (a page drawn smaller, as a thumbnail, or larger, or a PDF's text
    * scaled by Tm), as their positions already were: text space to
    * device space, made FreeType's (its y up, the surface's down). A
    * plain flip alone (a flipped view's) keeps the glyphs upright, as
    * before. */
   O2AffineTransform textLinear=_textMatrix;
   textLinear.tx=textLinear.ty=0;
   O2AffineTransform m=O2AffineTransformConcat(textLinear,transform);
   FT_Matrix ftMatrix;
   O2Float   xx=m.a,xy=m.c,yx=-m.b,yy=-m.d;

   if(xy==0 && yx==0 && xx>0 && yy<0)
    yy=-yy;
   ftMatrix.xx=(FT_Fixed)(xx*65536.0);
   ftMatrix.xy=(FT_Fixed)(xy*65536.0);
   ftMatrix.yx=(FT_Fixed)(yx*65536.0);
   ftMatrix.yy=(FT_Fixed)(yy*65536.0);
   BOOL transformed=(ftMatrix.xx!=65536 || ftMatrix.yy!=65536 || ftMatrix.xy!=0 || ftMatrix.yx!=0);
   if(transformed)
    FT_Set_Transform(face,&ftMatrix,NULL);

   /* Minkar: with subpixel positioning allowed and asked for
    * (CGContextSetShouldSubpixelPositionFonts), a glyph is rendered
    * shifted by the fraction of a pixel it starts at, and the pen moves
    * by the exact advance; else at whole pixels, as before. */
   BOOL subpixel=O2ContextGetDrawsGlyphsAtSubpixelPositions(self);

   for(i=0;i<count;i++){
    O2Float x=subpixel?floor(point.x):(int)point.x;

    if(subpixel){
     FT_Vector delta={ (FT_Pos)((point.x-x)*64),0 };

     FT_Set_Transform(face,transformed?&ftMatrix:NULL,&delta);
    }
    ftError=FT_Load_Glyph(face,glyphs[i],FT_LOAD_DEFAULT);
    if(ftError){
     /* Minkar: said once per font: a glyph number of another font (one
        found by name instead of the one made from data) drew nothing. */
     static O2Font_FT *lastMissing;

     if(lastMissing!=font){
      lastMissing=font;
      NSLog(@"O2Context: glyph %u of font %@ (%ld glyphs) not drawn: FreeType error %d",
            (unsigned)glyphs[i],[(NSString *)O2FontCopyFullName(font) autorelease],(long)face->num_glyphs,ftError);
     }
     continue;
    }
      
    ftError=FT_Render_Glyph(face->glyph,FT_RENDER_MODE_NORMAL);
    if(ftError)
     continue;
      
    drawFreeTypeBitmap(self,surface,&slot->bitmap,x+slot->bitmap_left,point.y-slot->bitmap_top,paint);

    if(advances!=NULL){
     point.x += m.a*advances[i].width+m.c*advances[i].height;
     point.y += m.b*advances[i].width+m.d*advances[i].height;
    }
    else if(transformed){
     point.x += slot->advance.x/64.0;
     point.y -= slot->advance.y/64.0;
    }
    else if(subpixel)
     point.x += slot->linearHoriAdvance/65536.0;
    else
     point.x += slot->advance.x >> 6;
   }
   if(subpixel || transformed)
    FT_Set_Transform(face,NULL,NULL);
   [font unlockFace];
   
   O2PaintRelease(paint);

   if(advances!=NULL){
    for(i=0;i<count;i++){
     _textMatrix.tx += advances[i].width;
     _textMatrix.ty += advances[i].height;
    }
    return;
   }

   /* Minkar: the font's advances are summed a block at a time, in a
      block of fixed size, in the order they were summed whole. The block
      was a stack array of count advances, as long as the caller's text:
      millions of glyphs ran the thread out of stack (a secondary thread's
      512 KiB at 131072), and a count of 0 made an array of none. 256 is
      the block's own size, 1 KiB of stack: no allocation that may fail. */
   enum { advanceBlock=256 };
   int     glyphAdvances[advanceBlock];
   O2Float total=0;
   unsigned done;

   for(done=0;done<count;){
    unsigned block=MIN(count-done,(unsigned)advanceBlock);
    unsigned k;

    O2FontGetGlyphAdvances(font,glyphs+done,block,glyphAdvances);
    for(k=0;k<block;k++)
     total+=glyphAdvances[k];
    done+=block;
   }

   total=(total/O2FontGetUnitsPerEm(font))*gState->_pointSize;
   
   //FIXME: _textTransform no longer exists--are these lines still needed?
   //O2ContextCurrentGState(self)->_textTransform.tx+=total;
   //O2ContextCurrentGState(self)->_textTransform.ty+=0;
   _textMatrix.tx += total;
}

@end
