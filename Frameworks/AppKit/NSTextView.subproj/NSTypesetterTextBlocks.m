// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

/* How the typesetter lays out text blocks and tables (NSTextBlock,
   NSTextTable, NSTextTableBlock; API 10.4), from their documentation.

   A paragraph's style lists the blocks it is in, the outermost first.
   When a paragraph starts, the blocks it is no longer in are closed and
   the new ones opened: a block's content goes where the block's
   rectForLayoutAtPoint:inRect:... says, inside its parent's content (or
   the container), from the line the text has reached; its lines are
   kept inside that content; when it closes, its bounds go around the
   content laid out (boundsRectForContentRect:...) and the text goes on
   below them. Both rectangles are set in the layout manager for the
   block's glyphs, which draws the blocks from them.

   A cell of a table (an NSTextTableBlock) opens its table first when it
   is the first of it. The table's columns are worked out then, from the
   cells that follow (NSTextTable.m says how); the table's rows go down
   one after another: a cell starts at the top of its row, and a row is as
   tall as its tallest cell (a cell spanning rows counts in its last).
   When a row is finished its cells are made as tall as the row, their
   content moved down for middle and bottom alignment. The state is kept
   beside the typesetter's instance variables, whose layout stays as it
   is. */

#import "NSTypesetter_concrete+TextBlocks.h"
#import <AppKit/NSLayoutManager.h>
#import <AppKit/NSTextContainer.h>
#import <AppKit/NSTextStorage.h>
#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSFont.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdlib.h>

#import "NSTextTable/NSTextBlockLayout.h"

/* A block open, a table open, or a cell closed whose row is not done. */
@interface _NSTextBlockFrame : NSObject {
@public
    NSTextBlock *_block;             /* the block, or the table */
    BOOL _isTable;
    _NSTextBlockFrame *_table;       /* a cell's table (not retained) */
    NSUInteger _start, _end;         /* its glyphs */
    NSRect _rect;                    /* the rect it was given */
    NSRect _content;                 /* where its content goes */
    NSRect _bounds;                  /* a closed cell's bounds */
    NSInteger _lastRow;              /* a cell's last row */
    /* A table's rows. */
    NSInteger _row;                  /* the row being laid out, -1 before the first */
    CGFloat _rowTop;
    NSMutableArray *_cells;          /* closed cells whose last row is not done */
}
@end

@implementation _NSTextBlockFrame

- (void)dealloc {
    [_block release];
    [_cells release];
    [super dealloc];
}

@end

@interface _NSTextBlockTypesetting : NSObject {
@public
    NSMutableArray *_open;           /* outermost first */
    NSUInteger _checked;             /* the paragraph start last looked at, +1 */
}
@end

@implementation _NSTextBlockTypesetting

- (instancetype)init {
    if ((self = [super init]) != nil)
        _open = [[NSMutableArray alloc] init];
    return self;
}

- (void)dealloc {
    [_open release];
    [super dealloc];
}

@end

static char typesettingKey;

static _NSTextBlockTypesetting *typesettingOf(id self, BOOL create) {
    _NSTextBlockTypesetting *state = objc_getAssociatedObject(self, &typesettingKey);

    if (state == nil && create) {
        state = [[[_NSTextBlockTypesetting alloc] init] autorelease];
        objc_setAssociatedObject(self, &typesettingKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return state;
}

static NSMutableArray *openFrames(_NSTextBlockTypesetting *state) {
    return (state != nil) ? state->_open : nil;
}

static BOOL isParagraphSeparator(unichar c) {
    return c == '\n' || c == '\r' || c == 0x2029 || c == 0x0085;
}

/* The width of the text in the range, as its fonts lay it out on one
   line: its widest line (a line separator starts another). */
static CGFloat naturalWidth(NSAttributedString *text, NSRange range) {
    NSString *string = [text string];
    CGFloat widest = 0, line = 0;
    NSUInteger index = range.location, limit = MIN(NSMaxRange(range), [string length]);

    while (index < limit) {
        NSRange run;
        NSDictionary *attributes = [text attributesAtIndex:index effectiveRange:&run];
        NSFont *font = NSFontAttributeInDictionary(attributes);
        NSUInteger end = MIN(NSMaxRange(run), limit);

        while (index < end) {
            unichar characters[128];
            NSGlyph glyphs[128];
            NSUInteger i, count = MIN(end - index, (NSUInteger)128);

            [string getCharacters:characters range:NSMakeRange(index, count)];
            [font getGlyphs:glyphs forCharacters:characters length:count];
            for (i = 0; i < count; i++) {
                unichar c = characters[i];

                if (isParagraphSeparator(c) || c == 0x2028) {
                    widest = MAX(widest, line);
                    line = 0;
                } else if (c == '\t')
                    /* The default tab stops, every 28 points. */
                    line = (floor(line / 28.0) + 1) * 28.0;
                else
                    line += [font advancementForGlyph:glyphs[i]].width;
            }
            index += count;
        }
    }
    return ceil(MAX(widest, line));
}

static NSArray *blocksAt(NSAttributedString *text, NSUInteger index) {
    NSParagraphStyle *style;

    if (index >= [text length])
        return nil;
    style = [text attribute:NSParagraphStyleAttributeName atIndex:index effectiveRange:NULL];
    return [style textBlocks];
}

static NSTextTable *tableOf(NSTextBlock *block) {
    return [block isKindOfClass:[NSTextTableBlock class]] ? [(NSTextTableBlock *)block table] : nil;
}

/* What a paragraph's blocks open, outermost first: each block, a cell's
   table before it. */
static NSArray *chainFor(NSArray *blocks) {
    NSMutableArray *chain = [NSMutableArray array];

    for (NSTextBlock *block in blocks) {
        NSTextTable *table = tableOf(block);

        if (table != nil)
            [chain addObject:table];
        [chain addObject:block];
    }
    return chain;
}

@implementation NSTypesetter_concrete (NSTextBlocks)

- (void)_beginTextBlocks {
    _NSTextBlockTypesetting *state = typesettingOf(self, NO);

    [_layoutManager _removeTextBlockLayout];
    if (state != nil) {
        [state->_open removeAllObjects];
        state->_checked = 0;
    }
}

/* The bottom of what was laid out in the glyphs (their line fragments and
   the blocks inside them), and the right edge of their text. */
- (CGFloat)_bottomOfGlyphRange:(NSRange)range from:(CGFloat)top maxX:(CGFloat *)maxX {
    CGFloat bottom = top, right = 0;
    NSUInteger index = range.location;

    while (index < NSMaxRange(range)) {
        NSRange effective;
        NSRect used = [_layoutManager lineFragmentUsedRectForGlyphAtIndex:index effectiveRange:&effective];

        if (effective.length == 0 || NSMaxRange(effective) <= index) {
            index++;
            continue;
        }
        if (!NSIsEmptyRect(used) || NSHeight(used) > 0) {
            bottom = MAX(bottom, NSMaxY(used));
            right = MAX(right, NSMaxX(used));
        }
        index = NSMaxRange(effective);
    }
    for (_NSTextBlockRecord *record in [_layoutManager _textBlockRecords])
        if (record->_hasBoundsRect && record->_range.location >= range.location && NSMaxRange(record->_range) <= NSMaxRange(range)) {
            bottom = MAX(bottom, NSMaxY(record->_boundsRect));
            if (NSWidth(record->_boundsRect) < NSTextBlockUnboundedWidth)
                right = MAX(right, NSMaxX(record->_boundsRect));
        }
    if (maxX != NULL)
        *maxX = right;
    return bottom;
}

- (void)_setRecordForBlock:(NSTextBlock *)block range:(NSRange)range layoutRect:(NSRect)layoutRect boundsRect:(NSRect)boundsRect {
    [_layoutManager setLayoutRect:layoutRect forTextBlock:block glyphRange:range];
    [_layoutManager setBoundsRect:boundsRect forTextBlock:block glyphRange:range];
    [_layoutManager _setTextContainer:_container forTextBlockRecordsInRange:range];
}

/* The rect a block opened at y is given: its parent's content, or the
   container, from y down. */
- (NSRect)_rectForChildOf:(_NSTextBlockFrame *)parent at:(CGFloat)y {
    NSRect rect;

    if (parent != nil) {
        rect = parent->_content;
        y = MAX(y, NSMinY(rect));
        rect.size.height = MAX(NSMaxY(rect) - y, 0);
        rect.origin.y = y;
    } else
        rect = NSMakeRect(0, y, _containerSize.width, MAX(_containerSize.height - y, 0));
    return rect;
}

/* ---- Tables ---- */

/* The columns of the table whose cells are at depth in the paragraphs
   from index on: each as wide as the widest content of the cells in it,
   the table as wide as they are up to what it is given. */
- (_NSTextTableColumns *)_columnsForTable:(NSTextTable *)table depth:(NSUInteger)depth from:(NSUInteger)index inRect:(NSRect)rect content:(NSRect *)content {
    NSAttributedString *text = _attributedString;
    NSString *string = [text string];
    NSUInteger length = [string length];
    CGFloat padding = 2 * [_container lineFragmentPadding];
    NSMutableArray *cells = [NSMutableArray array];
    NSMutableArray *needs = [NSMutableArray array];
    NSInteger count = [table numberOfColumns], i;
    CGFloat available, width, sum = 0;
    BOOL unbounded = (NSWidth(rect) >= NSTextBlockUnboundedWidth);
    _NSTextTableColumns *columns;
    CGFloat *natural;

    /* Each cell's widest paragraph. */
    while (index < length) {
        NSArray *blocks = blocksAt(text, index);
        NSRange paragraph = [string paragraphRangeForRange:NSMakeRange(index, 0)];
        NSTextBlock *cell;
        NSUInteger at;
        CGFloat need;

        if ([blocks count] <= depth || tableOf(cell = [blocks objectAtIndex:depth]) != table)
            break;
        /* A point more than the text, for the rounding of its glyphs'
           positions: the text must fit in it on one line. */
        need = naturalWidth(text, paragraph) + padding + 1;
        /* The blocks inside the cell, with their layers. */
        for (i = depth + 1; i < (NSInteger)[blocks count]; i++) {
            NSTextBlock *inner = [blocks objectAtIndex:i];

            need += [inner _widthThroughLayer:NSTextBlockMargin edge:NSMinXEdge relativeTo:0] +
                    [inner _widthThroughLayer:NSTextBlockMargin edge:NSMaxXEdge relativeTo:0];
        }
        at = [cells indexOfObjectIdenticalTo:cell];
        if (at == NSNotFound) {
            [cells addObject:cell];
            [needs addObject:[NSNumber numberWithDouble:need]];
        } else if (need > [[needs objectAtIndex:at] doubleValue])
            [needs replaceObjectAtIndex:at withObject:[NSNumber numberWithDouble:need]];
        if (NSMaxRange(paragraph) <= index)
            break;
        index = NSMaxRange(paragraph);
    }
    for (NSTextTableBlock *cell in cells)
        count = MAX(count, [cell startingColumn] + [cell columnSpan]);
    count = MIN(MAX(count, 1), (NSInteger)NSTextTableMaximumExtent);

    /* Where the table's content goes, and how wide it may be. */
    *content = [table _contentRectAtPoint:rect.origin inRect:rect];
    available = NSWidth(*content);
    columns = [[[_NSTextTableColumns alloc] initWithCount:count] autorelease];
    if (columns->_count == 0)
        return nil;
    natural = columns->_width;

    /* Each cell's own width: its layers (the borders alone when they
       collapse) and its content, or the width it sets. */
    for (i = 0; i < (NSInteger)[cells count]; i++) {
        NSTextTableBlock *cell = [cells objectAtIndex:i];
        NSTextBlockLayer outer = [table collapsesBorders] ? NSTextBlockBorder : NSTextBlockMargin;
        CGFloat layers = [cell _widthThroughLayer:outer edge:NSMinXEdge relativeTo:0] +
                         [cell _widthThroughLayer:outer edge:NSMaxXEdge relativeTo:0];
        CGFloat set = [cell _valueForDimension:NSTextBlockWidth relativeTo:unbounded ? 0 : available];
        CGFloat need = (set >= 0) ? set + layers : [[needs objectAtIndex:i] doubleValue] + layers;

        [needs replaceObjectAtIndex:i withObject:[NSNumber numberWithDouble:need]];
    }
    /* Cells in one column first, then those spanning more, sharing what
       their columns lack equally. */
    for (i = 0; i < (NSInteger)[cells count]; i++) {
        NSTextTableBlock *cell = [cells objectAtIndex:i];
        NSInteger column = [cell startingColumn];

        if ([cell columnSpan] == 1 && column < count)
            natural[column] = MAX(natural[column], [[needs objectAtIndex:i] doubleValue]);
    }
    for (i = 0; i < (NSInteger)[cells count]; i++) {
        NSTextTableBlock *cell = [cells objectAtIndex:i];
        NSInteger first = MIN([cell startingColumn], count - 1);
        NSInteger last = MIN(first + [cell columnSpan], count), c;
        CGFloat have = 0, need = [[needs objectAtIndex:i] doubleValue];

        if ([cell columnSpan] == 1)
            continue;
        for (c = first; c < last; c++)
            have += natural[c];
        if (need > have)
            for (c = first; c < last; c++)
                natural[c] += (need - have) / (last - first);
    }
    for (i = 0; i < count; i++)
        sum += natural[i];

    /* The table's width. */
    if ([table _valueForDimension:NSTextBlockWidth relativeTo:NSWidth(rect)] >= 0)
        width = available;
    else if (unbounded)
        width = sum;
    else if ([table layoutAlgorithm] == NSTextTableFixedLayoutAlgorithm)
        width = available;
    else
        width = MIN(sum, available);
    if (unbounded && width >= NSTextBlockUnboundedWidth)
        width = sum;

    /* The columns share it: equally with the fixed algorithm (or nothing
       to go by), else in proportion to what they need. */
    if ([table layoutAlgorithm] == NSTextTableFixedLayoutAlgorithm || sum <= 0)
        for (i = 0; i < count; i++)
            natural[i] = width / count;
    else if (sum != width)
        for (i = 0; i < count; i++)
            natural[i] = natural[i] * width / sum;
    for (i = 0; i < count; i++) {
        columns->_x[i] = (i == 0) ? NSMinX(*content) : columns->_x[i - 1] + natural[i - 1];
    }
    content->size.width = width;
    return columns;
}

/* Finishes the rows of the table up to and including row: each as tall
   as the tallest cell ending in it; the cells ending in it made that
   tall, their content moved for their vertical alignment. */
- (void)_finishRowsOf:(_NSTextBlockFrame *)table through:(NSInteger)row {
    while ([table->_cells count] > 0) {
        NSInteger last = NSIntegerMax;
        CGFloat bottom = table->_rowTop;
        NSMutableArray *done = [NSMutableArray array];

        for (_NSTextBlockFrame *cell in table->_cells)
            last = MIN(last, cell->_lastRow);
        if (last > row)
            break;
        for (_NSTextBlockFrame *cell in table->_cells)
            if (cell->_lastRow == last) {
                [done addObject:cell];
                bottom = MAX(bottom, NSMaxY(cell->_bounds));
            }
        for (_NSTextBlockFrame *cell in done) {
            CGFloat extra = bottom - NSMaxY(cell->_bounds), dy = 0;
            NSRange range = NSMakeRange(cell->_start, cell->_end - cell->_start);

            switch ([cell->_block verticalAlignment]) {
                case NSTextBlockMiddleAlignment:
                    dy = floor(extra / 2);
                    break;
                case NSTextBlockBottomAlignment:
                    dy = extra;
                    break;
                default:
                    break;
            }
            if (dy != 0) {
                [_layoutManager _moveLaidOutGlyphRange:range by:dy];
                cell->_content.origin.y += dy;
            }
            cell->_bounds.size.height = bottom - NSMinY(cell->_bounds);
            [self _setRecordForBlock:cell->_block range:range layoutRect:cell->_content boundsRect:cell->_bounds];
            [table->_cells removeObjectIdenticalTo:cell];
        }
        table->_rowTop = bottom;
    }
    table->_row = MAX(table->_row, row + 1);
}

/* ---- Opening and closing ---- */

- (void)_openBlock:(NSTextBlock *)block isTable:(BOOL)isTable depth:(NSUInteger)depth atGlyphIndex:(NSUInteger)index {
    _NSTextBlockTypesetting *state = typesettingOf(self, YES);
    _NSTextBlockFrame *parent = [state->_open lastObject];
    _NSTextBlockFrame *frame = [[[_NSTextBlockFrame alloc] init] autorelease];
    CGFloat y = _scanRect.origin.y;
    NSRange characters = NSMakeRange(index, 0);

    frame->_block = [block retain];
    frame->_isTable = isTable;
    frame->_start = index;
    frame->_row = -1;
    if (isTable) {
        _NSTextTableColumns *columns;

        frame->_rect = [self _rectForChildOf:parent at:y];
        columns = [self _columnsForTable:(NSTextTable *)block depth:depth from:index inRect:frame->_rect content:&frame->_content];
        if (columns == nil)
            frame->_content = [block _contentRectAtPoint:frame->_rect.origin inRect:frame->_rect];
        [_layoutManager _setColumns:columns forTextTable:(NSTextTable *)block];
        frame->_rowTop = NSMinY(frame->_content);
        frame->_cells = [[NSMutableArray alloc] init];
        y = NSMinY(frame->_content);
    } else if (parent != nil && parent->_isTable && tableOf(block) == (NSTextTable *)parent->_block) {
        NSTextTableBlock *cell = (NSTextTableBlock *)block;
        NSInteger row = [cell startingRow];

        frame->_table = parent;
        if (parent->_row < 0)
            parent->_row = row;
        else if (row > parent->_row)
            [self _finishRowsOf:parent through:row - 1];
        frame->_lastRow = MAX(row + [cell rowSpan] - 1, row);
        frame->_rect = parent->_content;
        frame->_rect.origin.y = parent->_rowTop;
        frame->_rect.size.height = MAX(NSMaxY(parent->_content) - parent->_rowTop, 0);
        if ([_attributedString respondsToSelector:@selector(rangeOfTextBlock:atIndex:)])
            characters = [_attributedString rangeOfTextBlock:block atIndex:index];
        frame->_content = [block rectForLayoutAtPoint:frame->_rect.origin inRect:frame->_rect textContainer:_container characterRange:characters];
        y = NSMinY(frame->_content);
    } else {
        frame->_rect = [self _rectForChildOf:parent at:y];
        if ([_attributedString respondsToSelector:@selector(rangeOfTextBlock:atIndex:)])
            characters = [_attributedString rangeOfTextBlock:block atIndex:index];
        frame->_content = [block rectForLayoutAtPoint:frame->_rect.origin inRect:frame->_rect textContainer:_container characterRange:characters];
        y = NSMinY(frame->_content);
    }
    [state->_open addObject:frame];
    _scanRect.origin.y = y;
}

- (void)_closeBlockAtGlyphIndex:(NSUInteger)index {
    _NSTextBlockTypesetting *state = typesettingOf(self, NO);
    _NSTextBlockFrame *frame = [openFrames(state) lastObject];
    NSRange range;
    CGFloat bottom, right, y;
    NSRect content, bounds;

    if (frame == nil)
        return;
    [[frame retain] autorelease];
    [state->_open removeLastObject];
    frame->_end = MAX(index, frame->_start);
    range = NSMakeRange(frame->_start, frame->_end - frame->_start);
    content = frame->_content;

    if (frame->_isTable) {
        NSInteger last = frame->_row;

        for (_NSTextBlockFrame *cell in frame->_cells)
            last = MAX(last, cell->_lastRow);
        [self _finishRowsOf:frame through:last];
        content.size.height = MAX(frame->_rowTop - NSMinY(content), 0);
        bounds = [frame->_block boundsRectForContentRect:content inRect:frame->_rect textContainer:_container
                                          characterRange:[_layoutManager characterRangeForGlyphRange:range actualGlyphRange:NULL]];
        [self _setRecordForBlock:frame->_block range:range layoutRect:content boundsRect:bounds];
        y = NSMaxY(bounds);
    } else {
        NSRange characters = [_layoutManager characterRangeForGlyphRange:range actualGlyphRange:NULL];

        bottom = [self _bottomOfGlyphRange:range from:NSMinY(content) maxX:&right];
        content.size.height = bottom - NSMinY(content);
        /* With no limit and no width of its own, as wide as its text. */
        if (NSWidth(content) >= NSTextBlockUnboundedWidth / 2 && right > 0)
            content.size.width = MAX(right + [_container lineFragmentPadding] - NSMinX(content), 1);
        bounds = [frame->_block boundsRectForContentRect:content inRect:frame->_rect textContainer:_container characterRange:characters];
        if (frame->_table != nil) {
            /* A cell: set when its last row is done. */
            frame->_content = content;
            frame->_bounds = bounds;
            [frame->_table->_cells addObject:frame];
            y = frame->_table->_rowTop;
        } else {
            [self _setRecordForBlock:frame->_block range:range layoutRect:content boundsRect:bounds];
            y = NSMaxY(bounds);
        }
    }
    _scanRect.origin.y = y;
}

- (void)_layOutTextBlocksAtGlyphIndex:(NSUInteger)glyphIndex {
    _NSTextBlockTypesetting *state = typesettingOf(self, NO);
    NSArray *blocks, *chain;
    NSUInteger common = 0, i, depth;

    if (glyphIndex > 0) {
        unichar previous = [_string characterAtIndex:glyphIndex - 1];

        if (!isParagraphSeparator(previous))
            return;
        if (previous == '\r' && glyphIndex < [_string length] && [_string characterAtIndex:glyphIndex] == '\n')
            return;
    }
    blocks = blocksAt(_attributedString, glyphIndex);
    if ([blocks count] == 0 && [openFrames(state) count] == 0)
        return;
    if (state == nil)
        state = typesettingOf(self, YES);
    if (state->_checked == glyphIndex + 1)
        return;
    state->_checked = glyphIndex + 1;

    chain = chainFor(blocks);
    while (common < [chain count] && common < [state->_open count] &&
           ((_NSTextBlockFrame *)[state->_open objectAtIndex:common])->_block == [chain objectAtIndex:common])
        common++;
    while ([state->_open count] > common)
        [self _closeBlockAtGlyphIndex:glyphIndex];
    /* The depth of each block in the paragraph's list (a table shares its
       cell's). */
    for (i = common; i < [chain count]; i++) {
        NSTextBlock *block = [chain objectAtIndex:i];
        BOOL isTable = (i + 1 < [chain count] && tableOf([chain objectAtIndex:i + 1]) == (NSTextTable *)block &&
                        [blocks indexOfObjectIdenticalTo:block] == NSNotFound);

        depth = [blocks indexOfObjectIdenticalTo:isTable ? [chain objectAtIndex:i + 1] : block];
        [self _openBlock:block isTable:isTable depth:depth atGlyphIndex:glyphIndex];
    }
}

- (void)_endTextBlocks {
    _NSTextBlockTypesetting *state = typesettingOf(self, NO);

    while ([openFrames(state) count] > 0)
        [self _closeBlockAtGlyphIndex:_nextGlyphLocation];
}

- (NSRect)_lineFragmentRectForProposedRect:(NSRect)proposedRect remainingRect:(NSRectPointer)remainingRect {
    _NSTextBlockTypesetting *state = typesettingOf(self, NO);
    _NSTextBlockFrame *frame = [openFrames(state) lastObject];
    NSRect result;
    CGFloat minX, maxX, padding;

    if (frame != nil && !frame->_isTable && NSMinY(proposedRect) < NSMinY(frame->_content))
        proposedRect.origin.y = NSMinY(frame->_content);
    result = [_container lineFragmentRectForProposedRect:proposedRect sweepDirection:NSLineSweepRight
                                       movementDirection:NSLineMovesDown remainingRect:remainingRect];
    if (frame == nil || frame->_isTable || NSEqualRects(result, NSZeroRect))
        return result;
    padding = [_container lineFragmentPadding];
    minX = MAX(NSMinX(result), NSMinX(frame->_content));
    maxX = MIN(NSMaxX(result), NSMaxX(frame->_content));
    /* Room for the paddings and a point at least, however narrow. */
    if (maxX - minX < 2 * padding + 1)
        maxX = minX + 2 * padding + 1;
    result.origin.x = minX;
    result.size.width = maxX - minX;
    if (remainingRect != NULL)
        *remainingRect = NSZeroRect;
    return result;
}

@end
