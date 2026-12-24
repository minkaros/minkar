/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSGlyphInfo.h>
#import <AppKit/NSRaise.h>

#import <Foundation/NSValue.h>
#import <objc/runtime.h>

static char glyphKey,fontKey,baseStringKey;

@implementation NSGlyphInfo

-initWithCharacterIdentifier:(NSUInteger)identifier collection:(NSCharacterCollection)collection glyphName:(NSString *)glyphName {
   _identifier=identifier;
   _collection=collection;
   _glyphName=[glyphName copy];
   return self;
}

-(void)dealloc {
   [_glyphName release];
   [super dealloc];
}

+(NSGlyphInfo *)glyphInfoWithCharacterIdentifier:(NSUInteger)identifier collection:(NSCharacterCollection)collection baseString:(NSString *)baseString {
   NSUnimplementedMethod();
   return nil;
}

+(NSGlyphInfo *)glyphInfoWithGlyph:(NSGlyph)glyph forFont:(NSFont *)font baseString:(NSString *)baseString {
   NSUnimplementedMethod();
   return nil;
}

/* The font's glyph of that name, standing for baseString (the characters
   it replaces, as NSGlyphInfoAttributeName's range): nil when the font has
   no glyph of that name, as the documentation allows. The glyph, the font
   and the string are kept beside the object (NSGlyphInfo's instance
   variables do not change). */
+(NSGlyphInfo *)glyphInfoWithGlyphName:(NSString *)glyphName forFont:(NSFont *)font baseString:(NSString *)baseString {
   NSGlyph      glyph;
   NSGlyphInfo *result;

   if(glyphName==nil || font==nil || baseString==nil)
    return nil;
   glyph=[font glyphWithName:glyphName];
   if(glyph==0 || glyph>=[font numberOfGlyphs])
    return nil;
   result=[[[self alloc] initWithCharacterIdentifier:0 collection:0 glyphName:glyphName] autorelease];
   objc_setAssociatedObject(result,&glyphKey,[NSNumber numberWithUnsignedInt:glyph],OBJC_ASSOCIATION_RETAIN);
   objc_setAssociatedObject(result,&fontKey,font,OBJC_ASSOCIATION_RETAIN);
   objc_setAssociatedObject(result,&baseStringKey,baseString,OBJC_ASSOCIATION_COPY);
   return result;
}

/* Minkar: the glyph and the font it was made for, for the text system. */
-(NSGlyph)_glyph {
   return [objc_getAssociatedObject(self,&glyphKey) unsignedIntValue];
}

-(NSFont *)_font {
   return objc_getAssociatedObject(self,&fontKey);
}

-(NSString *)_baseString {
   return objc_getAssociatedObject(self,&baseStringKey);
}

/* Immutable: a copy is the object itself (an attribute's value may be
   copied with its string). */
-copyWithZone:(NSZone *)zone {
   return [self retain];
}

-(NSUInteger)characterIdentifier {
   return _identifier;
}

-(NSCharacterCollection)characterCollection {
   return _collection;
}

-(NSString *)glyphName {
   return _glyphName;
}

@end
