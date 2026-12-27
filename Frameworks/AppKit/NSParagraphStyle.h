/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSText.h>

typedef enum {
    NSLineBreakByWordWrapping,
    NSLineBreakByCharWrapping,
    NSLineBreakByClipping,
    NSLineBreakByTruncatingHead,
    NSLineBreakByTruncatingTail,
    NSLineBreakByTruncatingMiddle
} NSLineBreakMode;

typedef NS_OPTIONS(NSUInteger, NSLineBreakStrategy) {
    NSLineBreakStrategyNone = 0,
    NSLineBreakStrategyPushOut = 1 << 0,
    NSLineBreakStrategyHangulWordPriority = 1 << 1,
    NSLineBreakStrategyStandard = 0xFFFF
} API_AVAILABLE(macos(11.0));

@interface NSParagraphStyle : NSObject <NSCopying, NSMutableCopying, NSSecureCoding> {
    NSWritingDirection _writingDirection;
    CGFloat _paragraphSpacing;
    CGFloat _paragraphSpacingBefore;
    NSArray *_textBlocks;
    NSArray *_textLists;
    int _headerLevel;
    CGFloat _firstLineHeadIndent;
    CGFloat _headIndent;
    CGFloat _tailIndent;
    NSTextAlignment _alignment;
    NSLineBreakMode _lineBreakMode;
    CGFloat _minimumLineHeight;
    CGFloat _maximumLineHeight;
    CGFloat _lineHeightMultiple;
    CGFloat _lineSpacing;
    CGFloat _defaultTabInterval;
    NSArray *_tabStops;
    float _hyphenationFactor;
    float _tighteningFactorForTruncation;
    NSLineBreakStrategy _lineBreakStrategy;
}

@property (class, readonly, strong) NSParagraphStyle *defaultParagraphStyle;

@property (readonly) NSWritingDirection baseWritingDirection;

@property (readonly) CGFloat paragraphSpacing;
@property (readonly) CGFloat paragraphSpacingBefore;

@property (readonly, strong) NSArray *textBlocks;
@property (readonly, strong) NSArray *textLists;

@property (readonly) NSInteger headerLevel;

@property (readonly) CGFloat firstLineHeadIndent;
@property (readonly) CGFloat headIndent;
@property (readonly) CGFloat tailIndent;

@property (readonly) NSTextAlignment alignment;
@property (readonly) NSLineBreakMode lineBreakMode;
/* Kept and copied; line breaking does not use it yet. */
- (NSLineBreakStrategy)lineBreakStrategy API_AVAILABLE(macos(11.0));

@property (readonly) CGFloat minimumLineHeight;
@property (readonly) CGFloat maximumLineHeight;
@property (readonly) CGFloat lineHeightMultiple;
@property (readonly) CGFloat lineSpacing;

@property (readonly) CGFloat defaultTabInterval;
@property (readonly, strong) NSArray *tabStops;

@property (readonly) float hyphenationFactor;
@property (readonly) float tighteningFactorForTruncation;

/* Whether the paragraph takes the system's hyphenation settings (API 23).
   Kept, copied and compared; the typesetter does not hyphenate yet. */
@property (readonly) BOOL usesDefaultHyphenation API_AVAILABLE(macos(14.0));

@end

#import <AppKit/NSMutableParagraphStyle.h>

/* Minkar: tightening before truncating (API 10.11). */
@interface NSParagraphStyle (MinkarTightening)
@property (readonly) BOOL allowsDefaultTighteningForTruncation;
@end
