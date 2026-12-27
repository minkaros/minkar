// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

/* How the text system lays out text blocks and tables: what the
   typesetter (NSTypesetterTextBlocks.m) leaves in the layout manager
   (NSLayoutManager+TextBlocks.m) and what the blocks
   (NSTextBlock.m, NSTextTable.m) read back. Private to AppKit. */

#import <AppKit/NSLayoutManager.h>
#import <AppKit/NSTextBlock.h>
#import <AppKit/NSTextTable.h>
#import <AppKit/NSTextTableBlock.h>

/* A width at least this large is no limit (the string drawer lays text
   out in a very wide container to measure it): a block in it is as wide
   as its content, a percentage of it nothing. */
#define NSTextBlockUnboundedWidth 1.0e6

/* The most columns or rows a table is laid out with. */
#define NSTextTableMaximumExtent 4096

/* A table's columns as laid out: where each starts and how wide it is,
   in the text container's coordinates. */
@interface _NSTextTableColumns : NSObject {
@public
    NSInteger _count;
    CGFloat *_x, *_width;
}
- (instancetype)initWithCount:(NSInteger)count;
@end

/* A block's rectangles, as the typesetter set them for its glyphs. */
@interface _NSTextBlockRecord : NSObject {
@public
    NSTextBlock *_block;
    NSRange _range;
    NSTextContainer *_container;
    NSRect _layoutRect, _boundsRect;
    BOOL _hasLayoutRect, _hasBoundsRect;
}
@end

@interface NSLayoutManager (NSTextBlockLayout)
/* Forgets the blocks' rectangles and the tables' columns (a new layout). */
- (void)_removeTextBlockLayout;
/* Every block's rectangles, in the order they were set. */
- (NSArray *)_textBlockRecords;
- (void)_setTextContainer:(NSTextContainer *)container forTextBlockRecordsInRange:(NSRange)glyphRange;
/* Moves the blocks whose glyphs are all in the range down by dy. */
- (void)_moveTextBlockRecordsInRange:(NSRange)glyphRange by:(CGFloat)dy;
- (void)_setColumns:(_NSTextTableColumns *)columns forTextTable:(NSTextTable *)table;
- (_NSTextTableColumns *)_columnsForTextTable:(NSTextTable *)table;
/* Draws the backgrounds and borders of the blocks in the glyph range,
   tables before their cells, outer blocks before inner ones. */
- (void)_drawTextBlocksForGlyphRange:(NSRange)glyphRange atPoint:(NSPoint)origin usedHeight:(CGFloat)usedHeight;
@end

/* In NSLayoutManager.m, beside the line fragments. */
@interface NSLayoutManager (NSTextBlockFragments)
/* Moves the line fragments of the glyphs, and the blocks in them, down by dy. */
- (void)_moveLaidOutGlyphRange:(NSRange)glyphRange by:(CGFloat)dy;
@end

@interface NSTextBlock (NSTextBlockLayout)
/* The widths of the layers from the padding out to layer on one edge
   (percentages of width). */
- (CGFloat)_widthThroughLayer:(NSTextBlockLayer)layer edge:(NSRectEdge)edge relativeTo:(CGFloat)width;
/* A dimension's value (percentages of size), or -1 when it is not set. */
- (CGFloat)_valueForDimension:(NSTextBlockDimension)dimension relativeTo:(CGFloat)size;
/* NSTextBlock's own rules, which a table block's methods hand to its
   table: the content's rectangle at point in rect, and the block's
   bounds around its content. */
- (NSRect)_contentRectAtPoint:(NSPoint)point inRect:(NSRect)rect;
- (NSRect)_boundsRectForContentRect:(NSRect)contentRect inRect:(NSRect)rect;
- (void)_drawBackgroundWithFrame:(NSRect)frame;
@end

