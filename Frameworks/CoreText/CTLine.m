/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Lines laid out one glyph per UTF-16 unit, in runs of equal attributes
 * and equal direction. The font is the run's kCTFontAttributeName (a
 * CTFont, or an AppKit font, which stands for one), else Helvetica 12.
 *
 * Direction: the Unicode Bidirectional Algorithm (UAX #9, through ICU's
 * ubidi) gives each character its embedding level, from the paragraph's
 * base writing direction (natural: its first strong character). A run
 * keeps one level; an odd one is right to left (kCTRunStatusRightToLeft).
 * When a line has right-to-left text its runs are put in visual order
 * (rule L2) and a right-to-left run's glyphs from right to left, so the
 * glyphs of every run go left to right on the line and a right-to-left
 * run's string indices go down.
 */

#import <CoreText/CTLine.h>
#import <CoreText/CTFont.h>
#import <CoreText/CTStringAttributes.h>
#import <CoreText/CTParagraphStyle.h>
#include <math.h>
#import <objc/runtime.h>
#import "KTFont.h"
#import "CTTypes.h"
#import <Foundation/Foundation.h>
#include <minkar/stub.h>
#include <unicode/ubidi.h>

@interface CTRun : NSObject {
@public
   NSDictionary *_attributes;
   KTFont       *_font;
   CFRange       _range;
   CFIndex       _count;
   CGGlyph      *_glyphs;
   CGPoint      *_positions;
   CGSize       *_advances;
   CFIndex      *_indices;
   CGFloat       _width;
   CTRunStatus   _status;
}
@end

@interface CTLine : NSObject {
@public
   NSArray *_runs;
   CFRange  _range;
   CGFloat  _width;
   CGFloat  _ascent, _descent, _leading;
   CGFloat  _trailingWhitespace;
}
@end

CT_DEFINE_TYPE(CTLine, "CTLine")
CT_DEFINE_TYPE(CTRun, "CTRun")

/* The KTFont of an attribute value. */
KTFont *CTFontOfAttribute(id value) {
   if([value isKindOfClass:[KTFont class]])
    return value;
   if([value respondsToSelector:@selector(_ctFont)])
    return [value performSelector:@selector(_ctFont)];
   return nil;
}

static KTFont *defaultFont(void) {
   static KTFont *font;
   if(font==nil)
    font=(KTFont *)CTFontCreateWithName(CFSTR("Helvetica"),12,NULL);
   return font;
}

@implementation CTRun

-(void)dealloc {
   [_attributes release];
   [_font release];
   free(_glyphs);
   free(_positions);
   free(_advances);
   free(_indices);
   [super dealloc];
}

@end

@implementation CTLine

-(void)dealloc {
   [_runs release];
   [super dealloc];
}

@end

/* Where a tab at x ends: the first of the paragraph style's tab stops past
 * x, then the multiples of its default interval (28 points when it has
 * none, as with no style). */
static CGFloat tabStopAfter(NSDictionary *attributes, CGFloat x) {
   id         style=[attributes objectForKey:(NSString *)kCTParagraphStyleAttributeName];
   CFArrayRef stops=NULL;
   CGFloat    interval=0;

   // The key is AppKit's too: an NSParagraphStyle has its NSTextTabs.
   if(style!=nil && [style respondsToSelector:@selector(tabStops)] && [style respondsToSelector:@selector(defaultTabInterval)]){
    for(id tab in [style tabStops]){
     CGFloat location=[[tab valueForKey:@"location"] doubleValue];

     if(location>x)
      return location;
    }
    interval=[[style valueForKey:@"defaultTabInterval"] doubleValue];
   }
   else if(style!=nil && [style isKindOfClass:objc_lookUpClass("CTParagraphStyle")]){
    CTParagraphStyleGetValueForSpecifier((CTParagraphStyleRef)style,kCTParagraphStyleSpecifierTabStops,sizeof(stops),&stops);
    CTParagraphStyleGetValueForSpecifier((CTParagraphStyleRef)style,kCTParagraphStyleSpecifierDefaultTabInterval,sizeof(interval),&interval);
   }
   if(stops!=NULL){
    CFIndex i,count=CFArrayGetCount(stops);

    for(i=0;i<count;i++){
     CGFloat location=CTTextTabGetLocation((CTTextTabRef)CFArrayGetValueAtIndex(stops,i));

     if(location>x)
      return location;
    }
   }
   if(interval<=0)
    interval=28;
   return (floor(x/interval)+1)*interval;
}

static CTRun *makeRun(NSString *string, NSRange range, NSDictionary *attributes, CGFloat x) {
   CTRun   *run=[[CTRun alloc] init];
   KTFont  *font=CTFontOfAttribute([attributes objectForKey:(NSString *)kCTFontAttributeName]);
   CGFloat  kern=[[attributes objectForKey:(NSString *)kCTKernAttributeName] doubleValue];
   unichar *characters=malloc(sizeof(unichar)*MAX(range.length,1));

   if(font==nil)
    font=defaultFont();
   run->_attributes=[attributes copy];
   run->_font=[font retain];
   run->_range=CFRangeMake(range.location,range.length);
   run->_count=range.length;
   run->_glyphs=calloc(MAX(range.length,1),sizeof(CGGlyph));
   run->_positions=calloc(MAX(range.length,1),sizeof(CGPoint));
   run->_advances=calloc(MAX(range.length,1),sizeof(CGSize));
   run->_indices=calloc(MAX(range.length,1),sizeof(CFIndex));
   [string getCharacters:characters range:range];
   [font getGlyphs:run->_glyphs forCharacters:characters length:(unsigned)range.length];
   [font getAdvancements:run->_advances forGlyphs:run->_glyphs count:(unsigned)range.length];
   for(NSUInteger i=0;i<range.length;i++){
    // A tab draws nothing (the space's glyph, not the font's missing
    // glyph) and reaches the next tab stop.
    if(characters[i]=='\t'){
     unichar space=' ';

     [font getGlyphs:&run->_glyphs[i] forCharacters:&space length:1];
     run->_advances[i].width=tabStopAfter(attributes,x+run->_width)-(x+run->_width);
    }
    else
     run->_advances[i].width+=kern;
    run->_positions[i]=CGPointMake(x+run->_width,0);
    run->_indices[i]=range.location+i;
    run->_width+=run->_advances[i].width;
   }
   free(characters);
   return [run autorelease];
}

/* The paragraph's base level for ubidi: from the base writing direction
 * of the paragraph style at the line's start (a CTParagraphStyle, or an
 * AppKit paragraph style, whose numbers are the same), natural when it
 * has none. */
static UBiDiLevel baseLevelOf(NSAttributedString *text) {
   id      style=([text length]>0)?[text attribute:(NSString *)kCTParagraphStyleAttributeName atIndex:0 effectiveRange:NULL]:nil;
   int8_t  direction=kCTWritingDirectionNatural;

   if(style!=nil && [style isKindOfClass:objc_lookUpClass("CTParagraphStyle")]){
    CTWritingDirection value=kCTWritingDirectionNatural;

    if(CTParagraphStyleGetValueForSpecifier((CTParagraphStyleRef)style,kCTParagraphStyleSpecifierBaseWritingDirection,sizeof(value),&value))
     direction=value;
   }
   else if(style!=nil && [style respondsToSelector:@selector(baseWritingDirection)])
    direction=(int8_t)[[style valueForKey:@"baseWritingDirection"] integerValue];
   if(direction==kCTWritingDirectionLeftToRight)
    return 0;
   if(direction==kCTWritingDirectionRightToLeft)
    return 1;
   return UBIDI_DEFAULT_LTR;
}

/* Each UTF-16 unit's embedding level, or NULL when the line is left to
 * right throughout (every level 0), as most are. */
static UBiDiLevel *copyLevels(NSString *string, NSAttributedString *text) {
   NSUInteger  length=[string length];
   UChar      *units;
   UBiDi      *bidi;
   UErrorCode  status=U_ZERO_ERROR;
   UBiDiLevel *levels=NULL;

   if(length==0 || length>INT32_MAX)
    return NULL;
   units=malloc(sizeof(UChar)*length);
   [string getCharacters:(unichar *)units range:NSMakeRange(0,length)];
   bidi=ubidi_openSized((int32_t)length,0,&status);
   if(U_SUCCESS(status))
    ubidi_setPara(bidi,units,(int32_t)length,baseLevelOf(text),NULL,&status);
   if(U_SUCCESS(status) && !(ubidi_getDirection(bidi)==UBIDI_LTR && ubidi_getParaLevel(bidi)==0)){
    const UBiDiLevel *all=ubidi_getLevels(bidi,&status);

    if(U_SUCCESS(status) && all!=NULL){
     levels=malloc(sizeof(UBiDiLevel)*length);
     memcpy(levels,all,sizeof(UBiDiLevel)*length);
    }
   }
   if(bidi!=NULL)
    ubidi_close(bidi);
   free(units);
   return levels;
}

/* The runs in visual order (UAX #9, rule L2, by their levels), each
 * right-to-left run's glyphs reversed, and every glyph placed again from
 * x = 0 left to right. */
static NSArray *visualRuns(NSArray *runs, const UBiDiLevel *runLevels) {
   NSUInteger      count=[runs count],i;
   int32_t        *order=malloc(sizeof(int32_t)*MAX(count,1));
   NSMutableArray *visual=[NSMutableArray arrayWithCapacity:count];
   CGFloat         x=0;

   ubidi_reorderVisual(runLevels,(int32_t)count,order);
   for(i=0;i<count;i++){
    CTRun *run=[runs objectAtIndex:order[i]];

    if(run->_status&kCTRunStatusRightToLeft){
     for(CFIndex a=0,b=run->_count-1;a<b;a++,b--){
      CGGlyph glyph=run->_glyphs[a]; run->_glyphs[a]=run->_glyphs[b]; run->_glyphs[b]=glyph;
      CGSize  advance=run->_advances[a]; run->_advances[a]=run->_advances[b]; run->_advances[b]=advance;
      CFIndex index=run->_indices[a]; run->_indices[a]=run->_indices[b]; run->_indices[b]=index;
     }
    }
    for(CFIndex g=0;g<run->_count;g++){
     run->_positions[g]=CGPointMake(x,0);
     x+=run->_advances[g].width;
    }
    [visual addObject:run];
   }
   free(order);
   return visual;
}

CTLineRef CTLineCreateWithAttributedString(CFAttributedStringRef attrString) {
   NSAttributedString *text=(NSAttributedString *)attrString;
   NSString           *string=[text string];
   NSUInteger          length=[string length],location=0;
   NSMutableArray     *runs=[NSMutableArray array];
   CTLine             *line=[[CTLine alloc] init];
   CGFloat             x=0;
   UBiDiLevel         *levels=copyLevels(string,text);
   NSMutableData      *runLevels=[NSMutableData data];

   while(location<length){
    NSRange       range;
    NSDictionary *attributes=[text attributesAtIndex:location effectiveRange:&range];
    range=NSIntersectionRange(range,NSMakeRange(location,length-location));
    // A run keeps one level: it ends where the level changes.
    if(levels!=NULL)
     for(NSUInteger i=range.location+1;i<NSMaxRange(range);i++)
      if(levels[i]!=levels[range.location]){
       range.length=i-range.location;
       break;
      }
    CTRun        *run=makeRun(string,range,attributes,x);
    if(levels!=NULL){
     UBiDiLevel level=levels[range.location];

     if(level&1)
      run->_status|=kCTRunStatusRightToLeft;
     [runLevels appendBytes:&level length:sizeof(level)];
    }
    [runs addObject:run];
    x+=run->_width;
    line->_ascent=MAX(line->_ascent,[run->_font ascender]);
    line->_descent=MAX(line->_descent,[run->_font descender]);
    line->_leading=MAX(line->_leading,[run->_font leading]);
    location=NSMaxRange(range);
   }
   if(length==0){
    KTFont *font=defaultFont();
    line->_ascent=[font ascender];
    line->_descent=[font descender];
    line->_leading=[font leading];
   }
   /* Trailing white space: spaces, tabs and line ends at the end. */
   {
    NSCharacterSet *white=[NSCharacterSet whitespaceAndNewlineCharacterSet];
    for(CTRun *run in [runs reverseObjectEnumerator]){
     CFIndex i;
     for(i=run->_count-1;i>=0;i--){
      if(![white characterIsMember:[string characterAtIndex:run->_indices[i]]])
       break;
      line->_trailingWhitespace+=run->_advances[i].width;
     }
     if(i>=0)
      break;
    }
   }
   if(levels!=NULL && [runs count]>0)
    line->_runs=[visualRuns(runs,(const UBiDiLevel *)[runLevels bytes]) copy];
   else
    line->_runs=[runs copy];
   free(levels);
   line->_range=CFRangeMake(0,length);
   line->_width=x;
   return (CTLineRef)line;
}

CFIndex CTLineGetGlyphCount(CTLineRef self) {
   CFIndex count=0;
   for(CTRun *run in ((CTLine *)self)->_runs)
    count+=run->_count;
   return count;
}

CFArrayRef CTLineGetGlyphRuns(CTLineRef self) {
   return (CFArrayRef)((CTLine *)self)->_runs;
}

CFRange CTLineGetStringRange(CTLineRef self) {
   return ((CTLine *)self)->_range;
}

double CTLineGetTypographicBounds(CTLineRef self, CGFloat *ascent, CGFloat *descent, CGFloat *leading) {
   CTLine *line=(CTLine *)self;
   if(ascent!=NULL) *ascent=line->_ascent;
   if(descent!=NULL) *descent=line->_descent;
   if(leading!=NULL) *leading=line->_leading;
   return line->_width;
}

double CTLineGetTrailingWhitespaceWidth(CTLineRef self) {
   return ((CTLine *)self)->_trailingWhitespace;
}

CGRect CTLineGetBoundsWithOptions(CTLineRef self, CTLineBoundsOptions options) {
   CTLine *line=(CTLine *)self;
   CGFloat leading=(options&kCTLineBoundsExcludeTypographicLeading)?0:line->_leading;
   return CGRectMake(0,-line->_descent-leading,line->_width,line->_ascent+line->_descent+leading);
}

CGRect CTLineGetImageBounds(CTLineRef self, CGContextRef context) {
   CTLine *line=(CTLine *)self;
   CGPoint origin=(context!=NULL)?CGContextGetTextPosition(context):CGPointZero;
   CGFloat width=line->_width-line->_trailingWhitespace;
   if(width<=0)
    return CGRectNull;
   return CGRectMake(origin.x,origin.y-line->_descent,width,line->_ascent+line->_descent);
}

double CTLineGetPenOffsetForFlush(CTLineRef self, CGFloat flushFactor, double flushWidth) {
   CTLine *line=(CTLine *)self;
   double  room=flushWidth-(line->_width-line->_trailingWhitespace);
   if(room<=0)
    return 0;
   return room*MIN(MAX(flushFactor,0),1);
}

CGFloat CTLineGetOffsetForStringIndex(CTLineRef self, CFIndex charIndex, CGFloat *secondaryOffset) {
   CTLine *line=(CTLine *)self;
   CGFloat offset=line->_width;

   for(CTRun *run in line->_runs){
    if(charIndex<run->_range.location+run->_range.length && charIndex>=run->_range.location){
     // The caret before the character: its glyph's left edge, or its
     // right edge in a right-to-left run.
     for(CFIndex i=0;i<run->_count;i++)
      if(run->_indices[i]==charIndex){
       offset=run->_positions[i].x;
       if(run->_status&kCTRunStatusRightToLeft)
        offset+=run->_advances[i].width;
       break;
      }
     break;
    }
   }
   if(charIndex<=0)
    offset=0;
   if(secondaryOffset!=NULL)
    *secondaryOffset=offset;
   return offset;
}

/* The caret index nearest the point: before a glyph's character when the
   point is in the glyph's leading half (its left half, or its right half
   in a right-to-left run), after it otherwise. */
CFIndex CTLineGetStringIndexForPosition(CTLineRef self, CGPoint position) {
   CTLine *line=(CTLine *)self;

   if(position.x<=0)
    return line->_range.location;
   for(CTRun *run in line->_runs)
    for(CFIndex i=0;i<run->_count;i++){
     CGFloat start=run->_positions[i].x,advance=run->_advances[i].width;
     if(position.x<start+advance){
      BOOL leftHalf=(position.x<start+advance/2);
      BOOL before=(run->_status&kCTRunStatusRightToLeft)?!leftHalf:leftHalf;

      return run->_indices[i]+(before?0:1);
     }
    }
   return line->_range.location+line->_range.length;
}

static CGColorRef colorOf(id value) {
   if(value==nil)
    return NULL;
   if([value respondsToSelector:@selector(CGColor)])
    return (CGColorRef)[value performSelector:@selector(CGColor)];
   return (CGColorRef)value;
}

static void drawRun(CTRun *run, CGContextRef context, CFRange range, CGPoint origin) {
   NSDictionary *attributes=run->_attributes;
   CGFontRef     cgFont;
   CFIndex       start=range.location,count=(range.length==0)?run->_count-range.location:range.length;
   CGPoint      *positions;
   CGColorRef    color=colorOf([attributes objectForKey:(NSString *)kCTForegroundColorAttributeName]);
   BOOL          fromContext=[[attributes objectForKey:(NSString *)kCTForegroundColorFromContextAttributeName] boolValue];
   int32_t       underline=[[attributes objectForKey:(NSString *)kCTUnderlineStyleAttributeName] intValue];

   if(count<=0 || start<0 || start+count>run->_count)
    return;
   /* The run's own face: by its name, a font made from data (a web page's,
      named as an installed font) drew its glyph numbers with another
      font's glyphs. */
   cgFont=CTFontCopyGraphicsFont((CTFontRef)run->_font,NULL);
   if(cgFont==NULL)
    cgFont=CGFontCreateWithFontName((CFStringRef)[(NSString *)CTFontCopyFullName((CTFontRef)run->_font) autorelease]);
   CGContextSaveGState(context);
   if(color!=NULL && !fromContext)
    CGContextSetFillColorWithColor(context,color);
   if(cgFont!=NULL){
    CGContextSetFont(context,cgFont);
    CGContextSetFontSize(context,[run->_font pointSize]);
   }
   positions=malloc(sizeof(CGPoint)*count);
   for(CFIndex i=0;i<count;i++)
    positions[i]=CGPointMake(origin.x+run->_positions[start+i].x,origin.y+run->_positions[start+i].y);
   /* From the run's origin, in text space; positions, in user space, are
      the underline's. */
   CGContextSetTextPosition(context,origin.x,origin.y);
   CGContextShowGlyphsAtPositions(context,run->_glyphs+start,run->_positions+start,count);
   if((underline&0xff)!=kCTUnderlineStyleNone){
    CGFloat thickness=[run->_font underlineThickness],y=origin.y+[run->_font underlinePosition];
    CGFloat from=positions[0].x,to=positions[count-1].x+run->_advances[start+count-1].width;
    CGColorRef lineColor=colorOf([attributes objectForKey:(NSString *)kCTUnderlineColorAttributeName]);
    if(lineColor!=NULL)
     CGContextSetFillColorWithColor(context,lineColor);
    if((underline&0xff)==kCTUnderlineStyleThick)
     thickness*=2;
    CGContextFillRect(context,CGRectMake(from,y-thickness/2,to-from,MAX(thickness,1)));
    if((underline&0xff)==kCTUnderlineStyleDouble)
     CGContextFillRect(context,CGRectMake(from,y-thickness*2.5,to-from,MAX(thickness,1)));
   }
   free(positions);
   CGContextRestoreGState(context);
   CGFontRelease(cgFont);
}

void CTLineDraw(CTLineRef self, CGContextRef context) {
   CGPoint origin=CGContextGetTextPosition(context);
   for(CTRun *run in ((CTLine *)self)->_runs)
    drawRun(run,context,CFRangeMake(0,0),origin);
}

CTLineRef CTLineCreateTruncatedLine(CTLineRef self, double width, CTLineTruncationType truncationType, CTLineRef token) {
   CTLine *line=(CTLine *)self;
   if(line->_width<=width)
    return (CTLineRef)[line retain];
   if(width<=0)
    return NULL;
   /* Only from the end: keep the glyphs that fit with the token. */
   CGFloat room=width-((token!=NULL)?((CTLine *)token)->_width:0);
   CTLine         *cut=[[CTLine alloc] init];
   NSMutableArray *runs=[NSMutableArray array];
   CGFloat         x=0;
   for(CTRun *run in line->_runs){
    CFIndex n=0;
    while(n<run->_count && run->_positions[n].x+run->_advances[n].width<=room)
     n++;
    if(n==0)
     break;
    CTRun *part=[[[CTRun alloc] init] autorelease];
    part->_attributes=[run->_attributes retain];
    part->_font=[run->_font retain];
    part->_count=n;
    part->_status=run->_status;
    part->_glyphs=malloc(sizeof(CGGlyph)*n); memcpy(part->_glyphs,run->_glyphs,sizeof(CGGlyph)*n);
    part->_positions=malloc(sizeof(CGPoint)*n); memcpy(part->_positions,run->_positions,sizeof(CGPoint)*n);
    part->_advances=malloc(sizeof(CGSize)*n); memcpy(part->_advances,run->_advances,sizeof(CGSize)*n);
    part->_indices=malloc(sizeof(CFIndex)*n); memcpy(part->_indices,run->_indices,sizeof(CFIndex)*n);
    // The characters kept: the lowest index kept on (a right-to-left
    // run's glyphs on the left are its last characters).
    CFIndex first=part->_indices[0];
    for(CFIndex i=0;i<n;i++){
     part->_width+=part->_advances[i].width;
     first=MIN(first,part->_indices[i]);
    }
    part->_range=CFRangeMake(first,n);
    x=part->_positions[n-1].x+part->_advances[n-1].width;
    [runs addObject:part];
    if(n<run->_count)
     break;
   }
   if(token!=NULL)
    for(CTRun *run in ((CTLine *)token)->_runs){
     CTRun *part=[[[CTRun alloc] init] autorelease];
     CFIndex n=run->_count;
     part->_attributes=[run->_attributes retain];
     part->_font=[run->_font retain];
     part->_range=CFRangeMake(line->_range.location+line->_range.length,0);
     part->_count=n;
     part->_glyphs=malloc(sizeof(CGGlyph)*MAX(n,1)); memcpy(part->_glyphs,run->_glyphs,sizeof(CGGlyph)*n);
     part->_positions=malloc(sizeof(CGPoint)*MAX(n,1));
     part->_advances=malloc(sizeof(CGSize)*MAX(n,1)); memcpy(part->_advances,run->_advances,sizeof(CGSize)*n);
     part->_indices=malloc(sizeof(CFIndex)*MAX(n,1));
     for(CFIndex i=0;i<n;i++){
      part->_positions[i]=CGPointMake(x+run->_positions[i].x,0);
      part->_indices[i]=kCFNotFound;
      part->_width+=part->_advances[i].width;
     }
     [runs addObject:part];
    }
   cut->_runs=[runs copy];
   cut->_range=line->_range;
   cut->_ascent=line->_ascent;
   cut->_descent=line->_descent;
   cut->_leading=line->_leading;
   for(CTRun *run in runs)
    cut->_width+=run->_width;
   return (CTLineRef)cut;
}

/* ---- Runs ---- */

CFIndex CTRunGetGlyphCount(CTRunRef self) { return ((CTRun *)self)->_count; }
CFDictionaryRef CTRunGetAttributes(CTRunRef self) { return (CFDictionaryRef)((CTRun *)self)->_attributes; }
/* Right to left for a run of an odd embedding level (above). A run's
   string indices always go one way (one glyph per UTF-16 unit, no
   reordering within it), so it is never non-monotonic; fonts here are
   drawn without a matrix of their own (CTFontGetMatrix), so no run has a
   non-identity one. */
CTRunStatus CTRunGetStatus(CTRunRef self) { return ((CTRun *)self)->_status; }
const CGGlyph *CTRunGetGlyphsPtr(CTRunRef self) { return ((CTRun *)self)->_glyphs; }
const CGPoint *CTRunGetPositionsPtr(CTRunRef self) { return ((CTRun *)self)->_positions; }
const CGSize *CTRunGetAdvancesPtr(CTRunRef self) { return ((CTRun *)self)->_advances; }
const CFIndex *CTRunGetStringIndicesPtr(CTRunRef self) { return ((CTRun *)self)->_indices; }
CFRange CTRunGetStringRange(CTRunRef self) { return ((CTRun *)self)->_range; }

#define COPY_RANGE(field,type) \
   CTRun *run=(CTRun *)self; \
   CFIndex n=(range.length==0)?run->_count-range.location:range.length; \
   if(range.location>=0 && n>=0 && range.location+n<=run->_count) \
    memcpy(buffer,run->field+range.location,sizeof(type)*n);

void CTRunGetGlyphs(CTRunRef self, CFRange range, CGGlyph *buffer) { COPY_RANGE(_glyphs,CGGlyph) }
void CTRunGetPositions(CTRunRef self, CFRange range, CGPoint *buffer) { COPY_RANGE(_positions,CGPoint) }
void CTRunGetAdvances(CTRunRef self, CFRange range, CGSize *buffer) { COPY_RANGE(_advances,CGSize) }
void CTRunGetStringIndices(CTRunRef self, CFRange range, CFIndex *buffer) { COPY_RANGE(_indices,CFIndex) }

double CTRunGetTypographicBounds(CTRunRef self, CFRange range, CGFloat *ascent, CGFloat *descent, CGFloat *leading) {
   CTRun  *run=(CTRun *)self;
   CFIndex n=(range.length==0)?run->_count-range.location:range.length;
   double  width=0;
   if(ascent!=NULL) *ascent=[run->_font ascender];
   if(descent!=NULL) *descent=[run->_font descender];
   if(leading!=NULL) *leading=[run->_font leading];
   for(CFIndex i=range.location;i<range.location+n && i<run->_count;i++)
    width+=run->_advances[i].width;
   return width;
}

void CTRunDraw(CTRunRef self, CGContextRef context, CFRange range) {
   drawRun((CTRun *)self,context,range,CGContextGetTextPosition(context));
}
