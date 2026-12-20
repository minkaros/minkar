/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSParagraphStyle.h>

@interface NSMutableParagraphStyle : NSParagraphStyle

- (void)setParagraphStyle:(NSParagraphStyle *)other;

@property NSWritingDirection baseWritingDirection;

@property CGFloat paragraphSpacing;
@property CGFloat paragraphSpacingBefore;

@property (strong) NSArray *textBlocks;
@property (strong) NSArray *textLists;

@property NSInteger headerLevel;

@property CGFloat firstLineHeadIndent;
@property CGFloat headIndent;
@property CGFloat tailIndent;

@property NSTextAlignment alignment;
@property NSLineBreakMode lineBreakMode;
- (void)setLineBreakStrategy:(NSLineBreakStrategy)strategy API_AVAILABLE(macos(11.0));

@property CGFloat minimumLineHeight;
@property CGFloat maximumLineHeight;
@property CGFloat lineHeightMultiple;
@property CGFloat lineSpacing;

@property CGFloat defaultTabInterval;
@property (strong) NSArray *tabStops;

@property float hyphenationFactor;
@property float tighteningFactorForTruncation;
@property BOOL usesDefaultHyphenation API_AVAILABLE(macos(14.0));
@end

@interface NSMutableParagraphStyle (MinkarTightening)
@property BOOL allowsDefaultTighteningForTruncation;
@end
