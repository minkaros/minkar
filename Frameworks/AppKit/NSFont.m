/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
   Copyright (c) 2022-2024 Zoe Knox <zoe@ravynsoft.com>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <sys/param.h>
#import <AppKit/NSFont.h>
#import <AppKit/KTFont.h>
#include <math.h>
#import <AppKit/NSFontDescriptor.h>
#import <AppKit/NSFontFamily.h>
#import <AppKit/NSFontTypeface.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSGraphicsContextFunctions.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Foundation/NSKeyedArchiver.h>
#import <AppKit/NSRaise.h>
#import "NSAppKitSecureDecoding.h"
#import <Foundation/NSAffineTransform.h>

#import <Onyx2D/O2Font.h>

FOUNDATION_EXPORT char *NSUnicodeToSymbol(const unichar *characters,unsigned length,
  BOOL lossy,unsigned *resultLength,NSZone *zone);

/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause).
   MINKAR-INTERFACE-UNSOURCED: the string; the documentation gives the
   name, not the string. It holds its own name. See Docs/Licensing.md. */
NSString *const NSFontSetChangedNotification=@"NSFontSetChangedNotification";

@implementation NSNibFontNameTranslator
// It seems the default mapping should really go to some platform specific place
-(NSString *)translateToNibFontName:(NSString *)name {
        NSString *displayName = [O2Font displayNameForPostscriptName:name];
        if([displayName isEqual:@"Inter-Regular"])
                return[O2Font postscriptNameForDisplayName:@"Helvetica"];
        if([displayName isEqual:@"Inter-Bold"])
                return @"Helvetica-Bold";
        if([displayName isEqual:@"Inter-Italic"])
                return @"Helvetica-Oblique";
        if([displayName isEqual:@"Inter-Bold Italic"])
                return @"Helvetica-BoldOblique";

        if([displayName isEqual:@"Nimbus Roman-Regular"])
                return @"Times-Roman";
        if([displayName isEqual:@"Agave-Regular"])
                return @"Courier";

        return name;
}

-(NSString *)translateFromNibFontName:(NSString *)name {
        NSString *displayName = [O2Font displayNameForPostscriptName:name];

        if ([name isEqual:@"Helvetica"] || [name isEqual:@".AppleSystemUIFont"])
                return [O2Font postscriptNameForDisplayName:@"Inter-Regular"];
        if([name isEqual:@"Helvetica-Bold"] || [name isEqual:@".AppleSystemUIFontBold"])
                return [O2Font postscriptNameForDisplayName:@"Inter-Bold"];
        if([name isEqual:@"Helvetica-Oblique"])
                return [O2Font postscriptNameForDisplayName:@"Inter-Italic"];
        if([name isEqual:@"Helvetica-BoldOblique"])
                return [O2Font postscriptNameForDisplayName:@"Inter-Bold Italic"];

        if([name isEqual:@"Times-Roman"])
                return [O2Font postscriptNameForDisplayName:@"Nimbus Roman-Regular"];
        if([name isEqual:@"Ohlfs"])
                return [O2Font postscriptNameForDisplayName:@"Agave-Regular"];
        if([name isEqual:@"Courier"])
                return [O2Font postscriptNameForDisplayName:@"Agave-Regular"];

        if([name isEqual:@"LucidaGrande"])
                return [O2Font postscriptNameForDisplayName:@"URW Bookman-Light"];
        if([name isEqual:@"LucidaGrande-Bold"])
                return [O2Font postscriptNameForDisplayName:@"URW Bookman-Demi"];

    // Special fonts used by Xcode 5 when compiling some xibs
        if([name isEqual:@".LucidaGrandeUI"])
                return [O2Font postscriptNameForDisplayName:@"URW Bookman-Light"];
        if([name isEqual:@".LucidaGrandeUI-Bold"])
                return [O2Font postscriptNameForDisplayName:@"URW Bookman-Demi"];

        if([name isEqual:@"HelveticaNeue-CondensedBold"])
                return [O2Font postscriptNameForDisplayName:@"Inter-Bold"];
        if([name isEqual:@"HelveticaNeue-Bold"])
                return [O2Font postscriptNameForDisplayName:@"Inter-Bold"];
        if([name isEqual:@"HelveticaNeue-Regular"])
                return [O2Font postscriptNameForDisplayName:@"Inter-Regular"];

        return name;
}

@end

/* A font whose digits advance by the widest digit's width. Kept apart
   from the font cache, which holds the plain fonts. */
@interface NSFont_monospacedDigits : NSFont {
   CGGlyph _digits[10];
   CGFloat _digitAdvance;
}
+(NSFont *)fontWithFont:(NSFont *)font;
@end

@implementation NSFont

static NSNibFontNameTranslator* _nibFontTranslator = nil;

static unsigned _fontCacheCapacity=0;
static unsigned _fontCacheSize=0;
static NSFont **_fontCache=NULL;

static NSLock *_cacheLock=nil;

+(void)initialize {
   if(self==[NSFont class]){
    _fontCacheCapacity=4;
    _fontCacheSize=0;
    _fontCache=NSZoneMalloc([self zone],sizeof(NSFont *)*_fontCacheCapacity);
           _nibFontTranslator = [[NSNibFontNameTranslator alloc] init];
       _cacheLock = [[NSLock alloc] init];
   }
}

+(unsigned long)_cacheIndexOfFontWithName:(NSString *)name size:(CGFloat)size {
   unsigned long i;

   for(i=0;i<_fontCacheSize;i++){
    NSFont *check=_fontCache[i];

    if(check!=nil && [[check fontName] isEqualToString:name] && [check pointSize]==size)
     return i;
   }

   return NSNotFound;
}

+(NSFont *)cachedFontWithName:(NSString *)name size:(CGFloat)size {

    NSFont *font = nil;
    [_cacheLock lock];
    unsigned long i=[self _cacheIndexOfFontWithName:name size:size];

    font = (i==NSNotFound)?(NSFont *)nil:_fontCache[i];
    [_cacheLock unlock];
    return font;
}

+(void)addFontToCache:(NSFont *)font {

        if (font == nil) {
                return;
        }
   unsigned long i;

    [_cacheLock lock];
   for(i=0;i<_fontCacheSize;i++){
    if(_fontCache[i]==nil){
     _fontCache[i]=font;
        [_cacheLock unlock];
     return;
    }
   }

   if(_fontCacheSize>=_fontCacheCapacity){
    _fontCacheCapacity*=2;
    _fontCache=NSZoneRealloc([self zone],_fontCache,sizeof(NSFont *)*_fontCacheCapacity);
   }
   _fontCache[_fontCacheSize++]=font;
    [_cacheLock unlock];
}

/* Minkar: the font itself, not the first one of its name and size: a font
   outside the cache (one made from a CTFont of data, named as an installed
   font) took the installed font's entry away when it went, and a second
   font of one name left its own entry pointing at freed memory. */
+(void)removeFontFromCache:(NSFont *)font {
   unsigned long i;

    [_cacheLock lock];
   for(i=0;i<_fontCacheSize;i++)
    if(_fontCache[i]==font)
     _fontCache[i]=nil;
    [_cacheLock unlock];
}

/* The reference's sizes: 13 for the system font, 11 small, 10 for
   labels; a size of 0 asks for the one of the font's kind. */
+(CGFloat)systemFontSize {
   return 13.0;
}

+(CGFloat)smallSystemFontSize {
   return 11.0;
}

+(CGFloat)labelFontSize {
   return 10.0;
}

+(CGFloat)systemFontSizeForControlSize:(NSControlSize)size {
   switch(size){
    default:
    case NSRegularControlSize:
     return 13.0;

    case NSSmallControlSize:
     return 11.0;

    case NSMiniControlSize:
     return 9.0;
   }
}

+(NSFont *)_uiFontOfType:(CTFontUIFontType)type size:(CGFloat)size fallbackName:(NSString *)fallbackName
{
    NSFont *result = nil;
    CTFontRef ctFont=CTFontCreateUIFontForLanguage(type,size,nil);
    if (ctFont) {
        NSString *name=(NSString *)CTFontCopyFullName(ctFont);
        size=CTFontGetSize(ctFont);

        result=[NSFont fontWithName:name size:size];

        CFRelease(ctFont);
        [name release];
    } else {
        result = [NSFont fontWithName:[O2Font postscriptNameForDisplayName:fallbackName] size:size];
    }
    O2FontLog(@"asked for type: %d got font: %@", type, result);
    return result;
}

+(NSFont *)boldSystemFontOfSize:(CGFloat)size {
    NSFont *font = [self systemFontOfSize:size];
    return [[NSFontManager sharedFontManager] convertFont:font toHaveTrait:NSBoldFontMask];
}

+(NSFont *)controlContentFontOfSize:(CGFloat)size {
    return [self _uiFontOfType:kCTFontControlContentFontType size:(size<=0)?[self systemFontSize]:size fallbackName:@"Inter-Regular"];
}

+(NSFont *)labelFontOfSize:(CGFloat)size {
    return [self _uiFontOfType:kCTFontLabelFontType size:(size<=0)?[self labelFontSize]:size fallbackName:@"Inter-Regular"];
}

+(NSFont *)menuFontOfSize:(CGFloat)size {
    return [self _uiFontOfType:kCTFontMenuItemFontType size:size fallbackName:@"Inter-Regular"];
}

+(NSFont *)menuBarFontOfSize:(CGFloat)size {
    return [self _uiFontOfType:kCTFontMenuTitleFontType size:size fallbackName:@"Inter-Regular"];
}

+(NSFont *)messageFontOfSize:(CGFloat)size {
    return [self _uiFontOfType:kCTFontSystemFontType size:(size<=0)?[self systemFontSize]:size fallbackName:@"Inter-Regular"];
}

+(NSFont *)paletteFontOfSize:(CGFloat)size {
    return [self _uiFontOfType:kCTFontPaletteFontType size:(size<=0)?[self smallSystemFontSize]:size fallbackName:@"Inter-Regular"];
}

+(NSFont *)systemFontOfSize:(CGFloat)size {
   return [self messageFontOfSize:size];
}

const NSFontWeight NSFontWeightUltraLight=-0.8;
const NSFontWeight NSFontWeightThin=-0.6;
const NSFontWeight NSFontWeightLight=-0.4;
const NSFontWeight NSFontWeightRegular=0;
const NSFontWeight NSFontWeightMedium=0.23;
const NSFontWeight NSFontWeightSemibold=0.3;
const NSFontWeight NSFontWeightBold=0.4;
const NSFontWeight NSFontWeightHeavy=0.56;
const NSFontWeight NSFontWeightBlack=0.62;

/* Inter's face for a weight, the nearest of the API's weights. */
static NSString *interFaceForWeight(NSFontWeight weight){
   static const struct { CGFloat weight; const char *face; } faces[]={
    {-0.8,"Inter-Thin"},{-0.6,"Inter-ExtraLight"},{-0.4,"Inter-Light"},{0,"Inter-Regular"},
    {0.23,"Inter-Medium"},{0.3,"Inter-SemiBold"},{0.4,"Inter-Bold"},{0.56,"Inter-ExtraBold"},{0.62,"Inter-Black"},
   };
   size_t i,best=3;

   for(i=0;i<sizeof(faces)/sizeof(faces[0]);i++)
    if(fabs(faces[i].weight-weight)<fabs(faces[best].weight-weight))
     best=i;
   return [NSString stringWithUTF8String:faces[best].face];
}

+(NSFont *)systemFontOfSize:(CGFloat)fontSize weight:(NSFontWeight)weight {
   NSFont *font;

   if(fontSize<=0)
    fontSize=[self systemFontSize];
   font=[NSFont fontWithName:[O2Font postscriptNameForDisplayName:interFaceForWeight(weight)] size:fontSize];
   return (font!=nil)?font:[self systemFontOfSize:fontSize];
}

/* The system font with its digits all as wide as the widest (Inter's
   are proportional). */
+(NSFont *)monospacedDigitSystemFontOfSize:(CGFloat)fontSize weight:(NSFontWeight)weight {
   NSFont *font=[self systemFontOfSize:fontSize weight:weight];

   return [NSFont_monospacedDigits fontWithFont:font];
}

/* Agave has a regular and a bold face. */
+(NSFont *)monospacedSystemFontOfSize:(CGFloat)fontSize weight:(NSFontWeight)weight {
   NSFont *font;

   if(fontSize<=0)
    fontSize=[self systemFontSize];
   font=[NSFont fontWithName:[O2Font postscriptNameForDisplayName:(weight>=NSFontWeightSemibold)?@"Agave-Bold":@"Agave-Regular"] size:fontSize];
   return (font!=nil)?font:[self userFixedPitchFontOfSize:fontSize];
}

+(NSFont *)titleBarFontOfSize:(CGFloat)size {
    return [self boldSystemFontOfSize:size];
}

+(NSFont *)toolTipsFontOfSize:(CGFloat)size {
    return [self _uiFontOfType:kCTFontToolTipFontType size:(size<=0)?[self smallSystemFontSize]:size fallbackName:@"Inter-Regular"];
}

+(NSFont *)userFontOfSize:(CGFloat)size {
   return [NSFont fontWithName:[O2Font postscriptNameForDisplayName:@"Inter-Regular"] size:(size<=0)?12.0:size];
}

/* The user's fixed-pitch font: the NSFixedPitchFont default (a
 * PostScript name) at NSFixedPitchFontSize when size is 0, as on the
 * reference platform; without them, Agave, the system's fixed-pitch
 * font (/System/Library/Fonts), and the system font if neither is
 * installed. */
+(NSFont *)userFixedPitchFontOfSize:(CGFloat)size {
   NSUserDefaults *defaults=[NSUserDefaults standardUserDefaults];
   NSString *name=[defaults stringForKey:@"NSFixedPitchFont"];
   NSFont *font=nil;

   if(size==0) {
      float saved=[defaults floatForKey:@"NSFixedPitchFontSize"];
      size=(saved>0)?saved:12.0;
   }
   if([name length]==0)
      name=@"Agave-Regular";
   font=[NSFont fontWithName:[O2Font postscriptNameForDisplayName:name] size:size];
   if(font==nil)
      font=[NSFont fontWithName:[O2Font postscriptNameForDisplayName:@"Inter-Regular"] size:size];
   return font;
}

+(void)setUserFont:(NSFont *)value {
   NSUnimplementedMethod();
}

+(void)setUserFixedPitchFont:(NSFont *)value {
   NSUserDefaults *defaults=[NSUserDefaults standardUserDefaults];

   if(value==nil) {
      [defaults removeObjectForKey:@"NSFixedPitchFont"];
      [defaults removeObjectForKey:@"NSFixedPitchFontSize"];
   } else {
      [defaults setObject:[value fontName] forKey:@"NSFixedPitchFont"];
      [defaults setFloat:[value pointSize] forKey:@"NSFixedPitchFontSize"];
   }
}

+(NSArray *)preferredFontNames
{
    return [O2Font preferredFontNames];
}

+(void)setPreferredFontNames:(NSArray *)fontNames
{
    [O2Font setPreferredFontNames:fontNames];
}


-(void)encodeWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
     [coder encodeObject:[[NSFont nibFontTranslator] translateToNibFontName:_name] forKey:@"NSName"];
     [coder encodeFloat:_pointSize forKey:@"NSSize"];
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"%@ can not encodeWithCoder:%@",[self class],[coder class]];
   }
}

/* The documentation of NSSecureCoding: initWithCoder: reads the name as
   a string and bounds the size. */
+(BOOL)supportsSecureCoding {
   return YES;
}

/* Every font is archived as an NSFont (the monospaced-digits one as the
   font it is made from: its name and size). */
-(Class)classForKeyedArchiver {
   return [NSFont class];
}

/* The largest size read from an archive (Minkar's own bound: no font is
   drawn that large, and the size sizes the glyph caches). */
#define MAX_DECODED_FONT_SIZE 16384

-initWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
    NSString *fontName=[coder decodeObjectOfClass:[NSString class] forKey:@"NSName"];
    float     size=[coder decodeFloatForKey:@"NSSize"];
    NSString *name;
    NSFont   *realFont=nil;

    // int                flags=[keyed decodeIntForKey:@"NSfFlags"]; // ?

    if(fontName==nil || [fontName length]==0 || !isfinite(size) || size>MAX_DECODED_FONT_SIZE ||
       NSAppKitDecodingHasFailed(coder)){
     NSAppKitDecodingFailed(coder,@"The font's name or size could not be read");
    }
    else {
     name=[[NSFont nibFontTranslator] translateFromNibFontName:fontName];
     /* fontWithName:size: takes a size of 0 or less as the default one. */
     realFont=[NSFont fontWithName:(name!=nil)?name:fontName size:size];
     /* A font that is not installed: the user's font at that size, so that
        a document that names it can still be read (Minkar's choice). */
     if(realFont==nil)
      realFont=[NSFont userFontOfSize:size];
     O2FontLog(@"coded font name: %@ translated font name: %@ rendered font: %@", fontName, name, realFont);
    }
    [self dealloc];
    return [realFont retain];
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"%@ can not initWithCoder:%@",[self class],[coder class]];
   }
   return nil;
}


-initWithName:(NSString *)name size:(CGFloat)size {
   _name=[name copy];
   _pointSize=size;
   _matrix[0]=_pointSize;
   _matrix[1]=0;
   _matrix[2]=0;
   _matrix[3]=_pointSize;
   _matrix[4]=0;
   _matrix[5]=0;

   if([_name isEqualToString:@"Symbol"])
    _encoding=NSSymbolStringEncoding;
   else
    _encoding=NSUnicodeStringEncoding;

        _cgFont=CGFontCreateWithFontName((CFStringRef)_name);
        if (_cgFont) {
                _ctFont=CTFontCreateWithGraphicsFont(_cgFont,_pointSize,NULL,NULL);
                [[self class] addFontToCache:self];
        O2FontLog(@"name: %@ _cgFont: %@ _ctFont: %@", name, _cgFont, (id)_ctFont);
        } else {
                [self release];
                self = nil;
        }
        return self;
}

/* Minkar (private, CoreText's KTFont asks for it): the NSFont of a font
   made from data (a web page's, a document's), its own face. By its name
   it was the installed font of that name (a page's Roboto subset is
   "Roboto-Regular"), whose glyph numbers are not the subset's. It is not
   put in the cache, which finds fonts by name. */
-(id)_initWithGraphicsFont:(CGFontRef)cgFont size:(CGFloat)size {
   if(cgFont==NULL){
    [self release];
    return nil;
   }
   _name=(NSString *)CGFontCopyPostScriptName(cgFont);
   if(_name==nil)
    _name=@"";
   _pointSize=(size>0)?size:12;
   _matrix[0]=_pointSize;
   _matrix[1]=0;
   _matrix[2]=0;
   _matrix[3]=_pointSize;
   _matrix[4]=0;
   _matrix[5]=0;
   _encoding=NSUnicodeStringEncoding;
   _cgFont=CGFontRetain(cgFont);
   _ctFont=CTFontCreateWithGraphicsFont(_cgFont,_pointSize,NULL,NULL);
   return self;
}

+(NSFont *)_fontWithGraphicsFont:(CGFontRef)cgFont size:(CGFloat)size {
   return [[[NSFont alloc] _initWithGraphicsFont:cgFont size:size] autorelease];
}

-(void)dealloc {
   [[self class] removeFontFromCache:self];

   [_name release];
   CGFontRelease(_cgFont);
   if(_ctFont!=NULL)
    CFRelease(_ctFont);
   [super dealloc];
}

+(NSFont *)fontWithName:(NSString *)name size:(CGFloat)size {
   NSFont *result;

   if(name==nil)
    [NSException raise:NSInvalidArgumentException format:@"-[%@ %s] name==nil",self,sel_getName(_cmd)];

        // Name can be PS name or a display name - internally we want a PS name - that's what Cocoa is doing
        name = [O2Font postscriptNameForFontName:name];

   // Minkar: 0 (or less) is the default size, 12, as on the reference
   // platform; it made a font of size 0, and text of no height.
   if(size<=0)
    size=12;

   result=[self cachedFontWithName:name size:size];

    if(result==nil) {
        result=[[[NSFont alloc] initWithName:name size:size] autorelease];
    }

   return result;
}

+(NSFont *)fontWithName:(NSString *)name matrix:(const CGFloat *)matrix {
   return [self fontWithName:name size:matrix[0]];
}

+(NSFont *)fontWithDescriptor:(NSFontDescriptor *)descriptor size:(CGFloat)size {
        // Minkar: 0 is the descriptor's own size, as on the reference
        // platform (TextMate's status bar asks for its font this way).
        if(size<=0)
                size=[descriptor pointSize];

        NSDictionary* attributes = [descriptor fontAttributes];
        NSString* fontName = [attributes objectForKey: NSFontNameAttribute];
        if (fontName) {
                return [NSFont fontWithName: fontName size: size];
        }

        NSString* fontFamily = [attributes objectForKey: NSFontFamilyAttribute];

        if (fontFamily) {
                NSFontManager* fontMgr = [NSFontManager sharedFontManager];

                NSArray* matchingFonts = [fontMgr availableMembersOfFontFamily: fontFamily];

                if ([matchingFonts count] == 1) {
                        // won't find anything better than this
                        NSArray* members = [matchingFonts objectAtIndex: 0];
                        return [NSFont fontWithName: [members objectAtIndex: 0] size: size];
                } else {
                        // Let's hope that we've got more to go on.
                        NSString* fontFace = [attributes objectForKey: NSFontFaceAttribute];
                        if (fontFace != nil) {
                                int i = 0;
                                for (i = 0; i < [matchingFonts count]; i++) {
                                        NSArray* members = [matchingFonts objectAtIndex: i];
                                        NSString* candidateFace = [members objectAtIndex: 1];
                                        if ([candidateFace isEqualToString: fontFace]) {
                                                return [NSFont fontWithName: [members objectAtIndex: 0] size: size];
                                        }
                                }
                        } else {
                                // just take the first one
                                NSArray* members = [matchingFonts objectAtIndex: 0];
                                return [NSFont fontWithName: [members objectAtIndex: 0] size: size];
                        }

                }
        }
        NSLog(@"unable to match font descriptor: %@", descriptor);
        return nil;
}

/* A font from a descriptor and a text transform (iTerm2 makes its
   terminal font with a nil transform). A nil transform is the descriptor's
   size, unscaled; otherwise the size is the transform's scale, as
   fontWithName:matrix: takes it from the matrix (fonts here are drawn
   unskewed and unrotated). */
+(NSFont *)fontWithDescriptor:(NSFontDescriptor *)descriptor size:(CGFloat)size textTransform:(NSAffineTransform *)transform {
   if(transform!=nil && size<=0){
    NSAffineTransformStruct fields=[transform transformStruct];

    size=fields.m11;
   }
   return [self fontWithDescriptor:descriptor size:size];
}

+(NSFont *)fontWithDescriptor:(NSFontDescriptor *)descriptor textTransform:(NSAffineTransform *)transform {
   return [self fontWithDescriptor:descriptor size:0 textTransform:transform];
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

/* Minkar: the same face at another size (API 23; written from the session's
   knowledge of the public page for NSFont fontWithSize:, without network
   access to fetch it; to be checked by the audit). A size of 0 or less keeps
   the receiver's, as fontWithDescriptor:size: keeps the descriptor's. A
   font with digits of one width stays so; a font made from data (outside
   the cache, which holds the installed fonts by name) keeps its own face,
   not the installed font of its name. */
-(NSFont *)fontWithSize:(CGFloat)fontSize {
   BOOL          cached=NO;
   unsigned long i;

   if(fontSize<=0 || fontSize==_pointSize)
    return [[self retain] autorelease];

   if([self isKindOfClass:[NSFont_monospacedDigits class]])
    return [NSFont_monospacedDigits fontWithFont:[NSFont fontWithName:_name size:fontSize]];

   [_cacheLock lock];
   for(i=0;i<_fontCacheSize;i++)
    if(_fontCache[i]==self){
     cached=YES;
     break;
    }
   [_cacheLock unlock];

   if(!cached && _cgFont!=NULL)
    return [NSFont _fontWithGraphicsFont:_cgFont size:fontSize];

   return [NSFont fontWithName:_name size:fontSize];
}

-(CGFloat)pointSize {
   return _pointSize;
}

-(NSString *)fontName {
   return _name;
}

-(const CGFloat *)matrix {
   return _matrix;
}

-(NSAffineTransform *)textTransform {
   NSAffineTransform      *result=[NSAffineTransform transform];
   NSAffineTransformStruct fields={
    _matrix[0],_matrix[1],_matrix[2],
    _matrix[3],_matrix[4],_matrix[5],
   };

   [result setTransformStruct:fields];

   return result;
}

-(NSFontRenderingMode)renderingMode {
   NSUnimplementedMethod();
   return 0;
}

-(NSCharacterSet *)coveredCharacterSet {
   return O2FontGetCoveredCharacterSet(_cgFont);
}

-(NSStringEncoding)mostCompatibleStringEncoding {
   return _encoding;
}

-(NSString *)familyName {
   NSString *familyName = [[NSFontFamily fontFamilyWithTypefaceName:_name]
name];
   if (familyName == nil)
   {
      NSString *blank = @" ";
      NSMutableArray *nameComponents = [NSMutableArray
arrayWithArray:[_name componentsSeparatedByString:blank]];
      while ([nameComponents count] > 1 && familyName == nil)
      {
         [nameComponents removeLastObject];
         familyName = [[NSFontFamily fontFamilyWithName:
[nameComponents componentsJoinedByString:blank]] name];
      }
   }

        // Fall back to using the font name - nil is not an option
        if (familyName == nil) {
                familyName = _name;
        }
   return familyName;
}

/* The font's full name, as it names itself ("Menlo Regular", "PT
   Mono"), as the reference shows it; else its typeface's. */
-(NSString *)displayName {
   NSString *full=[(NSString *)CTFontCopyName(_ctFont,kCTFontFullNameKey) autorelease];

   if([full length]>0)
    return full;
   return [[NSFontFamily fontTypefaceWithName:_name] displayName];
}

- (NSDictionary*)_fontTraitsAsDictionary
{
        NSFontManager* fm = [NSFontManager sharedFontManager];

        NSMutableDictionary* traitsDictionary = [NSMutableDictionary dictionaryWithCapacity: 4];
        NSFontFamily   *family=[NSFontFamily fontFamilyWithTypefaceName:[self fontName]];
        NSFontTypeface *typeface=[family typefaceWithName:[self fontName]];
        NSFontTraitMask symbolicTraits=[typeface traits];
        [traitsDictionary setObject: [NSNumber numberWithInt: symbolicTraits] forKey: NSFontSymbolicTrait];
        [traitsDictionary setObject: [NSNumber numberWithInt: [fm weightOfFont: self]] forKey: NSFontWeightTrait];
//      [traitsDictionary setObject: [NSNumber numberWithInt: ??] forKey: NSFontWidthTrait]; // not sure what's put here
        [traitsDictionary setObject: [NSNumber numberWithFloat: [self italicAngle]] forKey: NSFontSlantTrait];
        return traitsDictionary;
}

-(NSFontDescriptor *)fontDescriptor {

        NSFontFamily   *fontFamily=[NSFontFamily fontFamilyWithName: [self familyName]];
        NSFontTypeface *typeface=[fontFamily typefaceWithName:[self fontName]];

        NSDictionary* attributes = [NSDictionary dictionaryWithObjectsAndKeys:
                                                                [self fontName],        NSFontNameAttribute,
                                                                [self familyName],      NSFontFamilyAttribute,
                                                                [[NSNumber numberWithFloat: [self pointSize]] stringValue], NSFontSizeAttribute,
//                                                              [self matrix], NSFontMatrixAttribute, // currently returns nil
                                                                [self coveredCharacterSet], NSFontCharacterSetAttribute,
                                                                [self _fontTraitsAsDictionary], NSFontTraitsAttribute,
                                                                [typeface traitName], NSFontFaceAttribute,
                                                                [NSNumber numberWithFloat: [self maximumAdvancement].width], NSFontFixedAdvanceAttribute,
                                                                [self displayName], NSFontVisibleNameAttribute,
                                                                nil];

        NSFontDescriptor* descriptor = [NSFontDescriptor fontDescriptorWithFontAttributes: attributes];
        return descriptor;
}

-(NSFont *)printerFont {
   NSUnimplementedMethod();
   return nil;
}

/* The font that draws the characters from the first on: this one if it
   has their glyphs, otherwise the one the system falls back to (Core
   Text's cascade). actualCoveredLength: how many, from the first, it
   draws. Tk asks for it for each character it cannot draw. */
-(NSFont *)bestMatchingFontForCharacters:(const unichar *)characters length:(NSUInteger)length
    attributes:(NSDictionary *)attributes actualCoveredLength:(NSUInteger *)covered {
   CTFontRef font=_ctFont;
   NSFont   *result=self;
   NSUInteger count=0;

   if(characters==NULL || length==0){
    if(covered!=NULL)
     *covered=0;
    return self;
   }
   if(font!=NULL){
    CGGlyph glyph;
    if(!CTFontGetGlyphsForCharacters(font,characters,&glyph,1) || glyph==0){
     CFStringRef string=CFStringCreateWithCharactersNoCopy(NULL,characters,(CFIndex)length,kCFAllocatorNull);
     CTFontRef fallback=CTFontCreateForString(font,string,CFRangeMake(0,(CFIndex)length));
     CFRelease(string);
     if(fallback!=NULL){
      CFStringRef name=CTFontCopyPostScriptName(fallback);
      NSFont *other=name!=NULL?[NSFont fontWithName:(NSString *)name size:[self pointSize]]:nil;
      if(name!=NULL)
       CFRelease(name);
      font=fallback;
      if(other!=nil)
       result=other;
     }
    }
    while(count<length){
     CGGlyph g;
     if(!CTFontGetGlyphsForCharacters(font,characters+count,&g,1) || g==0)
      break;
     count++;
    }
    if(font!=_ctFont)
     CFRelease(font);
   }
   if(covered!=NULL)
    *covered=count>0?count:1;
   return result;
}

-(NSFont *)screenFont {
   return self;
}

/* The font for the screen in that rendering mode: the font itself, as
   -screenFont (Minkar draws outlines, antialiased, in every mode). */
-(NSFont *)screenFontWithRenderingMode:(NSFontRenderingMode)mode {
   return self;
}

-(NSRect)boundingRectForFont {
   return CTFontGetBoundingBox(_ctFont);
}

/* The glyph's ink, in points, in the font's space (from its baseline and
   origin, y up), as the documentation describes; a glyph the font does
   not have, or one with no outline (a space), has an empty rect. */
-(NSRect)boundingRectForGlyph:(NSGlyph)glyph {
   CGGlyph cgGlyph=(CGGlyph)glyph;
   CGRect  rect=CGRectZero;

   if(glyph>=(NSGlyph)CTFontGetGlyphCount(_ctFont))
    return NSZeroRect;
   CTFontGetBoundingRectsForGlyphs(_ctFont,kCTFontOrientationHorizontal,&cgGlyph,&rect,1);
   return NSMakeRect(rect.origin.x,rect.origin.y,rect.size.width,rect.size.height);
}

-(NSMultibyteGlyphPacking)glyphPacking {
   return NSNativeShortGlyphPacking;
}

-(NSUInteger)numberOfGlyphs {
   return CTFontGetGlyphCount(_ctFont);
}

-(NSGlyph)glyphWithName:(NSString *)name {
   return (name!=nil)?CGFontGetGlyphWithGlyphName(_cgFont,(CFStringRef)name):0;
}

-(BOOL)glyphIsEncoded:(NSGlyph)glyph {
   return (glyph<CTFontGetGlyphCount(_ctFont))?YES:NO;
}

-(NSSize)advancementForGlyph:(NSGlyph)glyph {
   CGSize  cgSize;
   CGGlyph cgGlyphs[1]={glyph};

   CTFontGetAdvancesForGlyphs(_ctFont,0,cgGlyphs,&cgSize,1);

   return NSMakeSize(cgSize.width,cgSize.height);
}

/* The font's glyphs, in blocks of a fixed size: two stack arrays as long
   as the font's glyph count (up to 65536, a number of the font's file)
   took 1.1 MiB, past a thread's stack. A glyph's advance does not depend
   on the others, so the largest is the same. */
#define NSFontGlyphBlock 256

-(NSSize)maximumAdvancement {
   CGSize  max=CGSizeZero;
   size_t  glyphCount=CTFontGetGlyphCount(_ctFont);
   CGGlyph glyphs[NSFontGlyphBlock];
   CGSize  advances[NSFontGlyphBlock];

   /* CGGlyph numbers a font's glyphs: there are no more than 65536. */
   if(glyphCount>65536)
    glyphCount=65536;
   for(size_t start=0;start<glyphCount;start+=NSFontGlyphBlock){
    size_t i,n=MIN((size_t)NSFontGlyphBlock,glyphCount-start);

    for(i=0;i<n;i++)
     glyphs[i]=(CGGlyph)(start+i);

    CTFontGetAdvancesForGlyphs(_ctFont,0,glyphs,advances,n);

    for(i=0;i<n;i++){
     max.width=MAX(max.width,advances[i].width);
     max.height=MAX(max.height,advances[i].height);
    }
   }

   return max;
}

-(CGFloat)underlinePosition {
   return CTFontGetUnderlinePosition(_ctFont);
}

-(CGFloat)underlineThickness {
   return CTFontGetUnderlineThickness(_ctFont);
}

/* The CoreText font this font draws with: CoreText takes an NSFont where
   it takes a CTFont (kCTFontAttributeName), as on the reference platform. */
-(CTFontRef)_ctFont {
   return _ctFont;
}

-(CGFloat)ascender {
   return CTFontGetAscent(_ctFont);
}

// CT & NS descender value have opposite value on Cocoa
-(CGFloat)descender {
   return -CTFontGetDescent(_ctFont);
}

-(CGFloat)leading {
   return CTFontGetLeading(_ctFont);
}

-(CGFloat)defaultLineHeightForFont {
   return roundf(CTFontGetAscent(_ctFont) + CTFontGetDescent(_ctFont) + CTFontGetLeading(_ctFont));
}

-(BOOL)isFixedPitch {
   /* Minkar: the advances of characters as narrow and as wide as text has
      (every glyph's made the system's fixed-pitch font, Agave, not one:
      its missing glyph and its combining marks have other widths). */
   static const UniChar probe[]={ 'i','W','m','.','0',' ','_' };
   enum { count=sizeof(probe)/sizeof(probe[0]) };
   CGGlyph glyphs[count];
   CGSize  advances[count];
   int     i;

   if(!CTFontGetGlyphsForCharacters(_ctFont,probe,glyphs,count))
    return NO;
   CTFontGetAdvancesForGlyphs(_ctFont,0,glyphs,advances,count);
   for(i=1;i<count;i++)
    if(advances[i].width!=advances[0].width)
     return NO;
   return advances[0].width>0;
}

-(CGFloat)italicAngle {
   return CTFontGetSlantAngle(_ctFont);
}

-(CGFloat)xHeight {
   return CTFontGetXHeight(_ctFont);
}

-(CGFloat)capHeight {
   return CTFontGetCapHeight(_ctFont);
}

-(void)setInContext:(NSGraphicsContext *)context {
   CGContextRef cgContext=[context graphicsPort];

   CGContextSetFont(cgContext,_cgFont);
   CGContextSetFontSize(cgContext,_pointSize);

   CGAffineTransform textMatrix;

// FIX, should check the focusView in the context instead of NSView's
   if([[NSGraphicsContext currentContext] isFlipped])
    textMatrix=(CGAffineTransform){1,0,0,-1,0,0};
   else
    textMatrix=CGAffineTransformIdentity;

   CGContextSetTextMatrix(cgContext,textMatrix);
}

-(void)set {
   [self setInContext:[NSGraphicsContext currentContext]];
}

-(NSPoint)positionOfGlyph:(NSGlyph)current precededByGlyph:(NSGlyph)previous isNominal:(BOOL *)isNominalp {
   return [(KTFont *)_ctFont positionOfGlyph:current precededByGlyph:previous isNominal:isNominalp];
}

/* In blocks: a stack array as long as the text's glyphs ran past a
   thread's stack. */
-(void)getAdvancements:(NSSize *)advancements forGlyphs:(const NSGlyph *)glyphs count:(NSUInteger)count {
   CGGlyph cgGlyphs[NSFontGlyphBlock];

   for(NSUInteger start=0;start<count;start+=NSFontGlyphBlock){
    NSUInteger i,n=MIN((NSUInteger)NSFontGlyphBlock,count-start);

    for(i=0;i<n;i++)
     cgGlyphs[i]=glyphs[start+i];

    CTFontGetAdvancesForGlyphs(_ctFont,0,cgGlyphs,advancements+start,n);
   }
}

-(void)getAdvancements:(NSSize *)advancements forPackedGlyphs:(const void *)packed length:(NSUInteger)length {
   CTFontGetAdvancesForGlyphs(_ctFont,0,packed,advancements,length);
}

-(void)getBoundingRects:(NSRect *)rects forGlyphs:(const NSGlyph *)glyphs count:(NSUInteger)count {
   NSUnimplementedMethod();
}

/* In blocks, as the advances: a block does not end between the halves of
   a surrogate pair, which map to one glyph together. */
-(NSUInteger)getGlyphs:(NSGlyph *)glyphs forCharacters:(unichar *)characters length:(NSUInteger)length {
   CGGlyph cgGlyphs[NSFontGlyphBlock];

   for(NSUInteger start=0;start<length;){
    NSUInteger j,n=MIN((NSUInteger)NSFontGlyphBlock,length-start);

    if(n>1 && start+n<length && characters[start+n-1]>=0xD800 && characters[start+n-1]<0xDC00 &&
       characters[start+n]>=0xDC00 && characters[start+n]<0xE000)
     n--;

    CTFontGetGlyphsForCharacters(_ctFont,characters+start,cgGlyphs,n);

    for(j=0;j<n;j++){
     NSUInteger i=start+j;
     unichar check=characters[i];

     if(check<' ' || (check>=0x7F && check<=0x9F) || check==0x200B || check==0x2028 || check==0x2029)
      glyphs[i]=NSControlGlyph;
     /* Minkar: a surrogate pair is one character, one glyph: the first
        half has it, the second takes no room (a control glyph the
        typesetter advances by nothing). */
     else if(check>=0xDC00 && check<0xE000 && i>0 && characters[i-1]>=0xD800 && characters[i-1]<0xDC00)
      glyphs[i]=NSControlGlyph;
     else
      glyphs[i]=cgGlyphs[j];
    }
    start+=n;
   }

   return length;
}

-(NSString *)description {
   return [NSString stringWithFormat:@"<%@ %@ %f>",[self class],_name,_pointSize];
}

int NSConvertGlyphsToPackedGlyphs(NSGlyph *glyphs,int length,NSMultibyteGlyphPacking packing,char *outputX) {
   int      i,result=0;
   CGGlyph *output=(CGGlyph *)outputX;

   for(i=0;i<length;i++){
    NSGlyph check=glyphs[i];

    if(check!=NSNullGlyph && check!=NSControlGlyph)
     output[result++]=check;
   }

   return result*2;
}

@end

@implementation NSFont (PortatibilityAdditions)

+ (void)setNibFontTranslator:(NSNibFontNameTranslator*)fontTranslator
{
        [fontTranslator retain];
        [_nibFontTranslator release];
        _nibFontTranslator = fontTranslator;
}

+ (NSNibFontNameTranslator*)nibFontTranslator
{
        return _nibFontTranslator;
}

@end

@implementation NSFont_monospacedDigits

+(NSFont *)fontWithFont:(NSFont *)font {
   static NSMutableDictionary *fonts;
   NSString               *key;
   NSFont_monospacedDigits *result;

   if(font==nil)
    return nil;
   key=[NSString stringWithFormat:@"%@/%g",[font fontName],(double)[font pointSize]];
   @synchronized(self){
    if(fonts==nil)
     fonts=[[NSMutableDictionary alloc] init];
    result=[fonts objectForKey:key];
    if(result==nil){
     result=[[[self alloc] initWithName:[font fontName] size:[font pointSize]] autorelease];
     if(result!=nil)
      [fonts setObject:result forKey:key];
    }
   }
   return (result!=nil)?result:font;
}

+(void)addFontToCache:(NSFont *)font {
}

+(void)removeFontFromCache:(NSFont *)font {
}

-initWithName:(NSString *)name size:(CGFloat)size {
   UniChar characters[10];
   CGSize  advances[10];
   int     i;

   self=[super initWithName:name size:size];
   if(self==nil)
    return nil;
   for(i=0;i<10;i++)
    characters[i]='0'+i;
   CTFontGetGlyphsForCharacters(_ctFont,characters,_digits,10);
   CTFontGetAdvancesForGlyphs(_ctFont,0,_digits,advances,10);
   for(i=0;i<10;i++)
    _digitAdvance=MAX(_digitAdvance,advances[i].width);
   return self;
}

-(void)_widenDigits:(CGSize *)advances glyphs:(const CGGlyph *)glyphs count:(NSUInteger)count {
   NSUInteger i;
   int        d;

   for(i=0;i<count;i++)
    for(d=0;d<10;d++)
     if(glyphs[i]==_digits[d] && _digits[d]!=0){
      advances[i].width=_digitAdvance;
      break;
     }
}

-(NSSize)advancementForGlyph:(NSGlyph)glyph {
   NSSize  result=[super advancementForGlyph:glyph];
   CGGlyph cgGlyph=glyph;
   CGSize  advance=CGSizeMake(result.width,result.height);

   [self _widenDigits:&advance glyphs:&cgGlyph count:1];
   return NSMakeSize(advance.width,advance.height);
}

-(void)getAdvancements:(NSSize *)advancements forGlyphs:(const NSGlyph *)glyphs count:(NSUInteger)count {
   CGGlyph cgGlyphs[NSFontGlyphBlock];

   [super getAdvancements:advancements forGlyphs:glyphs count:count];
   /* In blocks: each glyph is widened on its own. */
   for(NSUInteger start=0;start<count;start+=NSFontGlyphBlock){
    NSUInteger i,n=MIN((NSUInteger)NSFontGlyphBlock,count-start);

    for(i=0;i<n;i++)
     cgGlyphs[i]=glyphs[start+i];
    [self _widenDigits:(CGSize *)advancements+start glyphs:cgGlyphs count:n];
   }
}

/* The typesetter gets each glyph's place after the previous one here
   (the previous glyph's advance): after a digit, the widest digit's. */
-(NSPoint)positionOfGlyph:(NSGlyph)current precededByGlyph:(NSGlyph)previous isNominal:(BOOL *)isNominalp {
   NSPoint result=[super positionOfGlyph:current precededByGlyph:previous isNominal:isNominalp];
   int     d;

   for(d=0;d<10;d++)
    if(previous==_digits[d] && _digits[d]!=0){
     result.x=_digitAdvance;
     if(isNominalp!=NULL)
      *isNominalp=YES;
     break;
    }
   return result;
}

-(void)getAdvancements:(NSSize *)advancements forPackedGlyphs:(const void *)packed length:(NSUInteger)length {
   [super getAdvancements:advancements forPackedGlyphs:packed length:length];
   [self _widenDigits:(CGSize *)advancements glyphs:(const CGGlyph *)packed count:length];
}

@end
