/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/Foundation.h>
#import <AppKit/AppKitExport.h>
#import <AppKit/NSStringDrawing.h>

@class NSFont, NSColor, NSParagraphStyle, NSTextAttachment, NSFileWrapper, NSTextList, NSTextBlock, NSTextTable;

APPKIT_EXPORT NSAttributedStringKey const NSFontAttributeName NS_SWIFT_NAME(font);
APPKIT_EXPORT NSAttributedStringKey const NSParagraphStyleAttributeName NS_SWIFT_NAME(paragraphStyle);
APPKIT_EXPORT NSAttributedStringKey const NSForegroundColorAttributeName NS_SWIFT_NAME(foregroundColor);
APPKIT_EXPORT NSAttributedStringKey const NSBackgroundColorAttributeName NS_SWIFT_NAME(backgroundColor);
APPKIT_EXPORT NSAttributedStringKey const NSUnderlineStyleAttributeName NS_SWIFT_NAME(underlineStyle);
APPKIT_EXPORT NSAttributedStringKey const NSUnderlineColorAttributeName NS_SWIFT_NAME(underlineColor);
APPKIT_EXPORT NSAttributedStringKey const NSAttachmentAttributeName NS_SWIFT_NAME(attachment);
APPKIT_EXPORT NSAttributedStringKey const NSGlyphInfoAttributeName NS_SWIFT_NAME(glyphInfo);
APPKIT_EXPORT NSAttributedStringKey const NSKernAttributeName NS_SWIFT_NAME(kern);
APPKIT_EXPORT NSAttributedStringKey const NSLigatureAttributeName NS_SWIFT_NAME(ligature);
APPKIT_EXPORT NSAttributedStringKey const NSStrikethroughStyleAttributeName NS_SWIFT_NAME(strikethroughStyle);
APPKIT_EXPORT NSAttributedStringKey const NSStrikethroughColorAttributeName NS_SWIFT_NAME(strikethroughColor);
APPKIT_EXPORT NSAttributedStringKey const NSObliquenessAttributeName NS_SWIFT_NAME(obliqueness);
APPKIT_EXPORT NSAttributedStringKey const NSStrokeWidthAttributeName NS_SWIFT_NAME(strokeWidth);
APPKIT_EXPORT NSAttributedStringKey const NSStrokeColorAttributeName NS_SWIFT_NAME(strokeColor);
APPKIT_EXPORT NSAttributedStringKey const NSBaselineOffsetAttributeName NS_SWIFT_NAME(baselineOffset);
APPKIT_EXPORT NSAttributedStringKey const NSSuperscriptAttributeName NS_SWIFT_NAME(superscript);
APPKIT_EXPORT NSAttributedStringKey const NSLinkAttributeName NS_SWIFT_NAME(link);
APPKIT_EXPORT NSAttributedStringKey const NSShadowAttributeName NS_SWIFT_NAME(shadow);
APPKIT_EXPORT NSAttributedStringKey const NSExpansionAttributeName NS_SWIFT_NAME(expansion);
APPKIT_EXPORT NSAttributedStringKey const NSCursorAttributeName NS_SWIFT_NAME(cursor);
APPKIT_EXPORT NSAttributedStringKey const NSToolTipAttributeName NS_SWIFT_NAME(toolTip);
APPKIT_EXPORT NSAttributedStringKey const NSWritingDirectionAttributeName NS_SWIFT_NAME(writingDirection);
APPKIT_EXPORT NSString *const NSBackgroundColorDocumentAttribute;
APPKIT_EXPORT NSString *const NSTitleDocumentAttribute;
APPKIT_EXPORT NSString *const NSAuthorDocumentAttribute;
APPKIT_EXPORT NSString *const NSCreationTimeDocumentAttribute;
APPKIT_EXPORT NSString *const NSDefaultAttributesDocumentAttribute;
APPKIT_EXPORT NSString *const NSPaperSizeDocumentAttribute;
APPKIT_EXPORT NSString *const NSLeftMarginDocumentAttribute;
APPKIT_EXPORT NSString *const NSRightMarginDocumentAttribute;
APPKIT_EXPORT NSString *const NSTopMarginDocumentAttribute;
APPKIT_EXPORT NSString *const NSBottomMarginDocumentAttribute;
APPKIT_EXPORT NSString *const NSViewSizeDocumentAttribute;
APPKIT_EXPORT NSString *const NSViewZoomDocumentAttribute;
APPKIT_EXPORT NSString *const NSViewModeDocumentAttribute;
APPKIT_EXPORT NSString *const NSReadOnlyDocumentAttribute;
APPKIT_EXPORT NSString *const NSDefaultTabIntervalDocumentAttribute;
APPKIT_EXPORT NSString *const NSCompanyDocumentAttribute;
APPKIT_EXPORT NSString *const NSCopyrightDocumentAttribute;
APPKIT_EXPORT NSString *const NSSubjectDocumentAttribute;
APPKIT_EXPORT NSString *const NSKeywordsDocumentAttribute;
APPKIT_EXPORT NSString *const NSCommentDocumentAttribute;
APPKIT_EXPORT NSString *const NSEditorDocumentAttribute;
APPKIT_EXPORT NSString *const NSModificationTimeDocumentAttribute;
APPKIT_EXPORT NSString *const NSManagerDocumentAttribute;
APPKIT_EXPORT NSString *const NSCategoryDocumentAttribute;
APPKIT_EXPORT NSString *const NSExcludedElementsDocumentAttribute;
APPKIT_EXPORT NSString *const NSPrefixSpacesDocumentAttribute;
APPKIT_EXPORT NSString *const NSDocumentTypeDocumentAttribute;
APPKIT_EXPORT NSString *const NSHTMLTextDocumentType;
APPKIT_EXPORT NSString *const NSPlainTextDocumentType;
APPKIT_EXPORT NSString *const NSRTFTextDocumentType;
APPKIT_EXPORT NSString *const NSRTFDTextDocumentType;
APPKIT_EXPORT NSString *const NSMacSimpleTextDocumentType;
APPKIT_EXPORT NSString *const NSDocFormatTextDocumentType;
APPKIT_EXPORT NSString *const NSWordMLTextDocumentType;
APPKIT_EXPORT NSString *const NSWebArchiveTextDocumentType;
APPKIT_EXPORT NSString *const NSOfficeOpenXMLTextDocumentType;
APPKIT_EXPORT NSString *const NSOpenDocumentTextDocumentType;
APPKIT_EXPORT NSString *const NSBaseURLDocumentOption;
APPKIT_EXPORT NSString *const NSCharacterEncodingDocumentAttribute;
APPKIT_EXPORT NSString *const NSCharacterEncodingDocumentOption;
APPKIT_EXPORT NSString *const NSDefaultAttributesDocumentOption;
APPKIT_EXPORT NSString *const NSDocumentTypeDocumentOption;
APPKIT_EXPORT NSString *const NSTextEncodingNameDocumentOption;
APPKIT_EXPORT NSString *const NSTextEncodingNameDocumentAttribute;
APPKIT_EXPORT NSString *const NSTextSizeMultiplierDocumentOption;
APPKIT_EXPORT NSString *const NSTimeoutDocumentOption;
APPKIT_EXPORT NSString *const NSFileTypeDocumentOption;
APPKIT_EXPORT NSString *const NSFileTypeDocumentAttribute;

APPKIT_EXPORT NSAttributedStringKey const NSSpellingStateAttributeName NS_SWIFT_NAME(spellingState);
APPKIT_EXPORT NSAttributedStringKey const NSMarkedClauseSegmentAttributeName NS_SWIFT_NAME(markedClauseSegment);
APPKIT_EXPORT NSAttributedStringKey const NSTextInputReplacementRangeAttributeName NS_SWIFT_NAME(textInputReplacementRange);
APPKIT_EXPORT NSAttributedStringKey const NSVerticalGlyphFormAttributeName NS_SWIFT_NAME(verticalGlyphForm);

enum {
    NSSpellingStateSpellingFlag = 0x01,
    NSSpellingStateGrammarFlag = 0x02,
};

enum {
    NSUnderlineStyleNone,
    NSUnderlineStyleSingle,
    NSUnderlineStyleThick,
    NSUnderlineStyleDouble,
};

// Deprecated constants
enum {
    NSNoUnderlineStyle = NSUnderlineStyleNone,
    NSSingleUnderlineStyle = NSUnderlineStyleSingle,
};

enum {
    NSUnderlinePatternSolid = 0x000,
    NSUnderlinePatternDot = 0x100,
    NSUnderlinePatternDash = 0x200,
    NSUnderlinePatternDashDot = 0x300,
    NSUnderlinePatternDashDotDot = 0x400,
};

@interface NSAttributedString (NSAttributedString_AppKit)

#pragma mark -
#pragma mark Creating an NSAttributedString

+ (NSAttributedString *)attributedStringWithAttachment:(NSTextAttachment *)attachment;

- initWithData:(NSData *)data options:(NSDictionary *)options documentAttributes:(NSDictionary **)attributes error:(NSError **)error;
- initWithDocFormat:(NSData *)werd documentAttributes:(NSDictionary **)attributes;

- initWithHTML:(NSData *)html baseURL:(NSURL *)url documentAttributes:(NSDictionary **)attributes;
- initWithHTML:(NSData *)html documentAttributes:(NSDictionary **)attributes;
- initWithHTML:(NSData *)html options:(NSDictionary *)options documentAttributes:(NSDictionary **)attributes;
- initWithPath:(NSString *)path documentAttributes:(NSDictionary **)attributes;

- initWithRTF:(NSData *)rtf documentAttributes:(NSDictionary **)attributes;

- initWithRTFD:(NSData *)rtfd documentAttributes:(NSDictionary **)attributes;
- initWithRTFDFileWrapper:(NSFileWrapper *)wrapper documentAttributes:(NSDictionary **)attributes;

- initWithURL:(NSURL *)url documentAttributes:(NSDictionary **)attributes;
- initWithURL:(NSURL *)url options:(NSDictionary *)options documentAttributes:(NSDictionary **)attributes error:(NSError **)error;

#pragma mark -
#pragma mark Retrieving Font Attribute Information

@property (readonly) BOOL containsAttachments;
/* API 10.11: whether a character in range has an attachment
   (NSAttachmentAttributeName). */
- (BOOL)containsAttachmentsInRange:(NSRange)range API_AVAILABLE(macos(10.11));
- (NSDictionary *)fontAttributesInRange:(NSRange)range;
- (NSDictionary *)rulerAttributesInRange:(NSRange)range;

#pragma mark -
#pragma mark Calculating Linguistic Units

- (NSRange)doubleClickAtIndex:(NSUInteger)index;
- (NSUInteger)lineBreakBeforeIndex:(NSUInteger)index withinRange:(NSRange)range;
- (NSUInteger)lineBreakByHyphenatingBeforeIndex:(NSUInteger)index withinRange:(NSRange)range;
- (NSUInteger)nextWordFromIndex:(NSUInteger)index forward:(BOOL)forward;

#pragma mark -
#pragma mark Calculating Ranges

- (NSInteger)itemNumberInTextList:(NSTextList *)list atIndex:(NSUInteger)index;
- (NSRange)rangeOfTextBlock:(NSTextBlock *)block atIndex:(NSUInteger)index;
- (NSRange)rangeOfTextList:(NSTextList *)list atIndex:(NSUInteger)index;
- (NSRange)rangeOfTextTable:(NSTextTable *)table atIndex:(NSUInteger)index;

#pragma mark -
#pragma mark Generating Data

- (NSData *)dataFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes error:(NSError **)error;
- (NSFileWrapper *)fileWrapperFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes error:(NSError **)error;
- (NSData *)docFormatFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes;
- (NSData *)RTFFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes;
- (NSData *)RTFDFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes;
- (NSFileWrapper *)RTFDFileWrapperFromRange:(NSRange)range documentAttributes:(NSDictionary *)attributes;

#pragma mark -
#pragma mark Drawing the String

- (void)drawAtPoint:(NSPoint)point;
- (void)drawInRect:(NSRect)rect;
- (void)drawWithRect:(NSRect)rect options:(NSStringDrawingOptions)options;
@property (readonly) NSSize size;

#pragma mark -
#pragma mark Getting the Bounding Rectangle of Rendered Strings

- (NSRect)boundingRectWithSize:(NSSize)size options:(NSStringDrawingOptions)options;

#pragma mark -
#pragma mark Testing String Data Sources

+ (NSArray *)textTypes;
+ (NSArray *)textUnfilteredTypes;

#pragma mark -
#pragma mark Deprecated in 10.5

+ (NSArray *)textFileTypes;
+ (NSArray *)textPasteboardTypes;

+ (NSArray *)textUnfilteredFileTypes;
+ (NSArray *)textUnfilteredPasteboardTypes;

@end

#pragma mark -
#pragma mark Private

APPKIT_EXPORT NSFont *NSFontAttributeInDictionary(NSDictionary *dictionary);
APPKIT_EXPORT NSColor *NSForegroundColorAttributeInDictionary(NSDictionary *dictionary);
APPKIT_EXPORT NSParagraphStyle *NSParagraphStyleAttributeInDictionary(NSDictionary *dictionary);

#import <AppKit/NSMutableAttributedString.h>

/* Minkar: read from and written to a pasteboard by its types. */
#import <AppKit/NSPasteboard.h>
@interface NSAttributedString (NSPasteboardSupport) <NSPasteboardWriting, NSPasteboardReading>
@end
