// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

/* What a collection view keeps beside its instance variables (whose
   layout stays as it is): its items, its data source's counts, and the
   state of a selection the user is making. Private to AppKit. */

#import <AppKit/NSCollectionView.h>

@interface _NSCollectionViewDataSourceState : NSObject {
@public
    id _dataSource, _delegate;
    NSCollectionViewLayout *_layout;
    NSMutableDictionary *_registered;   /* identifier: class or nib */
    NSMutableDictionary *_items;        /* index path: item shown */
    NSMutableArray *_sectionCounts;
    NSSet *_selection;
    BOOL _tiling;
    /* The updates of the batch being made (performBatchUpdates:, or one
       call on its own): deletions, reloads and the moves' sources in the
       index paths from before it, insertions and the moves' destinations
       in those after it. */
    NSInteger _batchDepth;
    NSMutableSet *_deleted, *_reloaded, *_inserted;
    NSMutableDictionary *_moved;        /* old index path: new one */

    /* Without a data source (content and itemPrototype, API 10.5): an
       item for each object of the content, in its order. */
    NSMutableArray *_contentItems;
    BOOL _disallowsEmptySelection;
    /* The user's selection: where an extension with Shift starts, and
       the item the arrow keys move from. */
    NSIndexPath *_anchor, *_cursor;
    /* The items highlighted while the mouse is down, for selection and
       for deselection. */
    NSMutableSet *_highlightedForSelection, *_highlightedForDeselection;
    /* The rubber band being dragged, drawn over the items. */
    NSView *_marquee;
    /* The part of the view the items were last made for, and the width
       they were given: the view may be wider than that (an item that does
       not fit), and is not placed again for it. */
    NSRect _tiledRect;
    CGFloat _tiledWidth;
}
@end

__attribute__((visibility("hidden")))
_NSCollectionViewDataSourceState *NSCollectionViewStateOf(NSCollectionView *view);

/* Whether the view's items come from a data source (otherwise from its
   content and prototype). */
__attribute__((visibility("hidden")))
BOOL NSCollectionViewUsesDataSource(NSCollectionView *view);

@interface NSCollectionViewItem (NSCollectionViewPrivate)
- (void)_setCollectionView:(NSCollectionView *)view;
@end

@interface NSCollectionView (NSCollectionViewPrivate)
/* Every item's index path, in order (sections, then items). */
- (NSArray *)_allIndexPaths;
/* Where the item at the index path is, in the view's coordinates; empty
   when there is no such item. */
- (NSRect)_frameForItemAtIndexPath:(NSIndexPath *)indexPath;
/* The index paths of the items whose frames meet the rectangle. */
- (NSSet *)_indexPathsOfItemsInRect:(NSRect)rect;
/* The item under a point of the view, or nil. */
- (NSIndexPath *)_indexPathForItemAtPoint:(NSPoint)point;
/* The items made again and placed for the view's size and what shows:
   by the layout with a data source, in the grid without one. */
- (void)_tileItems;
- (void)_tileDataSourceItems;
- (void)_tileContentItems;
@end
