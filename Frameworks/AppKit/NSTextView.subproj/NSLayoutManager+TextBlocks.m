// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

/* The layout manager's part in text blocks (API 10.4): it keeps the
   rectangles the typesetter sets for each block's glyphs (where its
   content is laid out, and the bounds it takes with its padding, border
   and margin), and the columns of each table, until the text is laid out
   again; it measures its container with them and draws the blocks'
   backgrounds and borders under the text. Kept beside its instance
   variables, whose layout stays as it is. */

#import <AppKit/NSLayoutManager.h>
#import <AppKit/NSTextContainer.h>
#import <AppKit/NSTextStorage.h>
#import <AppKit/NSGraphicsContext.h>
#import <AppKit/NSView.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdlib.h>

#import "NSTextTable/NSTextBlockLayout.h"

@interface NSLayoutManager (NSTextBlocksValidation)
- (NSRange)validateGlyphsAndLayoutForGlyphRange:(NSRange)glyphRange;
@end

@implementation _NSTextTableColumns

- (instancetype)initWithCount:(NSInteger)count {
    if ((self = [super init]) != nil) {
        _count = MAX(MIN(count, (NSInteger)NSTextTableMaximumExtent), 0);
        _x = calloc(MAX(_count, 1), sizeof(CGFloat));
        _width = calloc(MAX(_count, 1), sizeof(CGFloat));
        if (_x == NULL || _width == NULL)
            _count = 0;
    }
    return self;
}

- (void)dealloc {
    free(_x);
    free(_width);
    [super dealloc];
}

@end

@implementation _NSTextBlockRecord

- (void)dealloc {
    [_block release];
    [super dealloc];
}

@end

/* What the layout manager keeps. */
@interface _NSTextBlockLayoutStore : NSObject {
@public
    NSMutableArray *_records;
    NSMutableArray *_tables;        /* tables, retained while their columns are kept */
    NSMutableArray *_columns;       /* the columns of each, in the same order */
}
@end

@implementation _NSTextBlockLayoutStore

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _records = [[NSMutableArray alloc] init];
        _tables = [[NSMutableArray alloc] init];
        _columns = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc {
    [_records release];
    [_tables release];
    [_columns release];
    [super dealloc];
}

@end

static char storeKey;

static _NSTextBlockLayoutStore *storeOf(NSLayoutManager *self, BOOL create) {
    _NSTextBlockLayoutStore *store = objc_getAssociatedObject(self, &storeKey);

    if (store == nil && create) {
        store = [[[_NSTextBlockLayoutStore alloc] init] autorelease];
        objc_setAssociatedObject(self, &storeKey, store, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return store;
}

static _NSTextBlockRecord *recordFor(NSLayoutManager *self, NSTextBlock *block, NSRange range, BOOL create) {
    _NSTextBlockLayoutStore *store = storeOf(self, create);
    _NSTextBlockRecord *record;

    if (store == nil)
        return nil;
    for (record in store->_records)
        if (record->_block == block && NSEqualRanges(record->_range, range))
            return record;
    if (!create || block == nil)
        return nil;
    record = [[[_NSTextBlockRecord alloc] init] autorelease];
    record->_block = [block retain];
    record->_range = range;
    [store->_records addObject:record];
    return record;
}

/* The record of the block whose glyphs include the index. */
static _NSTextBlockRecord *recordAt(NSLayoutManager *self, NSTextBlock *block, NSUInteger index) {
    _NSTextBlockLayoutStore *store = storeOf(self, NO);

    if (store == nil)
        return nil;
    for (_NSTextBlockRecord *record in store->_records)
        if (record->_block == block && NSLocationInRange(index, record->_range))
            return record;
    return nil;
}

@implementation NSLayoutManager (NSTextBlockLayout)

- (void)_removeTextBlockLayout {
    _NSTextBlockLayoutStore *store = storeOf(self, NO);

    if (store == nil)
        return;
    [store->_records removeAllObjects];
    [store->_tables removeAllObjects];
    [store->_columns removeAllObjects];
}

- (NSArray *)_textBlockRecords {
    _NSTextBlockLayoutStore *store = storeOf(self, NO);

    return (store != nil) ? store->_records : nil;
}

- (void)_setTextContainer:(NSTextContainer *)container forTextBlockRecordsInRange:(NSRange)glyphRange {
    _NSTextBlockLayoutStore *store = storeOf(self, NO);

    if (store == nil)
        return;
    for (_NSTextBlockRecord *record in store->_records)
        if (NSLocationInRange(record->_range.location, glyphRange) || NSEqualRanges(record->_range, glyphRange))
            record->_container = container;
}

- (void)_moveTextBlockRecordsInRange:(NSRange)glyphRange by:(CGFloat)dy {
    _NSTextBlockLayoutStore *store = storeOf(self, NO);

    if (store == nil || dy == 0)
        return;
    for (_NSTextBlockRecord *record in store->_records)
        if (record->_range.location >= glyphRange.location && NSMaxRange(record->_range) <= NSMaxRange(glyphRange)) {
            record->_layoutRect.origin.y += dy;
            record->_boundsRect.origin.y += dy;
        }
}

- (void)_setColumns:(_NSTextTableColumns *)columns forTextTable:(NSTextTable *)table {
    _NSTextBlockLayoutStore *store = storeOf(self, YES);
    NSUInteger index = [store->_tables indexOfObjectIdenticalTo:table];

    if (index != NSNotFound) {
        [store->_tables removeObjectAtIndex:index];
        [store->_columns removeObjectAtIndex:index];
    }
    if (table != nil && columns != nil) {
        [store->_tables addObject:table];
        [store->_columns addObject:columns];
    }
}

- (_NSTextTableColumns *)_columnsForTextTable:(NSTextTable *)table {
    _NSTextBlockLayoutStore *store = storeOf(self, NO);
    NSUInteger index = (store != nil) ? [store->_tables indexOfObjectIdenticalTo:table] : NSNotFound;

    return (index != NSNotFound) ? [store->_columns objectAtIndex:index] : nil;
}

/* Outer blocks first: by where their glyphs start, the longer first. */
static NSInteger compareRecords(id a, id b, void *context) {
    _NSTextBlockRecord *x = a, *y = b;

    if (x->_range.location != y->_range.location)
        return (x->_range.location < y->_range.location) ? NSOrderedAscending : NSOrderedDescending;
    if (x->_range.length != y->_range.length)
        return (x->_range.length > y->_range.length) ? NSOrderedAscending : NSOrderedDescending;
    return NSOrderedSame;
}

- (void)_drawTextBlocksForGlyphRange:(NSRange)glyphRange atPoint:(NSPoint)origin usedHeight:(CGFloat)usedHeight {
    _NSTextBlockLayoutStore *store = storeOf(self, NO);
    NSMutableArray *drawn;
    BOOL flipped;
    NSView *view;

    if (store == nil || [store->_records count] == 0)
        return;
    drawn = [NSMutableArray array];
    for (_NSTextBlockRecord *record in store->_records)
        if (record->_hasBoundsRect && (NSIntersectionRange(record->_range, glyphRange).length > 0 ||
                                       NSLocationInRange(glyphRange.location, record->_range)))
            [drawn addObject:record];
    [drawn sortUsingFunction:compareRecords context:NULL];
    flipped = [[NSGraphicsContext currentContext] isFlipped];
    view = [NSView focusView];
    for (_NSTextBlockRecord *record in drawn) {
        NSRect frame = record->_boundsRect;

        if (!flipped)
            frame.origin.y = usedHeight - NSMaxY(frame);
        frame.origin.x += origin.x;
        frame.origin.y += origin.y;
        [record->_block drawBackgroundWithFrame:frame inView:view
                                 characterRange:[self characterRangeForGlyphRange:record->_range actualGlyphRange:NULL]
                                  layoutManager:self];
    }
}

/* ---- The documented methods ---- */

- (void)setLayoutRect:(NSRect)rect forTextBlock:(NSTextBlock *)block glyphRange:(NSRange)glyphRange {
    _NSTextBlockRecord *record = recordFor(self, block, glyphRange, YES);

    if (record != nil) {
        record->_layoutRect = rect;
        record->_hasLayoutRect = YES;
    }
}

- (void)setBoundsRect:(NSRect)rect forTextBlock:(NSTextBlock *)block glyphRange:(NSRange)glyphRange {
    _NSTextBlockRecord *record = recordFor(self, block, glyphRange, YES);

    if (record != nil) {
        record->_boundsRect = rect;
        record->_hasBoundsRect = YES;
    }
}

- (NSRect)layoutRectForTextBlock:(NSTextBlock *)block glyphRange:(NSRange)glyphRange {
    _NSTextBlockRecord *record = recordFor(self, block, glyphRange, NO);

    return (record != nil && record->_hasLayoutRect) ? record->_layoutRect : NSZeroRect;
}

- (NSRect)boundsRectForTextBlock:(NSTextBlock *)block glyphRange:(NSRange)glyphRange {
    _NSTextBlockRecord *record = recordFor(self, block, glyphRange, NO);

    return (record != nil && record->_hasBoundsRect) ? record->_boundsRect : NSZeroRect;
}

- (NSRect)layoutRectForTextBlock:(NSTextBlock *)block atIndex:(NSUInteger)glyphIndex effectiveRange:(NSRangePointer)effectiveGlyphRange {
    _NSTextBlockRecord *record;

    [self validateGlyphsAndLayoutForGlyphRange:NSMakeRange(0, [self numberOfGlyphs])];
    record = recordAt(self, block, glyphIndex);
    if (effectiveGlyphRange != NULL)
        *effectiveGlyphRange = (record != nil) ? record->_range : NSMakeRange(NSNotFound, 0);
    return (record != nil && record->_hasLayoutRect) ? record->_layoutRect : NSZeroRect;
}

- (NSRect)boundsRectForTextBlock:(NSTextBlock *)block atIndex:(NSUInteger)glyphIndex effectiveRange:(NSRangePointer)effectiveGlyphRange {
    _NSTextBlockRecord *record;

    [self validateGlyphsAndLayoutForGlyphRange:NSMakeRange(0, [self numberOfGlyphs])];
    record = recordAt(self, block, glyphIndex);
    if (effectiveGlyphRange != NULL)
        *effectiveGlyphRange = (record != nil) ? record->_range : NSMakeRange(NSNotFound, 0);
    return (record != nil && record->_hasBoundsRect) ? record->_boundsRect : NSZeroRect;
}

@end
