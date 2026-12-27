/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/NSKeyedArchiver.h>

#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSTextTab.h>
#import <AppKit/NSTextList.h>
#import <AppKit/NSTextBlock.h>
#import <Foundation/NSSet.h>
#import "NSAppKitSecureDecoding.h"
#import <objc/runtime.h>

/* Minkar: state kept beside the instance variables (apps subclass the
   class, so its layout does not change), copied with the style. */
static char tighteningKey;
static char usesDefaultHyphenationKey;

void _NSParagraphStyleCopyAssociatedState(NSParagraphStyle *style,NSParagraphStyle *other) {
   objc_setAssociatedObject(style,&tighteningKey,objc_getAssociatedObject(other,&tighteningKey),OBJC_ASSOCIATION_RETAIN);
   objc_setAssociatedObject(style,&usesDefaultHyphenationKey,objc_getAssociatedObject(other,&usesDefaultHyphenationKey),OBJC_ASSOCIATION_RETAIN);
}

void _NSParagraphStyleSetUsesDefaultHyphenation(NSParagraphStyle *style,BOOL flag) {
   objc_setAssociatedObject(style,&usesDefaultHyphenationKey,[NSNumber numberWithBool:flag],OBJC_ASSOCIATION_RETAIN);
}

@implementation NSParagraphStyle

+(NSParagraphStyle *)defaultParagraphStyle {
   static NSParagraphStyle *shared=nil;

   if(shared==nil)
    shared=[self new];

   return shared;
}

+(NSArray *)_defaultTabStops {
   static NSArray *shared=nil;

   if(shared==nil){
    int        i,count=12;
    NSTextTab *tabs[count];

    for(i=0;i<count;i++){
     tabs[i]=[[[NSTextTab alloc] initWithType:NSLeftTabStopType location:(i+1)*28.0] autorelease];
    }
    shared=[[NSArray alloc] initWithObjects:tabs count:count];
   }

   return shared;
}

-(void)_initWithDefaults {
   /* Minkar: natural, as the public page for defaultParagraphStyle gives
      it (written from the session's knowledge of that page, without network
      access to fetch it; to be checked by the audit). The typesetter takes
      natural as the direction the paragraph's text gives, what it did for
      every paragraph before; left to right and right to left now set it. */
   _writingDirection=NSWritingDirectionNatural;
   _paragraphSpacing=0;
   _paragraphSpacingBefore=0;
   _textBlocks=nil;
   _textLists=nil;
   _headerLevel=0;
   _firstLineHeadIndent=0;
   _headIndent=0;
   _tailIndent=0;
   _alignment=NSNaturalTextAlignment;
   _lineBreakMode=NSLineBreakByWordWrapping;
   _minimumLineHeight=0;
   _maximumLineHeight=0;
   _lineHeightMultiple=0;
   _lineSpacing=0;
   _defaultTabInterval=0;
   _tabStops=[[[self class] _defaultTabStops] retain];
   _hyphenationFactor=0;
   _tighteningFactorForTruncation=0;
}

/* The documentation of NSSecureCoding: each object is read with its
   class and each number bounded before it is kept. A length (indents,
   spacings, line heights, the tab interval) is finite and at most
   MAX_DECODED_LENGTH points: Minkar's own bound, no text is laid out that
   wide. */
+(BOOL)supportsSecureCoding {
   return YES;
}

#define MAX_DECODED_LENGTH 1000000.0

static BOOL decodeLength(NSCoder *coder,NSString *key,double min,double max,CGFloat *value){
   double decoded=[coder decodeDoubleForKey:key];

   if(!NSAppKitDecodedNumberIsValid(decoded,min,max))
    return NO;
   *value=decoded;
   return YES;
}

static NSArray *decodeArrayOf(NSCoder *coder,NSString *key,Class cls,BOOL *valid){
   NSArray *array;

   if(![coder containsValueForKey:key])
    return nil;
   array=[coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class],cls,nil] forKey:key];
   /* A style without blocks or lists has the key, with nil. */
   if(array==nil)
    return nil;
   if(![array isKindOfClass:[NSArray class]]){
    *valid=NO;
    return nil;
   }
   for(id item in array)
    if(![item isKindOfClass:cls]){
     *valid=NO;
     return nil;
    }
   return array;
}

-initWithCoder:(NSCoder *)coder {
   if([coder allowsKeyedCoding]){
    BOOL    valid=YES;
    NSInteger direction=[coder containsValueForKey:@"BaseWritingDirection"]?[coder decodeIntegerForKey:@"BaseWritingDirection"]:NSWritingDirectionNatural;
    NSInteger headerLevel=[coder decodeIntegerForKey:@"HeaderLevel"];
    NSInteger alignment=[coder decodeIntegerForKey:@"Alignment"];
    NSInteger lineBreakMode=[coder decodeIntegerForKey:@"LineBreakMode"];
    NSArray *blocks=decodeArrayOf(coder,@"Blocks",[NSTextBlock class],&valid);
    NSArray *lists=decodeArrayOf(coder,@"Lists",[NSTextList class],&valid);
    NSArray *tabs=decodeArrayOf(coder,@"Tabs",[NSTextTab class],&valid);
    CGFloat hyphenation=0,tightening=0;

    /* Minkar: an archive without the key is natural, the default. */
    _writingDirection=direction;
    _headerLevel=headerLevel;
    _alignment=alignment;
    _lineBreakMode=lineBreakMode;
    /* The documented values: a direction (natural, left to right, right to
       left), an alignment and a line break mode of their enumerations, a
       header level of 0 (none) to 6. */
    if(direction<NSWritingDirectionNatural || direction>NSWritingDirectionRightToLeft ||
       alignment<NSTextAlignmentLeft || alignment>NSTextAlignmentNatural ||
       lineBreakMode<NSLineBreakByWordWrapping || lineBreakMode>NSLineBreakByTruncatingMiddle ||
       headerLevel<0 || headerLevel>6)
     valid=NO;
    if(!decodeLength(coder,@"ParagraphSpacing",0,MAX_DECODED_LENGTH,&_paragraphSpacing) ||
       !decodeLength(coder,@"ParagraphSpacingBefore",0,MAX_DECODED_LENGTH,&_paragraphSpacingBefore) ||
       !decodeLength(coder,@"FirstLineHeadIndent",0,MAX_DECODED_LENGTH,&_firstLineHeadIndent) ||
       !decodeLength(coder,@"HeadIndent",0,MAX_DECODED_LENGTH,&_headIndent) ||
       /* Negative: from the trailing margin. */
       !decodeLength(coder,@"TailIndent",-MAX_DECODED_LENGTH,MAX_DECODED_LENGTH,&_tailIndent) ||
       !decodeLength(coder,@"MinimumLineHeight",0,MAX_DECODED_LENGTH,&_minimumLineHeight) ||
       !decodeLength(coder,@"MaximumLineHeight",0,MAX_DECODED_LENGTH,&_maximumLineHeight) ||
       !decodeLength(coder,@"LineHeightMultiple",0,MAX_DECODED_LENGTH,&_lineHeightMultiple) ||
       !decodeLength(coder,@"LineSpacing",0,MAX_DECODED_LENGTH,&_lineSpacing) ||
       !decodeLength(coder,@"DefaultTabInterval",0,MAX_DECODED_LENGTH,&_defaultTabInterval) ||
       /* The documentation: 0.0 to 1.0. */
       !decodeLength(coder,@"HyphenationFactor",0,1,&hyphenation) ||
       !decodeLength(coder,@"TighteningFactor",0,MAX_DECODED_LENGTH,&tightening))
     valid=NO;
    _hyphenationFactor=hyphenation;
    _tighteningFactorForTruncation=tightening;
    _lineBreakStrategy=NSLineBreakStrategyNone;
    if(!valid || NSAppKitDecodingHasFailed(coder)){
     NSAppKitDecodingFailed(coder,@"The paragraph style could not be read");
     [self release];
     return nil;
    }
    _textBlocks=[blocks copy];
    _textLists=[lists copy];
    _tabStops=[tabs copy];
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"-[%@ %s] is not implemented for coder %@",[self class],sel_getName(_cmd),coder];
   }

   return self;
}

-init {
   [self _initWithDefaults];
   return self;
}

-initWithParagraphStyle:(NSParagraphStyle *)other {
   _writingDirection=other->_writingDirection;
   _paragraphSpacing=other->_paragraphSpacing;
   _paragraphSpacingBefore=other->_paragraphSpacingBefore;
   _textBlocks=[other->_textBlocks copy];
   _textLists=[other->_textLists copy];
   _headerLevel=other->_headerLevel;
   _firstLineHeadIndent=other->_firstLineHeadIndent;
   _headIndent=other->_headIndent;
   _tailIndent=other->_tailIndent;
   _alignment=other->_alignment;
   _lineBreakMode=other->_lineBreakMode;
   _lineBreakStrategy=other->_lineBreakStrategy;
   _minimumLineHeight=other->_minimumLineHeight;
   _maximumLineHeight=other->_maximumLineHeight;
   _lineHeightMultiple=other->_lineHeightMultiple;
   _lineSpacing=other->_lineSpacing;
   _defaultTabInterval=other->_defaultTabInterval;
   _tabStops=[other->_tabStops copy];
   _hyphenationFactor=other->_hyphenationFactor;
   _tighteningFactorForTruncation=other->_tighteningFactorForTruncation;
   _NSParagraphStyleCopyAssociatedState(self,other);
   return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
        if ([coder isKindOfClass: [NSKeyedArchiver class]]) {
                [coder encodeInt: _writingDirection forKey: @"BaseWritingDirection"];
                [coder encodeFloat: _paragraphSpacing forKey: @"ParagraphSpacing"];
                [coder encodeFloat: _paragraphSpacingBefore forKey: @"ParagraphSpacingBefore"];
                [coder encodeObject: _textBlocks forKey: @"Blocks"];
                [coder encodeObject: _textLists forKey: @"Lists"];
                [coder encodeInt: _headerLevel forKey: @"HeaderLevel"];
                [coder encodeFloat: _firstLineHeadIndent forKey: @"FirstLineHeadIndent"];
                [coder encodeFloat: _headIndent forKey: @"HeadIndent"];
                [coder encodeFloat: _tailIndent forKey: @"TailIndent"];
                [coder encodeInt: _alignment forKey: @"Alignment"];
                [coder encodeInt: _lineBreakMode forKey: @"LineBreakMode"];
                [coder encodeFloat: _minimumLineHeight forKey: @"MinimumLineHeight"];
                [coder encodeFloat: _maximumLineHeight forKey: @"MaximumLineHeight"];
                [coder encodeFloat: _lineHeightMultiple forKey: @"LineHeightMultiple"];
                [coder encodeFloat: _lineSpacing forKey: @"LineSpacing"];
                [coder encodeFloat: _defaultTabInterval forKey: @"DefaultTabInterval"];
                [coder encodeObject: _tabStops forKey: @"Tabs"];
                [coder encodeFloat: _hyphenationFactor forKey: @"HyphenationFactor"];
                [coder encodeFloat: _tighteningFactorForTruncation forKey: @"TighteningFactor"];
        } else {
                NSUnimplementedMethod();
        }
}

-(void)dealloc {
   [_textBlocks release];
   [_textLists release];
   [_tabStops release];
   [super dealloc];
}

-copy {
   return [self retain];
}

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

static inline id mutableCopyWithZone(NSParagraphStyle *self,NSZone *zone){
   return [[NSMutableParagraphStyle allocWithZone:zone] initWithParagraphStyle:self];
}

-mutableCopy {
   return mutableCopyWithZone(self,NULL);
}

-mutableCopyWithZone:(NSZone *)zone {
   return mutableCopyWithZone(self,zone);
}

-(NSWritingDirection)baseWritingDirection {
   return _writingDirection;
}

-(CGFloat)paragraphSpacing {
   return _paragraphSpacing;
}

-(CGFloat)paragraphSpacingBefore {
   return _paragraphSpacingBefore;
}

-(NSArray *)textBlocks {
   return _textBlocks;
}

-(NSArray *)textLists {
   return _textLists;
}

-(NSInteger)headerLevel {
   return _headerLevel;
}

-(CGFloat)firstLineHeadIndent {
   return _firstLineHeadIndent;
}

-(CGFloat)headIndent {
   return _headIndent;
}

-(CGFloat)tailIndent {
   return _tailIndent;
}

-(NSTextAlignment)alignment {
   return _alignment;
}

-(NSLineBreakMode)lineBreakMode {
   return _lineBreakMode;
}

-(NSLineBreakStrategy)lineBreakStrategy {
   return _lineBreakStrategy;
}

-(CGFloat)minimumLineHeight {
   return _minimumLineHeight;
}

-(CGFloat)maximumLineHeight {
   return _maximumLineHeight;
}

-(CGFloat)lineHeightMultiple {
   return _lineHeightMultiple;
}

-(CGFloat)lineSpacing {
   return _lineSpacing;
}

-(CGFloat)defaultTabInterval {
   return _defaultTabInterval;
}

-(NSArray *)tabStops {
   return _tabStops;
}

-(float)hyphenationFactor {
   return _hyphenationFactor;
}

-(float)tighteningFactorForTruncation {
   return _tighteningFactorForTruncation;
}

/* API 23 (written from the session's knowledge of the public page for
   NSParagraphStyle usesDefaultHyphenation, without network access to fetch
   it; to be checked by the audit): NO unless set. */
-(BOOL)usesDefaultHyphenation {
   return [objc_getAssociatedObject(self,&usesDefaultHyphenationKey) boolValue];
}

- (BOOL)isEqual:(id)object
{
    if (self == object)  {
        return YES;
    }
    if (![object isKindOfClass:[NSParagraphStyle class]]) {
        return NO;
    }
    NSParagraphStyle *other = (NSParagraphStyle *)object;
    return (_writingDirection == other->_writingDirection &&
            _paragraphSpacing == other->_paragraphSpacing &&
            _paragraphSpacingBefore == other->_paragraphSpacingBefore &&
            _headerLevel == other->_headerLevel &&
            _firstLineHeadIndent == other->_firstLineHeadIndent &&
            _headIndent == other->_headIndent &&
            _tailIndent == other->_tailIndent &&
            _alignment == other->_alignment &&
            _lineBreakMode == other->_lineBreakMode &&
            _minimumLineHeight == other->_minimumLineHeight &&
            _maximumLineHeight == other->_maximumLineHeight &&
            _lineHeightMultiple == other->_lineHeightMultiple &&
            _lineSpacing == other->_lineSpacing &&
            _defaultTabInterval == other->_defaultTabInterval &&
            _hyphenationFactor == other->_hyphenationFactor &&
            _tighteningFactorForTruncation == other->_tighteningFactorForTruncation &&
            [self usesDefaultHyphenation] == [other usesDefaultHyphenation] &&
            [self allowsDefaultTighteningForTruncation] == [other allowsDefaultTighteningForTruncation] &&
            (_tabStops == other->_tabStops || [_tabStops isEqual:other->_tabStops]) &&
            (_textBlocks == other->_textBlocks || [_textBlocks isEqual:other->_textBlocks]) &&
            (_textLists == other->_textLists || [_textLists isEqual:other->_textLists]));
}

- (NSString*)description
{
        NSMutableString* tabsString = [NSMutableString stringWithString: @" (\n"];

        for (NSTextTab* tab in _tabStops) {
                switch ([tab tabStopType]) {
                        case NSLeftTabStopType:
                                [tabsString appendString: [NSString stringWithFormat: @"%fL", [tab location]]];
                                break;
                        case NSRightTabStopType:
                                [tabsString appendString: [NSString stringWithFormat: @"%fR", [tab location]]];
                                break;
                        case NSCenterTabStopType:
                                [tabsString appendString: [NSString stringWithFormat: @"%fC", [tab location]]];
                                break;
                        case NSDecimalTabStopType:
                                [tabsString appendString: [NSString stringWithFormat: @"%fD", [tab location]]];
                                break;
                }
        }
        [tabsString appendString: @")"];

        return [NSString stringWithFormat: @"Alignment %d, LineSpacing %f, ParagraphSpacing %f, "
            @"ParagraphSpacingBefore %f, HeadIndent %f, TailIndent %f, FirstLineHeadIndent %f, "
            @"LineHeight %f/%f, LineHeightMultiple %f, LineBreakMode %d, Tabs %@, "
            @"DefaultTabInterval %f, Blocks %@, Lists %@, BaseWritingDirection %d, "
            @"HyphenationFactor %f, TighteningFactor %f, HeaderLevel %d",
            _alignment, _lineSpacing, _paragraphSpacing,
            _paragraphSpacingBefore, _headIndent, _tailIndent, _firstLineHeadIndent,
            _minimumLineHeight, _maximumLineHeight, _lineHeightMultiple, _lineBreakMode, tabsString,
            _defaultTabInterval, _textBlocks, _textLists, _writingDirection,
            _hyphenationFactor, _tighteningFactorForTruncation, _headerLevel];
}

@end

@implementation NSParagraphStyle (MinkarTightening)
-(BOOL)allowsDefaultTighteningForTruncation { return [objc_getAssociatedObject(self,&tighteningKey) boolValue]; }
@end

@implementation NSMutableParagraphStyle (MinkarTightening)
-(void)setAllowsDefaultTighteningForTruncation:(BOOL)flag {
   objc_setAssociatedObject(self,&tighteningKey,[NSNumber numberWithBool:flag],OBJC_ASSOCIATION_RETAIN);
}
@end
