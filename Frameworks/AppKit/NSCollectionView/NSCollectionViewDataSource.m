// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

#import <AppKit/NSCollectionView.h>
#import <AppKit/NSScrollView.h>
#import <AppKit/NSClipView.h>
#import <AppKit/NSNib.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

#import "NSCollectionViewPrivate.h"

@interface NSCollectionViewLayout (NSCollectionViewPrivate)
- (void)_setCollectionView:(NSCollectionView *)view;
@end

@implementation _NSCollectionViewDataSourceState

- (instancetype)init {
    if ((self = [super init]) != nil) {
        _registered = [[NSMutableDictionary alloc] init];
        _items = [[NSMutableDictionary alloc] init];
        _sectionCounts = [[NSMutableArray alloc] init];
        _selection = [[NSSet alloc] init];
        _deleted = [[NSMutableSet alloc] init];
        _reloaded = [[NSMutableSet alloc] init];
        _inserted = [[NSMutableSet alloc] init];
        _moved = [[NSMutableDictionary alloc] init];
        _contentItems = [[NSMutableArray alloc] init];
        _highlightedForSelection = [[NSMutableSet alloc] init];
        _highlightedForDeselection = [[NSMutableSet alloc] init];
    }
    return self;
}

- (void)dealloc {
    [_layout _setCollectionView:nil];
    [_layout release];
    [_registered release];
    [_items release];
    [_sectionCounts release];
    [_selection release];
    [_deleted release];
    [_reloaded release];
    [_inserted release];
    [_moved release];
    [_contentItems release];
    [_anchor release];
    [_cursor release];
    [_highlightedForSelection release];
    [_highlightedForDeselection release];
    [_marquee release];
    [super dealloc];
}

@end

static char stateKey;

_NSCollectionViewDataSourceState *NSCollectionViewStateOf(NSCollectionView *self) {
    _NSCollectionViewDataSourceState *state = objc_getAssociatedObject(self, &stateKey);

    if (state == nil) {
        state = [[[_NSCollectionViewDataSourceState alloc] init] autorelease];
        objc_setAssociatedObject(self, &stateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return state;
}

BOOL NSCollectionViewUsesDataSource(NSCollectionView *view) {
    return NSCollectionViewStateOf(view)->_dataSource != nil;
}

#define stateOf NSCollectionViewStateOf

@implementation NSIndexPath (NSCollectionViewAdditions)

+ (NSIndexPath *)indexPathForItem:(NSInteger)item inSection:(NSInteger)section {
    NSUInteger indexes[2] = { (NSUInteger)section, (NSUInteger)item };
    return [self indexPathWithIndexes:indexes length:2];
}

- (NSInteger)item {
    return ([self length] > 1) ? (NSInteger)[self indexAtPosition:1] : NSNotFound;
}

- (NSInteger)section {
    return ([self length] > 0) ? (NSInteger)[self indexAtPosition:0] : NSNotFound;
}

@end

@implementation NSCollectionView (NSCollectionViewDataSourceItems)

- (id<NSCollectionViewDataSource>)dataSource { return stateOf(self)->_dataSource; }
- (void)setDataSource:(id<NSCollectionViewDataSource>)source { stateOf(self)->_dataSource = source; [self reloadData]; }
- (id<NSCollectionViewDelegate>)delegate { return stateOf(self)->_delegate; }
- (void)setDelegate:(id<NSCollectionViewDelegate>)delegate { stateOf(self)->_delegate = delegate; [stateOf(self)->_layout invalidateLayout]; }
- (NSCollectionViewLayout *)collectionViewLayout { return stateOf(self)->_layout; }

- (void)setCollectionViewLayout:(NSCollectionViewLayout *)layout {
    _NSCollectionViewDataSourceState *state = stateOf(self);

    if (layout == state->_layout)
        return;
    [state->_layout _setCollectionView:nil];
    [layout retain];
    [state->_layout release];
    state->_layout = layout;
    [layout _setCollectionView:self];
    [layout invalidateLayout];
}

/* Without a data source, one section of the content's items. */
- (NSInteger)numberOfSections {
    if (!NSCollectionViewUsesDataSource(self))
        return 1;
    return (NSInteger)[stateOf(self)->_sectionCounts count];
}

- (NSInteger)numberOfItemsInSection:(NSInteger)section {
    NSArray *counts = stateOf(self)->_sectionCounts;
    if (!NSCollectionViewUsesDataSource(self))
        return (section == 0) ? (NSInteger)[stateOf(self)->_contentItems count] : 0;
    return (section >= 0 && section < (NSInteger)[counts count]) ? [[counts objectAtIndex:section] integerValue] : 0;
}

- (void)registerClass:(Class)itemClass forItemWithIdentifier:(NSUserInterfaceItemIdentifier)identifier {
    if (itemClass != Nil)
        [stateOf(self)->_registered setObject:itemClass forKey:identifier];
    else
        [stateOf(self)->_registered removeObjectForKey:identifier];
}

- (void)registerNib:(NSNib *)nib forItemWithIdentifier:(NSUserInterfaceItemIdentifier)identifier {
    if (nib != nil)
        [stateOf(self)->_registered setObject:nib forKey:identifier];
    else
        [stateOf(self)->_registered removeObjectForKey:identifier];
}

/* An item of a registered class (its view made by loadView), or the
   first item in a registered nib; a nib named as the identifier when
   nothing is registered. */
- (NSCollectionViewItem *)makeItemWithIdentifier:(NSUserInterfaceItemIdentifier)identifier forIndexPath:(NSIndexPath *)indexPath {
    id kind = [stateOf(self)->_registered objectForKey:identifier];
    NSCollectionViewItem *item = nil;

    if (kind == nil)
        kind = [[[NSNib alloc] initWithNibNamed:identifier bundle:nil] autorelease];
    if ([kind isKindOfClass:[NSNib class]]) {
        NSArray *objects = nil;
        if ([(NSNib *)kind instantiateWithOwner:nil topLevelObjects:&objects])
            for (id object in objects)
                if ([object isKindOfClass:[NSCollectionViewItem class]]) {
                    item = object;
                    break;
                }
    } else if (kind != nil)
        item = [[[(Class)kind alloc] initWithNibName:nil bundle:nil] autorelease];
    if (item == nil)
        [NSException raise:NSInternalInconsistencyException format:@"-[NSCollectionView makeItemWithIdentifier:forIndexPath:] could not make an item with the identifier %@", identifier];
    [item _setCollectionView:self];
    /* Its view loaded, so its outlets (textField, imageView) are there
       for the data source to fill in, as on the reference. */
    [item view];
    return item;
}

- (NSCollectionViewItem *)itemAtIndexPath:(NSIndexPath *)indexPath {
    if (!NSCollectionViewUsesDataSource(self)) {
        NSArray *items = stateOf(self)->_contentItems;
        NSInteger item = [indexPath item];
        return ([indexPath length] == 2 && [indexPath section] == 0 && item >= 0 && item < (NSInteger)[items count]) ? [items objectAtIndex:item] : nil;
    }
    return [stateOf(self)->_items objectForKey:indexPath];
}

- (NSCollectionViewItem *)itemAtIndex:(NSUInteger)index {
    return [self itemAtIndexPath:[NSIndexPath indexPathForItem:(NSInteger)index inSection:0]];
}

- (NSIndexPath *)indexPathForItem:(NSCollectionViewItem *)item {
    NSDictionary *items = stateOf(self)->_items;

    if (!NSCollectionViewUsesDataSource(self)) {
        NSUInteger index = [stateOf(self)->_contentItems indexOfObjectIdenticalTo:item];
        return (index != NSNotFound) ? [NSIndexPath indexPathForItem:(NSInteger)index inSection:0] : nil;
    }
    for (NSIndexPath *path in items)
        if ([items objectForKey:path] == item)
            return path;
    return nil;
}

/* Without a data source every item of the content is made. */
- (NSArray *)visibleItems {
    if (!NSCollectionViewUsesDataSource(self))
        return [NSArray arrayWithArray:stateOf(self)->_contentItems];
    return [stateOf(self)->_items allValues];
}

- (NSSet *)indexPathsForVisibleItems {
    if (!NSCollectionViewUsesDataSource(self))
        return [NSSet setWithArray:[self _allIndexPaths]];
    return [NSSet setWithArray:[stateOf(self)->_items allKeys]];
}

- (NSCollectionViewLayoutAttributes *)layoutAttributesForItemAtIndexPath:(NSIndexPath *)indexPath {
    if (!NSCollectionViewUsesDataSource(self)) {
        NSRect frame = [self _frameForItemAtIndexPath:indexPath];
        NSCollectionViewLayoutAttributes *attributes;

        if (NSIsEmptyRect(frame))
            return nil;
        attributes = [NSCollectionViewLayoutAttributes layoutAttributesForItemWithIndexPath:indexPath];
        [attributes setFrame:frame];
        return attributes;
    }
    return [stateOf(self)->_layout layoutAttributesForItemAtIndexPath:indexPath];
}

- (NSRect)frameForItemAtIndex:(NSUInteger)index {
    return [self _frameForItemAtIndexPath:[NSIndexPath indexPathForItem:(NSInteger)index inSection:0]];
}

/* Without a data source, the selection is selectionIndexes', in the one
   section. */
- (NSSet *)selectionIndexPaths {
    if (!NSCollectionViewUsesDataSource(self)) {
        NSMutableSet *paths = [NSMutableSet set];
        NSIndexSet *indexes = [self selectionIndexes];

        for (NSUInteger index = [indexes firstIndex]; index != NSNotFound; index = [indexes indexGreaterThanIndex:index])
            [paths addObject:[NSIndexPath indexPathForItem:(NSInteger)index inSection:0]];
        return paths;
    }
    return stateOf(self)->_selection;
}

- (void)setSelectionIndexPaths:(NSSet *)paths {
    _NSCollectionViewDataSourceState *state = stateOf(self);

    if (!NSCollectionViewUsesDataSource(self)) {
        NSMutableIndexSet *indexes = [NSMutableIndexSet indexSet];

        for (NSIndexPath *path in paths)
            if ([path length] == 2 && [path section] == 0 && [path item] >= 0)
                [indexes addIndex:(NSUInteger)[path item]];
        [self setSelectionIndexes:indexes];
        return;
    }
    paths = [paths copy];
    [state->_selection release];
    state->_selection = (paths != nil) ? paths : [[NSSet alloc] init];
    for (NSIndexPath *path in state->_items) {
        NSCollectionViewItem *item = [state->_items objectForKey:path];
        BOOL selected = [state->_selection containsObject:path];

        if ([item isSelected] != selected)
            [item setSelected:selected];
    }
}

- (void)selectItemsAtIndexPaths:(NSSet *)paths scrollPosition:(NSCollectionViewScrollPosition)position {
    NSMutableSet *selection;

    if ([paths count] == 0)
        return;
    if ([self allowsMultipleSelection])
        selection = [NSMutableSet setWithSet:[self selectionIndexPaths]];
    else {
        selection = [NSMutableSet set];
        paths = [NSSet setWithObject:[paths anyObject]];
    }
    [selection unionSet:paths];
    [self setSelectionIndexPaths:selection];
    [self scrollToItemsAtIndexPaths:paths scrollPosition:position];
}

- (void)deselectItemsAtIndexPaths:(NSSet *)paths {
    NSMutableSet *selection = [NSMutableSet setWithSet:[self selectionIndexPaths]];

    [selection minusSet:paths];
    [self setSelectionIndexPaths:selection];
}

/* Minkar: the items' frames brought into view; the positions other than
   None are not told apart yet (each scrolls as little as it takes). */
- (void)scrollToItemsAtIndexPaths:(NSSet *)paths scrollPosition:(NSCollectionViewScrollPosition)position {
    NSRect target = NSZeroRect;

    if (position == NSCollectionViewScrollPositionNone)
        return;
    for (NSIndexPath *path in paths) {
        NSRect frame = [self _frameForItemAtIndexPath:path];
        target = NSIsEmptyRect(target) ? frame : NSUnionRect(target, frame);
    }
    if (!NSIsEmptyRect(target) && [self scrollRectToVisible:target])
        [self _tileItems];
}

/* The counts asked again, the items made again. */
- (void)reloadData {
    _NSCollectionViewDataSourceState *state = stateOf(self);
    id source = state->_dataSource;
    NSInteger sections = 0;

    for (NSCollectionViewItem *item in [state->_items allValues])
        [[item view] removeFromSuperview];
    [state->_items removeAllObjects];
    [state->_sectionCounts removeAllObjects];
    if (source != nil)
        sections = [source respondsToSelector:@selector(numberOfSectionsInCollectionView:)] ? [source numberOfSectionsInCollectionView:self] : 1;
    for (NSInteger section = 0; section < sections; section++)
        [state->_sectionCounts addObject:[NSNumber numberWithInteger:[source collectionView:self numberOfItemsInSection:section]]];
    [state->_layout invalidateLayout];
    [self _tileItems];
}

/* ---- Updates (API 19, 10.11): the collection view's documentation ----

   Within a batch, deletions, reloads and the sources of moves name items
   by where they were before it, insertions and the destinations of moves
   by where they are after it, whatever order they were asked in. When the
   batch ends, the data source is asked its counts again; the items that
   stay keep their order in their section and fill, in order, the places
   the insertions and moves leave free. The items shown and the selection
   follow their items; a deleted item leaves the selection, a reloaded one
   is asked of the data source again. Counts that do not add up are the
   caller's error, an NSInternalInconsistencyException, as on the
   reference. There are no animations: the completion handler is called
   when the batch has been laid out, with YES. */

static void checkPath(NSCollectionView *self, NSIndexPath *path, NSArray *counts, BOOL after, SEL cmd) {
    NSInteger section = [path section], item = [path item];

    if (path == nil || [path length] != 2 || section < 0 || item < 0 ||
        (!after && (section >= (NSInteger)[counts count] || item >= [[counts objectAtIndex:section] integerValue])))
        [NSException raise:NSInternalInconsistencyException format:@"-[NSCollectionView %@]: index path %@ is not an item of the collection view", NSStringFromSelector(cmd), path];
}

static void beginUpdates(NSCollectionView *self) {
    stateOf(self)->_batchDepth++;
}

static void endUpdates(NSCollectionView *self) {
    _NSCollectionViewDataSourceState *state = stateOf(self);
    id source = state->_dataSource;
    NSArray *oldCounts;
    NSMutableArray *newCounts;
    NSMutableDictionary *map, *items;
    NSMutableSet *selection;
    NSInteger sections;

    if (--state->_batchDepth > 0)
        return;
    if (source == nil) {
        [state->_deleted removeAllObjects];
        [state->_reloaded removeAllObjects];
        [state->_inserted removeAllObjects];
        [state->_moved removeAllObjects];
        return;
    }
    oldCounts = [[state->_sectionCounts copy] autorelease];
    sections = [source respondsToSelector:@selector(numberOfSectionsInCollectionView:)] ? [source numberOfSectionsInCollectionView:self] : 1;
    newCounts = [NSMutableArray array];
    for (NSInteger section = 0; section < sections; section++)
        [newCounts addObject:[NSNumber numberWithInteger:[source collectionView:self numberOfItemsInSection:section]]];

    /* Where each item that stays goes: the moves' destinations, then, in
       each section, the free places in order. */
    map = [NSMutableDictionary dictionary];
    @try {
        if (sections != (NSInteger)[oldCounts count])
            [NSException raise:NSInternalInconsistencyException format:@"-[NSCollectionView performBatchUpdates:completionHandler:]: the number of sections changed from %lu to %ld", (unsigned long)[oldCounts count], (long)sections];
        for (NSIndexPath *path in state->_inserted)
            if ([path section] >= sections || [path item] >= [[newCounts objectAtIndex:[path section]] integerValue])
                [NSException raise:NSInternalInconsistencyException format:@"-[NSCollectionView insertItemsAtIndexPaths:]: index path %@ is past the items of the collection view after the update", path];
        for (NSIndexPath *from in state->_moved) {
            NSIndexPath *to = [state->_moved objectForKey:from];
            if ([to section] >= sections || [to item] >= [[newCounts objectAtIndex:[to section]] integerValue])
                [NSException raise:NSInternalInconsistencyException format:@"-[NSCollectionView moveItemAtIndexPath:toIndexPath:]: index path %@ is past the items of the collection view after the update", to];
            [map setObject:to forKey:from];
        }
        for (NSInteger section = 0; section < sections; section++) {
            NSInteger oldCount = [[oldCounts objectAtIndex:section] integerValue];
            NSInteger newCount = [[newCounts objectAtIndex:section] integerValue];
            NSInteger next = 0;

            for (NSInteger item = 0; item < oldCount; item++) {
                NSIndexPath *from = [NSIndexPath indexPathForItem:item inSection:section];
                NSIndexPath *to;

                if ([state->_deleted containsObject:from] || [state->_moved objectForKey:from] != nil)
                    continue;
                for (;; next++) {
                    to = [NSIndexPath indexPathForItem:next inSection:section];
                    if (![state->_inserted containsObject:to] && ![[map allValues] containsObject:to])
                        break;
                }
                if (next >= newCount)
                    [NSException raise:NSInternalInconsistencyException format:@"-[NSCollectionView performBatchUpdates:completionHandler:]: section %ld has %ld items after the update, fewer than the %ld before it less the deletions and moves out, plus the insertions and moves in", (long)section, (long)newCount, (long)oldCount];
                [map setObject:to forKey:from];
                next++;
            }
            /* Every place after the update filled exactly once. */
            NSInteger filled = 0;
            for (NSIndexPath *to in [map allValues])
                if ([to section] == section)
                    filled++;
            for (NSIndexPath *to in state->_inserted)
                if ([to section] == section)
                    filled++;
            if (filled != newCount)
                [NSException raise:NSInternalInconsistencyException format:@"-[NSCollectionView performBatchUpdates:completionHandler:]: section %ld has %ld items after the update, and the update accounts for %ld", (long)section, (long)newCount, (long)filled];
        }
    } @catch (id exception) {
        [state->_deleted removeAllObjects];
        [state->_reloaded removeAllObjects];
        @throw;
    } @finally {
        [state->_inserted removeAllObjects];
        [state->_moved removeAllObjects];
    }

    /* The items shown and the selection follow their items. */
    items = [NSMutableDictionary dictionary];
    for (NSIndexPath *from in state->_items) {
        NSCollectionViewItem *item = [state->_items objectForKey:from];
        NSIndexPath *to = [map objectForKey:from];

        if (to == nil || [state->_reloaded containsObject:from])
            [[item view] removeFromSuperview];
        else
            [items setObject:item forKey:to];
    }
    [state->_items setDictionary:items];
    selection = [NSMutableSet set];
    for (NSIndexPath *from in state->_selection) {
        NSIndexPath *to = [map objectForKey:from];
        if (to != nil)
            [selection addObject:to];
    }
    [state->_selection release];
    state->_selection = [selection copy];
    [state->_deleted removeAllObjects];
    [state->_reloaded removeAllObjects];
    [state->_sectionCounts setArray:newCounts];
    [state->_layout invalidateLayout];
    [self _tileItems];
}

- (void)performBatchUpdates:(void (NS_NOESCAPE ^)(void))updates completionHandler:(void (^)(BOOL finished))completionHandler {
    beginUpdates(self);
    @try {
        if (updates != nil)
            updates();
    } @catch (id exception) {
        _NSCollectionViewDataSourceState *state = stateOf(self);

        /* The batch is dropped with the caller's exception. */
        if (--state->_batchDepth == 0) {
            [state->_deleted removeAllObjects];
            [state->_reloaded removeAllObjects];
            [state->_inserted removeAllObjects];
            [state->_moved removeAllObjects];
        }
        @throw;
    }
    endUpdates(self);
    if (completionHandler != nil)
        completionHandler(YES);
}

- (void)insertItemsAtIndexPaths:(NSSet *)indexPaths {
    _NSCollectionViewDataSourceState *state = stateOf(self);

    beginUpdates(self);
    for (NSIndexPath *path in indexPaths) {
        checkPath(self, path, state->_sectionCounts, YES, _cmd);
        [state->_inserted addObject:path];
    }
    endUpdates(self);
}

- (void)deleteItemsAtIndexPaths:(NSSet *)indexPaths {
    _NSCollectionViewDataSourceState *state = stateOf(self);

    beginUpdates(self);
    for (NSIndexPath *path in indexPaths) {
        checkPath(self, path, state->_sectionCounts, NO, _cmd);
        [state->_deleted addObject:path];
    }
    endUpdates(self);
}

- (void)reloadItemsAtIndexPaths:(NSSet *)indexPaths {
    _NSCollectionViewDataSourceState *state = stateOf(self);

    beginUpdates(self);
    for (NSIndexPath *path in indexPaths) {
        checkPath(self, path, state->_sectionCounts, NO, _cmd);
        [state->_reloaded addObject:path];
    }
    endUpdates(self);
}

- (void)moveItemAtIndexPath:(NSIndexPath *)indexPath toIndexPath:(NSIndexPath *)newIndexPath {
    _NSCollectionViewDataSourceState *state = stateOf(self);

    beginUpdates(self);
    checkPath(self, indexPath, state->_sectionCounts, NO, _cmd);
    checkPath(self, newIndexPath, state->_sectionCounts, YES, _cmd);
    [state->_moved setObject:newIndexPath forKey:indexPath];
    endUpdates(self);
}

- (void)_layoutDidInvalidate {
    [self _tileItems];
}

/* Every index path: the data source's counts, or the content's items. */
- (NSArray *)_allIndexPaths {
    NSMutableArray *paths = [NSMutableArray array];
    NSInteger sections = [self numberOfSections];

    for (NSInteger section = 0; section < sections; section++) {
        NSInteger count = [self numberOfItemsInSection:section];

        for (NSInteger item = 0; item < count; item++)
            [paths addObject:[NSIndexPath indexPathForItem:item inSection:section]];
    }
    return paths;
}

/* Sized to the layout's content (at least its scroll view's visible
   size), the items in view made and placed. */
- (void)_tileDataSourceItems {
    _NSCollectionViewDataSourceState *state = stateOf(self);
    NSCollectionViewLayout *layout = state->_layout;
    id source = state->_dataSource;

    if (layout == nil || source == nil || state->_tiling)
        return;
    state->_tiling = YES;
    [layout prepareLayout];
    NSSize content = [layout collectionViewContentSize];
    NSScrollView *scrollView = [self enclosingScrollView];
    if (scrollView != nil) {
        NSSize visible = [scrollView contentSize];
        content.width = MAX(content.width, visible.width);
        content.height = MAX(content.height, visible.height);
    }
    if (!NSEqualSizes(content, [self frame].size) && (content.width > 0 || content.height > 0))
        [self setFrameSize:content];

    NSRect visibleRect = (scrollView != nil) ? [self visibleRect] : [self bounds];
    if (NSIsEmptyRect(visibleRect))
        visibleRect = [self bounds];
    NSMutableDictionary *shown = [NSMutableDictionary dictionary];
    for (NSCollectionViewLayoutAttributes *attributes in [layout layoutAttributesForElementsInRect:visibleRect]) {
        if ([attributes representedElementCategory] != NSCollectionElementCategoryItem)
            continue;
        NSIndexPath *path = [attributes indexPath];
        NSCollectionViewItem *item = [state->_items objectForKey:path];
        if (item == nil)
            item = [source collectionView:self itemForRepresentedObjectAtIndexPath:path];
        if (item == nil)
            continue;
        NSView *view = [item view];
        [view setFrame:[attributes frame]];
        [view setHidden:[attributes isHidden]];
        [view setAlphaValue:[attributes alpha]];
        if ([view superview] != self)
            [self addSubview:view positioned:NSWindowBelow relativeTo:state->_marquee];
        if ([item isSelected] != [state->_selection containsObject:path])
            [item setSelected:[state->_selection containsObject:path]];
        [shown setObject:item forKey:path];
    }
    for (NSIndexPath *path in [state->_items allKeys])
        if ([shown objectForKey:path] == nil)
            [[[state->_items objectForKey:path] view] removeFromSuperview];
    [state->_items setDictionary:shown];
    state->_tiledRect = visibleRect;
    state->_tiledWidth = (scrollView != nil) ? [scrollView contentSize].width : [self bounds].size.width;
    state->_tiling = NO;
}

@end
