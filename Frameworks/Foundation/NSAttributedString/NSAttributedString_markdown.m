/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Markdown into attributed strings (API 21): NSPresentationIntent, the
 * parsing options, and NSAttributedString's Markdown initializers. Cyberduck
 * and IINA reach them through Sparkle, for release notes written in
 * Markdown (group cr/appkit-selectors-4).
 *
 * Minkar's own parser, written from the CommonMark specification (its
 * block structure, then inline structure: emphasis by delimiter runs,
 * links and their reference definitions, code spans, autolinks, raw HTML,
 * entities, escapes, line breaks) and the GitHub Flavored Markdown
 * extensions the inline intents name (strikethrough, tables). What the
 * text and its attributes are comes from the public documentation of the
 * classes:
 *
 * - The text is the source without its markup. With the full syntax the
 *   blocks follow one another with nothing between them: where a block
 *   starts and ends is its NSPresentationIntentAttributeName, as the tree's
 *   Swift overlay (Libraries/swift/overlays/Foundation/AttributedString.swift)
 *   already reads it. A code block keeps its lines, each ended by a line
 *   feed; a thematic break has no text.
 * - Inline elements: NSInlinePresentationIntentAttributeName (an NSNumber of
 *   NSInlinePresentationIntent); a link, NSLinkAttributeName with its URL
 *   (resolved against baseURL); an image, its description as text with
 *   NSImageURLAttributeName and NSAlternateDescriptionAttributeName.
 * - ^[text](name: value, ...) with allowsExtendedAttributes: each name an
 *   attribute of the text, its value a string, number, boolean, array or
 *   dictionary. One that cannot be read is the only failure Markdown has (a
 *   CommonMark source is always valid): an error with
 *   NSAttributedStringMarkdownParsingFailureReturnError, the text as
 *   written with ...ReturnPartiallyParsedIfPossible.
 *
 * Not done: the full table of HTML entity names (the common ones are
 * here; another name stays as written), extended autolinks (www. without
 * angle brackets) and the exact column of every inline element in the
 * source positions (each block gets its own lines and columns).
 */

#import <Foundation/Foundation.h>
#include <ctype.h>
#include <string.h>

/* The strings of the attribute names hold their own names (decided 16 Dec
   2026); see the header's MINKAR-INTERFACE-UNSOURCED note. */
NSString *const NSInlinePresentationIntentAttributeName=@"NSInlinePresentationIntentAttributeName";
NSString *const NSAlternateDescriptionAttributeName=@"NSAlternateDescriptionAttributeName";
NSString *const NSImageURLAttributeName=@"NSImageURLAttributeName";
NSString *const NSLanguageIdentifierAttributeName=@"NSLanguageIdentifierAttributeName";
NSString *const NSMarkdownSourcePositionAttributeName=@"NSMarkdownSourcePositionAttributeName";

/* AppKit's NSLinkAttributeName (Frameworks/AppKit/NSAttributedString.m),
   so that AppKit's text shows the links. */
static NSString *const kLinkAttribute=@"NSLinkAttributeName";

#pragma mark - NSPresentationIntent

@implementation NSPresentationIntent {
    NSPresentationIntentKind _kind;
    NSPresentationIntent *_parent;
    NSInteger _identity;
    NSInteger _ordinal;
    NSArray *_alignments;
    NSInteger _columnCount;
    NSInteger _headerLevel;
    NSString *_languageHint;
    NSInteger _column;
    NSInteger _row;
}

+(BOOL)supportsSecureCoding {
    return YES;
}

-initWithKind:(NSPresentationIntentKind)kind identity:(NSInteger)identity parent:(NSPresentationIntent *)parent {
    if((self=[super init])!=nil){
        _kind=kind;
        _identity=identity;
        _parent=[parent retain];
    }
    return self;
}

-(void)dealloc {
    [_parent release];
    [_alignments release];
    [_languageHint release];
    [super dealloc];
}

static NSPresentationIntent *intent(NSPresentationIntentKind kind,NSInteger identity,NSPresentationIntent *parent) {
    return [[[NSPresentationIntent alloc] initWithKind:kind identity:identity parent:parent] autorelease];
}

+(NSPresentationIntent *)paragraphIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent {
    return intent(NSPresentationIntentKindParagraph,identity,parent);
}

+(NSPresentationIntent *)headerIntentWithIdentity:(NSInteger)identity level:(NSInteger)level nestedInsideIntent:(NSPresentationIntent *)parent {
    NSPresentationIntent *result=intent(NSPresentationIntentKindHeader,identity,parent);

    result->_headerLevel=level;
    return result;
}

+(NSPresentationIntent *)codeBlockIntentWithIdentity:(NSInteger)identity languageHint:(NSString *)languageHint nestedInsideIntent:(NSPresentationIntent *)parent {
    NSPresentationIntent *result=intent(NSPresentationIntentKindCodeBlock,identity,parent);

    result->_languageHint=[languageHint copy];
    return result;
}

+(NSPresentationIntent *)thematicBreakIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent {
    return intent(NSPresentationIntentKindThematicBreak,identity,parent);
}

+(NSPresentationIntent *)orderedListIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent {
    return intent(NSPresentationIntentKindOrderedList,identity,parent);
}

+(NSPresentationIntent *)unorderedListIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent {
    return intent(NSPresentationIntentKindUnorderedList,identity,parent);
}

+(NSPresentationIntent *)listItemIntentWithIdentity:(NSInteger)identity ordinal:(NSInteger)ordinal nestedInsideIntent:(NSPresentationIntent *)parent {
    NSPresentationIntent *result=intent(NSPresentationIntentKindListItem,identity,parent);

    result->_ordinal=ordinal;
    return result;
}

+(NSPresentationIntent *)blockQuoteIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent {
    return intent(NSPresentationIntentKindBlockQuote,identity,parent);
}

+(NSPresentationIntent *)tableIntentWithIdentity:(NSInteger)identity columnCount:(NSInteger)columnCount alignments:(NSArray *)alignments nestedInsideIntent:(NSPresentationIntent *)parent {
    NSPresentationIntent *result=intent(NSPresentationIntentKindTable,identity,parent);

    result->_columnCount=columnCount;
    result->_alignments=[alignments copy];
    return result;
}

+(NSPresentationIntent *)tableHeaderRowIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent {
    return intent(NSPresentationIntentKindTableHeaderRow,identity,parent);
}

+(NSPresentationIntent *)tableRowIntentWithIdentity:(NSInteger)identity row:(NSInteger)row nestedInsideIntent:(NSPresentationIntent *)parent {
    NSPresentationIntent *result=intent(NSPresentationIntentKindTableRow,identity,parent);

    result->_row=row;
    return result;
}

+(NSPresentationIntent *)tableCellIntentWithIdentity:(NSInteger)identity column:(NSInteger)column nestedInsideIntent:(NSPresentationIntent *)parent {
    NSPresentationIntent *result=intent(NSPresentationIntentKindTableCell,identity,parent);

    result->_column=column;
    return result;
}

-(NSPresentationIntentKind)intentKind { return _kind; }
-(NSPresentationIntent *)parentIntent { return _parent; }
-(NSInteger)identity { return _identity; }
-(NSInteger)ordinal { return _ordinal; }
-(NSArray *)columnAlignments { return _alignments; }
-(NSInteger)columnCount { return _columnCount; }
-(NSInteger)headerLevel { return _headerLevel; }
-(NSString *)languageHint { return _languageHint; }
-(NSInteger)column { return _column; }
-(NSInteger)row { return _row; }

-(NSInteger)indentationLevel {
    NSInteger level=0;
    NSPresentationIntent *check;

    for(check=self;check!=nil;check=check->_parent)
        if(check->_kind==NSPresentationIntentKindOrderedList || check->_kind==NSPresentationIntentKindUnorderedList ||
           check->_kind==NSPresentationIntentKindBlockQuote)
            level++;
    return level;
}

static BOOL sameObject(id a,id b) {
    return a==b || [a isEqual:b];
}

/* The same kind and values, nested in equivalent intents. */
-(BOOL)isEquivalentToPresentationIntent:(NSPresentationIntent *)other {
    if(other==self)
        return YES;
    if(other==nil || _kind!=other->_kind || _ordinal!=other->_ordinal || _columnCount!=other->_columnCount ||
       _headerLevel!=other->_headerLevel || _column!=other->_column || _row!=other->_row ||
       !sameObject(_alignments,other->_alignments) || !sameObject(_languageHint,other->_languageHint))
        return NO;
    if(_parent==nil || other->_parent==nil)
        return _parent==other->_parent;
    return [_parent isEquivalentToPresentationIntent:other->_parent];
}

-(BOOL)isEqual:other {
    if(other==self)
        return YES;
    if(![other isKindOfClass:[NSPresentationIntent class]])
        return NO;
    return _identity==((NSPresentationIntent *)other)->_identity && [self isEquivalentToPresentationIntent:other] &&
        sameObject(_parent,((NSPresentationIntent *)other)->_parent);
}

-(NSUInteger)hash {
    return (NSUInteger)_identity*31+(NSUInteger)_kind;
}

-copyWithZone:(NSZone *)zone {
    return [self retain];
}

-(void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeInteger:_kind forKey:@"kind"];
    [coder encodeInteger:_identity forKey:@"identity"];
    [coder encodeObject:_parent forKey:@"parent"];
    [coder encodeInteger:_ordinal forKey:@"ordinal"];
    [coder encodeObject:_alignments forKey:@"alignments"];
    [coder encodeInteger:_columnCount forKey:@"columnCount"];
    [coder encodeInteger:_headerLevel forKey:@"headerLevel"];
    [coder encodeObject:_languageHint forKey:@"languageHint"];
    [coder encodeInteger:_column forKey:@"column"];
    [coder encodeInteger:_row forKey:@"row"];
}

-initWithCoder:(NSCoder *)coder {
    if((self=[super init])!=nil){
        _kind=[coder decodeIntegerForKey:@"kind"];
        _identity=[coder decodeIntegerForKey:@"identity"];
        _parent=[[coder decodeObjectForKey:@"parent"] retain];
        _ordinal=[coder decodeIntegerForKey:@"ordinal"];
        _alignments=[[coder decodeObjectForKey:@"alignments"] copy];
        _columnCount=[coder decodeIntegerForKey:@"columnCount"];
        _headerLevel=[coder decodeIntegerForKey:@"headerLevel"];
        _languageHint=[[coder decodeObjectForKey:@"languageHint"] copy];
        _column=[coder decodeIntegerForKey:@"column"];
        _row=[coder decodeIntegerForKey:@"row"];
    }
    return self;
}

-(NSString *)description {
    static const char *names[]={"paragraph","header","orderedList","unorderedList","listItem","codeBlock",
        "blockQuote","thematicBreak","table","tableHeaderRow","tableRow","tableCell"};
    NSMutableString *result=[NSMutableString string];
    NSPresentationIntent *check;

    for(check=self;check!=nil;check=check->_parent){
        if(check!=self)
            [result appendString:@" < "];
        [result appendFormat:@"%s (id %ld)",(check->_kind>=0 && check->_kind<12)?names[check->_kind]:"?",(long)check->_identity];
    }
    return result;
}

@end

#pragma mark - Options and source positions

@implementation NSAttributedStringMarkdownSourcePosition {
    NSInteger _startLine,_startColumn,_endLine,_endColumn;
}

+(BOOL)supportsSecureCoding {
    return YES;
}

-initWithStartLine:(NSInteger)startLine startColumn:(NSInteger)startColumn endLine:(NSInteger)endLine endColumn:(NSInteger)endColumn {
    if((self=[super init])!=nil){
        _startLine=startLine;
        _startColumn=startColumn;
        _endLine=endLine;
        _endColumn=endColumn;
    }
    return self;
}

-(NSInteger)startLine { return _startLine; }
-(NSInteger)startColumn { return _startColumn; }
-(NSInteger)endLine { return _endLine; }
-(NSInteger)endColumn { return _endColumn; }

/* The range of string these lines and columns cover (columns count
   UTF-8 bytes in CommonMark's positions; here, characters). */
-(NSRange)rangeInString:(NSString *)string {
    NSUInteger length=[string length],index=0,start=NSNotFound,end=NSNotFound;
    NSInteger line=1;

    while(index<=length){
        NSRange lineRange=[string lineRangeForRange:NSMakeRange(MIN(index,length),0)];

        if(line==_startLine)
            start=MIN(lineRange.location+(NSUInteger)MAX(_startColumn-1,0),length);
        if(line==_endLine){
            end=MIN(lineRange.location+(NSUInteger)MAX(_endColumn,0),length);
            break;
        }
        if(NSMaxRange(lineRange)<=index)
            break;
        index=NSMaxRange(lineRange);
        line++;
    }
    if(start==NSNotFound || end==NSNotFound || end<start)
        return NSMakeRange(NSNotFound,0);
    return NSMakeRange(start,end-start);
}

-(BOOL)isEqual:other {
    NSAttributedStringMarkdownSourcePosition *o=other;

    if(![other isKindOfClass:[NSAttributedStringMarkdownSourcePosition class]])
        return NO;
    return _startLine==o->_startLine && _startColumn==o->_startColumn && _endLine==o->_endLine && _endColumn==o->_endColumn;
}

-(NSUInteger)hash {
    return (NSUInteger)(_startLine*1000003+_startColumn*1009+_endLine*31+_endColumn);
}

-copyWithZone:(NSZone *)zone {
    return [self retain];
}

-(void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeInteger:_startLine forKey:@"startLine"];
    [coder encodeInteger:_startColumn forKey:@"startColumn"];
    [coder encodeInteger:_endLine forKey:@"endLine"];
    [coder encodeInteger:_endColumn forKey:@"endColumn"];
}

-initWithCoder:(NSCoder *)coder {
    return [self initWithStartLine:[coder decodeIntegerForKey:@"startLine"] startColumn:[coder decodeIntegerForKey:@"startColumn"]
                           endLine:[coder decodeIntegerForKey:@"endLine"] endColumn:[coder decodeIntegerForKey:@"endColumn"]];
}

-(NSString *)description {
    return [NSString stringWithFormat:@"%ld:%ld-%ld:%ld",(long)_startLine,(long)_startColumn,(long)_endLine,(long)_endColumn];
}

@end

@implementation NSAttributedStringMarkdownParsingOptions {
    BOOL _allowsExtendedAttributes;
    NSAttributedStringMarkdownInterpretedSyntax _interpretedSyntax;
    NSAttributedStringMarkdownParsingFailurePolicy _failurePolicy;
    NSString *_languageCode;
    BOOL _appliesSourcePositionAttributes;
}

/* The documented defaults: the full syntax, an error on failure, no
   extended attributes, no language, no source positions. */
-init {
    if((self=[super init])!=nil){
        _interpretedSyntax=NSAttributedStringMarkdownInterpretedSyntaxFull;
        _failurePolicy=NSAttributedStringMarkdownParsingFailureReturnError;
    }
    return self;
}

-(void)dealloc {
    [_languageCode release];
    [super dealloc];
}

-(BOOL)allowsExtendedAttributes { return _allowsExtendedAttributes; }
-(void)setAllowsExtendedAttributes:(BOOL)value { _allowsExtendedAttributes=value; }
-(NSAttributedStringMarkdownInterpretedSyntax)interpretedSyntax { return _interpretedSyntax; }
-(void)setInterpretedSyntax:(NSAttributedStringMarkdownInterpretedSyntax)value { _interpretedSyntax=value; }
-(NSAttributedStringMarkdownParsingFailurePolicy)failurePolicy { return _failurePolicy; }
-(void)setFailurePolicy:(NSAttributedStringMarkdownParsingFailurePolicy)value { _failurePolicy=value; }
-(NSString *)languageCode { return _languageCode; }
-(void)setLanguageCode:(NSString *)value {
    if(value!=_languageCode){
        [_languageCode release];
        _languageCode=[value copy];
    }
}
-(BOOL)appliesSourcePositionAttributes { return _appliesSourcePositionAttributes; }
-(void)setAppliesSourcePositionAttributes:(BOOL)value { _appliesSourcePositionAttributes=value; }

-copyWithZone:(NSZone *)zone {
    NSAttributedStringMarkdownParsingOptions *copy=[[NSAttributedStringMarkdownParsingOptions alloc] init];

    copy->_allowsExtendedAttributes=_allowsExtendedAttributes;
    copy->_interpretedSyntax=_interpretedSyntax;
    copy->_failurePolicy=_failurePolicy;
    copy->_languageCode=[_languageCode copy];
    copy->_appliesSourcePositionAttributes=_appliesSourcePositionAttributes;
    return copy;
}

@end

#pragma mark - Characters

static BOOL isSpaceOrTab(unichar c) {
    return c==' ' || c=='\t';
}

/* Whether c is one of the ASCII characters of set. */
static BOOL inSet(const char *set,unichar c) {
    return c!=0 && c<128 && strchr(set,(int)c)!=NULL;
}

static BOOL isASCIIPunctuation(unichar c) {
    return c<128 && ispunct((int)c);
}

/* CommonMark's Unicode whitespace and punctuation (P and S categories). */
static BOOL isUnicodeWhitespace(unichar c) {
    static NSCharacterSet *set;

    if(set==nil)
        set=[[NSCharacterSet whitespaceAndNewlineCharacterSet] retain];
    return c==0 || [set characterIsMember:c];
}

static BOOL isUnicodePunctuation(unichar c) {
    static NSMutableCharacterSet *set;

    if(c<128)
        return isASCIIPunctuation(c);
    if(set==nil){
        set=[[NSCharacterSet punctuationCharacterSet] mutableCopy];
        [set formUnionWithCharacterSet:[NSCharacterSet symbolCharacterSet]];
    }
    return [set characterIsMember:c];
}

/* A label as references match it: case folded, whitespace runs as one
   space, trimmed. */
static NSString *normalizedLabel(NSString *label) {
    NSArray *words=[[label lowercaseString] componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableArray *kept=[NSMutableArray array];

    for(NSString *word in words)
        if([word length]>0)
            [kept addObject:word];
    return [kept componentsJoinedByString:@" "];
}

/* A named or numeric entity at s[i] ('&'): its text and length, or nil. */
static NSString *entityAt(NSString *s,NSUInteger i,NSUInteger *length) {
    static NSDictionary *names;
    NSUInteger n=[s length],j=i+1;

    if(names==nil)
        names=[[NSDictionary alloc] initWithObjectsAndKeys:
            @"&",@"amp",@"<",@"lt",@">",@"gt",@"\"",@"quot",@"'",@"apos",@" ",@"nbsp",
            @"©",@"copy",@"®",@"reg",@"™",@"trade",@"…",@"hellip",@"—",@"mdash",
            @"–",@"ndash",@"‘",@"lsquo",@"’",@"rsquo",@"“",@"ldquo",@"”",@"rdquo",
            @"«",@"laquo",@"»",@"raquo",@"•",@"bull",@"·",@"middot",@"°",@"deg",
            @"±",@"plusmn",@"×",@"times",@"÷",@"divide",@"€",@"euro",@"£",@"pound",
            @"¥",@"yen",@"¢",@"cent",@"§",@"sect",@"¶",@"para",@"­",@"shy",
            @"→",@"rarr",@"←",@"larr",@"↑",@"uarr",@"↓",@"darr",@"é",@"eacute",
            @"á",@"aacute",@"í",@"iacute",@"ó",@"oacute",@"ú",@"uacute",@"ñ",@"ntilde",
            @"ü",@"uuml",@"ö",@"ouml",@"ä",@"auml",@"ß",@"szlig",@" ",@"thinsp",
            @" ",@"ensp",@" ",@"emsp",nil];
    if(j<n && [s characterAtIndex:j]=='#'){
        BOOL hex=NO;
        unsigned long value=0;
        NSUInteger digits=0,max;

        j++;
        if(j<n && ([s characterAtIndex:j]=='x' || [s characterAtIndex:j]=='X')){
            hex=YES;
            j++;
        }
        max=hex?6:7;
        while(j<n && digits<max){
            unichar c=[s characterAtIndex:j];

            if(c>='0' && c<='9')
                value=value*(hex?16:10)+(unsigned long)(c-'0');
            else if(hex && c>='a' && c<='f')
                value=value*16+(unsigned long)(c-'a'+10);
            else if(hex && c>='A' && c<='F')
                value=value*16+(unsigned long)(c-'A'+10);
            else
                break;
            digits++;
            j++;
        }
        if(digits==0 || j>=n || [s characterAtIndex:j]!=';')
            return nil;
        *length=j+1-i;
        if(value==0 || value>0x10FFFF || (value>=0xD800 && value<=0xDFFF))
            value=0xFFFD;
        if(value>0xFFFF){
            unichar pair[2]={(unichar)(0xD800+((value-0x10000)>>10)),(unichar)(0xDC00+((value-0x10000)&0x3FF))};
            return [NSString stringWithCharacters:pair length:2];
        }
        unichar single=(unichar)value;
        return [NSString stringWithCharacters:&single length:1];
    }
    while(j<n && j-i<=32 && isalnum((int)([s characterAtIndex:j]&0x7F)) && [s characterAtIndex:j]<128)
        j++;
    if(j>=n || j==i+1 || [s characterAtIndex:j]!=';')
        return nil;
    NSString *value=[names objectForKey:[s substringWithRange:NSMakeRange(i+1,j-i-1)]];
    if(value!=nil)
        *length=j+1-i;
    return value;
}

/* Backslash escapes and entities resolved (link destinations, titles,
   code block info strings). */
static NSString *unescaped(NSString *s) {
    NSMutableString *result=[NSMutableString string];
    NSUInteger i,n=[s length];

    for(i=0;i<n;i++){
        unichar c=[s characterAtIndex:i];

        if(c=='\\' && i+1<n && isASCIIPunctuation([s characterAtIndex:i+1])){
            i++;
            [result appendFormat:@"%C",[s characterAtIndex:i]];
            continue;
        }
        if(c=='&'){
            NSUInteger length=0;
            NSString *entity=entityAt(s,i,&length);

            if(entity!=nil){
                [result appendString:entity];
                i+=length-1;
                continue;
            }
        }
        [result appendFormat:@"%C",c];
    }
    return result;
}

#pragma mark - Blocks

typedef enum {
    MDDocument,
    MDParagraph,
    MDHeading,
    MDCode,
    MDThematicBreak,
    MDBlockQuote,
    MDList,
    MDListItem,
    MDTable,
    MDHTML,
} MDBlockKind;

/* A line of a container's content: its text and where it is in the source. */
@interface MDLine : NSObject {
@public
    NSString *text;
    NSInteger line;     /* from 1 */
    NSInteger column;   /* from 1: where text starts */
}
@end

@implementation MDLine
-(void)dealloc {
    [text release];
    [super dealloc];
}
@end

static MDLine *makeLine(NSString *text,NSInteger line,NSInteger column) {
    MDLine *result=[[[MDLine alloc] init] autorelease];

    result->text=[text copy];
    result->line=line;
    result->column=column;
    return result;
}

@interface MDBlock : NSObject {
@public
    MDBlockKind kind;
    NSMutableArray *children;
    NSMutableArray *lines;      /* MDLine, for leaf blocks */
    NSInteger level;            /* heading level */
    NSString *info;             /* code block language */
    BOOL ordered;
    NSInteger start;            /* first number of an ordered list */
    NSMutableArray *rows;       /* table: arrays of cell strings, the header first */
    NSMutableArray *alignments; /* table: NSNumber per column */
    NSInteger firstLine,firstColumn,lastLine,lastColumn;
}
@end

@implementation MDBlock
-(void)dealloc {
    [children release];
    [lines release];
    [info release];
    [rows release];
    [alignments release];
    [super dealloc];
}
@end

static MDBlock *makeBlock(MDBlockKind kind) {
    MDBlock *result=[[[MDBlock alloc] init] autorelease];

    result->kind=kind;
    result->children=[[NSMutableArray alloc] init];
    result->lines=[[NSMutableArray alloc] init];
    return result;
}

static void setSpan(MDBlock *block,NSArray *lines) {
    MDLine *first=[lines count]>0?[lines objectAtIndex:0]:nil,*last=[lines lastObject];

    if(first==nil)
        return;
    block->firstLine=first->line;
    block->firstColumn=first->column;
    block->lastLine=last->line;
    block->lastColumn=last->column+(NSInteger)[last->text length]-1;
    if(block->lastColumn<block->firstColumn && block->lastLine==block->firstLine)
        block->lastColumn=block->firstColumn;
}

/* The leading spaces of a line (tabs were expanded before). */
static NSUInteger indentOf(NSString *s) {
    NSUInteger i=0,n=[s length];

    while(i<n && [s characterAtIndex:i]==' ')
        i++;
    return i;
}

static BOOL isBlank(NSString *s) {
    NSUInteger i,n=[s length];

    for(i=0;i<n;i++)
        if(!isSpaceOrTab([s characterAtIndex:i]))
            return NO;
    return YES;
}

static NSString *dropSpaces(NSString *s,NSUInteger count) {
    NSUInteger i=0,n=[s length];

    while(i<n && i<count && [s characterAtIndex:i]==' ')
        i++;
    return [s substringFromIndex:i];
}

static NSString *trimmed(NSString *s) {
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" \t"]];
}

/* Tabs as spaces to the next multiple of 4 (CommonMark's tab stops). */
static NSString *expandTabs(NSString *s) {
    NSMutableString *result;
    NSUInteger i,n=[s length],column=0;

    if([s rangeOfString:@"\t"].location==NSNotFound)
        return s;
    result=[NSMutableString string];
    for(i=0;i<n;i++){
        unichar c=[s characterAtIndex:i];

        if(c=='\t'){
            NSUInteger spaces=4-(column%4);

            while(spaces-->0){
                [result appendString:@" "];
                column++;
            }
        }
        else {
            [result appendFormat:@"%C",c];
            column++;
        }
    }
    return result;
}

static BOOL isThematicBreak(NSString *line) {
    NSString *s;
    unichar mark=0;
    NSUInteger i,n,count=0;

    if(indentOf(line)>3)
        return NO;
    s=[line substringFromIndex:indentOf(line)];
    n=[s length];
    for(i=0;i<n;i++){
        unichar c=[s characterAtIndex:i];

        if(isSpaceOrTab(c))
            continue;
        if(c!='*' && c!='-' && c!='_')
            return NO;
        if(mark==0)
            mark=c;
        else if(c!=mark)
            return NO;
        count++;
    }
    return count>=3;
}

/* An ATX heading: its level, 0 when the line is none. */
static NSInteger atxLevel(NSString *line,NSString **content) {
    NSString *s;
    NSUInteger n,level=0;

    if(indentOf(line)>3)
        return 0;
    s=[line substringFromIndex:indentOf(line)];
    n=[s length];
    while(level<n && [s characterAtIndex:level]=='#')
        level++;
    if(level==0 || level>6 || (level<n && !isSpaceOrTab([s characterAtIndex:level])))
        return 0;
    if(content!=NULL){
        NSString *rest=trimmed([s substringFromIndex:level]);
        NSUInteger end=[rest length];

        /* A closing sequence of #s after a space (or alone) goes. */
        while(end>0 && [rest characterAtIndex:end-1]=='#')
            end--;
        if(end==0)
            rest=@"";
        else if(end<[rest length] && isSpaceOrTab([rest characterAtIndex:end-1]))
            rest=trimmed([rest substringToIndex:end]);
        *content=rest;
    }
    return (NSInteger)level;
}

/* An opening code fence: its character, length and info string. */
static BOOL openingFence(NSString *line,unichar *mark,NSUInteger *length,NSString **infoString) {
    NSString *s;
    NSUInteger i=0,n;
    unichar c;

    if(indentOf(line)>3)
        return NO;
    s=[line substringFromIndex:indentOf(line)];
    n=[s length];
    if(n<3)
        return NO;
    c=[s characterAtIndex:0];
    if(c!='`' && c!='~')
        return NO;
    while(i<n && [s characterAtIndex:i]==c)
        i++;
    if(i<3)
        return NO;
    NSString *rest=trimmed([s substringFromIndex:i]);
    if(c=='`' && [rest rangeOfString:@"`"].location!=NSNotFound)
        return NO;
    *mark=c;
    *length=i;
    *infoString=rest;
    return YES;
}

static BOOL closingFence(NSString *line,unichar mark,NSUInteger length) {
    NSString *s;
    NSUInteger i=0,n;

    if(indentOf(line)>3)
        return NO;
    s=[line substringFromIndex:indentOf(line)];
    n=[s length];
    while(i<n && [s characterAtIndex:i]==mark)
        i++;
    return i>=length && isBlank([s substringFromIndex:i]);
}

static BOOL isBlockQuoteStart(NSString *line) {
    return indentOf(line)<=3 && [line length]>indentOf(line) && [line characterAtIndex:indentOf(line)]=='>';
}

/* A list item's marker: bullet or number, its width with the spaces after
   it (the content's indent), and whether the item's first line is empty. */
typedef struct {
    BOOL ordered;
    unichar delimiter;  /* the bullet, or '.' or ')' */
    NSInteger number;
    NSUInteger contentIndent;
    BOOL empty;
} MDMarker;

static BOOL listMarker(NSString *line,MDMarker *marker) {
    NSUInteger indent=indentOf(line),i=indent,n=[line length],spaces=0;

    if(indent>3 || i>=n)
        return NO;
    unichar c=[line characterAtIndex:i];
    if(c=='-' || c=='+' || c=='*'){
        marker->ordered=NO;
        marker->delimiter=c;
        marker->number=0;
        i++;
    }
    else if(c>='0' && c<='9'){
        NSInteger value=0;
        NSUInteger digits=0;

        while(i<n && digits<9 && [line characterAtIndex:i]>='0' && [line characterAtIndex:i]<='9'){
            value=value*10+([line characterAtIndex:i]-'0');
            i++;
            digits++;
        }
        if(i>=n || ([line characterAtIndex:i]!='.' && [line characterAtIndex:i]!=')'))
            return NO;
        marker->ordered=YES;
        marker->delimiter=[line characterAtIndex:i];
        marker->number=value;
        i++;
    }
    else
        return NO;
    if(i<n && [line characterAtIndex:i]!=' ')
        return NO;
    while(i+spaces<n && [line characterAtIndex:i+spaces]==' ')
        spaces++;
    marker->empty=(i+spaces>=n);
    if(marker->empty || spaces>4)
        spaces=1;
    if(spaces==0)
        spaces=1;
    marker->contentIndent=i+spaces;
    return YES;
}

/* Whether a line starts a block that ends a paragraph. */
static BOOL interruptsParagraph(NSString *line) {
    MDMarker marker;
    unichar mark;
    NSUInteger length;
    NSString *info;

    if(isBlank(line))
        return YES;
    if(atxLevel(line,NULL)>0 || isThematicBreak(line) || isBlockQuoteStart(line) || openingFence(line,&mark,&length,&info))
        return YES;
    if(listMarker(line,&marker) && !marker.empty && (!marker.ordered || marker.number==1))
        return YES;
    if(indentOf(line)<=3){
        NSString *s=[line substringFromIndex:indentOf(line)];

        if([s hasPrefix:@"<!--"] || [s hasPrefix:@"<?"] || [s hasPrefix:@"<![CDATA["])
            return YES;
    }
    return NO;
}

/* The cells of a table row, split at unescaped pipes. */
static NSArray *tableCells(NSString *line) {
    NSMutableArray *cells=[NSMutableArray array];
    NSMutableString *cell=[NSMutableString string];
    NSString *s=trimmed(line);
    NSUInteger i,n=[s length];

    if(n>0 && [s characterAtIndex:0]=='|')
        s=[s substringFromIndex:1],n--;
    if(n>0 && [s characterAtIndex:n-1]=='|' && (n<2 || [s characterAtIndex:n-2]!='\\'))
        s=[s substringToIndex:n-1],n--;
    for(i=0;i<n;i++){
        unichar c=[s characterAtIndex:i];

        if(c=='\\' && i+1<n && [s characterAtIndex:i+1]=='|'){
            [cell appendString:@"|"];
            i++;
        }
        else if(c=='|'){
            [cells addObject:trimmed(cell)];
            cell=[NSMutableString string];
        }
        else
            [cell appendFormat:@"%C",c];
    }
    [cells addObject:trimmed(cell)];
    return cells;
}

/* A table's delimiter row: the columns' alignments, nil when it is none. */
static NSArray *tableAlignments(NSString *line) {
    NSMutableArray *result=[NSMutableArray array];

    if([line rangeOfString:@"-"].location==NSNotFound || indentOf(line)>3)
        return nil;
    for(NSString *cell in tableCells(line)){
        NSUInteger n=[cell length],i;
        BOOL left,right;

        if(n==0)
            return nil;
        left=[cell characterAtIndex:0]==':';
        right=[cell characterAtIndex:n-1]==':';
        for(i=left?1:0;i<(right?n-1:n);i++)
            if([cell characterAtIndex:i]!='-')
                return nil;
        if((right?n-1:n)<=(left?1u:0u))
            return nil;
        [result addObject:[NSNumber numberWithInteger:(left && right)?NSPresentationIntentTableColumnAlignmentCenter:
            right?NSPresentationIntentTableColumnAlignmentRight:NSPresentationIntentTableColumnAlignmentLeft]];
    }
    return result;
}

/* The start of an HTML block: 1 (ends at its end marker) or 2 (ends at a
   blank line), 0 for none. The 7th kind of CommonMark (any complete tag
   alone on its line) cannot interrupt a paragraph. */
static int htmlBlockStart(NSString *line,BOOL inParagraph,NSString **endMarker) {
    static NSSet *blockTags;
    NSString *s,*lower;
    NSUInteger i=1,n;

    if(indentOf(line)>3)
        return 0;
    s=[line substringFromIndex:indentOf(line)];
    n=[s length];
    if(n<2 || [s characterAtIndex:0]!='<')
        return 0;
    lower=[s lowercaseString];
    for(NSString *tag in [NSArray arrayWithObjects:@"<script",@"<pre",@"<style",@"<textarea",nil])
        if([lower hasPrefix:tag] && ([lower length]==[tag length] || inSet(" \t>",[lower characterAtIndex:[tag length]]))){
            *endMarker=[NSString stringWithFormat:@"</%@>",[tag substringFromIndex:1]];
            return 1;
        }
    if([s hasPrefix:@"<!--"]){ *endMarker=@"-->"; return 1; }
    if([s hasPrefix:@"<?"]){ *endMarker=@"?>"; return 1; }
    if([s hasPrefix:@"<![CDATA["]){ *endMarker=@"]]>"; return 1; }
    if(n>2 && [s characterAtIndex:1]=='!' && isalpha((int)([s characterAtIndex:2]&0x7F))){ *endMarker=@">"; return 1; }
    if(blockTags==nil)
        blockTags=[[NSSet alloc] initWithObjects:@"address",@"article",@"aside",@"base",@"basefont",@"blockquote",@"body",
            @"caption",@"center",@"col",@"colgroup",@"dd",@"details",@"dialog",@"dir",@"div",@"dl",@"dt",@"fieldset",
            @"figcaption",@"figure",@"footer",@"form",@"frame",@"frameset",@"h1",@"h2",@"h3",@"h4",@"h5",@"h6",@"head",
            @"header",@"hr",@"html",@"iframe",@"legend",@"li",@"link",@"main",@"menu",@"menuitem",@"nav",@"noframes",
            @"ol",@"optgroup",@"option",@"p",@"param",@"search",@"section",@"summary",@"table",@"tbody",@"td",@"tfoot",
            @"th",@"thead",@"title",@"tr",@"track",@"ul",nil];
    if(i<n && [s characterAtIndex:i]=='/')
        i++;
    NSUInteger nameStart=i;
    while(i<n && isalnum((int)([s characterAtIndex:i]&0x7F)) && [s characterAtIndex:i]<128)
        i++;
    if(i==nameStart)
        return 0;
    NSString *name=[[s substringWithRange:NSMakeRange(nameStart,i-nameStart)] lowercaseString];
    BOOL ends=(i>=n || inSet(" \t>",[s characterAtIndex:i]) || [[s substringFromIndex:i] hasPrefix:@"/>"]);
    if([blockTags containsObject:name] && ends){
        *endMarker=nil;
        return 2;
    }
    if(!inParagraph && [trimmed(s) hasSuffix:@">"] && [trimmed(s) rangeOfString:@"<" options:NSBackwardsSearch].location==0){
        *endMarker=nil;
        return 2;
    }
    return 0;
}

@interface MDParser : NSObject {
@public
    NSAttributedStringMarkdownParsingOptions *options;
    NSURL *baseURL;
    NSMutableDictionary *references;    /* label -> [destination, title] */
    NSInteger identity;
    BOOL failed;
    NSString *failure;
}
-(void)parseLines:(NSArray *)lines into:(MDBlock *)container;
@end

@implementation MDParser

-(void)dealloc {
    [options release];
    [baseURL release];
    [references release];
    [failure release];
    [super dealloc];
}

/* Link reference definitions at the start of a paragraph: taken out, and
   kept for the links that use them. */
-(NSUInteger)takeReferencesFrom:(NSArray *)paragraph {
    NSMutableString *text=[NSMutableString string];
    NSUInteger consumedLines=0;
    NSUInteger i;

    for(i=0;i<[paragraph count];i++){
        if(i>0)
            [text appendString:@"\n"];
        [text appendString:((MDLine *)[paragraph objectAtIndex:i])->text];
    }
    NSUInteger position=0,n=[text length];
    while(position<n && [text characterAtIndex:position]=='['){
        NSUInteger j=position+1,depth=0;
        NSString *label,*destination,*title=nil;

        /* [label] */
        while(j<n){
            unichar c=[text characterAtIndex:j];

            if(c=='\\' && j+1<n){ j+=2; continue; }
            if(c=='[') break;
            if(c==']') break;
            j++;
        }
        if(j>=n || [text characterAtIndex:j]!=']' || j-position-1>999)
            break;
        label=normalizedLabel([text substringWithRange:NSMakeRange(position+1,j-position-1)]);
        if([label length]==0 || j+1>=n || [text characterAtIndex:j+1]!=':')
            break;
        j+=2;
        while(j<n && (isSpaceOrTab([text characterAtIndex:j]) || [text characterAtIndex:j]=='\n'))
            j++;
        /* destination */
        if(j<n && [text characterAtIndex:j]=='<'){
            NSUInteger k=j+1;

            while(k<n && [text characterAtIndex:k]!='>' && [text characterAtIndex:k]!='\n' && [text characterAtIndex:k]!='<')
                k+=([text characterAtIndex:k]=='\\' && k+1<n)?2:1;
            if(k>=n || [text characterAtIndex:k]!='>')
                break;
            destination=[text substringWithRange:NSMakeRange(j+1,k-j-1)];
            j=k+1;
        }
        else {
            NSUInteger k=j;

            while(k<n && !isSpaceOrTab([text characterAtIndex:k]) && [text characterAtIndex:k]!='\n'){
                unichar c=[text characterAtIndex:k];

                if(c=='\\' && k+1<n){ k+=2; continue; }
                if(c=='(') depth++;
                if(c==')'){ if(depth==0) break; depth--; }
                k++;
            }
            if(k==j)
                break;
            destination=[text substringWithRange:NSMakeRange(j,k-j)];
            j=k;
        }
        /* optional title, after whitespace, then only spaces to the line's end */
        NSUInteger afterDestination=j,k=j;
        BOOL sawSpace=NO;
        while(k<n && (isSpaceOrTab([text characterAtIndex:k]) || [text characterAtIndex:k]=='\n')){
            sawSpace=YES;
            k++;
        }
        if(sawSpace && k<n && inSet("\"'(",[text characterAtIndex:k])){
            unichar open=[text characterAtIndex:k],close=(open=='(')?')':open;
            NSUInteger m=k+1;

            while(m<n && [text characterAtIndex:m]!=close)
                m+=([text characterAtIndex:m]=='\\' && m+1<n)?2:1;
            if(m<n){
                NSUInteger end=m+1;

                while(end<n && isSpaceOrTab([text characterAtIndex:end]))
                    end++;
                if(end>=n || [text characterAtIndex:end]=='\n'){
                    title=[text substringWithRange:NSMakeRange(k+1,m-k-1)];
                    j=end;
                }
            }
        }
        if(title==nil){
            j=afterDestination;
            while(j<n && isSpaceOrTab([text characterAtIndex:j]))
                j++;
            if(j<n && [text characterAtIndex:j]!='\n')
                break;
        }
        if([references objectForKey:label]==nil)
            [references setObject:[NSArray arrayWithObjects:unescaped(destination),title?unescaped(title):@"",nil] forKey:label];
        position=(j<n)?j+1:n;
    }
    /* Whole lines taken: those that end before position. */
    NSUInteger lineStart=0;
    for(i=0;i<[paragraph count];i++){
        NSUInteger lineEnd=lineStart+[((MDLine *)[paragraph objectAtIndex:i])->text length];

        if(position>=n || lineEnd<position)
            consumedLines=i+1;
        else
            break;
        lineStart=lineEnd+1;
    }
    return consumedLines;
}

-(void)addParagraph:(NSMutableArray *)paragraph to:(MDBlock *)container {
    NSUInteger taken;

    if([paragraph count]==0)
        return;
    taken=[self takeReferencesFrom:paragraph];
    if(taken<[paragraph count]){
        MDBlock *block=makeBlock(MDParagraph);
        NSArray *rest=[paragraph subarrayWithRange:NSMakeRange(taken,[paragraph count]-taken)];

        [block->lines addObjectsFromArray:rest];
        setSpan(block,rest);
        [container->children addObject:block];
    }
    [paragraph removeAllObjects];
}

/* The blocks of a container's lines (CommonMark's block structure, a
   container at a time: its lines with its marker taken off are parsed
   again inside it). */
-(void)parseLines:(NSArray *)lines into:(MDBlock *)container {
    NSMutableArray *paragraph=[NSMutableArray array];
    NSUInteger i=0,count=[lines count];

    while(i<count){
        MDLine *current=[lines objectAtIndex:i];
        NSString *line=current->text;
        NSUInteger indent=indentOf(line);
        NSString *content=nil,*infoString=nil,*endMarker=nil;
        unichar mark;
        NSUInteger fenceLength;
        MDMarker marker;
        NSInteger level;
        int html;

        if(isBlank(line)){
            [self addParagraph:paragraph to:container];
            i++;
            continue;
        }

        /* A paragraph continues unless a block interrupts it; a setext
           underline makes it a heading. */
        if([paragraph count]>0){
            NSString *s=trimmed(line);
            BOOL underline=(indent<=3 && [s length]>0);
            NSUInteger k;

            for(k=0;underline && k<[s length];k++)
                if([s characterAtIndex:k]!=[s characterAtIndex:0] || ([s characterAtIndex:0]!='=' && [s characterAtIndex:0]!='-'))
                    underline=NO;
            if(underline){
                NSUInteger taken=[self takeReferencesFrom:paragraph];

                if(taken<[paragraph count]){
                    MDBlock *heading=makeBlock(MDHeading);
                    NSArray *rest=[paragraph subarrayWithRange:NSMakeRange(taken,[paragraph count]-taken)];

                    heading->level=([s characterAtIndex:0]=='=')?1:2;
                    [heading->lines addObjectsFromArray:rest];
                    setSpan(heading,[rest arrayByAddingObject:current]);
                    [container->children addObject:heading];
                    [paragraph removeAllObjects];
                    i++;
                    continue;
                }
                [paragraph removeAllObjects];
            }
            if(!interruptsParagraph(line) && htmlBlockStart(line,YES,&endMarker)==0){
                [paragraph addObject:makeLine(dropSpaces(line,indent),current->line,current->column+(NSInteger)indent)];
                i++;
                continue;
            }
            [self addParagraph:paragraph to:container];
        }

        /* Indented code. */
        if(indent>=4){
            MDBlock *code=makeBlock(MDCode);
            NSUInteger end=i;

            while(end<count && (isBlank(((MDLine *)[lines objectAtIndex:end])->text) ||
                                indentOf(((MDLine *)[lines objectAtIndex:end])->text)>=4))
                end++;
            while(end>i && isBlank(((MDLine *)[lines objectAtIndex:end-1])->text))
                end--;
            for(;i<end;i++){
                MDLine *l=[lines objectAtIndex:i];

                [code->lines addObject:makeLine(dropSpaces(l->text,4),l->line,l->column+4)];
            }
            setSpan(code,code->lines);
            [container->children addObject:code];
            continue;
        }

        if(openingFence(line,&mark,&fenceLength,&infoString)){
            MDBlock *code=makeBlock(MDCode);
            NSArray *words=[infoString componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

            if([infoString length]>0)
                code->info=[unescaped([words objectAtIndex:0]) copy];
            code->firstLine=current->line;
            code->firstColumn=current->column+(NSInteger)indent;
            code->lastLine=current->line;
            code->lastColumn=current->column+(NSInteger)[line length]-1;
            for(i++;i<count;i++){
                MDLine *l=[lines objectAtIndex:i];

                code->lastLine=l->line;
                code->lastColumn=l->column+(NSInteger)[l->text length]-1;
                if(closingFence(l->text,mark,fenceLength)){
                    i++;
                    break;
                }
                [code->lines addObject:makeLine(dropSpaces(l->text,indent),l->line,l->column)];
            }
            [container->children addObject:code];
            continue;
        }

        if((level=atxLevel(line,&content))>0){
            MDBlock *heading=makeBlock(MDHeading);

            heading->level=level;
            [heading->lines addObject:makeLine(content,current->line,current->column+(NSInteger)indent)];
            setSpan(heading,[NSArray arrayWithObject:current]);
            [container->children addObject:heading];
            i++;
            continue;
        }

        if(isThematicBreak(line)){
            MDBlock *rule=makeBlock(MDThematicBreak);

            setSpan(rule,[NSArray arrayWithObject:current]);
            [container->children addObject:rule];
            i++;
            continue;
        }

        if(isBlockQuoteStart(line)){
            MDBlock *quote=makeBlock(MDBlockQuote);
            NSMutableArray *inner=[NSMutableArray array];
            BOOL lastWasText=NO;

            while(i<count){
                MDLine *l=[lines objectAtIndex:i];
                NSString *t=l->text;

                if(isBlockQuoteStart(t)){
                    NSUInteger at=indentOf(t)+1,skip=(at<[t length] && [t characterAtIndex:at]==' ')?1:0;
                    NSString *rest=[t substringFromIndex:at+skip];

                    [inner addObject:makeLine(rest,l->line,l->column+(NSInteger)(at+skip))];
                    lastWasText=!isBlank(rest) && indentOf(rest)<4;
                    i++;
                }
                else if(lastWasText && !isBlank(t) && !interruptsParagraph(t)){
                    /* A lazy continuation of the quote's paragraph. */
                    [inner addObject:l];
                    i++;
                }
                else
                    break;
            }
            setSpan(quote,inner);
            [self parseLines:inner into:quote];
            [container->children addObject:quote];
            continue;
        }

        if(listMarker(line,&marker)){
            MDBlock *list=makeBlock(MDList);
            MDMarker first=marker;
            NSInteger ordinal=0;

            list->ordered=marker.ordered;
            list->start=marker.ordered?marker.number:1;
            list->firstLine=current->line;
            list->firstColumn=current->column+(NSInteger)indent;
            while(i<count){
                MDLine *l=[lines objectAtIndex:i];
                MDMarker itemMarker;

                if(!listMarker(l->text,&itemMarker) || itemMarker.ordered!=first.ordered || itemMarker.delimiter!=first.delimiter)
                    break;
                MDBlock *item=makeBlock(MDListItem);
                NSMutableArray *inner=[NSMutableArray array];
                NSUInteger contentIndent=itemMarker.contentIndent;
                BOOL lastWasText,blankBefore=NO;

                item->start=first.ordered?(list->start+ordinal):(ordinal+1);
                ordinal++;
                NSString *firstContent=itemMarker.empty?@"":[l->text substringFromIndex:MIN(contentIndent,[l->text length])];
                [inner addObject:makeLine(firstContent,l->line,l->column+(NSInteger)contentIndent)];
                lastWasText=!isBlank(firstContent);
                i++;
                while(i<count){
                    MDLine *next=[lines objectAtIndex:i];
                    NSString *t=next->text;

                    if(isBlank(t)){
                        /* An item that starts empty takes no blank line. */
                        if(itemMarker.empty && [inner count]==1)
                            break;
                        [inner addObject:makeLine(@"",next->line,next->column)];
                        lastWasText=NO;
                        blankBefore=YES;
                        i++;
                        continue;
                    }
                    if(indentOf(t)>=contentIndent){
                        [inner addObject:makeLine([t substringFromIndex:contentIndent],next->line,next->column+(NSInteger)contentIndent)];
                        lastWasText=YES;
                        blankBefore=NO;
                        i++;
                        continue;
                    }
                    if(lastWasText && !blankBefore && !interruptsParagraph(t) && !listMarker(t,&marker)){
                        [inner addObject:next];
                        i++;
                        continue;
                    }
                    break;
                }
                while([inner count]>1 && isBlank(((MDLine *)[inner lastObject])->text))
                    [inner removeLastObject];
                setSpan(item,inner);
                [self parseLines:inner into:item];
                [list->children addObject:item];
                list->lastLine=item->lastLine;
                list->lastColumn=item->lastColumn;
                /* Blank lines between items keep the list going. */
                while(i<count && isBlank(((MDLine *)[lines objectAtIndex:i])->text)){
                    NSUInteger k=i;
                    MDMarker after;

                    while(k<count && isBlank(((MDLine *)[lines objectAtIndex:k])->text))
                        k++;
                    if(k<count && listMarker(((MDLine *)[lines objectAtIndex:k])->text,&after) &&
                       after.ordered==first.ordered && after.delimiter==first.delimiter)
                        i=k;
                    else
                        break;
                }
            }
            [container->children addObject:list];
            continue;
        }

        if((html=htmlBlockStart(line,NO,&endMarker))!=0){
            MDBlock *block=makeBlock(MDHTML);

            while(i<count){
                MDLine *l=[lines objectAtIndex:i];

                if(html==2 && isBlank(l->text))
                    break;
                [block->lines addObject:l];
                i++;
                if(html==1 && [l->text rangeOfString:endMarker options:NSCaseInsensitiveSearch].location!=NSNotFound)
                    break;
            }
            setSpan(block,block->lines);
            [container->children addObject:block];
            continue;
        }

        /* A table: a header row, then its delimiter row. */
        if(i+1<count && [line rangeOfString:@"|"].location!=NSNotFound){
            NSArray *alignments=tableAlignments(((MDLine *)[lines objectAtIndex:i+1])->text);
            NSArray *header=tableCells(line);

            if(alignments!=nil && [alignments count]==[header count]){
                MDBlock *table=makeBlock(MDTable);
                NSUInteger columns=[header count];

                table->alignments=[alignments mutableCopy];
                table->rows=[[NSMutableArray alloc] initWithObjects:header,nil];
                table->firstLine=current->line;
                table->firstColumn=current->column+(NSInteger)indent;
                i+=2;
                table->lastLine=((MDLine *)[lines objectAtIndex:i-1])->line;
                while(i<count){
                    MDLine *l=[lines objectAtIndex:i];
                    NSMutableArray *cells;

                    if(isBlank(l->text) || (interruptsParagraph(l->text) && [l->text rangeOfString:@"|"].location==NSNotFound))
                        break;
                    cells=[NSMutableArray arrayWithArray:tableCells(l->text)];
                    while([cells count]<columns)
                        [cells addObject:@""];
                    while([cells count]>columns)
                        [cells removeLastObject];
                    [table->rows addObject:cells];
                    table->lastLine=l->line;
                    table->lastColumn=l->column+(NSInteger)[l->text length]-1;
                    i++;
                }
                [container->children addObject:table];
                continue;
            }
        }

        [paragraph addObject:makeLine(dropSpaces(line,indent),current->line,current->column+(NSInteger)indent)];
        i++;
    }
    [self addParagraph:paragraph to:container];
    if(container->kind==MDDocument)
        return;
}

@end

#pragma mark - Inlines

typedef enum {
    MIText,
    MICode,
    MISoftBreak,
    MIHardBreak,
    MIHTML,
    MIEmphasis,
    MIStrong,
    MIStrike,
    MILink,
    MIImage,
    MIAttributes,
} MDInlineKind;

@interface MDInline : NSObject {
@public
    MDInlineKind kind;
    NSMutableString *text;
    NSMutableArray *children;
    NSURL *url;
    NSDictionary *attributes;
    /* A delimiter run (text of * _ ~) */
    unichar delimiter;
    NSInteger count,originalCount;
    BOOL canOpen,canClose,isDelimiter;
    /* A bracket ([, ![ or ^[) */
    BOOL isBracket,isImage,isExtended,active;
    NSUInteger sourceAfter;   /* where its label starts in the source */
}
@end

@implementation MDInline
-(void)dealloc {
    [text release];
    [children release];
    [url release];
    [attributes release];
    [super dealloc];
}
@end

static MDInline *makeInline(MDInlineKind kind,NSString *text) {
    MDInline *result=[[[MDInline alloc] init] autorelease];

    result->kind=kind;
    result->text=[[NSMutableString alloc] initWithString:text?text:@""];
    return result;
}

/* CommonMark's emphasis: closers matched with the nearest opener that
   fits, from the first closer on (the rule of 3 included). */
static void processEmphasis(NSMutableArray *nodes) {
    NSUInteger closerIndex=0;

    while(closerIndex<[nodes count]){
        MDInline *closer=[nodes objectAtIndex:closerIndex];
        NSInteger openerIndex;
        MDInline *opener=nil;

        if(!closer->isDelimiter || !closer->canClose || closer->count==0){
            closerIndex++;
            continue;
        }
        for(openerIndex=(NSInteger)closerIndex-1;openerIndex>=0;openerIndex--){
            MDInline *check=[nodes objectAtIndex:(NSUInteger)openerIndex];

            if(!check->isDelimiter || !check->canOpen || check->delimiter!=closer->delimiter || check->count==0)
                continue;
            if(closer->delimiter=='~'){
                if(check->count!=closer->count)
                    continue;
            }
            else if((check->canClose || closer->canOpen) &&
                    (check->originalCount+closer->originalCount)%3==0 &&
                    !(check->originalCount%3==0 && closer->originalCount%3==0))
                continue;
            opener=check;
            break;
        }
        if(opener==nil){
            if(!closer->canOpen)
                closer->isDelimiter=NO;
            closerIndex++;
            continue;
        }

        NSInteger used=(closer->delimiter=='~')?closer->count:((opener->count>=2 && closer->count>=2)?2:1);
        MDInline *wrapper=makeInline(closer->delimiter=='~'?MIStrike:(used==2?MIStrong:MIEmphasis),nil);
        NSRange inside=NSMakeRange((NSUInteger)openerIndex+1,closerIndex-(NSUInteger)openerIndex-1);

        wrapper->children=[[nodes subarrayWithRange:inside] mutableCopy];
        for(MDInline *child in wrapper->children)
            if(child->isDelimiter)
                child->isDelimiter=NO;
        [nodes removeObjectsInRange:inside];
        [nodes insertObject:wrapper atIndex:(NSUInteger)openerIndex+1];
        closerIndex=(NSUInteger)openerIndex+2;

        opener->count-=used;
        closer->count-=used;
        [opener->text deleteCharactersInRange:NSMakeRange([opener->text length]-(NSUInteger)used,(NSUInteger)used)];
        [closer->text deleteCharactersInRange:NSMakeRange(0,(NSUInteger)used)];
        if(opener->count==0){
            [nodes removeObjectAtIndex:(NSUInteger)openerIndex];
            closerIndex--;
        }
        if(closer->count==0)
            [nodes removeObjectAtIndex:closerIndex];
    }
    for(MDInline *node in nodes)
        node->isDelimiter=NO;
}

@interface MDInlineParser : NSObject {
@public
    MDParser *parser;
    NSString *source;
    NSUInteger position,length;
    NSMutableArray *nodes;
    NSMutableArray *brackets;
    NSMutableString *pending;
    BOOL preserveWhitespace;
}
@end

@implementation MDInlineParser

-(void)dealloc {
    [source release];
    [nodes release];
    [brackets release];
    [pending release];
    [super dealloc];
}

-(unichar)at:(NSUInteger)i {
    return (i<length)?[source characterAtIndex:i]:0;
}

-(void)flush {
    if([pending length]>0){
        [nodes addObject:makeInline(MIText,pending)];
        [pending setString:@""];
    }
}

-(void)addNode:(MDInline *)node {
    [self flush];
    [nodes addObject:node];
}

/* A backtick run: a code span to the next run as long, or the backticks
   as text. */
-(void)codeSpan {
    NSUInteger start=position,run=0,j;

    while([self at:position+run]=='`')
        run++;
    for(j=position+run;j<length;){
        if([self at:j]=='`'){
            NSUInteger closing=0;

            while([self at:j+closing]=='`')
                closing++;
            if(closing==run){
                NSMutableString *code=[NSMutableString stringWithString:[source substringWithRange:NSMakeRange(start+run,j-start-run)]];

                [code replaceOccurrencesOfString:@"\n" withString:@" " options:0 range:NSMakeRange(0,[code length])];
                if([code length]>=2 && [code characterAtIndex:0]==' ' && [code characterAtIndex:[code length]-1]==' ' &&
                   [trimmed(code) length]>0)
                    [code setString:[code substringWithRange:NSMakeRange(1,[code length]-2)]];
                [self addNode:makeInline(MICode,code)];
                position=j+closing;
                return;
            }
            j+=closing;
        }
        else
            j++;
    }
    [pending appendString:[source substringWithRange:NSMakeRange(start,run)]];
    position+=run;
}

/* A run of * _ or ~: a delimiter, with whether it can open or close. */
-(void)delimiterRun {
    unichar c=[self at:position];
    NSUInteger run=0;
    unichar before=(position>0)?[self at:position-1]:'\n',after;
    BOOL leftFlanking,rightFlanking;

    while([self at:position+run]==c)
        run++;
    after=(position+run<length)?[self at:position+run]:'\n';
    if(c=='~' && run>2){
        [pending appendString:[source substringWithRange:NSMakeRange(position,run)]];
        position+=run;
        return;
    }
    leftFlanking=!isUnicodeWhitespace(after) &&
        (!isUnicodePunctuation(after) || isUnicodeWhitespace(before) || isUnicodePunctuation(before));
    rightFlanking=!isUnicodeWhitespace(before) &&
        (!isUnicodePunctuation(before) || isUnicodeWhitespace(after) || isUnicodePunctuation(after));

    MDInline *node=makeInline(MIText,[source substringWithRange:NSMakeRange(position,run)]);
    node->isDelimiter=YES;
    node->delimiter=c;
    node->count=node->originalCount=(NSInteger)run;
    if(c=='_'){
        node->canOpen=leftFlanking && (!rightFlanking || isUnicodePunctuation(before));
        node->canClose=rightFlanking && (!leftFlanking || isUnicodePunctuation(after));
    }
    else {
        node->canOpen=leftFlanking;
        node->canClose=rightFlanking;
    }
    [self addNode:node];
    position+=run;
}

/* A link destination and title after "(", up to ")": NO when there is
   none. */
-(BOOL)inlineLinkAt:(NSUInteger)start destination:(NSString **)destination end:(NSUInteger *)end {
    NSUInteger j=start;
    NSInteger depth=0;
    NSString *dest=@"";

    if([self at:j]!='(')
        return NO;
    j++;
    while(j<length && (isSpaceOrTab([self at:j]) || [self at:j]=='\n'))
        j++;
    if([self at:j]=='<'){
        NSUInteger k=j+1;

        while(k<length && [self at:k]!='>' && [self at:k]!='\n' && [self at:k]!='<')
            k+=([self at:k]=='\\' && k+1<length)?2:1;
        if([self at:k]!='>')
            return NO;
        dest=[source substringWithRange:NSMakeRange(j+1,k-j-1)];
        j=k+1;
    }
    else {
        NSUInteger k=j;

        while(k<length){
            unichar c=[self at:k];

            if(c=='\\' && k+1<length){ k+=2; continue; }
            if(isSpaceOrTab(c) || c=='\n' || c<0x20)
                break;
            if(c=='(') depth++;
            if(c==')'){
                if(depth==0)
                    break;
                depth--;
            }
            k++;
        }
        if(depth!=0)
            return NO;
        dest=[source substringWithRange:NSMakeRange(j,k-j)];
        j=k;
    }
    NSUInteger beforeSpace=j;
    while(j<length && (isSpaceOrTab([self at:j]) || [self at:j]=='\n'))
        j++;
    if(j>beforeSpace && inSet("\"'(",[self at:j])){
        unichar open=[self at:j],close=(open=='(')?')':open;
        NSUInteger k=j+1;

        while(k<length && [self at:k]!=close)
            k+=([self at:k]=='\\' && k+1<length)?2:1;
        if(k>=length)
            return NO;
        j=k+1;
        while(j<length && (isSpaceOrTab([self at:j]) || [self at:j]=='\n'))
            j++;
    }
    if([self at:j]!=')')
        return NO;
    *destination=unescaped(dest);
    *end=j+1;
    return YES;
}

/* A link's URL, resolved against the base URL; nil when it is not one. */
-(NSURL *)URLFor:(NSString *)destination {
    static NSCharacterSet *allowed;
    NSURL *url;

    if(allowed==nil)
        allowed=[[NSCharacterSet characterSetWithCharactersInString:
            @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~:/?#[]@!$&'()*+,;=%"] retain];
    url=[NSURL URLWithString:destination relativeToURL:parser->baseURL];
    if(url==nil)
        url=[NSURL URLWithString:[destination stringByAddingPercentEncodingWithAllowedCharacters:allowed] relativeToURL:parser->baseURL];
    return url;
}

/* The value of an extended attribute: a string, a number, true, false,
   null, an array or a dictionary (JSON5-like, as the documented examples
   write it). */
static id attributeValue(NSString *s,NSUInteger *i,NSUInteger n);

static void skipSpace(NSString *s,NSUInteger *i,NSUInteger n) {
    while(*i<n && isUnicodeWhitespace([s characterAtIndex:*i]))
        (*i)++;
}

static NSString *attributeKey(NSString *s,NSUInteger *i,NSUInteger n) {
    NSUInteger start;

    skipSpace(s,i,n);
    if(*i<n && ([s characterAtIndex:*i]=='"' || [s characterAtIndex:*i]=='\'')){
        id value=attributeValue(s,i,n);

        return [value isKindOfClass:[NSString class]]?value:nil;
    }
    start=*i;
    while(*i<n){
        unichar c=[s characterAtIndex:*i];

        if(!(isalnum((int)(c&0x7F)) && c<128) && c!='_' && c!='$' && c!='.' && c!='-')
            break;
        (*i)++;
    }
    return (*i>start)?[s substringWithRange:NSMakeRange(start,*i-start)]:nil;
}

static NSDictionary *attributeDictionary(NSString *s,NSUInteger *i,NSUInteger n,unichar close) {
    NSMutableDictionary *result=[NSMutableDictionary dictionary];

    skipSpace(s,i,n);
    if(*i<n && [s characterAtIndex:*i]==close)
        return result;
    while(*i<n){
        NSString *key=attributeKey(s,i,n);
        id value;

        if(key==nil)
            return nil;
        skipSpace(s,i,n);
        if(*i>=n || [s characterAtIndex:*i]!=':')
            return nil;
        (*i)++;
        value=attributeValue(s,i,n);
        if(value==nil)
            return nil;
        [result setObject:value forKey:key];
        skipSpace(s,i,n);
        if(*i<n && [s characterAtIndex:*i]==','){
            (*i)++;
            skipSpace(s,i,n);
            if(*i<n && [s characterAtIndex:*i]==close)
                return result;
            continue;
        }
        if(*i<n && [s characterAtIndex:*i]==close)
            return result;
        return nil;
    }
    return nil;
}

static id attributeValue(NSString *s,NSUInteger *i,NSUInteger n) {
    unichar c;

    skipSpace(s,i,n);
    if(*i>=n)
        return nil;
    c=[s characterAtIndex:*i];
    if(c=='"' || c=='\''){
        NSMutableString *value=[NSMutableString string];

        for((*i)++;*i<n;(*i)++){
            unichar d=[s characterAtIndex:*i];

            if(d==c){
                (*i)++;
                return value;
            }
            if(d=='\\' && *i+1<n){
                unichar e=[s characterAtIndex:++(*i)];

                [value appendFormat:@"%C",(e=='n')?'\n':(e=='t')?'\t':e];
            }
            else
                [value appendFormat:@"%C",d];
        }
        return nil;
    }
    if(c=='{'){
        NSDictionary *value;

        (*i)++;
        value=attributeDictionary(s,i,n,'}');
        if(value==nil || *i>=n || [s characterAtIndex:*i]!='}')
            return nil;
        (*i)++;
        return value;
    }
    if(c=='['){
        NSMutableArray *value=[NSMutableArray array];

        (*i)++;
        skipSpace(s,i,n);
        if(*i<n && [s characterAtIndex:*i]==']'){
            (*i)++;
            return value;
        }
        while(*i<n){
            id item=attributeValue(s,i,n);

            if(item==nil)
                return nil;
            [value addObject:item];
            skipSpace(s,i,n);
            if(*i<n && [s characterAtIndex:*i]==','){
                (*i)++;
                continue;
            }
            if(*i<n && [s characterAtIndex:*i]==']'){
                (*i)++;
                return value;
            }
            return nil;
        }
        return nil;
    }
    if(c=='-' || c=='+' || c=='.' || (c>='0' && c<='9')){
        NSUInteger start=*i;
        BOOL real=NO;

        (*i)++;
        while(*i<n){
            unichar d=[s characterAtIndex:*i];

            if(d=='.' || d=='e' || d=='E')
                real=YES;
            else if(!((d>='0' && d<='9') || ((d=='-' || d=='+') && real)))
                break;
            (*i)++;
        }
        NSString *number=[s substringWithRange:NSMakeRange(start,*i-start)];
        if([number isEqualToString:@"-"] || [number isEqualToString:@"+"] || [number isEqualToString:@"."])
            return nil;
        return real?(id)[NSNumber numberWithDouble:[number doubleValue]]:(id)[NSNumber numberWithLongLong:[number longLongValue]];
    }
    NSString *word=attributeKey(s,i,n);
    if([word isEqualToString:@"true"])
        return [NSNumber numberWithBool:YES];
    if([word isEqualToString:@"false"])
        return [NSNumber numberWithBool:NO];
    if([word isEqualToString:@"null"])
        return [NSNull null];
    return nil;
}

/* "](name: value, ...)" after ^[text: the attributes and where they end;
   nil when they cannot be read. */
-(NSDictionary *)extendedAttributesAt:(NSUInteger)start end:(NSUInteger *)end {
    NSUInteger i=start+1;
    NSDictionary *result;

    if([self at:start]!='(')
        return nil;
    result=attributeDictionary(source,&i,length,')');
    if(result==nil || [self at:i]!=')')
        return nil;
    *end=i+1;
    return result;
}

/* "]": a link, an image or extended attributes when what follows makes
   one, else the bracket as text. */
-(void)closeBracket {
    MDInline *opener=nil;
    NSUInteger index,after=position+1,end=0;
    NSString *destination=nil;
    NSDictionary *attributes=nil;
    BOOL matched=NO;

    [self flush];
    while([brackets count]>0){
        opener=[brackets lastObject];
        if(opener->active)
            break;
        [brackets removeLastObject];
        opener=nil;
    }
    if(opener==nil){
        [pending appendString:@"]"];
        position++;
        return;
    }
    NSString *label=[source substringWithRange:NSMakeRange(opener->sourceAfter,position-opener->sourceAfter)];

    if(opener->isExtended){
        attributes=[self extendedAttributesAt:after end:&end];
        if(attributes!=nil)
            matched=YES;
        else if([self at:after]=='(' && !parser->failed){
            parser->failed=YES;
            parser->failure=[[NSString alloc] initWithFormat:@"Extended attributes that cannot be read after \"^[%@]\"",label];
        }
    }
    else if([self inlineLinkAt:after destination:&destination end:&end])
        matched=YES;
    else {
        /* A reference: [text][label], [text][] or [text]. */
        NSString *key=nil;

        if([self at:after]=='['){
            NSUInteger k=after+1;

            while(k<length && [self at:k]!=']' && [self at:k]!='[')
                k+=([self at:k]=='\\' && k+1<length)?2:1;
            if([self at:k]==']'){
                NSString *inner=[source substringWithRange:NSMakeRange(after+1,k-after-1)];

                key=normalizedLabel([inner length]>0?inner:label);
                end=k+1;
            }
        }
        else {
            key=normalizedLabel(label);
            end=after;
        }
        NSArray *reference=(key!=nil)?[parser->references objectForKey:key]:nil;
        if(reference!=nil){
            destination=[reference objectAtIndex:0];
            matched=YES;
        }
    }
    if(!matched){
        [brackets removeLastObject];
        [pending appendString:@"]"];
        position++;
        return;
    }

    index=[nodes indexOfObjectIdenticalTo:opener];
    MDInline *node=makeInline(opener->isExtended?MIAttributes:(opener->isImage?MIImage:MILink),nil);
    node->children=[[nodes subarrayWithRange:NSMakeRange(index+1,[nodes count]-index-1)] mutableCopy];
    processEmphasis(node->children);
    if(attributes!=nil)
        node->attributes=[attributes retain];
    else
        node->url=[[self URLFor:destination] retain];
    [nodes removeObjectsInRange:NSMakeRange(index,[nodes count]-index)];
    [nodes addObject:node];
    [brackets removeLastObject];
    /* No link inside a link. */
    if(node->kind==MILink)
        for(MDInline *earlier in brackets)
            if(!earlier->isImage && !earlier->isExtended)
                earlier->active=NO;
    position=end;
}

/* "<": an autolink, raw HTML, or the character. */
-(void)angle {
    NSUInteger j=position+1,start=position;

    /* An autolink: <scheme:...> or <address@domain>. */
    while(j<length && [self at:j]!='>' && [self at:j]!='<' && !isUnicodeWhitespace([self at:j]))
        j++;
    if([self at:j]=='>' && j>position+1){
        NSString *inner=[source substringWithRange:NSMakeRange(position+1,j-position-1)];
        NSRange colon=[inner rangeOfString:@":"];
        BOOL uri=NO,email=NO;

        if(colon.location>=2 && colon.location<=32 && colon.location!=NSNotFound){
            uri=isalpha((int)([inner characterAtIndex:0]&0x7F)) && [inner characterAtIndex:0]<128;
            for(NSUInteger k=1;uri && k<colon.location;k++){
                unichar c=[inner characterAtIndex:k];

                uri=(c<128 && (isalnum((int)c) || c=='+' || c=='.' || c=='-'));
            }
        }
        if(!uri){
            NSRange at=[inner rangeOfString:@"@"];

            email=(at.location!=NSNotFound && at.location>0 && at.location+1<[inner length] &&
                   [inner rangeOfString:@"\\"].location==NSNotFound);
        }
        if(uri || email){
            MDInline *link=makeInline(MILink,nil);

            link->children=[[NSMutableArray alloc] initWithObjects:makeInline(MIText,inner),nil];
            link->url=[[self URLFor:email?[@"mailto:" stringByAppendingString:inner]:inner] retain];
            [self addNode:link];
            position=j+1;
            return;
        }
    }
    /* Raw HTML: a tag, a closing tag, a comment, a processing instruction,
       a declaration or CDATA. */
    NSString *rest=[source substringFromIndex:position];
    NSString *endMarker=nil;
    if([rest hasPrefix:@"<!--"]) endMarker=@"-->";
    else if([rest hasPrefix:@"<?"]) endMarker=@"?>";
    else if([rest hasPrefix:@"<![CDATA["]) endMarker=@"]]>";
    else if([rest length]>2 && [rest characterAtIndex:1]=='!' && isalpha((int)([rest characterAtIndex:2]&0x7F))) endMarker=@">";
    if(endMarker!=nil){
        NSRange found=[rest rangeOfString:endMarker options:0 range:NSMakeRange(2,[rest length]-2)];

        if(found.location!=NSNotFound){
            [self addNode:makeInline(MIHTML,[rest substringToIndex:NSMaxRange(found)])];
            position+=NSMaxRange(found);
            return;
        }
    }
    else {
        NSUInteger k=1;
        BOOL closing=NO;

        if(k<[rest length] && [rest characterAtIndex:k]=='/'){
            closing=YES;
            k++;
        }
        if(k<[rest length] && isalpha((int)([rest characterAtIndex:k]&0x7F)) && [rest characterAtIndex:k]<128){
            unichar quote=0;

            while(k<[rest length] && ([rest characterAtIndex:k]<128 && (isalnum((int)[rest characterAtIndex:k]) || [rest characterAtIndex:k]=='-')))
                k++;
            for(;k<[rest length];k++){
                unichar c=[rest characterAtIndex:k];

                if(quote!=0){
                    if(c==quote)
                        quote=0;
                    continue;
                }
                if(c=='"' || c=='\''){
                    if(closing)
                        break;
                    quote=c;
                    continue;
                }
                if(c=='<')
                    break;
                if(c=='>'){
                    [self addNode:makeInline(MIHTML,[rest substringToIndex:k+1])];
                    position+=k+1;
                    return;
                }
            }
        }
    }
    (void)start;
    [pending appendString:@"<"];
    position++;
}

-(void)lineEnd {
    NSUInteger trailing=0,plen=[pending length];

    if(preserveWhitespace){
        [pending appendString:@"\n"];
        position++;
        return;
    }
    while(trailing<plen && [pending characterAtIndex:plen-1-trailing]==' ')
        trailing++;
    [pending deleteCharactersInRange:NSMakeRange(plen-trailing,trailing)];
    [self addNode:makeInline(trailing>=2?MIHardBreak:MISoftBreak,trailing>=2?@"\n":@" ")];
    position++;
    while(position<length && isSpaceOrTab([self at:position]))
        position++;
}

-(NSMutableArray *)parse {
    nodes=[[NSMutableArray alloc] init];
    brackets=[[NSMutableArray alloc] init];
    pending=[[NSMutableString alloc] init];
    length=[source length];
    position=0;
    while(position<length){
        unichar c=[self at:position];

        switch(c){
        case '\\':
            if(position+1<length && isASCIIPunctuation([self at:position+1])){
                [pending appendFormat:@"%C",[self at:position+1]];
                position+=2;
            }
            else if(position+1<length && [self at:position+1]=='\n' && !preserveWhitespace){
                [self addNode:makeInline(MIHardBreak,@"\n")];
                position+=2;
                while(position<length && isSpaceOrTab([self at:position]))
                    position++;
            }
            else {
                [pending appendString:@"\\"];
                position++;
            }
            break;
        case '`':
            [self codeSpan];
            break;
        case '*':
        case '_':
        case '~':
            [self delimiterRun];
            break;
        case '!':
        case '^':
            if([self at:position+1]=='[' && (c=='!' || parser->options.allowsExtendedAttributes)){
                MDInline *opener=makeInline(MIText,c=='!'?@"![":@"^[");

                opener->isBracket=YES;
                opener->active=YES;
                opener->isImage=(c=='!');
                opener->isExtended=(c=='^');
                opener->sourceAfter=position+2;
                [self addNode:opener];
                [brackets addObject:opener];
                position+=2;
            }
            else {
                [pending appendFormat:@"%C",c];
                position++;
            }
            break;
        case '[': {
            MDInline *opener=makeInline(MIText,@"[");

            opener->isBracket=YES;
            opener->active=YES;
            opener->sourceAfter=position+1;
            [self addNode:opener];
            [brackets addObject:opener];
            position++;
            break;
        }
        case ']':
            [self closeBracket];
            break;
        case '<':
            [self angle];
            break;
        case '&': {
            NSUInteger entityLength=0;
            NSString *entity=entityAt(source,position,&entityLength);

            if(entity!=nil){
                [pending appendString:entity];
                position+=entityLength;
            }
            else {
                [pending appendString:@"&"];
                position++;
            }
            break;
        }
        case '\n':
            [self lineEnd];
            break;
        default:
            [pending appendFormat:@"%C",c];
            position++;
            break;
        }
    }
    /* Trailing spaces of the last line go. */
    if(!preserveWhitespace)
        while([pending length]>0 && [pending characterAtIndex:[pending length]-1]==' ')
            [pending deleteCharactersInRange:NSMakeRange([pending length]-1,1)];
    [self flush];
    processEmphasis(nodes);
    return nodes;
}

@end

#pragma mark - Output

/* Appends inline nodes with the attributes of what they are in. */
static void appendInlines(NSMutableAttributedString *out,NSArray *nodes,NSUInteger intent,NSURL *link,NSURL *image,
                          NSDictionary *extra) {
    for(MDInline *node in nodes){
        NSUInteger flags=intent;
        NSString *text=node->text;

        switch(node->kind){
        case MIEmphasis: appendInlines(out,node->children,intent|NSInlinePresentationIntentEmphasized,link,image,extra); continue;
        case MIStrong: appendInlines(out,node->children,intent|NSInlinePresentationIntentStronglyEmphasized,link,image,extra); continue;
        case MIStrike: appendInlines(out,node->children,intent|NSInlinePresentationIntentStrikethrough,link,image,extra); continue;
        case MILink: appendInlines(out,node->children,intent,node->url?node->url:link,image,extra); continue;
        case MIImage: {
            NSUInteger before=[out length];

            appendInlines(out,node->children,intent,link,node->url,extra);
            if([out length]>before)
                [out addAttribute:NSAlternateDescriptionAttributeName value:[[out string] substringFromIndex:before]
                    range:NSMakeRange(before,[out length]-before)];
            continue;
        }
        case MIAttributes: {
            NSMutableDictionary *merged=[NSMutableDictionary dictionaryWithDictionary:extra?extra:[NSDictionary dictionary]];

            [merged addEntriesFromDictionary:node->attributes];
            appendInlines(out,node->children,intent,link,image,merged);
            continue;
        }
        case MICode: flags|=NSInlinePresentationIntentCode; break;
        case MISoftBreak: flags|=NSInlinePresentationIntentSoftBreak; break;
        case MIHardBreak: flags|=NSInlinePresentationIntentLineBreak; break;
        case MIHTML: flags|=NSInlinePresentationIntentInlineHTML; break;
        case MIText: break;
        }
        if([text length]==0)
            continue;

        NSMutableDictionary *attributes=[NSMutableDictionary dictionary];
        if(extra!=nil)
            [attributes addEntriesFromDictionary:extra];
        if(flags!=0)
            [attributes setObject:[NSNumber numberWithUnsignedInteger:flags] forKey:NSInlinePresentationIntentAttributeName];
        if(link!=nil)
            [attributes setObject:link forKey:kLinkAttribute];
        if(image!=nil)
            [attributes setObject:image forKey:NSImageURLAttributeName];
        [out appendAttributedString:[[[NSAttributedString alloc] initWithString:text attributes:attributes] autorelease]];
    }
}

static NSArray *parseInlines(MDParser *parser,NSString *text,BOOL preserveWhitespace) {
    MDInlineParser *inline_=[[[MDInlineParser alloc] init] autorelease];

    inline_->parser=parser;
    inline_->source=[text copy];
    inline_->preserveWhitespace=preserveWhitespace;
    return [inline_ parse];
}

static NSString *joinedLines(NSArray *lines,BOOL endEach) {
    NSMutableString *result=[NSMutableString string];

    for(MDLine *line in lines){
        [result appendString:line->text];
        if(endEach || line!=[lines lastObject])
            [result appendString:@"\n"];
    }
    return result;
}

@interface MDParser (Output)
-(void)render:(MDBlock *)block into:(NSMutableAttributedString *)out parent:(NSPresentationIntent *)parent;
@end

@implementation MDParser (Output)

-(NSInteger)nextIdentity {
    return ++identity;
}

/* The block's intent and source position on what it added. */
-(void)finish:(MDBlock *)block from:(NSUInteger)start into:(NSMutableAttributedString *)out intent:(NSPresentationIntent *)intent {
    NSRange range=NSMakeRange(start,[out length]-start);

    if(range.length==0)
        return;
    [out addAttribute:NSPresentationIntentAttributeName value:intent range:range];
    if(options.appliesSourcePositionAttributes && block->firstLine>0)
        [out addAttribute:NSMarkdownSourcePositionAttributeName
            value:[[[NSAttributedStringMarkdownSourcePosition alloc] initWithStartLine:block->firstLine
                startColumn:block->firstColumn endLine:block->lastLine endColumn:block->lastColumn] autorelease]
            range:range];
}

-(void)render:(MDBlock *)block into:(NSMutableAttributedString *)out parent:(NSPresentationIntent *)parent {
    NSUInteger start=[out length];
    NSPresentationIntent *intent;

    switch(block->kind){
    case MDDocument:
        for(MDBlock *child in block->children)
            [self render:child into:out parent:parent];
        break;
    case MDParagraph:
        intent=[NSPresentationIntent paragraphIntentWithIdentity:[self nextIdentity] nestedInsideIntent:parent];
        appendInlines(out,parseInlines(self,joinedLines(block->lines,NO),NO),0,nil,nil,nil);
        [self finish:block from:start into:out intent:intent];
        break;
    case MDHeading:
        intent=[NSPresentationIntent headerIntentWithIdentity:[self nextIdentity] level:block->level nestedInsideIntent:parent];
        appendInlines(out,parseInlines(self,trimmed(joinedLines(block->lines,NO)),NO),0,nil,nil,nil);
        [self finish:block from:start into:out intent:intent];
        break;
    case MDCode:
        intent=[NSPresentationIntent codeBlockIntentWithIdentity:[self nextIdentity] languageHint:block->info nestedInsideIntent:parent];
        [out appendAttributedString:[[[NSAttributedString alloc] initWithString:joinedLines(block->lines,YES)] autorelease]];
        [self finish:block from:start into:out intent:intent];
        break;
    case MDThematicBreak:
        (void)[NSPresentationIntent thematicBreakIntentWithIdentity:[self nextIdentity] nestedInsideIntent:parent];
        break;
    case MDHTML:
        intent=[NSPresentationIntent paragraphIntentWithIdentity:[self nextIdentity] nestedInsideIntent:parent];
        [out appendAttributedString:[[[NSAttributedString alloc] initWithString:joinedLines(block->lines,YES)
            attributes:[NSDictionary dictionaryWithObject:[NSNumber numberWithUnsignedInteger:NSInlinePresentationIntentBlockHTML]
                forKey:NSInlinePresentationIntentAttributeName]] autorelease]];
        [self finish:block from:start into:out intent:intent];
        break;
    case MDBlockQuote:
        intent=[NSPresentationIntent blockQuoteIntentWithIdentity:[self nextIdentity] nestedInsideIntent:parent];
        for(MDBlock *child in block->children)
            [self render:child into:out parent:intent];
        break;
    case MDList:
        intent=block->ordered?[NSPresentationIntent orderedListIntentWithIdentity:[self nextIdentity] nestedInsideIntent:parent]:
                              [NSPresentationIntent unorderedListIntentWithIdentity:[self nextIdentity] nestedInsideIntent:parent];
        for(MDBlock *item in block->children){
            NSPresentationIntent *itemIntent=[NSPresentationIntent listItemIntentWithIdentity:[self nextIdentity]
                ordinal:item->start nestedInsideIntent:intent];

            for(MDBlock *child in item->children)
                [self render:child into:out parent:itemIntent];
        }
        break;
    case MDTable: {
        NSInteger columns=(NSInteger)[block->alignments count],rowNumber=0;
        NSPresentationIntent *table=[NSPresentationIntent tableIntentWithIdentity:[self nextIdentity] columnCount:columns
            alignments:block->alignments nestedInsideIntent:parent];

        for(NSArray *cells in block->rows){
            NSPresentationIntent *row=(rowNumber==0)?
                [NSPresentationIntent tableHeaderRowIntentWithIdentity:[self nextIdentity] nestedInsideIntent:table]:
                [NSPresentationIntent tableRowIntentWithIdentity:[self nextIdentity] row:rowNumber nestedInsideIntent:table];
            NSInteger column=0;

            for(NSString *cell in cells){
                NSUInteger cellStart=[out length];
                NSPresentationIntent *cellIntent=[NSPresentationIntent tableCellIntentWithIdentity:[self nextIdentity]
                    column:column nestedInsideIntent:row];

                appendInlines(out,parseInlines(self,cell,NO),0,nil,nil,nil);
                [self finish:block from:cellStart into:out intent:cellIntent];
                column++;
            }
            rowNumber++;
        }
        break;
    }
    case MDListItem:
        for(MDBlock *child in block->children)
            [self render:child into:out parent:parent];
        break;
    }
}

@end

/* Whitespace runs as one space, none at the ends (inline only). */
static void collapseWhitespace(NSMutableAttributedString *out) {
    NSMutableString *string=[out mutableString];
    NSUInteger i=0;
    BOOL lastWasSpace=YES;

    while(i<[string length]){
        unichar c=[string characterAtIndex:i];

        if(isUnicodeWhitespace(c)){
            if(lastWasSpace){
                [out deleteCharactersInRange:NSMakeRange(i,1)];
                continue;
            }
            if(c!=' ')
                [out replaceCharactersInRange:NSMakeRange(i,1) withString:@" "];
            lastWasSpace=YES;
        }
        else
            lastWasSpace=NO;
        i++;
    }
    if([string length]>0 && [string characterAtIndex:[string length]-1]==' ')
        [out deleteCharactersInRange:NSMakeRange([string length]-1,1)];
}

/* The attributed string of a Markdown source, nil and *error when it
   cannot be read under the failure policy. */
static NSAttributedString *parseMarkdown(NSString *source,NSAttributedStringMarkdownParsingOptions *options,NSURL *baseURL,NSError **error) {
    NSAutoreleasePool *pool=[[NSAutoreleasePool alloc] init];
    MDParser *parser=[[[MDParser alloc] init] autorelease];
    NSMutableAttributedString *out=[[[NSMutableAttributedString alloc] init] autorelease];
    NSAttributedString *result=nil;
    NSError *failure=nil;

    parser->options=[(options?options:[[[NSAttributedStringMarkdownParsingOptions alloc] init] autorelease]) copy];
    parser->baseURL=[baseURL retain];
    parser->references=[[NSMutableDictionary alloc] init];

    /* Line ends as line feeds; tabs as spaces. */
    NSMutableString *text=[NSMutableString stringWithString:source];
    [text replaceOccurrencesOfString:@"\r\n" withString:@"\n" options:0 range:NSMakeRange(0,[text length])];
    [text replaceOccurrencesOfString:@"\r" withString:@"\n" options:0 range:NSMakeRange(0,[text length])];
    [text replaceOccurrencesOfString:@"\0" withString:@"�" options:0 range:NSMakeRange(0,[text length])];

    if(parser->options.interpretedSyntax==NSAttributedStringMarkdownInterpretedSyntaxFull){
        MDBlock *document=makeBlock(MDDocument);
        NSMutableArray *lines=[NSMutableArray array];
        NSArray *raw=[text componentsSeparatedByString:@"\n"];
        NSInteger number=1;

        for(NSString *line in raw)
            [lines addObject:makeLine(expandTabs(line),number++,1)];
        if([lines count]>0 && [((MDLine *)[lines lastObject])->text length]==0)
            [lines removeLastObject];
        [parser parseLines:lines into:document];
        [parser render:document into:out parent:nil];
    }
    else {
        BOOL preserve=(parser->options.interpretedSyntax==NSAttributedStringMarkdownInterpretedSyntaxInlineOnlyPreservingWhitespace);

        appendInlines(out,parseInlines(parser,text,preserve),0,nil,nil,nil);
        if(!preserve)
            collapseWhitespace(out);
    }

    if(parser->failed && parser->options.failurePolicy==NSAttributedStringMarkdownParsingFailureReturnError){
        failure=[[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError
            userInfo:[NSDictionary dictionaryWithObject:parser->failure forKey:NSDebugDescriptionErrorKey]] retain];
    }
    else {
        if([parser->options.languageCode length]>0 && [out length]>0)
            [out addAttribute:NSLanguageIdentifierAttributeName value:parser->options.languageCode range:NSMakeRange(0,[out length])];
        result=[out copy];
    }
    [pool release];
    if(error!=NULL)
        *error=[failure autorelease];
    else
        [failure release];
    return [result autorelease];
}

@implementation NSAttributedString (NSAttributedStringCreateFromMarkdown)

-(instancetype)initWithMarkdownString:(NSString *)markdownString options:(NSAttributedStringMarkdownParsingOptions *)options
                              baseURL:(NSURL *)baseURL error:(NSError **)error {
    NSAttributedString *parsed;

    if(![markdownString isKindOfClass:[NSString class]]){
        if(error!=NULL)
            *error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadUnknownError userInfo:nil];
        [self release];
        return nil;
    }
    parsed=parseMarkdown(markdownString,options,baseURL,error);
    if(parsed==nil){
        [self release];
        return nil;
    }
    return [self initWithAttributedString:parsed];
}

-(instancetype)initWithMarkdown:(NSData *)markdown options:(NSAttributedStringMarkdownParsingOptions *)options
                        baseURL:(NSURL *)baseURL error:(NSError **)error {
    NSString *string=(markdown!=nil)?[[[NSString alloc] initWithData:markdown encoding:NSUTF8StringEncoding] autorelease]:nil;

    if(string==nil){
        if(error!=NULL)
            *error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadInapplicableStringEncodingError userInfo:nil];
        [self release];
        return nil;
    }
    return [self initWithMarkdownString:string options:options baseURL:baseURL error:error];
}

-(instancetype)initWithContentsOfMarkdownFileAtURL:(NSURL *)markdownFile options:(NSAttributedStringMarkdownParsingOptions *)options
                                           baseURL:(NSURL *)baseURL error:(NSError **)error {
    NSData *data=(markdownFile!=nil)?[NSData dataWithContentsOfURL:markdownFile options:0 error:error]:nil;

    if(data==nil){
        if(error!=NULL && markdownFile==nil)
            *error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadInvalidFileNameError userInfo:nil];
        [self release];
        return nil;
    }
    return [self initWithMarkdown:data options:options baseURL:baseURL?baseURL:markdownFile error:error];
}

@end
