/* Copyright (c) 2008 Johannes Fortmann
   Copyright (c) 2009 Christopher J. W. Lloyd - <cjwl@objc.net>
   Modifications Copyright (c) 2026 The Minkar contributors

 Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

 The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <AppKit/NSFontFamily.h>
#import "O2Font_FT.h"
#import "NSScratchBuffer.h"
#import <Onyx2D/O2Encoding.h>
#import <Onyx2D/O2Context.h>
#include FT_TRUETYPE_TABLES_H

O2FontRef O2FontCreateWithFontName_platform(NSString *name) {
    return [[O2Font_FT alloc] initWithFontName:name];
}

/* Minkar: a font made from data is the same kind of font as one made
 * by name, so CoreText and AppKit can lay out and draw it. */
O2FontRef O2FontCreateWithDataProvider_platform(O2DataProviderRef provider) {
    return [[O2Font_FT alloc] initWithDataProvider:provider];
}

@implementation O2Font(FreeType)

+allocWithZone:(NSZone *)zone {
   return NSAllocateObject([O2Font_FT class],0,NULL);
}

@end

@implementation O2Font_FT

/* Minkar: the library's faces are opened and closed one at a time. FreeType
   keeps them in a list of its driver's, which FT_New_Face adds to and
   FT_Done_Face takes from: Firefox's GPU process opened and closed web
   fonts' faces on several WebRender threads at once, and crashed in
   FT_Done_Face walking a list another thread had broken. */
static pthread_mutex_t libraryLock=PTHREAD_MUTEX_INITIALIZER;

FT_Library O2FontSharedFreeTypeLibrary(){
   static FT_Library library=NULL;

   pthread_mutex_lock(&libraryLock);
   if(library==NULL){
    if(FT_Init_FreeType(&library)!=0)
     NSLog(@"FT_Init_FreeType failed");
   }
   pthread_mutex_unlock(&libraryLock);

   return library;
}

static FT_Error newFace(NSString *path,NSData *data,FT_Long index,FT_Face *face){
   FT_Library library=O2FontSharedFreeTypeLibrary();
   FT_Error   error;

   pthread_mutex_lock(&libraryLock);
   if(path!=nil)
    error=FT_New_Face(library,[path fileSystemRepresentation],index,face);
   else
    error=FT_New_Memory_Face(library,[data bytes],[data length],index,face);
   pthread_mutex_unlock(&libraryLock);
   return error;
}

static void doneFace(FT_Face face){
   pthread_mutex_lock(&libraryLock);
   FT_Done_Face(face);
   pthread_mutex_unlock(&libraryLock);
}

/* The face's own lock (recursive: a locked caller's -setPixelSize: takes
   it again). */
static void makeFaceLock(O2Font_FT *self){
   pthread_mutexattr_t attributes;

   pthread_mutexattr_init(&attributes);
   pthread_mutexattr_settype(&attributes,PTHREAD_MUTEX_RECURSIVE);
   pthread_mutex_init(&self->_faceLock,&attributes);
   pthread_mutexattr_destroy(&attributes);
   self->_faceLockMade=YES;
}

-(void)lockFace {
   pthread_mutex_lock(&_faceLock);
}

-(void)unlockFace {
   pthread_mutex_unlock(&_faceLock);
}

/* Minkar: CoreText's, so the fonts an app registers there are found here. */
extern void *_CTFontManagerSharedFontConfig(void);

FcConfig *O2FontSharedFontConfig() {
   return (FcConfig *)_CTFontManagerSharedFontConfig();
}

/* Minkar: a PostScript name is looked up as one first: a family whose
 * name has spaces ("Monaspace Neon", MonaspaceNeon-Regular) is not the
 * part before the hyphen, which matched no font and gave the first one. */
/* The face's index in its file: a collection (.ttc) holds several faces,
 * and the one asked for is rarely the first. */
static FT_Long faceIndexOf(FcPattern *font) {
   int index=0;

   if(FcPatternGetInteger(font, FC_INDEX, 0, &index)!=FcResultMatch)
    index=0;
   return index;
}

static NSString *filenameAndIndexForPostScriptName(NSString *name,FT_Long *index) {
   /* Minkar: a name that is nil, empty or not UTF-8 names no font. */
   const char *cName=[name UTF8String];

   if(cName==NULL || cName[0]=='\0')
    return nil;

   FcPattern *pat=FcPatternCreate();
   FcObjectSet *props=FcObjectSetBuild(FC_FILE, FC_INDEX, NULL);
   NSString *ret=nil;

   FcPatternAddString(pat, FC_POSTSCRIPT_NAME, (const FcChar8 *)cName);
   FcFontSet *set=FcFontList(O2FontSharedFontConfig(), pat, props);
   if(set!=NULL) {
      FcChar8 *filename;

      if(set->nfont>0 && FcPatternGetString(set->fonts[0], FC_FILE, 0, &filename)==FcResultMatch) {
         ret=[NSString stringWithUTF8String:(char *)filename];
         if(index!=NULL)
          *index=faceIndexOf(set->fonts[0]);
      }
      FcFontSetDestroy(set);
   }
   FcPatternDestroy(pat);
   FcObjectSetDestroy(props);
   return ret;
}

static NSString *filenameForPostScriptName(NSString *name) {
   return filenameAndIndexForPostScriptName(name,NULL);
}

static NSString *filenameAndIndexForPattern(Class self,NSString *pattern,FT_Long *index) {
   int i;
   if([pattern length]>0 && [pattern rangeOfString:@":"].location==NSNotFound) {
      NSString *file=filenameAndIndexForPostScriptName(pattern,index);

      if(file!=nil)
         return file;
   }
   pattern = [self nativeFontNameForPostscriptName:pattern];

   /* Minkar: a pattern that is nil or not UTF-8 (a name that was: a C
      string that is not UTF-8 gives nil) names no file, and one that
      fontconfig cannot parse either; it was given to FcNameParse as
      NULL, which ended the app. The caller falls back to its usual font. */
   const char *cPattern=[pattern UTF8String];

   if(cPattern==NULL)
    return nil;

   FcPattern *pat=FcNameParse((const FcChar8 *)cPattern);

   if(pat==NULL)
    return nil;

   FcObjectSet *props=FcObjectSetBuild(FC_FILE, FC_INDEX, NULL);

   FcFontSet *set = FcFontList (O2FontSharedFontConfig(), pat, props);
   NSString* ret=NULL;
   for(i = 0; set!=NULL && i < set->nfont && !ret; i++) {
      FcChar8 *filename;

      if (FcPatternGetString (set->fonts[i], FC_FILE, 0, &filename) == FcResultMatch) {
         ret=[NSString stringWithUTF8String:(char*)filename];
         if(index!=NULL)
          *index=faceIndexOf(set->fonts[i]);
      }
   }

   FcPatternDestroy(pat);
   FcObjectSetDestroy(props);
   FcFontSetDestroy(set);
   return ret;
}

+(NSString*)filenameForPattern:(NSString *)pattern {
   return filenameAndIndexForPattern(self,pattern,NULL);
}

/* Minkar: the fonts applications ask for by name that the system does not
 * have, led to free faces that take the same room (installed by
 * SystemLibrary/Fonts): a name is a family and a style, each face of a
 * family the style it is asked for in. A family not in the table goes by
 * its kind: fixed-pitch to Agave, serif to Liberation Serif, the rest to
 * the system font. A font that is installed is never replaced. */
typedef struct {
   const char *regular,*bold,*italic,*boldItalic;
} substituteFaces;

static const substituteFaces liberationSans={ "LiberationSans","LiberationSans-Bold","LiberationSans-Italic","LiberationSans-BoldItalic" };
static const substituteFaces liberationSerif={ "LiberationSerif","LiberationSerif-Bold","LiberationSerif-Italic","LiberationSerif-BoldItalic" };
static const substituteFaces liberationMono={ "LiberationMono","LiberationMono-Bold","LiberationMono-Italic","LiberationMono-BoldItalic" };
static const substituteFaces dejaVuSans={ "DejaVuSans","DejaVuSans-Bold","DejaVuSans-Oblique","DejaVuSans-BoldOblique" };
static const substituteFaces dejaVuSansMono={ "DejaVuSansMono","DejaVuSansMono-Bold","DejaVuSansMono-Oblique","DejaVuSansMono-BoldOblique" };
static const substituteFaces gelasio={ "Gelasio-Regular","Gelasio_700wght","Gelasio-Italic","GelasioItalic_700wght" };
static const substituteFaces pagella={ "TeXGyrePagella-Regular","TeXGyrePagella-Bold","TeXGyrePagella-Italic","TeXGyrePagella-BoldItalic" };
static const substituteFaces inter={ "Inter-Regular","Inter-Bold","Inter-Italic","Inter-BoldItalic" };
static const substituteFaces agave={ "Agave-Regular","Agave-Bold","Agave-Regular","Agave-Bold" };
static const substituteFaces notoJP={ "NotoSansCJKjp-Regular","NotoSansCJKjp-Bold","NotoSansCJKjp-Regular","NotoSansCJKjp-Bold" };
static const substituteFaces notoSC={ "NotoSansCJKsc-Regular","NotoSansCJKsc-Bold","NotoSansCJKsc-Regular","NotoSansCJKsc-Bold" };
static const substituteFaces notoTC={ "NotoSansCJKtc-Regular","NotoSansCJKtc-Bold","NotoSansCJKtc-Regular","NotoSansCJKtc-Bold" };
static const substituteFaces notoKR={ "NotoSansCJKkr-Regular","NotoSansCJKkr-Bold","NotoSansCJKkr-Regular","NotoSansCJKkr-Bold" };
static const substituteFaces notoArabic={ "NotoSansArabic-Regular","NotoSansArabic-Bold","NotoSansArabic-Regular","NotoSansArabic-Bold" };
static const substituteFaces notoEmoji={ "NotoEmoji-Regular","NotoEmoji_700wght","NotoEmoji-Regular","NotoEmoji_700wght" };

static const struct { const char *family; const substituteFaces *faces; } substituteFamilies[]={
   { "helvetica",&liberationSans }, { "helveticaneue",&liberationSans }, { "arial",&liberationSans },
   { "times",&liberationSerif }, { "timesnewroman",&liberationSerif },
   { "courier",&liberationMono }, { "couriernew",&liberationMono },
   { "menlo",&dejaVuSansMono }, { "monaco",&dejaVuSansMono }, { "sfmono",&dejaVuSansMono },
   { ".sfnsmono",&dejaVuSansMono }, { "andalemono",&dejaVuSansMono },
   { "lucidagrande",&dejaVuSans }, { "geneva",&dejaVuSans }, { "verdana",&dejaVuSans },
   { "georgia",&gelasio },
   { "palatino",&pagella }, { "palatinolinotype",&pagella },
   { ".applesystemuifont",&inter }, { ".sfnstext",&inter }, { ".sfnsdisplay",&inter },
   { ".sfns",&inter }, { "sfprotext",&inter }, { "sfprodisplay",&inter }, { "sfpro",&inter },
   { "sanfrancisco",&inter },
   /* Writing systems Inter lacks: the reference platform's families for
      them, to Noto's (a stand-in without their glyphs drew empty boxes). */
   { "hiraginosans",&notoJP }, { "hiraginokakugothicpro",&notoJP }, { "hiraginokakugothicpron",&notoJP },
   { "hiraginokakugothicstd",&notoJP }, { "hiraginomarugothicpro",&notoJP }, { "hiraginomarugothicpron",&notoJP },
   { "hiraginominchopro",&notoJP }, { "hiraginominchopron",&notoJP }, { "osaka",&notoJP }, { "yugothic",&notoJP },
   { "yumincho",&notoJP },
   { "pingfangsc",&notoSC }, { "heitisc",&notoSC }, { "stheitisc",&notoSC }, { "songtisc",&notoSC },
   { "stsong",&notoSC }, { "stheiti",&notoSC }, { "hiraginosansgb",&notoSC },
   { "pingfangtc",&notoTC }, { "pingfanghk",&notoTC }, { "heititc",&notoTC }, { "songtitc",&notoTC },
   { "applesdgothicneo",&notoKR }, { "applegothic",&notoKR }, { "applemyungjo",&notoKR },
   { "nanumgothic",&notoKR }, { "nanummyeongjo",&notoKR },
   { "geezapro",&notoArabic }, { "baghdad",&notoArabic }, { "damascus",&notoArabic }, { "alnile",&notoArabic },
   { "kufistandardgk",&notoArabic }, { "decotypenaskh",&notoArabic },
   /* Emoji, in black and white for now. */
   { "applecoloremoji",&notoEmoji }, { ".applecoloremojiui",&notoEmoji },
};

static NSString *stripSuffix(NSString *string,NSArray *suffixes) {
   for(NSString *suffix in suffixes)
    if([string length]>[suffix length] && [string hasSuffix:suffix])
     return [string substringToIndex:[string length]-[suffix length]];
   return string;
}

static NSString *substituteFontName(NSString *name) {
   NSString *lower=[[name lowercaseString] stringByReplacingOccurrencesOfString:@" " withString:@""];
   NSRange   hyphen=[lower rangeOfString:@"-"];
   NSString *family=(hyphen.location==NSNotFound)?lower:[lower substringToIndex:hyphen.location];
   NSString *style=(hyphen.location==NSNotFound)?@"":[lower substringFromIndex:NSMaxRange(hyphen)];
   NSArray  *vendor=[NSArray arrayWithObjects:@"psmt",@"mt",@"ps",nil];
   const substituteFaces *faces=NULL;
   size_t    i;

   family=stripSuffix(family,vendor);
   style=stripSuffix(style,vendor);
   for(i=0;i<sizeof(substituteFamilies)/sizeof(substituteFamilies[0]);i++)
    if([family isEqualToString:[NSString stringWithUTF8String:substituteFamilies[i].family]])
     faces=substituteFamilies[i].faces;
   if(faces==NULL){
    if([family rangeOfString:@"mono"].location!=NSNotFound || [family rangeOfString:@"courier"].location!=NSNotFound ||
       [family rangeOfString:@"code"].location!=NSNotFound || [family rangeOfString:@"console"].location!=NSNotFound ||
       [family rangeOfString:@"typewriter"].location!=NSNotFound)
     faces=&agave;
    else if([family rangeOfString:@"serif"].location!=NSNotFound && [family rangeOfString:@"sans"].location==NSNotFound)
     faces=&liberationSerif;
    else if([family rangeOfString:@"times"].location!=NSNotFound || [family rangeOfString:@"garamond"].location!=NSNotFound ||
            [family rangeOfString:@"baskerville"].location!=NSNotFound || [family rangeOfString:@"roman"].location!=NSNotFound)
     faces=&liberationSerif;
    else
     faces=&inter;
   }

   BOOL bold=[style rangeOfString:@"bold"].location!=NSNotFound || [style rangeOfString:@"black"].location!=NSNotFound ||
             [style rangeOfString:@"heavy"].location!=NSNotFound;
   BOOL italic=[style rangeOfString:@"italic"].location!=NSNotFound || [style rangeOfString:@"oblique"].location!=NSNotFound;

   return [NSString stringWithUTF8String:bold?(italic?faces->boldItalic:faces->bold):(italic?faces->italic:faces->regular)];
}

/* The metrics and character map of the face just opened. */
static void readFace(O2Font_FT *self,NSString *name) {
   FT_Face face=self->_face;

   FT_Select_Charmap(face, FT_ENCODING_UNICODE);

   if(!(face->face_flags&FT_FACE_FLAG_SCALABLE))
    NSLog(@"FreeType font face is not scalable: %@", name);

   self->_unitsPerEm=(float)face->units_per_EM;
   self->_ascent=face->ascender;
   self->_descent=face->descender;
   self->_leading=0;
   /* Minkar: the cap and x heights from the font's OS/2 table, or, when
      it has none, measured on H and x; they were the line's height. */
   {
    TT_OS2 *os2=FT_Get_Sfnt_Table(face,FT_SFNT_OS2);
    FT_UInt glyph;

    self->_capHeight=(os2!=NULL && os2->version>=2 && os2->sCapHeight>0)?os2->sCapHeight:0;
    self->_xHeight=(os2!=NULL && os2->version>=2 && os2->sxHeight>0)?os2->sxHeight:0;
    if(self->_capHeight==0 && (glyph=FT_Get_Char_Index(face,'H'))!=0 && FT_Load_Glyph(face,glyph,FT_LOAD_NO_SCALE)==0)
     self->_capHeight=face->glyph->metrics.horiBearingY;
    if(self->_xHeight==0 && (glyph=FT_Get_Char_Index(face,'x'))!=0 && FT_Load_Glyph(face,glyph,FT_LOAD_NO_SCALE)==0)
     self->_xHeight=face->glyph->metrics.horiBearingY;
    if(self->_capHeight==0)
     self->_capHeight=face->ascender*0.7;
    if(self->_xHeight==0)
     self->_xHeight=face->ascender*0.5;
   }
   self->_italicAngle=0;
   self->_stemV=0;
   self->_bbox.origin.x=face->bbox.xMin;
   self->_bbox.origin.y=face->bbox.yMin;
   self->_bbox.size.width=face->bbox.xMax-face->bbox.xMin;
   self->_bbox.size.height=face->bbox.yMax-face->bbox.yMin;
   self->_numberOfGlyphs=face->num_glyphs;
   self->_advances=NULL;
}

/* Minkar: a font read from memory (a web font, a font in a document);
 * its name is the face's PostScript name. */
-initWithDataProvider:(O2DataProviderRef)provider {
   CFDataRef   data;
   const char *psName;

   self=[super initWithDataProvider:provider];
   if(self==nil)
    return nil;
   makeFaceLock(self);
   data=O2DataProviderCopyData(provider);
   if(data==NULL || CFDataGetLength(data)==0){
    if(data!=NULL)
     CFRelease(data);
    [self release];
    return nil;
   }
   _data=(NSData *)data;
   if(newFace(nil,_data,0,&_face)!=0){
    _face=NULL;
    [self release];
    return nil;
   }
   psName=FT_Get_Postscript_Name(_face);
   _name=[[NSString alloc] initWithUTF8String:(psName!=NULL)?psName:""];
   readFace(self,_name);
   return self;
}

-initWithFontName:(NSString *)name {
   self = [super initWithFontName:name];
   if(self==nil)
    return nil;
   makeFaceLock(self);

   FT_Long   index=0;
   NSString *filename=filenameAndIndexForPattern([self class],name,&index);
   /* Minkar: a font that is not installed is drawn in the free face that
    * stands for it (substituteFontName), else in the system font, not in
    * whichever font fontconfig lists first. */
   if(filename==nil && [name length]>0)
    filename=filenameAndIndexForPostScriptName(substituteFontName(name),&index);
   if(filename==nil)
    filename=filenameAndIndexForPostScriptName(@"Inter-Regular",&index);
   if(filename==nil) {
    filename=filenameAndIndexForPattern([self class],@"",&index);

    if(filename==nil) {
      filename=@"/System/Library/Fonts/TTF/NimbusSans-Regular.ttf";
      index=0;
    }
   }

   FT_Error ret=newFace(filename,nil,index,&_face);

   if(ret!=0){
    NSLog(@"FT_New_Face returned %d",ret);
    [self release];
    return nil;
   }
   _path=[filename copy];
   _faceIndex=index;
   readFace(self,name);
   return self;
}

/* Minkar: the file the face was read from, for PDF to embed (a printer
   without the font drew nothing): its bytes, or the file's when it holds
   this face alone (a collection's faces are not taken apart). */
-(NSData *)pdfFontFileData {
   if(_data!=nil)
    return _data;
   if(_path==nil || _faceIndex!=0)
    return nil;
   NSData *file=[NSData dataWithContentsOfFile:_path options:NSDataReadingMappedIfSafe error:NULL];
   if([file length]>=4 && memcmp([file bytes],"ttcf",4)==0)
    return nil;
   return file;
}

-(void)dealloc {
   if(_face!=NULL)
    doneFace(_face);
   if(_faceLockMade)
    pthread_mutex_destroy(&_faceLock);
   [_path release];
   [_data release];
   [_variations release];
   [super dealloc];
}

/* Minkar: each glyph's box in font units, from its unscaled outline. */
/* Minkar: a glyph's PostScript name, as the PDF writer asks for it (its
   MacRoman encoding by glyph names): the font's own when it has names;
   else the name of the character it shows (ASCII's standard names,
   uniXXXX for the rest), or .notdef. */
static const char *const kASCIINames[95] = {
   "space","exclam","quotedbl","numbersign","dollar","percent","ampersand","quotesingle",
   "parenleft","parenright","asterisk","plus","comma","hyphen","period","slash",
   "zero","one","two","three","four","five","six","seven","eight","nine",
   "colon","semicolon","less","equal","greater","question","at",
   "A","B","C","D","E","F","G","H","I","J","K","L","M","N","O","P","Q","R","S","T","U","V","W","X","Y","Z",
   "bracketleft","backslash","bracketright","asciicircum","underscore","grave",
   "a","b","c","d","e","f","g","h","i","j","k","l","m","n","o","p","q","r","s","t","u","v","w","x","y","z",
   "braceleft","bar","braceright","asciitilde"
};

-(NSString *)copyGlyphNameForGlyph:(O2Glyph)glyph {
   char name[128];

   NSString *result=nil;

   if(_face==NULL)
    return [@".notdef" copy];
   [self lockFace];
   if(FT_HAS_GLYPH_NAMES(_face) && FT_Get_Glyph_Name(_face,glyph,name,sizeof(name))==0 && name[0]!='\0')
    result=[[NSString alloc] initWithUTF8String:name];
   else {
    FT_UInt  index;
    FT_ULong code=FT_Get_First_Char(_face,&index);
    while(index!=0){
     if(index==glyph){
      if(code>=32 && code<127)
       result=[[NSString alloc] initWithUTF8String:kASCIINames[code-32]];
      else
       result=[[NSString alloc] initWithFormat:@"uni%04lX",(unsigned long)code];
      break;
     }
     code=FT_Get_Next_Char(_face,code,&index);
    }
   }
   [self unlockFace];
   return (result!=nil)?result:[@".notdef" copy];
}

-(BOOL)getGlyphBBoxes:(const O2Glyph *)glyphs count:(size_t)count rects:(O2Rect *)rects {
   if(_face==NULL)
    return NO;
   [self lockFace];
   for(size_t i=0;i<count;i++){
    if(FT_Load_Glyph(_face,glyphs[i],FT_LOAD_NO_SCALE|FT_LOAD_NO_HINTING|FT_LOAD_NO_BITMAP)!=0){
     rects[i]=O2RectZero;
     continue;
    }
    FT_Glyph_Metrics *m=&_face->glyph->metrics;
    rects[i]=O2RectMake(m->horiBearingX,m->horiBearingY-m->height,m->width,m->height);
   }
   /* The face's size is set again before the next scaled load. */
   _pixelSize=0;
   [self unlockFace];
   return YES;
}

/* Minkar: an instance of a variable font. The keys are the axes' names
 * (CoreGraphics) or their tags as numbers (CoreText); axes not given
 * keep their default. */
-(O2FontRef)copyWithVariations:(NSDictionary *)variations {
   FT_MM_Var *mm=NULL;
   O2Font_FT *copy;
   FT_Face    face=NULL;
   FT_Error   error;

   if(_face==NULL || !FT_HAS_MULTIPLE_MASTERS(_face) || [variations count]==0)
    return [self retain];
   error=newFace(_path,_data,(_path!=nil)?_faceIndex:0,&face);
   if(error!=0)
    return [self retain];
   if(FT_Get_MM_Var(face,&mm)!=0){
    doneFace(face);
    return [self retain];
   }

   /* One coordinate per axis, a number of the font's file (FreeType has
      checked that the file holds that many): a stack array that long ran
      past a thread's stack. A font's few axes stay on the stack, more go
      to the heap; without room the font stays as it is. */
   FT_Fixed             smallCoords[16];
   FT_Fixed            *coords=NSScratchAllocate(smallCoords,sizeof(smallCoords),mm->num_axis,sizeof(FT_Fixed));
   NSMutableDictionary *applied=nil;

   if(coords==NULL){
    FT_Done_MM_Var(O2FontSharedFreeTypeLibrary(),mm);
    doneFace(face);
    return [self retain];
   }
   @try {
    applied=[NSMutableDictionary dictionary];
    for(FT_UInt i=0;i<mm->num_axis;i++){
     FT_Var_Axis *axis=&mm->axis[i];
     NSString    *axisName=[NSString stringWithUTF8String:(axis->name!=NULL)?axis->name:""];
     id           value=[variations objectForKey:axisName];

     if(value==nil)
      value=[variations objectForKey:[NSNumber numberWithUnsignedInt:(unsigned)axis->tag]];
     /* Its tag as four letters ("wght"): the name CGFontCopyVariationAxes
        gives an axis whose font names it nowhere, which Firefox asks by. */
     if(value==nil){
      char tag[5]={(char)(axis->tag>>24),(char)(axis->tag>>16),(char)(axis->tag>>8),(char)axis->tag,0};
      value=[variations objectForKey:[NSString stringWithUTF8String:tag]];
     }
     coords[i]=axis->def;
     if([value respondsToSelector:@selector(doubleValue)]){
      double v=[value doubleValue];
      double lo=axis->minimum/65536.0,hi=axis->maximum/65536.0;

      v=(v<lo)?lo:(v>hi)?hi:v;
      coords[i]=(FT_Fixed)(v*65536.0);
     }
     /* Minkar: an axis whose name is not UTF-8 (a TrueType axis's is its
        tag, four bytes of the file) is given by its tag as a number, as
        CoreText's keys are; a nil key raised and ended the app. */
     [applied setObject:[NSNumber numberWithDouble:coords[i]/65536.0]
                 forKey:(axisName!=nil)?(id)axisName:[NSNumber numberWithUnsignedInt:(unsigned)axis->tag]];
    }
    FT_Set_Var_Design_Coordinates(face,mm->num_axis,coords);
   }
   @finally {
    NSScratchFree(coords,smallCoords);
   }
   FT_Done_MM_Var(O2FontSharedFreeTypeLibrary(),mm);

   copy=NSAllocateObject([O2Font_FT class],0,NULL);
   makeFaceLock(copy);
   copy->_name=[_name copy];
   copy->_provider=(_provider!=NULL)?O2DataProviderRetain(_provider):NULL;
   copy->_face=face;
   copy->_path=[_path copy];
   copy->_faceIndex=_faceIndex;
   copy->_data=[_data retain];
   copy->_variations=[applied copy];
   readFace(copy,_name);
   return copy;
}

-(NSDictionary *)variations {
   return _variations;
}

-(FT_Face)face {
   return _face;
}

-(void)setPixelSize:(CGFloat)size {
   [self lockFace];
   if(size!=_pixelSize){
    FT_Set_Char_Size(_face,0,(FT_F26Dot6)(size*64),72,72);
    _pixelSize=size;
   }
   [self unlockFace];
}

/* An sfnt table's bytes ('post', 'OS/2', ...); nil when the font has none. */
/* A table's bytes: read into memory not cleared first (the table fills
   it all; a CJK font's tables are megabytes). */
-(NSData *)copyTableForTag:(uint32_t)tag {
   FT_ULong length=0;

   void    *bytes=NULL;

   if(_face==NULL)
    return nil;
   [self lockFace];
   if(FT_Load_Sfnt_Table(_face,tag,0,NULL,&length)==0 && length>0 && (bytes=malloc(length))!=NULL &&
      FT_Load_Sfnt_Table(_face,tag,0,bytes,&length)!=0){
    free(bytes);
    bytes=NULL;
   }
   [self unlockFace];
   if(bytes==NULL)
    return nil;
   return [[NSData alloc] initWithBytesNoCopy:bytes length:length freeWhenDone:YES];
}

/* The tables' tags from the face's table directory, without reading the
   file (CGFontCopyTableTags read the whole of it to find them). */
-(NSArray *)copyTableTags {
   FT_ULong tag,length;
   NSMutableArray *tags;

   if(_face==NULL || !FT_IS_SFNT(_face))
    return nil;
   tags=[[NSMutableArray alloc] init];
   [self lockFace];
   for(FT_UInt i=0;FT_Sfnt_Table_Info(_face,i,&tag,&length)==0;i++)
    [tags addObject:[NSNumber numberWithUnsignedInt:(uint32_t)tag]];
   [self unlockFace];
   return tags;
}

/* A PostScript glyph name's glyph (the post table, or a CFF font's
   charset), 0 when the face has no such name. */
-(O2Glyph)glyphWithGlyphName:(NSString *)name {
   const char *cName=[name UTF8String];
   O2Glyph     glyph=0;

   if(_face==NULL || cName==NULL || !FT_HAS_GLYPH_NAMES(_face))
    return 0;
   [self lockFace];
   glyph=(O2Glyph)FT_Get_Name_Index(_face,(FT_String *)cName);
   [self unlockFace];
   return glyph;
}

/* A character's glyph, the face locked. */
static O2Glyph glyphOf(O2Font_FT *self,FT_ULong character){
   O2Glyph glyph;

   if(self->_face==NULL)
    return 0;
   pthread_mutex_lock(&self->_faceLock);
   glyph=FT_Get_Char_Index(self->_face,character);
   pthread_mutex_unlock(&self->_faceLock);
   return glyph;
}

-(O2Glyph)glyphForCharacter:(unichar)character {
   return glyphOf(self,character);
}

/* Minkar: a character past U+FFFF (an emoji), for KTFont's surrogate
   pairs. */
-(O2Glyph)_glyphForLongCharacter:(uint32_t)character {
   return glyphOf(self,character);
}

/* Minkar: a PDF font's byte codes: each byte's character from the text
   encoding's table (WinAnsi, MacRoman, MacExpert; a font that names none
   has the byte itself), and the glyph the font's character map gives it
   (a symbol font's own codes are at U+F000 plus the byte). The default
   took each byte for a glyph number, so a PDF's text was measured, and
   drawn, with the wrong glyphs. */
-(O2Encoding *)createEncodingForTextEncoding:(O2TextEncoding)encoding {
   unichar unicode[256];
   O2Glyph glyphs[256];
   int     i;

   switch(encoding){
    case kO2EncodingWinAnsi: O2EncodingGetWinAnsiUnicode(unicode); break;
    case kO2EncodingMacRoman: O2EncodingGetMacRomanUnicode(unicode); break;
    case kO2EncodingMacExpert: O2EncodingGetMacExpertUnicode(unicode); break;
    default:
     for(i=0;i<256;i++)
      unicode[i]=i;
     break;
   }
   for(i=0;i<256;i++){
    FT_UInt glyph=glyphOf(self,unicode[i]);

    if(glyph==0 && encoding==kO2EncodingFontSpecific)
     glyph=glyphOf(self,0xF000+i);
    glyphs[i]=glyph;
   }
   return [[O2Encoding alloc] initWithGlyphs:glyphs unicode:unicode];
}

/* Minkar: every glyph's advance in font units, read from the font's
 * metrics (FT_Get_Advances) without loading the glyphs: loading each one
 * took seconds for a font of tens of thousands of glyphs (CJK), on every
 * font made. */
-(void)fetchAdvances {
   FT_Fixed *units;
   int      *advances;
   O2Glyph   glyph;

   /* Once, and whole before it is seen: another thread may ask at once. */
   [self lockFace];
   if(_advances!=NULL){
    [self unlockFace];
    return;
   }
   units=NSZoneMalloc(NULL,sizeof(FT_Fixed)*(_numberOfGlyphs>0?_numberOfGlyphs:1));
   advances=NSZoneMalloc(NULL,sizeof(int)*(_numberOfGlyphs>0?_numberOfGlyphs:1));
   if(_numberOfGlyphs>0 && FT_Get_Advances(_face,0,(FT_UInt)_numberOfGlyphs,FT_LOAD_NO_SCALE,units)==0){
    for(glyph=0;glyph<_numberOfGlyphs;glyph++)
     advances[glyph]=(int)units[glyph];
   }
   else {
    [self setPixelSize:_unitsPerEm];
    for(glyph=0;glyph<_numberOfGlyphs;glyph++){
     FT_Load_Glyph(_face, glyph, FT_LOAD_DEFAULT);

     advances[glyph]=_face->glyph->advance.x/(float)(2<<5);
    }
   }
   NSZoneFree(NULL,units);
   __atomic_store_n(&_advances,advances,__ATOMIC_RELEASE);
   [self unlockFace];
}

-(NSCharacterSet *)coveredCharacterSet {
    [self lockFace];
    if(_coveredCharSet == nil) {
        NSMutableCharacterSet *set = [[NSMutableCharacterSet alloc] init];
        uint32_t code, first, last, index;

        /* Minkar: the ranges are first..last inclusive. They were one
         * short, so the last character of each run (U+21E7, Shift's
         * arrow, in Inter) seemed missing and was drawn from another
         * font. */
        code = first = last = FT_Get_First_Char(_face, &index);
        while(index != 0) {
            last = code;
            code = FT_Get_Next_Char(_face, code, &index);
            if(index == 0 || code > (last+1)) {
                [set addCharactersInRange:NSMakeRange(first, last - first + 1)];
                first = code;
            }
        }
        _coveredCharSet = set;
    }
    [self unlockFace];
    return _coveredCharSet;
}

@end

@implementation O2Font(FT)

+ (NSString *)nativeFontNameForPostscriptName:(NSString *)name
{
    if([name rangeOfString:@"-"].length == NSNotFound)
        return [NSString stringWithFormat:@"%@:style=Regular", name];
    return [name stringByReplacingOccurrencesOfString:@"-" withString:@":style="];
}

+ (NSString *)postscriptNameForNativeName:(NSString *)name
{
   return [[name stringByReplacingOccurrencesOfString:@":style="
        withString:@"-"] stringByReplacingOccurrencesOfString:@"-Regular"
        withString:@""];
}

+ (NSString *)postscriptNameForDisplayName:(NSString *)name
{
   return name;
}

+ (NSString *)displayNameForPostscriptName:(NSString *)name
{
   return name;
}

+ (NSString *)postscriptNameForFontName:(NSString *)name
{
   // The name of the face drawn: the font's own when it is installed, else
   // that of the face that stands for it (NSFont's fontName is that face's).
   static NSMutableDictionary *names;
   NSString *result;

   if([name length]==0)
    return name;
   @synchronized(self){
    if(names==nil)
     names=[[NSMutableDictionary alloc] init];
    result=[names objectForKey:name];
   }
   if(result!=nil)
    return result;
   if([O2Font_FT filenameForPattern:name]!=nil)
    result=name;
   else {
    NSString *substitute=substituteFontName(name);

    result=(filenameForPostScriptName(substitute)!=nil)?substitute:name;
   }
   @synchronized(self){
    [names setObject:result forKey:name];
   }
   return result;
}

/* The installed family whose faces stand in for a family the system lacks
   (substituteFamilies: Times is Liberation Serif's), or nil: for one that
   is installed, or that is not known. Chromium asks for a family's members,
   not for a font by name, and ends when even Times has none. */
+(NSString *)familyStandingInForFamily:(NSString *)name {
   NSString *lower=[[name lowercaseString] stringByReplacingOccurrencesOfString:@" " withString:@""];
   size_t    i;

   if([lower length]==0 || [NSFontFamily fontFamilyWithName:name]!=nil)
    return nil;
   for(i=0;i<sizeof(substituteFamilies)/sizeof(substituteFamilies[0]);i++)
    if([lower isEqualToString:[NSString stringWithUTF8String:substituteFamilies[i].family]]){
     /* The face's PostScript name before its style: the family's, without
        its spaces. */
     NSString *face=[[[[NSString stringWithUTF8String:substituteFamilies[i].faces->regular] componentsSeparatedByString:@"-"]
        objectAtIndex:0] lowercaseString];

     for(NSFontFamily *check in [NSFontFamily fontFamilies])
      if([[[[check name] lowercaseString] stringByReplacingOccurrencesOfString:@" " withString:@""] isEqualToString:face])
       return [check name];
     return nil;
    }
   return nil;
}

@end
