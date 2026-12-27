/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/NSRange.h>
#import <Foundation/NSObject.h>
#import <os/availability.h>

@class NSDictionary<KeyType, ObjectType>;
@class NSString, NSAttributedString;

/* The name of a text attribute (Swift: NSAttributedString.Key). */
typedef NSString *NSAttributedStringKey NS_TYPED_EXTENSIBLE_ENUM NS_SWIFT_NAME(NSAttributedString.Key);

typedef NS_OPTIONS(NSUInteger, NSAttributedStringEnumerationOptions) {
    NSAttributedStringEnumerationReverse = (1UL << 1),
    NSAttributedStringEnumerationLongestEffectiveRangeNotRequired = (1UL << 20)
};

/* Minkar: the attribute of a run's presentation intent (API 21); kept
   and returned as given, not applied. */
FOUNDATION_EXPORT NSString *const NSPresentationIntentAttributeName;

@interface NSAttributedString : NSObject <NSCopying, NSSecureCoding, NSMutableCopying>

- (instancetype)initWithString:(NSString *)string;
- (instancetype)initWithString:(NSString *)string attributes:(NSDictionary<NSAttributedStringKey, id> *)attributes;
- (instancetype)initWithAttributedString:(NSAttributedString *)other;

- (BOOL)isEqualToAttributedString:(NSAttributedString *)other;

- (NSUInteger)length;
- (NSString *)string;

- (NSDictionary<NSAttributedStringKey, id> *)attributesAtIndex:(NSUInteger)location effectiveRange:(NSRange *)range;
- (NSDictionary<NSAttributedStringKey, id> *)attributesAtIndex:(NSUInteger)location longestEffectiveRange:(NSRange *)range inRange:(NSRange)inRange;

- attribute:(NSAttributedStringKey)name atIndex:(NSUInteger)location effectiveRange:(NSRange *)range;
- attribute:(NSAttributedStringKey)name atIndex:(NSUInteger)location longestEffectiveRange:(NSRange *)range inRange:(NSRange)inRange;

- (NSAttributedString *)attributedSubstringFromRange:(NSRange)range;

- (void)enumerateAttributesInRange:(NSRange)enumerationRange options:(NSAttributedStringEnumerationOptions)opts usingBlock:(void (^)(NSDictionary<NSAttributedStringKey, id> *attrs, NSRange range, BOOL *stop))block;
- (void)enumerateAttribute:(NSAttributedStringKey)attrName inRange:(NSRange)enumerationRange options:(NSAttributedStringEnumerationOptions)opts usingBlock:(void (^)(id value, NSRange range, BOOL *stop))block;
@end

/*
 * Minkar (API 21): Markdown, and the intents its blocks and inline
 * elements give the text. Written from the public documentation of these
 * classes and from the CommonMark specification; the parser is Minkar's
 * own (NSAttributedString_markdown.m).
 *
 * MINKAR-INTERFACE-UNSOURCED: the numbers of the enumerations below and the
 * strings of the attribute names: the documentation, read from memory in
 * the clean room (no network), gives their names in this order, not their
 * values; each enumeration counts 0, 1, 2... (one bit each for the inline
 * intents) in that order, and each name holds its own name.
 */
@class NSURL, NSError, NSData, NSArray<ObjectType>, NSNumber;

FOUNDATION_EXPORT NSString *const NSInlinePresentationIntentAttributeName API_AVAILABLE(macos(12.0));
FOUNDATION_EXPORT NSString *const NSAlternateDescriptionAttributeName API_AVAILABLE(macos(12.0));
FOUNDATION_EXPORT NSString *const NSImageURLAttributeName API_AVAILABLE(macos(12.0));
FOUNDATION_EXPORT NSString *const NSLanguageIdentifierAttributeName API_AVAILABLE(macos(12.0));
FOUNDATION_EXPORT NSString *const NSMarkdownSourcePositionAttributeName API_AVAILABLE(macos(13.0));

/* The inline elements a run of text is in (NSInlinePresentationIntentAttributeName,
   an NSNumber). */
typedef NS_OPTIONS(NSUInteger, NSInlinePresentationIntent) {
    NSInlinePresentationIntentEmphasized = 1 << 0,
    NSInlinePresentationIntentStronglyEmphasized = 1 << 1,
    NSInlinePresentationIntentCode = 1 << 2,
    NSInlinePresentationIntentStrikethrough = 1 << 3,
    NSInlinePresentationIntentSoftBreak = 1 << 4,
    NSInlinePresentationIntentLineBreak = 1 << 5,
    NSInlinePresentationIntentInlineHTML = 1 << 6,
    NSInlinePresentationIntentBlockHTML = 1 << 7,
} API_AVAILABLE(macos(12.0));

typedef NS_ENUM(NSInteger, NSAttributedStringMarkdownParsingFailurePolicy) {
    /* An error when the source cannot be read. */
    NSAttributedStringMarkdownParsingFailureReturnError = 0,
    /* What could be read, the rest as text. */
    NSAttributedStringMarkdownParsingFailureReturnPartiallyParsedIfPossible = 1,
} API_AVAILABLE(macos(12.0));

typedef NS_ENUM(NSInteger, NSAttributedStringMarkdownInterpretedSyntax) {
    /* Blocks and inline elements. */
    NSAttributedStringMarkdownInterpretedSyntaxFull = 0,
    /* Inline elements only; runs of whitespace become one space. */
    NSAttributedStringMarkdownInterpretedSyntaxInlineOnly = 1,
    /* Inline elements only; whitespace as written. */
    NSAttributedStringMarkdownInterpretedSyntaxInlineOnlyPreservingWhitespace = 2,
} API_AVAILABLE(macos(12.0));

/* Where a run's source is, lines and columns from 1 (API 22). */
API_AVAILABLE(macos(13.0))
@interface NSAttributedStringMarkdownSourcePosition : NSObject <NSCopying, NSSecureCoding>
@property (readonly) NSInteger startLine;
@property (readonly) NSInteger startColumn;
@property (readonly) NSInteger endLine;
@property (readonly) NSInteger endColumn;
- (instancetype)initWithStartLine:(NSInteger)startLine startColumn:(NSInteger)startColumn endLine:(NSInteger)endLine endColumn:(NSInteger)endColumn;
- (NSRange)rangeInString:(NSString *)string;
@end

API_AVAILABLE(macos(12.0))
@interface NSAttributedStringMarkdownParsingOptions : NSObject <NSCopying>
- (instancetype)init;
/* Whether ^[text](name: value) gives text attributes. */
@property BOOL allowsExtendedAttributes;
@property NSAttributedStringMarkdownInterpretedSyntax interpretedSyntax;
@property NSAttributedStringMarkdownParsingFailurePolicy failurePolicy;
/* The BCP 47 language of the text: NSLanguageIdentifierAttributeName on
   all of it when given. */
@property (copy) NSString *languageCode;
/* Whether each block's text gets NSMarkdownSourcePositionAttributeName. */
@property BOOL appliesSourcePositionAttributes API_AVAILABLE(macos(13.0));
@end

@interface NSAttributedString (NSAttributedStringCreateFromMarkdown)
- (instancetype)initWithContentsOfMarkdownFileAtURL:(NSURL *)markdownFile options:(NSAttributedStringMarkdownParsingOptions *)options baseURL:(NSURL *)baseURL error:(NSError **)error API_AVAILABLE(macos(12.0));
- (instancetype)initWithMarkdown:(NSData *)markdown options:(NSAttributedStringMarkdownParsingOptions *)options baseURL:(NSURL *)baseURL error:(NSError **)error API_AVAILABLE(macos(12.0));
- (instancetype)initWithMarkdownString:(NSString *)markdownString options:(NSAttributedStringMarkdownParsingOptions *)options baseURL:(NSURL *)baseURL error:(NSError **)error API_AVAILABLE(macos(12.0));
@end

typedef NS_ENUM(NSInteger, NSPresentationIntentKind) {
    NSPresentationIntentKindParagraph,
    NSPresentationIntentKindHeader,
    NSPresentationIntentKindOrderedList,
    NSPresentationIntentKindUnorderedList,
    NSPresentationIntentKindListItem,
    NSPresentationIntentKindCodeBlock,
    NSPresentationIntentKindBlockQuote,
    NSPresentationIntentKindThematicBreak,
    NSPresentationIntentKindTable,
    NSPresentationIntentKindTableHeaderRow,
    NSPresentationIntentKindTableRow,
    NSPresentationIntentKindTableCell,
} API_AVAILABLE(macos(12.0));

typedef NS_ENUM(NSInteger, NSPresentationIntentTableColumnAlignment) {
    NSPresentationIntentTableColumnAlignmentLeft,
    NSPresentationIntentTableColumnAlignmentCenter,
    NSPresentationIntentTableColumnAlignmentRight,
} API_AVAILABLE(macos(12.0));

/* The block a run of text is in (NSPresentationIntentAttributeName): its
   kind, and the blocks around it through parentIntent. Two blocks of the
   same document have different identities. */
API_AVAILABLE(macos(12.0))
@interface NSPresentationIntent : NSObject <NSCopying, NSSecureCoding>

@property (readonly) NSPresentationIntentKind intentKind;
@property (readonly, strong) NSPresentationIntent *parentIntent;
@property (readonly) NSInteger identity;
/* A list item's number (1 for the first item; an ordered list's items
   count from the number its first item is written with). */
@property (readonly) NSInteger ordinal;
@property (readonly, copy) NSArray<NSNumber *> *columnAlignments;
@property (readonly) NSInteger columnCount;
@property (readonly) NSInteger headerLevel;
@property (readonly, copy) NSString *languageHint;
@property (readonly) NSInteger column;
@property (readonly) NSInteger row;
/* How many lists and block quotes this intent is in, itself included. */
@property (readonly) NSInteger indentationLevel;

- (instancetype)init NS_UNAVAILABLE;

+ (NSPresentationIntent *)paragraphIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent;
+ (NSPresentationIntent *)headerIntentWithIdentity:(NSInteger)identity level:(NSInteger)level nestedInsideIntent:(NSPresentationIntent *)parent;
+ (NSPresentationIntent *)codeBlockIntentWithIdentity:(NSInteger)identity languageHint:(NSString *)languageHint nestedInsideIntent:(NSPresentationIntent *)parent;
+ (NSPresentationIntent *)thematicBreakIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent;
+ (NSPresentationIntent *)orderedListIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent;
+ (NSPresentationIntent *)unorderedListIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent;
+ (NSPresentationIntent *)listItemIntentWithIdentity:(NSInteger)identity ordinal:(NSInteger)ordinal nestedInsideIntent:(NSPresentationIntent *)parent;
+ (NSPresentationIntent *)blockQuoteIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent;
+ (NSPresentationIntent *)tableIntentWithIdentity:(NSInteger)identity columnCount:(NSInteger)columnCount alignments:(NSArray<NSNumber *> *)alignments nestedInsideIntent:(NSPresentationIntent *)parent;
+ (NSPresentationIntent *)tableHeaderRowIntentWithIdentity:(NSInteger)identity nestedInsideIntent:(NSPresentationIntent *)parent;
+ (NSPresentationIntent *)tableRowIntentWithIdentity:(NSInteger)identity row:(NSInteger)row nestedInsideIntent:(NSPresentationIntent *)parent;
+ (NSPresentationIntent *)tableCellIntentWithIdentity:(NSInteger)identity column:(NSInteger)column nestedInsideIntent:(NSPresentationIntent *)parent;

/* The same kind and values, nested in equivalent intents (identities
   aside). */
- (BOOL)isEquivalentToPresentationIntent:(NSPresentationIntent *)other;

@end
