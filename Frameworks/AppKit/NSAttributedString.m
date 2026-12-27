/* Copyright (c) 2006-2009 Christopher J. W. Lloyd <cjwl@objc.net>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSAttributedString.h>
#import "NSHTMLReader.h"
#import <AppKit/NSFont.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSTextTableBlock.h>
#import <AppKit/NSTextTable.h>
#import <AppKit/NSStringDrawer.h>
#import <AppKit/NSTextAttachment.h>
#import <AppKit/NSRichTextReader.h>
#import <AppKit/NSRichTextWriter.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSFontManager.h>
#import <AppKit/NSFileWrapper.h>
#include <math.h>
#import <CoreFoundation/CFString.h>

NSString * const NSFontAttributeName=@"NSFontAttributeName"; 
NSString * const NSMarkedClauseSegmentAttributeName=@"NSMarkedClauseSegmentAttributeName";
NSString * const NSTextInputReplacementRangeAttributeName=@"NSTextInputReplacementRangeAttributeName";
NSString * const NSVerticalGlyphFormAttributeName=@"NSVerticalGlyphFormAttributeName";
NSString * const NSParagraphStyleAttributeName=@"NSParagraphStyleAttributeName";
NSString * const NSForegroundColorAttributeName=@"NSForegroundColorAttributeName";
NSString * const NSBackgroundColorAttributeName=@"NSBackgroundColorAttributeName";
NSString * const NSUnderlineStyleAttributeName=@"NSUnderlineStyleAttributeName";
NSString * const NSUnderlineColorAttributeName=@"NSUnderlineColorAttributeName";
NSString * const NSAttachmentAttributeName=@"NSAttachmentAttributeName";
NSString * const NSGlyphInfoAttributeName=@"NSGlyphInfo";
NSString * const NSKernAttributeName=@"NSKernAttributeName";
NSString * const NSLigatureAttributeName=@"NSLigatureAttributeName";
NSString * const NSStrikethroughStyleAttributeName=@"NSStrikethroughStyleAttributeName";
NSString * const NSStrikethroughColorAttributeName=@"NSStrikethroughColorAttributeName";
NSString * const NSObliquenessAttributeName=@"NSObliquenessAttributeName";
NSString * const NSStrokeWidthAttributeName=@"NSStrokeWidthAttributeName";
NSString * const NSStrokeColorAttributeName=@"NSStrokeColorAttributeName";
NSString * const NSBaselineOffsetAttributeName=@"NSBaselineOffsetAttributeName";
NSString * const NSSuperscriptAttributeName=@"NSSuperscriptAttributeName";
NSString * const NSLinkAttributeName=@"NSLinkAttributeName";
NSString * const NSShadowAttributeName=@"NSShadowAttributeName";
NSString * const NSExpansionAttributeName=@"NSExpansionAttributeName";
NSString * const NSCursorAttributeName=@"NSCursorAttributeName";
NSString * const NSToolTipAttributeName=@"NSToolTipAttributeName";
/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause).
   MINKAR-INTERFACE-UNSOURCED: the string; the documentation gives the
   name, not the string. It holds its own name. See Docs/Licensing.md. */
NSString * const NSWritingDirectionAttributeName=@"NSWritingDirectionAttributeName";
NSString * const NSBackgroundColorDocumentAttribute=@"BackgroundColor";
NSString * const NSTitleDocumentAttribute=@"NSTitleDocumentAttribute";
NSString * const NSAuthorDocumentAttribute=@"NSAuthorDocumentAttribute";
NSString * const NSCreationTimeDocumentAttribute=@"NSCreationTimeDocumentAttribute";
NSString * const NSDefaultAttributesDocumentAttribute=@"DefaultAttributes";
NSString * const NSPaperSizeDocumentAttribute=@"PaperSize";
NSString * const NSLeftMarginDocumentAttribute=@"LeftMargin";
NSString * const NSRightMarginDocumentAttribute=@"RightMargin";
NSString * const NSTopMarginDocumentAttribute=@"TopMargin";
NSString * const NSBottomMarginDocumentAttribute=@"BottomMargin";
NSString * const NSViewSizeDocumentAttribute=@"ViewSize";
NSString * const NSViewZoomDocumentAttribute=@"ViewZoom";
NSString * const NSViewModeDocumentAttribute=@"ViewMode";
NSString * const NSReadOnlyDocumentAttribute=@"ReadOnly";
NSString * const NSDefaultTabIntervalDocumentAttribute=@"DefaultTabInterval";
NSString * const NSCompanyDocumentAttribute=@"NSCompanyDocumentAttribute";
NSString * const NSCopyrightDocumentAttribute=@"NSCopyrightDocumentAttribute";
NSString * const NSSubjectDocumentAttribute=@"NSSubjectDocumentAttribute";
NSString * const NSKeywordsDocumentAttribute=@"NSKeywordsDocumentAttribute";
NSString * const NSCommentDocumentAttribute=@"NSCommentDocumentAttribute";
NSString * const NSEditorDocumentAttribute=@"NSEditorDocumentAttribute";
NSString * const NSModificationTimeDocumentAttribute=@"NSModificationTimeDocumentAttribute";
NSString * const NSManagerDocumentAttribute=@"NSManagerDocumentAttribute";
NSString * const NSCategoryDocumentAttribute=@"NSCategoryDocumentAttribute";
NSString * const NSExcludedElementsDocumentAttribute=@"ExcludedElements";
NSString * const NSPrefixSpacesDocumentAttribute=@"PrefixSpaces";
NSString * const NSDocumentTypeDocumentAttribute=@"DocumentType";
NSString * const NSHTMLTextDocumentType=@"NSHTML";
NSString * const NSPlainTextDocumentType=@"NSPlainText";
NSString * const NSRTFTextDocumentType=@"NSRTF";
NSString * const NSRTFDTextDocumentType=@"NSRTFD";
NSString * const NSMacSimpleTextDocumentType=@"NSMacSimpleText";
NSString * const NSDocFormatTextDocumentType=@"NSDocFormat";
NSString * const NSWordMLTextDocumentType=@"NSWordML";
NSString * const NSWebArchiveTextDocumentType=@"NSWebArchive";
NSString * const NSOfficeOpenXMLTextDocumentType=@"NSOfficeOpenXML";
NSString * const NSOpenDocumentTextDocumentType=@"NSOpenDocument";
NSString * const NSBaseURLDocumentOption=@"BaseURL";
// The reference's values.
NSString * const NSCharacterEncodingDocumentAttribute=@"CharacterEncoding";
NSString * const NSCharacterEncodingDocumentOption=@"CharacterEncoding";
NSString * const NSDefaultAttributesDocumentOption=@"DefaultAttributes";
NSString * const NSDocumentTypeDocumentOption=@"DocumentType";
NSString * const NSTextEncodingNameDocumentOption=@"TextEncodingName";
NSString * const NSTextEncodingNameDocumentAttribute=@"TextEncodingName";
NSString * const NSTextSizeMultiplierDocumentOption=@"TextSizeMultiplier";
NSString * const NSTimeoutDocumentOption=@"Timeout";
NSString * const NSFileTypeDocumentOption=@"UTI";
NSString * const NSFileTypeDocumentAttribute=@"UTI";
NSString * const NSSpellingStateAttributeName=@"NSSpellingStateAttributeName"; // temporary attribute

@implementation NSAttributedString(NSAttributedString_AppKit)

#pragma mark -
#pragma mark Creating an NSAttributedString

+(NSAttributedString *)attributedStringWithAttachment:(NSTextAttachment *)attachment {
   unichar       unicode=NSAttachmentCharacter;
   NSString     *string=[NSString stringWithCharacters:&unicode length:1];
   NSDictionary *attributes=[NSDictionary dictionaryWithObject:attachment forKey:NSAttachmentAttributeName];
   
   return [[[self alloc] initWithString:string attributes:attributes] autorelease];
}

/* The office documents and web archives (NSAttributedStringDocuments.m). */
extern NSAttributedString *_NSAttributedStringFromOpenDocument(NSData *data,NSError **error);
extern NSAttributedString *_NSAttributedStringFromOfficeOpenXML(NSData *data,NSError **error);
extern NSData *_NSOpenDocumentFromAttributedString(NSAttributedString *string,NSRange range);
extern NSData *_NSOfficeOpenXMLFromAttributedString(NSAttributedString *string,NSRange range);
extern BOOL _NSDataIsWebArchive(NSData *data);
extern NSData *_NSWebArchiveMainResource(NSData *data,BOOL *isPlainText,NSError **error);
extern NSData *_NSWebArchiveFromHTML(NSData *html);
extern NSString *_NSOfficeTypeOfZip(NSData *data,NSString *openDocument,NSString *officeOpenXML);

/* A document's text in one of the types read here: RTF, HTML, plain
   text, OpenDocument text, Office Open XML and web archives, as the
   options name it or as its data starts. RTFD and the binary Word format
   are not read yet. */
static NSString *documentTypeOfData(NSData *data) {
   const char *bytes=[data bytes];
   NSUInteger  length=[data length],i=0;
   NSString   *office=_NSOfficeTypeOfZip(data,NSOpenDocumentTextDocumentType,NSOfficeOpenXMLTextDocumentType);

   if(office!=nil)
    return office;
   if(_NSDataIsWebArchive(data))
    return NSWebArchiveTextDocumentType;
   if(length>=5 && memcmp(bytes,"{\\rtf",5)==0)
    return NSRTFTextDocumentType;
   while(i<length && (bytes[i]==' ' || bytes[i]=='\t' || bytes[i]=='\n' || bytes[i]=='\r'))
    i++;
   if(i+1<length && bytes[i]=='<' && (bytes[i+1]=='!' || bytes[i+1]=='h' || bytes[i+1]=='H'))
    return NSHTMLTextDocumentType;
   return NSPlainTextDocumentType;
}

static NSError *readError(NSInteger code) {
   return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:nil];
}

-initWithData:(NSData *)data options:(NSDictionary *)options documentAttributes:(NSDictionary **)attributes error:(NSError **)error {
   NSString           *type=[options objectForKey:NSDocumentTypeDocumentOption];
   NSAttributedString *string=nil;
   NSMutableDictionary *document=[NSMutableDictionary dictionary];

   if(data==nil){
    if(error!=NULL)
     *error=readError(NSFileReadUnknownError);
    [self release];
    return nil;
   }
   if(type==nil)
    type=documentTypeOfData(data);

   if([type isEqualToString:NSWebArchiveTextDocumentType]){
    BOOL    plain=NO;
    NSData *main=_NSWebArchiveMainResource(data,&plain,error);

    if(main==nil){
     [self release];
     return nil;
    }
    string=plain?[[[NSAttributedString alloc] initWithString:[[[NSString alloc] initWithData:main encoding:NSUTF8StringEncoding] autorelease]
                     attributes:[options objectForKey:NSDefaultAttributesDocumentOption]] autorelease]
                :[NSHTMLReader attributedStringWithHTML:main baseURL:[options objectForKey:NSBaseURLDocumentOption] documentAttributes:NULL];
   }
   else if([type isEqualToString:NSOpenDocumentTextDocumentType] || [type isEqualToString:NSOfficeOpenXMLTextDocumentType]){
    NSError *failure=nil;

    string=[type isEqualToString:NSOpenDocumentTextDocumentType]?_NSAttributedStringFromOpenDocument(data,&failure)
                                                                 :_NSAttributedStringFromOfficeOpenXML(data,&failure);
    if(string==nil){
     if(error!=NULL)
      *error=failure;
     [self release];
     return nil;
    }
   }
   else if([type isEqualToString:NSRTFTextDocumentType])
    string=[NSRichTextReader attributedStringWithData:data];
   else if([type isEqualToString:NSHTMLTextDocumentType])
    string=[NSHTMLReader attributedStringWithHTML:data baseURL:[options objectForKey:NSBaseURLDocumentOption] documentAttributes:NULL];
   else if([type isEqualToString:NSPlainTextDocumentType]){
    NSNumber        *given=[options objectForKey:NSCharacterEncodingDocumentOption];
    NSStringEncoding encoding=[given unsignedIntegerValue];
    NSString        *text=nil;

    if(given!=nil)
     text=[[[NSString alloc] initWithData:data encoding:encoding] autorelease];
    else {
     encoding=[NSString stringEncodingForData:data encodingOptions:nil convertedString:&text usedLossyConversion:NULL];
     if(text==nil){
      encoding=NSUTF8StringEncoding;
      text=[[[NSString alloc] initWithData:data encoding:encoding] autorelease];
     }
    }
    if(text!=nil){
     NSDictionary *defaults=[options objectForKey:NSDefaultAttributesDocumentOption];

     string=[[[NSAttributedString alloc] initWithString:text attributes:defaults] autorelease];
     [document setObject:[NSNumber numberWithUnsignedInteger:encoding] forKey:NSCharacterEncodingDocumentAttribute];
    }
   }

   if(string==nil){
    if(error!=NULL)
     *error=readError(NSFileReadCorruptFileError);
    [self release];
    return nil;
   }
   [document setObject:type forKey:NSDocumentTypeDocumentAttribute];
   if(attributes!=NULL)
    *attributes=document;
   return [self initWithAttributedString:string];
}

-initWithDocFormat:(NSData *)werd documentAttributes:(NSDictionary **)attributes {
   NSUnimplementedMethod();
   return nil;
}

/* HTML: NSHTMLReader.m reads the part help books and credits use. */
-initWithHTML:(NSData *)html baseURL:(NSURL *)url documentAttributes:(NSDictionary **)attributes {
   NSAttributedString *string=[NSHTMLReader attributedStringWithHTML:html baseURL:url documentAttributes:attributes];

   if(string==nil){
    [self release];
    return nil;
   }
   return [self initWithAttributedString:string];
}

-initWithHTML:(NSData *)html documentAttributes:(NSDictionary **)attributes {
   return [self initWithHTML:html baseURL:nil documentAttributes:attributes];
}

-initWithHTML:(NSData *)html options:(NSDictionary *)options documentAttributes:(NSDictionary **)attributes {
   return [self initWithHTML:html baseURL:[options objectForKey:NSBaseURLDocumentOption] documentAttributes:attributes];
}

-initWithPath:(NSString *)path documentAttributes:(NSDictionary **)attributes {
   NSAttributedString *string=[NSRichTextReader attributedStringWithContentsOfFile:path];
   if(string==nil){
    [self release];
    return nil;
   }
   return [self initWithAttributedString:string];
}

-initWithRTF:(NSData *)rtf documentAttributes:(NSDictionary **)attributes {
    NSAttributedString *string=[NSRichTextReader attributedStringWithData:rtf];
    if(string==nil){
        [self release];
        return nil;
    }
    return [self initWithAttributedString:string];
}

-initWithRTFD:(NSData *)rtfd documentAttributes:(NSDictionary **)attributes {
   NSUnimplementedMethod();
   return nil;
}

-initWithRTFDFileWrapper:(NSFileWrapper *)wrapper documentAttributes:(NSDictionary **)attributes {
   NSUnimplementedMethod();
   return nil;
}

-initWithURL:(NSURL *)url documentAttributes:(NSDictionary **)attributes {
   return [self initWithURL:url options:[NSDictionary dictionary] documentAttributes:attributes error:NULL];
}

/* A file's document: its type from the options, else from its extension,
   else from its contents. */
-initWithURL:(NSURL *)url options:(NSDictionary *)options documentAttributes:(NSDictionary **)attributes error:(NSError **)error {
   NSString *extension=[[url pathExtension] lowercaseString];
   NSData   *data;

   if(![url isFileURL]){
    if(error!=NULL)
     *error=readError(NSFileReadUnsupportedSchemeError);
    [self release];
    return nil;
   }
   data=[NSData dataWithContentsOfURL:url options:0 error:error];
   if(data==nil){
    [self release];
    return nil;
   }
   if([options objectForKey:NSDocumentTypeDocumentOption]==nil){
    NSString *type=nil;

    if([extension isEqualToString:@"rtf"])
     type=NSRTFTextDocumentType;
    else if([extension isEqualToString:@"html"] || [extension isEqualToString:@"htm"])
     type=NSHTMLTextDocumentType;
    else if([extension isEqualToString:@"txt"] || [extension isEqualToString:@"text"])
     type=NSPlainTextDocumentType;
    else if([extension isEqualToString:@"odt"])
     type=NSOpenDocumentTextDocumentType;
    else if([extension isEqualToString:@"docx"])
     type=NSOfficeOpenXMLTextDocumentType;
    else if([extension isEqualToString:@"webarchive"])
     type=NSWebArchiveTextDocumentType;
    if(type!=nil){
     NSMutableDictionary *withType=[NSMutableDictionary dictionaryWithDictionary:options];

     [withType setObject:type forKey:NSDocumentTypeDocumentOption];
     options=withType;
    }
   }
   if([options objectForKey:NSBaseURLDocumentOption]==nil){
    NSMutableDictionary *withBase=[NSMutableDictionary dictionaryWithDictionary:options];

    [withBase setObject:url forKey:NSBaseURLDocumentOption];
    options=withBase;
   }
   return [self initWithData:data options:options documentAttributes:attributes error:error];
}

#pragma mark -
#pragma mark Retrieving Font Attribute Information

/* Minkar: over the whole string (containsAttachmentsInRange:). */
-(BOOL)containsAttachments {
	return [self containsAttachmentsInRange:NSMakeRange(0,[self length])];
}

/* Each run of the attachment attribute in range, until one has a value;
   a range past the end raises NSRangeException, as reading the
   attributes there does. */
-(BOOL)containsAttachmentsInRange:(NSRange)range {
	NSUInteger location=range.location,end;

	if(range.location>[self length] || range.length>[self length]-range.location)
		[NSException raise:NSRangeException format:@"-[%@ %s]: range %@ beyond the length %lu",[self class],sel_getName(_cmd),NSStringFromRange(range),(unsigned long)[self length]];
	end=NSMaxRange(range);
	while(location<end){
		NSRange run;

		if([self attribute:NSAttachmentAttributeName atIndex:location effectiveRange:&run]!=nil)
			return YES;
		location=MAX(location+1,NSMaxRange(run));
	}
	return NO;
}

-(NSDictionary *)fontAttributesInRange:(NSRange)range {
	NSUnimplementedMethod();
	return nil;
}

-(NSDictionary *)rulerAttributesInRange:(NSRange)range {
	NSUnimplementedMethod();
	return nil;
}

#pragma mark -
#pragma mark Calculating Linguistic Units

-(NSRange)doubleClickAtIndex:(NSUInteger)location {
	NSRange   result=NSMakeRange(location,0);
	NSString *string=[self string];
	unsigned  length=[string length];
	unichar   character=[string characterAtIndex:location];
	NSCharacterSet *set;
	BOOL      expand=NO;
	
	set=[NSCharacterSet alphanumericCharacterSet];
	if([set characterIsMember:character])
		expand=YES;
	else {
		set=[NSCharacterSet whitespaceCharacterSet];
		if([set characterIsMember:character])
			expand=YES;
	}
	
	if(expand){
		for(;result.location!=0;result.location--,result.length++) {
			if(![set characterIsMember:[string characterAtIndex:result.location-1]])
				break;
		}
		
		for(;NSMaxRange(result)<length;result.length++){
			if(![set characterIsMember:[string characterAtIndex:NSMaxRange(result)]])
				break;
		}
	}
	else if(location<length)
		result.length=1;
	
	return result;
}

-(NSUInteger)lineBreakBeforeIndex:(NSUInteger)index withinRange:(NSRange)range {
	NSUnimplementedMethod();
	return 0;
}

-(NSUInteger)lineBreakByHyphenatingBeforeIndex:(NSUInteger)index withinRange:(NSRange)range {
	NSUnimplementedMethod();
	return 0;
}

/* as usual, the documentation says one thing and the system behaves differently, this is the way i think it should work... (dwy 5/11/2003) */
-(NSUInteger)nextWordFromIndex:(NSUInteger)location forward:(BOOL)forward {
    NSCharacterSet *alpha = [NSCharacterSet alphanumericCharacterSet];
    NSString *string = [self string];
    int i = location, length = [self length];
    enum {
        STATE_INIT,	// skipping all whitespace
        STATE_ALNUM,	// body of word
        STATE_SPACE	// word delimiter
    } state = STATE_ALNUM;
	
    if (location == 0 && forward == NO) {
		//        NSLog(@"sanity check: location == 0 && forward == NO");
        return location;
    }
    if (location >= [self length]) {
		//        NSLog(@"sanity check: location >= [self length] && forward == YES");
        if (forward == YES)
            return [self length];
        else
            location = [self length]-1;
    }
	
    if (forward) {
        if (![alpha characterIsMember:[string characterAtIndex:location]])
            state = STATE_INIT;
        
        for (; i < length; ++i) {
            unichar ch = [string characterAtIndex:i];
            switch (state) {
                case STATE_INIT:
                    if (![alpha characterIsMember:ch])
                        state = STATE_ALNUM;
                    break;
                case STATE_ALNUM:
                    if ([alpha characterIsMember:ch])
                        state = STATE_SPACE;
                    break;
                case STATE_SPACE:
                    if (![alpha characterIsMember:ch])
                        return i;
            }
        }
		
        return length;
    }
    else {
        i--;
        if (![alpha characterIsMember:[string characterAtIndex:location]])
            state = STATE_INIT;
		
        for (; i >= 0; i--) {
            unichar ch = [string characterAtIndex:i];
            switch (state) {
                case STATE_INIT:
                    if (![alpha characterIsMember:ch])
                        state = STATE_ALNUM;
                    break;
                case STATE_ALNUM:
                    if ([alpha characterIsMember:ch])
                        state = STATE_SPACE;
                    break;
                case STATE_SPACE:
                    if (![alpha characterIsMember:ch])
                        return i+1;
            }
        }
		
        return 0;
    }
	
    return NSNotFound;
}

#pragma mark -
#pragma mark Calculating Ranges

-(NSInteger)itemNumberInTextList:(NSTextList *)list atIndex:(NSUInteger)index {
   NSUnimplementedMethod();
   return 0;
}

/* Minkar: whether the paragraph at index is in the block (or, with a
   table, in one of its cells). */
static BOOL paragraphIsInBlock(NSAttributedString *self,NSUInteger index,id block,BOOL table) {
   NSParagraphStyle *style=[self attribute:NSParagraphStyleAttributeName atIndex:index effectiveRange:NULL];

   for(NSTextBlock *each in [style textBlocks]){
    if(each==block)
     return YES;
    if(table && [each isKindOfClass:[NSTextTableBlock class]] && [(NSTextTableBlock *)each table]==block)
     return YES;
   }
   return NO;
}

/* The paragraphs around index that are all in the block: the range of
   the block (or the table) there, {NSNotFound, 0} when index is not in
   it. */
static NSRange rangeOfParagraphsInBlock(NSAttributedString *self,id block,NSUInteger index,BOOL table) {
   NSString  *string=[self string];
   NSUInteger length=[string length];
   NSRange    paragraph,result;

   if(block==nil || index>=length)
    return NSMakeRange(NSNotFound,0);
   paragraph=[string paragraphRangeForRange:NSMakeRange(index,0)];
   if(!paragraphIsInBlock(self,paragraph.location,block,table))
    return NSMakeRange(NSNotFound,0);
   result=paragraph;
   while(result.location>0){
    paragraph=[string paragraphRangeForRange:NSMakeRange(result.location-1,0)];
    if(paragraph.location>=result.location || !paragraphIsInBlock(self,paragraph.location,block,table))
     break;
    result=NSUnionRange(result,paragraph);
   }
   while(NSMaxRange(result)<length){
    paragraph=[string paragraphRangeForRange:NSMakeRange(NSMaxRange(result),0)];
    if(NSMaxRange(paragraph)<=NSMaxRange(result) || !paragraphIsInBlock(self,paragraph.location,block,table))
     break;
    result=NSUnionRange(result,paragraph);
   }
   return result;
}

-(NSRange)rangeOfTextBlock:(NSTextBlock *)block atIndex:(NSUInteger)index {
   return rangeOfParagraphsInBlock(self,block,index,NO);
}

-(NSRange)rangeOfTextList:(NSTextList *)list atIndex:(NSUInteger)index {
   NSUnimplementedMethod();
   return NSMakeRange(0,0);
}

-(NSRange)rangeOfTextTable:(NSTextTable *)table atIndex:(NSUInteger)index {
   return rangeOfParagraphsInBlock(self,table,index,YES);
}

#pragma mark -
#pragma mark Generating Data

/* Minkar: an RTFD package, as NSText's writeRTFDToFile:atomically: writes
   one and NSRichTextReader reads it: a directory with the text as TXT.rtf
   and, beside it, the file of each attachment that has one, under the name
   the text gives it (NSRichTextWriter). */
-(NSFileWrapper *)RTFDFileWrapperFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes {
   NSMutableDictionary *wrappers=[NSMutableDictionary dictionary];
   NSData              *text;
   NSFileWrapper       *result;

   if(NSMaxRange(range)>[self length])
    return nil;
   text=[NSRichTextWriter RTFDTextWithAttributedString:self range:range fileWrappers:wrappers];
   if(text==nil)
    return nil;
   result=[[[NSFileWrapper alloc] initDirectoryWithFileWrappers:[NSDictionary dictionary]] autorelease];
   for(NSString *name in wrappers){
    NSFileWrapper *wrapper=[wrappers objectForKey:name];

    if([wrapper isRegularFile])
     wrapper=[[[NSFileWrapper alloc] initRegularFileWithContents:[wrapper regularFileContents]] autorelease];
    [wrapper setPreferredFilename:name];
    [result addFileWrapper:wrapper];
   }
   NSFileWrapper *rtf=[[[NSFileWrapper alloc] initRegularFileWithContents:text] autorelease];

   [rtf setPreferredFilename:@"TXT.rtf"];
   [result addFileWrapper:rtf];
   return result;
}

-(NSData *)RTFDFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes {
    return [NSRichTextWriter dataWithAttributedString: self range:range];
}

-(NSData *)RTFFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes {
    return [NSRichTextWriter dataWithAttributedString: self range:range];
}


static NSError *writeError(NSInteger code) {
   return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:nil];
}

static void appendEscapedHTML(NSMutableString *html,NSString *text) {
   NSUInteger i,length=[text length];

   for(i=0;i<length;i++){
    unichar c=[text characterAtIndex:i];

    switch(c){
     case '&': [html appendString:@"&amp;"]; break;
     case '<': [html appendString:@"&lt;"]; break;
     case '>': [html appendString:@"&gt;"]; break;
     case '"': [html appendString:@"&quot;"]; break;
     case '\n': case 0x2029: [html appendString:@"</p>\n<p>"]; break;
     case 0x2028: [html appendString:@"<br>"]; break;
     case NSAttachmentCharacter: break;
     default: CFStringAppendCharacters((CFMutableStringRef)html,&c,1); break;
    }
   }
}

static NSString *cssColor(NSColor *color) {
   color=[color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
   if(color==nil)
    return nil;
   return [NSString stringWithFormat:@"#%02x%02x%02x",(int)lround([color redComponent]*255),(int)lround([color greenComponent]*255),(int)lround([color blueComponent]*255)];
}

/* HTML: one paragraph element per paragraph, its alignment in its style
   when it is not the natural one; each run in a span whose style gives its
   font (family, size, bold and italic), its colors and its underline and
   strike-through, inside a link element when it is a link. That is what
   NSHTMLReader reads back. */
static NSString *cssAlignment(NSParagraphStyle *style) {
   switch([style alignment]){
    case NSTextAlignmentLeft: return @"left";
    case NSTextAlignmentRight: return @"right";
    case NSTextAlignmentCenter: return @"center";
    case NSTextAlignmentJustified: return @"justify";
    default: return nil;
   }
}

static NSData *HTMLData(NSAttributedString *self,NSRange range) {
   NSMutableString *html=[NSMutableString stringWithString:@"<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"UTF-8\">\n</head>\n<body>\n"];
   NSString        *string=[self string];
   NSUInteger       paragraphStart=range.location;

   while(paragraphStart<NSMaxRange(range) || paragraphStart==range.location){
    NSUInteger end,contentsEnd;
    NSString  *align=nil;

    [string getParagraphStart:NULL end:&end contentsEnd:&contentsEnd forRange:NSMakeRange(paragraphStart,0)];
    end=MIN(end,NSMaxRange(range));
    contentsEnd=MIN(contentsEnd,end);
    if(paragraphStart<[self length])
     align=cssAlignment([self attribute:NSParagraphStyleAttributeName atIndex:paragraphStart effectiveRange:NULL]);
    if(align!=nil)
     [html appendFormat:@"<p style=\"text-align:%@\">",align];
    else
     [html appendString:@"<p>"];

    NSUInteger location=paragraphStart;

    while(location<contentsEnd){
     NSRange          run;
     NSDictionary    *attributes=[self attributesAtIndex:location longestEffectiveRange:&run inRange:NSMakeRange(location,contentsEnd-location)];
     NSFont          *font=[attributes objectForKey:NSFontAttributeName];
     NSMutableString *style=[NSMutableString string];
     NSString        *color=cssColor([attributes objectForKey:NSForegroundColorAttributeName]);
     NSString        *background=cssColor([attributes objectForKey:NSBackgroundColorAttributeName]);
     id               link=[attributes objectForKey:NSLinkAttributeName];
     NSString        *href=[link isKindOfClass:[NSURL class]]?[link absoluteString]:([link isKindOfClass:[NSString class]]?link:nil);

     if(font!=nil){
      NSFontTraitMask traits=[[NSFontManager sharedFontManager] traitsOfFont:font];

      [style appendFormat:@"font-family:'%@';font-size:%gpt;",[font familyName],(double)[font pointSize]];
      if(traits&NSBoldFontMask)
       [style appendString:@"font-weight:bold;"];
      if(traits&NSItalicFontMask)
       [style appendString:@"font-style:italic;"];
     }
     if(color!=nil)
      [style appendFormat:@"color:%@;",color];
     if(background!=nil)
      [style appendFormat:@"background-color:%@;",background];
     if([[attributes objectForKey:NSUnderlineStyleAttributeName] integerValue]!=0)
      [style appendString:@"text-decoration:underline;"];
     else if([[attributes objectForKey:NSStrikethroughStyleAttributeName] integerValue]!=0)
      [style appendString:@"text-decoration:line-through;"];
     if(href!=nil){
      [html appendString:@"<a href=\""];
      appendEscapedHTML(html,href);
      [html appendString:@"\">"];
     }
     if([style length]>0)
      [html appendFormat:@"<span style=\"%@\">",style];
     appendEscapedHTML(html,[string substringWithRange:run]);
     if([style length]>0)
      [html appendString:@"</span>"];
     if(href!=nil)
      [html appendString:@"</a>"];
     location=NSMaxRange(run);
    }
    [html appendString:@"</p>\n"];
    if(end<=paragraphStart)
     break;
    paragraphStart=end;
   }
   [html appendString:@"</body>\n</html>\n"];
   return [html dataUsingEncoding:NSUTF8StringEncoding];
}

/* Minkar: the document types written here, as the documentation of
   dataFromRange:documentAttributes:error: asks for them by the attributes'
   NSDocumentTypeDocumentAttribute: plain text (in the attributes' character
   encoding, UTF-8 when they give none), RTF, RTFD (as RTFDFromRange:
   gives it, the text without its attachments' files: a whole package is
   RTFDFileWrapperFromRange:'s), HTML, web archives (the HTML as the main
   resource), OpenDocument text and Office Open XML. The other types (the
   binary Word format, WordML, SimpleText) are not written yet: a noisy
   stub, and nil with an error. */
-(NSData *)dataFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes error:(NSError **)error {
   NSString *type=[attributes objectForKey:NSDocumentTypeDocumentAttribute];
   NSData   *result=nil;
   NSInteger code=NSFileWriteUnknownError;

   if(NSMaxRange(range)>[self length])
    [NSException raise:NSRangeException format:@"-[%@ %s]: range %@ beyond the length %lu",[self class],sel_getName(_cmd),NSStringFromRange(range),(unsigned long)[self length]];
   if([type isEqualToString:NSPlainTextDocumentType]){
    NSNumber        *given=[attributes objectForKey:NSCharacterEncodingDocumentAttribute];
    NSStringEncoding encoding=(given!=nil)?[given unsignedIntegerValue]:NSUTF8StringEncoding;

    result=[[[self string] substringWithRange:range] dataUsingEncoding:encoding allowLossyConversion:NO];
    if(result==nil)
     code=NSFileWriteInapplicableStringEncodingError;
   }
   else if([type isEqualToString:NSRTFTextDocumentType])
    result=[self RTFFromRange:range documentAttributes:attributes];
   else if([type isEqualToString:NSRTFDTextDocumentType])
    result=[self RTFDFromRange:range documentAttributes:attributes];
   else if([type isEqualToString:NSHTMLTextDocumentType])
    result=HTMLData(self,range);
   else if([type isEqualToString:NSWebArchiveTextDocumentType])
    result=_NSWebArchiveFromHTML(HTMLData(self,range));
   else if([type isEqualToString:NSOpenDocumentTextDocumentType])
    result=_NSOpenDocumentFromAttributedString(self,range);
   else if([type isEqualToString:NSOfficeOpenXMLTextDocumentType])
    result=_NSOfficeOpenXMLFromAttributedString(self,range);
   else if(type!=nil)
    NSUnimplementedMethod();

   if(result==nil && error!=NULL)
    *error=writeError(code);
   return result;
}

-(NSData *)docFormatFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes {
   NSUnimplementedMethod();
   return 0;
}

/* Minkar: RTFD as a package; every other type as one file of
   dataFromRange:documentAttributes:error:'s data. */
-(NSFileWrapper *)fileWrapperFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes error:(NSError **)error {
   NSData *data;

   if([[attributes objectForKey:NSDocumentTypeDocumentAttribute] isEqualToString:NSRTFDTextDocumentType]){
    NSFileWrapper *result=[self RTFDFileWrapperFromRange:range documentAttributes:attributes];

    if(result==nil && error!=NULL)
     *error=writeError(NSFileWriteUnknownError);
    return result;
   }
   data=[self dataFromRange:range documentAttributes:attributes error:error];
   return (data!=nil)?[[[NSFileWrapper alloc] initRegularFileWithContents:data] autorelease]:nil;
}

#pragma mark -
#pragma mark Drawing the string

- (void)drawAtPoint:(NSPoint)point
{
	NSStringDrawer* drawer = [NSStringDrawer sharedStringDrawer];
	[drawer drawAttributedString: self atPoint: point inSize: NSZeroSize];
}

- (void)drawInRect:(NSRect)rect
{
	NSStringDrawer* drawer = [NSStringDrawer sharedStringDrawer];
	[drawer drawAttributedString: self inRect: rect];
}

- (void)drawWithRect:(NSRect)rect options:(NSStringDrawingOptions)options
{
	NSStringDrawer* drawer = [NSStringDrawer sharedStringDrawer];
	[drawer drawAttributedString: self inRect: rect];
}

- (NSSize)size
{
	NSStringDrawer* drawer = [NSStringDrawer sharedStringDrawer];
	NSSize size = [drawer sizeOfAttributedString: self inSize:NSZeroSize];
	return size;
}

#pragma mark -
#pragma mark Getting the Bounding Rectangle of Rendered Strings

/* With NSStringDrawingUsesLineFragmentOrigin, the text laid out in lines
   of size's width (0: no limit), from the first line's top left;
   without it, on one line, from the baseline's start: below the baseline
   is negative. */
-(NSRect)boundingRectWithSize:(NSSize)size options:(NSStringDrawingOptions)options {
	if([self length]==0)
		return NSZeroRect;
	if(options&NSStringDrawingUsesLineFragmentOrigin){
		NSSize limit=NSMakeSize((size.width>0)?size.width:NSStringDrawerLargeDimension,
		                        (size.height>0)?size.height:NSStringDrawerLargeDimension);
		NSSize used=[[NSStringDrawer sharedStringDrawer] sizeOfAttributedString:self inSize:limit];

		return NSMakeRect(0,0,used.width,used.height);
	}

	NSSize  line=[self size];
	NSFont *font=[self attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];

	if(font==nil)
		font=[NSFont fontWithName:@"Helvetica" size:12];
	if(font==nil)
		font=[NSFont systemFontOfSize:12];
	return NSMakeRect(0,[font descender],line.width,line.height);
}

#pragma mark -
#pragma mark Testing String Data Sources

+ (NSArray*)textTypes
{
	NSUnimplementedMethod();
	return nil;
}

+ (NSArray*)textUnfilteredTypes
{
	NSUnimplementedMethod();
	return nil;
}

#pragma mark -
#pragma mark Deprecated in 10.5

+(NSArray *)textFileTypes {
	NSUnimplementedMethod();
	return nil;
}

+(NSArray *)textPasteboardTypes {
	NSUnimplementedMethod();
	return nil;
}

+(NSArray *)textUnfilteredFileTypes {
	NSUnimplementedMethod();
	return nil;
}

+(NSArray *)textUnfilteredPasteboardTypes {
	NSUnimplementedMethod();
	return nil;
}


@end

#pragma mark -
#pragma mark Private

NSFont *NSFontAttributeInDictionary(NSDictionary *dictionary) {
   NSFont *font=[dictionary objectForKey:NSFontAttributeName];

   if(font==nil)
    font=[NSFont fontWithName:@"Inter-Regular" size:12.0];

   return font;
}

NSColor *NSForegroundColorAttributeInDictionary(NSDictionary *dictionary) {
   NSColor *color=[dictionary objectForKey:NSForegroundColorAttributeName];

   if(color==nil)
    color=[NSColor blackColor];

   return color;
}

NSParagraphStyle *NSParagraphStyleAttributeInDictionary(NSDictionary *dictionary) {
   NSParagraphStyle  *style=[dictionary objectForKey:NSParagraphStyleAttributeName];

   if(style==nil)
    style=[NSParagraphStyle defaultParagraphStyle];

   return style;
}

