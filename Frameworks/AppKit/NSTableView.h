/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors
                 2009 Markus Hitter <mah@jump-ing.de>

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

/*
 * Subclassing notes:
 *
 * NSTableView maintains a cache for the height of each of the rows,
 * even if this array is set to all equal values by sending -setRowHeight.
 * To make sure your subclass does not invalidate this cache you have three choices:
 *
 * 1. Don't override -noteNumberOfRowsChanged or -noteHeightOfRowsWithIndexesChanged:
 *    and send them to self where appropriate (and let the cache do it's work).
 *
 * 2. Override -noteNumberOfRowsChanged, but send something like
 *      [super noteHeightOfRowsWithIndexesChanged:[NSIndexSet
 *          indexSetWithIndexesInRange:NSMakeRange(0, <rowCount>)]];
 *    each time the number of rows has changed. Or, send it to
 *    super before doing any size calculations.
 *
 *    If overriding -noteHeightOfRowsWithIndexesChanged:, send
 *    that to super before doing any display size calculations.
 *
 * 3. Override -noteNumberOfRowsChanged, but also override -rectOfRow:,
 *    -rectOfColumn:, -rowInRect:, -columnsInRect:, -setRowHeight:,
 *    -frameOfCellAtColumn:row: and -noteHeightOfRowsWithIndexesChanged:,
 *    i.e. replace everything using the cache.
 */

#import <AppKit/NSControl.h>
#import <Foundation/NSNotification.h>
#import <AppKit/NSDragging.h>
#import <AppKit/NSDraggingItem.h>

@class NSTableHeaderView, NSTableColumn, NSTableRowView, NSNib, NSImage, NSSortDescriptor;

APPKIT_EXPORT NSNotificationName const NSTableViewSelectionIsChangingNotification NS_SWIFT_NAME(NSTableView.selectionIsChangingNotification);
APPKIT_EXPORT NSNotificationName const NSTableViewSelectionDidChangeNotification NS_SWIFT_NAME(NSTableView.selectionDidChangeNotification);
APPKIT_EXPORT NSNotificationName const NSTableViewColumnDidMoveNotification NS_SWIFT_NAME(NSTableView.columnDidMoveNotification);
APPKIT_EXPORT NSNotificationName const NSTableViewColumnDidResizeNotification NS_SWIFT_NAME(NSTableView.columnDidResizeNotification);

typedef NS_OPTIONS(NSUInteger, NSTableViewGridLineStyle) {
    NSTableViewGridNone = 0,
    NSTableViewSolidVerticalGridLineMask = 1 << 0,
    NSTableViewSolidHorizontalGridLineMask = 1 << 1,
    NSTableViewDashedHorizontalGridLineMask = 1 << 3,
};

typedef NS_ENUM(NSInteger, NSTableViewSelectionHighlightStyle) {
    NSTableViewSelectionHighlightStyleNone = -1,
    NSTableViewSelectionHighlightStyleRegular = 0,
    NSTableViewSelectionHighlightStyleSourceList = 1,
};

typedef NS_ENUM(NSInteger, NSTableViewDraggingDestinationFeedbackStyle) {
    NSTableViewDraggingDestinationFeedbackStyleNone = -1,
    NSTableViewDraggingDestinationFeedbackStyleRegular = 0,
    NSTableViewDraggingDestinationFeedbackStyleSourceList = 1,
    NSTableViewDraggingDestinationFeedbackStyleGap = 2,
};

typedef NS_OPTIONS(NSUInteger, NSTableViewAnimationOptions) {
    NSTableViewAnimationEffectNone = 0x0,
    NSTableViewAnimationEffectFade = 0x1,
    NSTableViewAnimationEffectGap = 0x2,
    NSTableViewAnimationSlideUp = 0x10,
    NSTableViewAnimationSlideDown = 0x20,
    NSTableViewAnimationSlideLeft = 0x30,
    NSTableViewAnimationSlideRight = 0x40,
};

APPKIT_EXPORT NSString *const NSTableViewRowViewKey;

typedef enum {
    NSTableViewDropOn,
    NSTableViewDropAbove
} NSTableViewDropOperation;

typedef NS_ENUM(NSUInteger, NSTableViewColumnAutoresizingStyle) {
    NSTableViewNoColumnAutoresizing = 0,
    NSTableViewUniformColumnAutoresizingStyle,
    NSTableViewSequentialColumnAutoresizingStyle,
    NSTableViewReverseSequentialColumnAutoresizingStyle,
    NSTableViewLastColumnOnlyAutoresizingStyle,
    NSTableViewFirstColumnOnlyAutoresizingStyle
};

@interface NSTableView : NSControl {
    id _target;
    SEL _action;
    SEL _doubleAction;

    id _delegate;
    id _dataSource;

    NSTableHeaderView *_headerView;
    NSView *_cornerView;
    NSMutableArray *_tableColumns;

    NSInteger _rowHeightsCount;
    float *_rowHeights;
    CGFloat _standardRowHeight;
    NSColor *_backgroundColor;
    NSColor *_gridColor;
    BOOL _allowsColumnReordering;
    BOOL _allowsColumnResizing;
    BOOL _autoresizesAllColumnsToFit;
    BOOL _allowsMultipleSelection;
    BOOL _allowsEmptySelection;
    BOOL _allowsColumnSelection;
    NSSize _intercellSpacing;

    BOOL _alternatingRowBackground;
    unsigned int _gridStyleMask;
    NSTableViewSelectionHighlightStyle _selectionHighlightStyle;

    // temp ivars
    NSMutableArray *_selectedColumns;
    NSIndexSet *_selectedRowIndexes;
    int _clickedColumn, _clickedRow;
    int _editedColumn, _editedRow;
    NSInteger _numberOfRows;
    id _editingCell;
    NSRect _editingFrame, _editingBorder;
    NSArray *_sortDescriptors;

    int _draggingRow;

    // view-based tables
    NSMutableDictionary *_rowViews;
    NSMutableDictionary *_reusableViews;
    NSMutableDictionary *_registeredNibs;
    NSInteger _updateLevel;
    BOOL _floatsGroupRows;
    BOOL _usesAutomaticRowHeights;
    NSInteger _rowSizeStyle;
}

@property SEL doubleAction;

@property (assign) id dataSource;
@property (assign) id delegate;

@property (strong) NSView *headerView;
@property (strong) NSView *cornerView;

@property CGFloat rowHeight;
@property NSSize intercellSpacing;
@property (strong) NSColor *backgroundColor;
@property (strong) NSColor *gridColor;
@property (copy) NSString *autosaveName;

@property BOOL drawsGrid;
@property BOOL allowsColumnReordering;
@property BOOL allowsColumnResizing;
@property BOOL autoresizesAllColumnsToFit;
@property BOOL allowsMultipleSelection;
@property BOOL allowsEmptySelection;
@property BOOL allowsColumnSelection;
@property BOOL autosaveTableColumns;

@property BOOL usesAlternatingRowBackgroundColors;
@property NSTableViewGridLineStyle gridStyleMask;
@property NSTableViewSelectionHighlightStyle selectionHighlightStyle;

@property (readonly) NSInteger numberOfRows;
@property (readonly) NSUInteger numberOfColumns;
@property (readonly, copy) NSArray<NSTableColumn *> *tableColumns;
- (NSInteger)columnWithIdentifier:(id)identifier;
- (NSTableColumn *)tableColumnWithIdentifier:identifier;

- (NSRect)rectOfRow:(NSInteger)row;
- (NSRect)rectOfColumn:(NSInteger)column;
- (NSRange)rowsInRect:(NSRect)rect;
- (NSRange)columnsInRect:(NSRect)rect;
- (NSInteger)rowAtPoint:(NSPoint)point;
- (NSInteger)columnAtPoint:(NSPoint)point;
- (NSRect)frameOfCellAtColumn:(NSInteger)column row:(NSInteger)row;

- (void)setDoubleAction:(SEL)action;

- (void)setDataSource:dataSource;
- (void)setDelegate:delegate;

- (void)setHeaderView:(NSTableHeaderView *)headerView;
- (void)setCornerView:(NSView *)view;

- (void)setRowHeight:(CGFloat)height;
- (void)setIntercellSpacing:(NSSize)size;
- (void)setBackgroundColor:(NSColor *)color;
- (void)setGridColor:(NSColor *)color;
- (void)setAutosaveName:(NSString *)name;

- (void)setDrawsGrid:(BOOL)flag;
- (void)setAllowsColumnReordering:(BOOL)flag;
- (void)setAllowsColumnResizing:(BOOL)flag;
- (void)setAutoresizesAllColumnsToFit:(BOOL)flag;
- (void)setAllowsMultipleSelection:(BOOL)flag;
- (void)setAllowsEmptySelection:(BOOL)flag;
- (void)setAllowsColumnSelection:(BOOL)flag;
- (void)setAutosaveTableColumns:(BOOL)flag;

- (void)setUsesAlternatingRowBackgroundColors:(BOOL)flag;
- (void)setGridStyleMask:(NSTableViewGridLineStyle)gridStyle;
- (void)setSelectionHighlightStyle:(NSTableViewSelectionHighlightStyle)value;

- (void)addTableColumn:(NSTableColumn *)column;
- (void)removeTableColumn:(NSTableColumn *)column;
- (void)moveColumn:(NSInteger)columnIndex toColumn:(NSInteger)newIndex;

@property (readonly) NSInteger editedRow;
@property (readonly) NSInteger editedColumn;
- (void)editColumn:(NSInteger)column row:(NSInteger)row withEvent:(NSEvent *)event select:(BOOL)select;

@property (readonly) NSInteger clickedRow;
@property (readonly) NSInteger clickedColumn;
@property (readonly) NSInteger selectedRow;
@property (readonly) NSInteger selectedColumn;
@property (readonly) NSInteger numberOfSelectedRows;
@property (readonly) NSInteger numberOfSelectedColumns;
- (BOOL)isColumnSelected:(NSInteger)row;
- (BOOL)isRowSelected:(NSInteger)row;
@property (readonly, strong) NSEnumerator *selectedRowEnumerator;
@property (readonly, strong) NSEnumerator *selectedColumnEnumerator;
@property (readonly, strong) NSIndexSet *selectedColumnIndexes;

- (void)selectRow:(NSInteger)row byExtendingSelection:(BOOL)extend;
- (void)selectColumn:(NSInteger)column byExtendingSelection:(BOOL)extend;
- (void)deselectRow:(NSInteger)row;
- (void)deselectColumn:(NSInteger)column;

- (void)selectAll:sender;
- (void)deselectAll:sender;

- (void)scrollRowToVisible:(NSInteger)index;
- (void)scrollColumnToVisible:(NSInteger)index;

- (void)noteNumberOfRowsChanged;
- (void)noteHeightOfRowsWithIndexesChanged:(NSIndexSet *)indexSet;
- (void)reloadData;
- (void)tile;

- (void)sizeLastColumnToFit;

- (void)highlightSelectionInClipRect:(NSRect)rect;

- (void)drawRow:(NSInteger)row clipRect:(NSRect)rect;
- (void)drawBackgroundInClipRect:(NSRect)rect;
- (void)drawGridInClipRect:(NSRect)rect;
- (NSCell *)preparedCellAtColumn:(NSInteger)columnNumber row:(NSInteger)row;

@property (readonly, strong) NSIndexSet *selectedRowIndexes;
- (void)selectRowIndexes:(NSIndexSet *)indexes byExtendingSelection:(BOOL)extend;

@property (copy) NSArray<NSSortDescriptor *> *sortDescriptors;
- (void)setSortDescriptors:(NSArray *)value;

/* View-based tables: the delegate gives a view for each cell
   (tableView:viewForTableColumn:row:), shown in a row view; views that
   scroll out are kept by identifier for makeViewWithIdentifier:owner:. */
- (id)makeViewWithIdentifier:(NSString *)identifier owner:(id)owner;
- (void)registerNib:(NSNib *)nib forIdentifier:(NSString *)identifier;
@property (readonly, copy) NSDictionary *registeredNibsByIdentifier;
- (id)viewAtColumn:(NSInteger)column row:(NSInteger)row makeIfNecessary:(BOOL)makeIfNecessary;
- (id)rowViewAtRow:(NSInteger)row makeIfNecessary:(BOOL)makeIfNecessary;
- (NSInteger)rowForView:(NSView *)view;
- (NSInteger)columnForView:(NSView *)view;
- (void)enumerateAvailableRowViewsUsingBlock:(void (^)(NSTableRowView *rowView, NSInteger row))handler;
@property BOOL floatsGroupRows;
@property BOOL usesAutomaticRowHeights;
@property NSInteger rowSizeStyle;
@property (readonly) NSInteger effectiveRowSizeStyle;

/* Changes to the rows, shown at endUpdates when inside an update. */
- (void)beginUpdates;
- (void)endUpdates;
- (void)insertRowsAtIndexes:(NSIndexSet *)indexes withAnimation:(NSTableViewAnimationOptions)animationOptions;
- (void)removeRowsAtIndexes:(NSIndexSet *)indexes withAnimation:(NSTableViewAnimationOptions)animationOptions;
- (void)moveRowAtIndex:(NSInteger)oldIndex toIndex:(NSInteger)newIndex;
- (void)reloadDataForRowIndexes:(NSIndexSet *)rowIndexes columnIndexes:(NSIndexSet *)columnIndexes;

@property NSTableViewColumnAutoresizingStyle columnAutoresizingStyle;
@property BOOL allowsTypeSelect;
- (NSImage *)indicatorImageInTableColumn:(NSTableColumn *)tableColumn;
- (void)setIndicatorImage:(NSImage *)image inTableColumn:(NSTableColumn *)tableColumn;

/* Whether the row actions of a row (swiped) are shown. */
@property BOOL rowActionsVisible;
- (void)setDropRow:(NSInteger)row dropOperation:(NSTableViewDropOperation)dropOperation;
@property (retain) NSTableColumn *highlightedTableColumn;
@end

/* The formal protocols of API 19 (all optional), beside the informal ones. */
@protocol NSTableViewDataSource <NSObject>
@optional
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView;
- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
- (void)tableView:(NSTableView *)tableView setObjectValue:(id)object forTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
- (void)tableView:(NSTableView *)tableView sortDescriptorsDidChange:(NSArray *)oldDescriptors;

/* Minkar: also from the informal protocol. */
@optional
- (BOOL)tableView:(NSTableView *)tableView writeRowsWithIndexes:(NSIndexSet *)indexes toPasteboard:(NSPasteboard *)pasteboard;
- (NSDragOperation)tableView:(NSTableView *)tableView validateDrop:(id<NSDraggingInfo>)draggingInfo proposedRow:(NSInteger)proposedRow proposedDropOperation:(NSTableViewDropOperation)dropOperation;
- (BOOL)tableView:(NSTableView *)tableView acceptDrop:(id<NSDraggingInfo>)draggingInfo row:(NSInteger)row dropOperation:(NSTableViewDropOperation)dropOperation;
@end

typedef NS_ENUM(NSInteger, NSTableViewRowActionEdge) {
    NSTableViewRowActionEdgeLeading,
    NSTableViewRowActionEdgeTrailing,
};

@class NSTableViewRowAction;

@protocol NSTableViewDelegate <NSObject>
@optional
- (NSArray<NSTableViewRowAction *> *)tableView:(NSTableView *)tableView rowActionsForRow:(NSInteger)row edge:(NSTableViewRowActionEdge)edge;
- (BOOL)tableView:(NSTableView *)tableView shouldSelectRow:(NSInteger)row;
- (void)tableView:(NSTableView *)tableView willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
- (void)tableView:(NSTableView *)tableView didClickTableColumn:(NSTableColumn *)tableColumn;
- (void)tableView:(NSTableView *)tableView mouseDownInHeaderOfTableColumn:(NSTableColumn *)tableColumn;
- (void)tableViewSelectionDidChange:(NSNotification *)notification;
- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
- (NSTableRowView *)tableView:(NSTableView *)tableView rowViewForRow:(NSInteger)row;
- (void)tableView:(NSTableView *)tableView didAddRowView:(NSTableRowView *)rowView forRow:(NSInteger)row;
- (void)tableView:(NSTableView *)tableView didRemoveRowView:(NSTableRowView *)rowView forRow:(NSInteger)row;
- (CGFloat)tableView:(NSTableView *)tableView heightOfRow:(NSInteger)row;
- (BOOL)tableView:(NSTableView *)tableView isGroupRow:(NSInteger)row;
- (BOOL)selectionShouldChangeInTableView:(NSTableView *)tableView;

/* Minkar: also from the informal protocol. */
@optional
- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
- (BOOL)tableView:(NSTableView *)tableView shouldSelectTableColumn:(NSTableColumn *)tableColumn;

/* Minkar: also from the informal protocol. */
@optional
- (void)tableViewSelectionIsChanging:(NSNotification *)note;
- (void)tableViewColumnDidMove:(NSNotification *)note;
- (void)tableViewColumnDidResize:(NSNotification *)note;
@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSTableView_dataSource)
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView;
- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
- (void)tableView:(NSTableView *)tableView setObjectValue:object forTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
- (BOOL)tableView:(NSTableView *)tableView writeRowsWithIndexes:(NSIndexSet *)indexes toPasteboard:(NSPasteboard *)pasteboard;
- (NSDragOperation)tableView:(NSTableView *)tableView validateDrop:(id<NSDraggingInfo>)draggingInfo proposedRow:(NSInteger)proposedRow proposedDropOperation:(NSTableViewDropOperation)dropOperation;
- (BOOL)tableView:(NSTableView *)tableView acceptDrop:(id<NSDraggingInfo>)draggingInfo row:(NSInteger)row dropOperation:(NSTableViewDropOperation)dropOperation;
@end
#endif

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSTableView_delegate)
- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
- (BOOL)selectionShouldChangeInTableView:(NSTableView *)tableView;
- (CGFloat)tableView:(NSTableView *)tableView heightOfRow:(NSInteger)row;
- (BOOL)tableView:(NSTableView *)tableView shouldSelectRow:(NSInteger)row;
- (BOOL)tableView:(NSTableView *)tableView shouldSelectTableColumn:(NSTableColumn *)tableColumn;
- (void)tableView:(NSTableView *)tableView mouseDownInHeaderOfTableColumn:(NSTableColumn *)tableColumn;
- (void)tableView:(NSTableView *)tableView willDisplayCell:cell forTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
@end
#endif

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSTableView_notifications)
- (void)tableViewSelectionIsChanging:(NSNotification *)note;
- (void)tableViewSelectionDidChange:(NSNotification *)note;
- (void)tableViewColumnDidMove:(NSNotification *)note;
- (void)tableViewColumnDidResize:(NSNotification *)note;
@end
#endif

/* Minkar: the table's style (API 11.0) and the dragging source's
   operations (API 10.4, 10.7). */
typedef NS_ENUM(NSInteger, NSTableViewStyle) {
    NSTableViewStyleAutomatic = 0,
    NSTableViewStyleFullWidth = 1,
    NSTableViewStyleInset = 2,
    NSTableViewStyleSourceList = 3,
    NSTableViewStylePlain = 4,
};

@interface NSTableView (MinkarTableExtras)
@property NSTableViewStyle style;
@property (readonly) NSTableViewStyle effectiveStyle;
- (void)setDraggingSourceOperationMask:(NSDragOperation)mask forLocal:(BOOL)isLocal;
- (NSDragOperation)draggingSourceOperationMaskForLocal:(BOOL)isLocal;
- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context;
- (void)draggingSession:(NSDraggingSession *)session willBeginAtPoint:(NSPoint)screenPoint;
- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)screenPoint operation:(NSDragOperation)operation;
@end
