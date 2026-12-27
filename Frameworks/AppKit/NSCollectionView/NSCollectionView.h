/* Copyright (c) 2009 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <AppKit/NSView.h>
#import <AppKit/NSCollectionViewItem.h>
#import <AppKit/NSCollectionViewLayout.h>

@class NSNib;
@protocol NSCollectionViewDataSource, NSCollectionViewDelegate;

typedef NS_OPTIONS(NSUInteger, NSCollectionViewScrollPosition) {
    NSCollectionViewScrollPositionNone = 0,
    NSCollectionViewScrollPositionTop = 1 << 0,
    NSCollectionViewScrollPositionCenteredVertically = 1 << 1,
    NSCollectionViewScrollPositionBottom = 1 << 2,
    NSCollectionViewScrollPositionNearestHorizontalEdge = 1 << 9,
    NSCollectionViewScrollPositionLeft = 1 << 3,
    NSCollectionViewScrollPositionCenteredHorizontally = 1 << 4,
    NSCollectionViewScrollPositionRight = 1 << 5,
    NSCollectionViewScrollPositionLeadingEdge = 1 << 6,
    NSCollectionViewScrollPositionTrailingEdge = 1 << 7,
    NSCollectionViewScrollPositionNearestVerticalEdge = 1 << 8,
};

@interface NSCollectionView : NSView {
    NSArray *_content;
    NSCollectionViewItem *_itemPrototype;
    BOOL _isSelectable;
    NSSize _minItemSize;
    NSSize _maxItemSize;
    NSUInteger _maxNumberOfRows;
    NSUInteger _maxNumberOfColumns;
    NSArray *_backgroundColors;
    BOOL _allowsMultipleSelection;
    NSIndexSet *_selectionIndexes;
}

@property (strong) NSArray *content;
@property (strong) NSCollectionViewItem *itemPrototype;

- (BOOL)isSelectable;

@property NSSize minItemSize;
@property NSSize maxItemSize;

@property NSUInteger maxNumberOfRows;
@property NSUInteger maxNumberOfColumns;

@property (strong) NSArray *backgroundColors;
@property BOOL allowsMultipleSelection;
/* Whether the user may leave no item selected (YES until set). */
@property BOOL allowsEmptySelection;
@property (strong) NSIndexSet *selectionIndexes;

- (void)setContent:(NSArray *)value;
- (void)setItemPrototype:(NSCollectionViewItem *)value;
- (void)setSelectable:(BOOL)value;

- (void)setMinItemSize:(NSSize)value;
- (void)setMaxItemSize:(NSSize)value;
- (void)setMaxNumberOfRows:(NSUInteger)value;
- (void)setMaxNumberOfColumns:(NSUInteger)value;

- (void)setBackgroundColors:(NSArray *)value;
- (void)setAllowsMultipleSelection:(BOOL)value;
- (void)setSelectionIndexes:(NSIndexSet *)value;

@property (readonly, getter=isFirstResponder) BOOL firstResponder;
- (NSCollectionViewItem *)newItemForRepresentedObject:object;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isSelectable) BOOL selectable;

/* Every item selected, or none, as the user would (API 10.11). */
@end

NS_ASSUME_NONNULL_BEGIN

/* The collection view with a data source (API 19): its items by section
   and index path, made from registered classes or nibs, placed by its
   layout. */
@interface NSCollectionView (NSCollectionViewDataSourceItems)
@property (nullable, assign) id<NSCollectionViewDataSource> dataSource;
@property (nullable, assign) id<NSCollectionViewDelegate> delegate;
@property (nullable, strong) NSCollectionViewLayout *collectionViewLayout;
@property (readonly) NSInteger numberOfSections;
- (NSInteger)numberOfItemsInSection:(NSInteger)section;
- (void)reloadData;
- (void)registerClass:(nullable Class)itemClass forItemWithIdentifier:(NSUserInterfaceItemIdentifier)identifier;
- (void)registerNib:(nullable NSNib *)nib forItemWithIdentifier:(NSUserInterfaceItemIdentifier)identifier;
- (__kindof NSCollectionViewItem *)makeItemWithIdentifier:(NSUserInterfaceItemIdentifier)identifier forIndexPath:(NSIndexPath *)indexPath;
- (nullable NSCollectionViewItem *)itemAtIndexPath:(NSIndexPath *)indexPath;
- (nullable NSCollectionViewItem *)itemAtIndex:(NSUInteger)index;
- (nullable NSIndexPath *)indexPathForItem:(NSCollectionViewItem *)item;
@property (readonly, strong) NSArray<NSCollectionViewItem *> *visibleItems;
@property (readonly, strong) NSSet<NSIndexPath *> *indexPathsForVisibleItems;
- (nullable NSCollectionViewLayoutAttributes *)layoutAttributesForItemAtIndexPath:(NSIndexPath *)indexPath;
- (NSRect)frameForItemAtIndex:(NSUInteger)index;
@property (copy) NSSet<NSIndexPath *> *selectionIndexPaths;
/* Selected or deselected by the program: the delegate is not told. */
- (void)selectItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths scrollPosition:(NSCollectionViewScrollPosition)scrollPosition;
- (void)deselectItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths;
- (void)scrollToItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths scrollPosition:(NSCollectionViewScrollPosition)scrollPosition;
/* Updates (API 19, 10.11): deletions, reloads and the sources of moves by
   the index paths before the batch, insertions and the destinations of
   moves by those after it; the data source's counts are asked again when
   the batch (or the one call) ends. */
- (void)insertItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths API_AVAILABLE(macos(10.11));
- (void)deleteItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths API_AVAILABLE(macos(10.11));
- (void)reloadItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths API_AVAILABLE(macos(10.11));
- (void)moveItemAtIndexPath:(NSIndexPath *)indexPath toIndexPath:(NSIndexPath *)newIndexPath API_AVAILABLE(macos(10.11));
- (void)performBatchUpdates:(void (NS_NOESCAPE ^ _Nullable)(void))updates completionHandler:(void (^ _Nullable)(BOOL finished))completionHandler API_AVAILABLE(macos(10.11));
@end

@protocol NSCollectionViewDataSource <NSObject>
@required
- (NSInteger)collectionView:(NSCollectionView *)collectionView numberOfItemsInSection:(NSInteger)section;
- (NSCollectionViewItem *)collectionView:(NSCollectionView *)collectionView itemForRepresentedObjectAtIndexPath:(NSIndexPath *)indexPath;
@optional
- (NSInteger)numberOfSectionsInCollectionView:(NSCollectionView *)collectionView;
- (NSView *)collectionView:(NSCollectionView *)collectionView viewForSupplementaryElementOfKind:(NSCollectionViewSupplementaryElementKind)kind atIndexPath:(NSIndexPath *)indexPath;
@end

/* The user's selection (API 10.11): asked and told only when the user
   selects; each "should" method may return fewer index paths. */
@protocol NSCollectionViewDelegate <NSObject>
@optional
- (NSSet<NSIndexPath *> *)collectionView:(NSCollectionView *)collectionView shouldChangeItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths toHighlightState:(NSCollectionViewItemHighlightState)highlightState API_AVAILABLE(macos(10.11));
- (void)collectionView:(NSCollectionView *)collectionView didChangeItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths toHighlightState:(NSCollectionViewItemHighlightState)highlightState API_AVAILABLE(macos(10.11));
- (NSSet<NSIndexPath *> *)collectionView:(NSCollectionView *)collectionView shouldSelectItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths API_AVAILABLE(macos(10.11));
- (NSSet<NSIndexPath *> *)collectionView:(NSCollectionView *)collectionView shouldDeselectItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths API_AVAILABLE(macos(10.11));
- (void)collectionView:(NSCollectionView *)collectionView didSelectItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths;
- (void)collectionView:(NSCollectionView *)collectionView didDeselectItemsAtIndexPaths:(NSSet<NSIndexPath *> *)indexPaths;
@end

@protocol NSCollectionViewDelegateFlowLayout <NSCollectionViewDelegate>
@optional
- (NSSize)collectionView:(NSCollectionView *)collectionView layout:(NSCollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath;
@end

/* An item's place: its section and its index in it. */
@interface NSIndexPath (NSCollectionViewAdditions)
+ (NSIndexPath *)indexPathForItem:(NSInteger)item inSection:(NSInteger)section;
@property (readonly) NSInteger item;
@property (readonly) NSInteger section;
@end

/* Selecting every item, or none (the Select All and Deselect All commands). */
@interface NSCollectionView (NSCollectionViewUserSelection)
- (void)selectAll:(id)sender;
- (void)deselectAll:(id)sender;
@end

NS_ASSUME_NONNULL_END
