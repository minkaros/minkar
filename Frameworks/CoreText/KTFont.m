/* Copyright (c) 2006-2008 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import "KTFont.h"
#include <objc/runtime.h>
#include <objc/message.h>
#import <Onyx2D/O2Exceptions.h>
#import <Foundation/NSArray.h>

/* AppKit's FreeType font answers this (O2Font_FT.m). */
@interface NSObject (KTFontLongCharacter)
-(CGGlyph)_glyphForLongCharacter:(uint32_t)character;
@end

/* AppKit's NSFont answers this (NSFont.m): the NSFont of a CGFont. */
@interface NSObject (KTFontGraphicsFont)
+(id)_fontWithGraphicsFont:(CGFontRef)font size:(CGFloat)size;
@end

/* CoreGraphics (private): whether a CGFont was made from data. */
extern bool _CGFontIsMadeFromData(CGFontRef font);


@implementation KTFont

-initWithFont:(CGFontRef)font size:(CGFloat)size {
   _font=CGFontRetain(font);
   _unitsPerEm=CGFontGetUnitsPerEm(_font);
   _size=size;
   return self;
}

-initWithUIFontType:(CTFontUIFontType)uiFontType size:(CGFloat)size language:(NSString *)language {
   O2InvalidAbstractInvocation();
   return nil;
}

-(void)dealloc {
   CGFontRelease(_font);
   [super dealloc];
}

/* A CTFont is an NSFont on the reference (toll-free bridged): what apps
   send a font made by CoreText (CTFontCreateForString's, say) and only an
   NSFont answers goes to the NSFont of the same face and size, made once.
   CoreText does not link AppKit: without it there is none. */
static char bridgedFontKey;

static Class nsFontClass(void) {
   static Class cls;
   static BOOL  looked;

   if(!looked){
    cls=NSClassFromString(@"NSFont");
    looked=YES;
   }
   return cls;
}

static BOOL bridgesSelector(SEL selector) {
   Class cls=nsFontClass();

   return cls!=Nil && sel_getName(selector)[0]!='_' && [cls instancesRespondToSelector:selector];
}

-(id)_bridgedNSFont {
   id font=objc_getAssociatedObject(self,&bridgedFontKey);

   if(font==nil && nsFontClass()!=Nil){
    /* A font made from data is its own face: by its name it was the
       installed font of that name (a web page's Roboto subset is
       "Roboto-Regular"), with other glyph numbers. */
    if(_font!=NULL && _CGFontIsMadeFromData(_font) &&
       [nsFontClass() respondsToSelector:@selector(_fontWithGraphicsFont:size:)])
     font=((id (*)(id,SEL,CGFontRef,CGFloat))objc_msgSend)(nsFontClass(),@selector(_fontWithGraphicsFont:size:),_font,[self pointSize]);
    else {
     NSString *name=[(NSString *)CGFontCopyPostScriptName(_font) autorelease];

     font=((id (*)(id,SEL,id,CGFloat))objc_msgSend)(nsFontClass(),@selector(fontWithName:size:),name,[self pointSize]);
    }
    if(font!=nil)
     objc_setAssociatedObject(self,&bridgedFontKey,font,OBJC_ASSOCIATION_RETAIN);
   }
   return font;
}

-(id)forwardingTargetForSelector:(SEL)selector {
   if(bridgesSelector(selector)){
    id font=[self _bridgedNSFont];

    if(font!=nil)
     return font;
   }
   return [super forwardingTargetForSelector:selector];
}

-(BOOL)respondsToSelector:(SEL)selector {
   return [super respondsToSelector:selector] || bridgesSelector(selector);
}

-(CFStringRef)copyName {
   return CGFontCopyFullName(_font);
}

-(CGFloat)pointSize {
	return _size;
}

-(CGFloat)fontSize {
	return _size;
}

/* The font's bounding box, in points. */
-(CGRect)boundingRect {
   CGRect  box=CGFontGetFontBBox(_font);
   CGFloat scale=(_unitsPerEm>0)?_size/_unitsPerEm:0;

   return CGRectMake(box.origin.x*scale,box.origin.y*scale,box.size.width*scale,box.size.height*scale);
}

/* A signed 16-bit value of the 'post' table (font units), or the
   fallback when the font has none. */
static CGFloat postValue(CGFontRef font,size_t offset,CGFloat fallback){
   CFDataRef table=CGFontCopyTableForTag(font,'post');
   CGFloat   result=fallback;

   if(table!=NULL){
    if((size_t)CFDataGetLength(table)>=offset+2){
     const UInt8 *bytes=CFDataGetBytePtr(table);
     result=(int16_t)((bytes[offset]<<8)|bytes[offset+1]);
    }
    CFRelease(table);
   }
   return result;
}

-(CGFloat)ascender {
   CGFloat ascent=CGFontGetAscent(_font);
   
   return (ascent/_unitsPerEm)*_size;
}

// CT descenter is the opposite of the CG one on Cocoa
-(CGFloat)descender {
   CGFloat descent=CGFontGetDescent(_font);
   return -(descent/_unitsPerEm)*_size;
}

-(CGFloat)leading {
   CGFloat leading=CGFontGetLeading(_font);
   
   return (leading/_unitsPerEm)*_size;
}

-(CGFloat)underlineThickness {
   CGFloat units=postValue(_font,10,_unitsPerEm/14.0);
   return (_unitsPerEm>0)?units*_size/_unitsPerEm:1;
}

/* Below the baseline: negative. */
-(CGFloat)underlinePosition {
   CGFloat units=postValue(_font,8,-_unitsPerEm/10.0);
   return (_unitsPerEm>0)?units*_size/_unitsPerEm:-1;
}

-(CGFontRef)_cgFont {
   return _font;
}

-(CGFloat)italicAngle {
   return CGFontGetItalicAngle(_font);
}

-(CGFloat)xHeight {
   CGFloat xHeight=CGFontGetXHeight(_font);

   return (xHeight/_unitsPerEm)*_size;
}

-(CGFloat)capHeight {
   CGFloat capHeight=CGFontGetCapHeight(_font);
   
   return (capHeight/_unitsPerEm)*_size;
}

-(unsigned)numberOfGlyphs {
   return CGFontGetNumberOfGlyphs(_font);
}

-(CGPoint)positionOfGlyph:(CGGlyph)current precededByGlyph:(CGGlyph)previous isNominal:(BOOL *)isNominalp {
   int advancement;
   
   if(previous==0)
    return CGPointMake(0,0);

   *isNominalp=YES;
   CGFontGetGlyphAdvances(_font,&previous,1,&advancement);

   return CGPointMake(((CGFloat)advancement/_unitsPerEm)*_size,0);
}

-(void)getGlyphs:(CGGlyph *)glyphs forCharacters:(const unichar *)characters length:(unsigned)length {
   int i;
   
   for(i=0;i<length;i++){
    uint16_t code=characters[i];
    uint8_t  group=code>>8;
    uint8_t  index=code&0xFF;

    /* Minkar: a surrogate pair: its character's glyph (past U+FFFF, which
       the table below does not hold), the second half none, as CoreText's
       callers expect. */
    if(code>=0xD800 && code<0xDC00 && i+1<length && characters[i+1]>=0xDC00 && characters[i+1]<0xE000){
     uint32_t character=0x10000+((uint32_t)(code-0xD800)<<10)+(characters[i+1]-0xDC00);

     glyphs[i]=[(id)_font respondsToSelector:@selector(_glyphForLongCharacter:)]?
        [(id)_font _glyphForLongCharacter:character]:0;
     glyphs[++i]=0;
     continue;
    }
    if(_twoLevel[group]==NULL)
     glyphs[i]=0;
    else
     glyphs[i]=_twoLevel[group][index];
   }
}

/* Minkar: the advances are read in blocks of 256 glyphs; they were a
   stack array as long as the glyphs, which runs past a thread's stack for
   a text of hundreds of thousands of glyphs. Each glyph's advance is its
   own, so the advancements are the same. */
-(void)getAdvancements:(CGSize *)advancements forGlyphs:(const CGGlyph *)glyphs count:(unsigned)count {
   enum { kAdvanceBlock=256 };
   int      advances[kAdvanceBlock];
   unsigned first,piece;
   
   for(first=0;first<count;first+=piece){
    piece=MIN(count-first,(unsigned)kAdvanceBlock);
    CGFontGetGlyphAdvances(_font,glyphs+first,piece,advances);
    for(unsigned i=0;i<piece;i++){
     advancements[first+i].width=((CGFloat)advances[i]/(CGFloat)_unitsPerEm)*_size;
     advancements[first+i].height=0;
    }
   }
}

-(CGPathRef)createPathForGlyph:(CGGlyph)glyph transform:(CGAffineTransform *)xform {
   O2InvalidAbstractInvocation();
   return nil;
}

@end
