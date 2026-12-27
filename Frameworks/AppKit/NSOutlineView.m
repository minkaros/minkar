/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSTableRowView.h>
#import <sys/param.h>
#import <AppKit/NSOutlineView.h>
#import <AppKit/NSTreeController.h>
#import "NSKeyValueBinding/NSObject+BindingSupport.h"
#import <objc/runtime.h>
#import <AppKit/NSInterfaceStyle.h>
#import <AppKit/NSGraphicsStyle.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSImageCell.h>
#import <AppKit/NSTextFieldCell.h>
#import <AppKit/NSTableColumn.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSButtonCell.h>
#import <AppKit/NSGraphicsContextFunctions.h>
#import <Foundation/NSKeyedArchiver.h>
#import <AppKit/NSRaise.h>

NSString * const NSOutlineViewItemWillExpandNotification=@"NSOutlineViewItemWillExpandNotification";
NSString * const NSOutlineViewItemDidExpandNotification=@"NSOutlineViewItemDidExpandNotification";
NSString * const NSOutlineViewItemWillCollapseNotification=@"NSOutlineViewItemWillCollapseNotification";
NSString * const NSOutlineViewItemDidCollapseNotification=@"NSOutlineViewItemDidCollapseNotification";

NSString * const NSOutlineViewColumnDidMoveNotification=@"NSOutlineViewColumnDidMoveNotification";
NSString * const NSOutlineViewColumnDidResizeNotification=@"NSOutlineViewColumnDidResizeNotification";

NSString * const NSOutlineViewSelectionDidChangeNotification=@"NSOutlineViewSelectionDidChangeNotification";
NSString * const NSOutlineViewSelectionIsChangingNotification=@"NSOutlineViewSelectionIsChangingNotification";
/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause).
   MINKAR-INTERFACE-UNSOURCED: the string; the documentation gives the
   name, not the string. It holds its own name. See Docs/Licensing.md. */
NSString * const NSOutlineViewDisclosureButtonKey=@"NSOutlineViewDisclosureButtonKey";

// We probably don't want this public, but NSOutlineView needs it, and it would prove invaluable to
// other subclasses of NSTableView.
@interface NSTableView(NSTableView_notifications)

-(BOOL)delegateShouldSelectTableColumn:(NSTableColumn *)tableColumn ;
-(BOOL)delegateShouldSelectRow:(NSInteger)row;
-(BOOL)delegateShouldEditTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
-(BOOL)delegateSelectionShouldChange;
-(void)noteSelectionIsChanging;
-(void)noteSelectionDidChange;
-(void)noteColumnDidResizeWithOldWidth:(CGFloat)oldWidth;
-(void)_saveTableColumns;
-(id)dataSourceObjectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
-(BOOL)dataSourceCanSetObjectValue;
-(void)dataSourceSetObjectValue:(id)object forTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;

-(void)drawHighlightedSelectionForColumn:(NSInteger)column row:(NSInteger)row inRect:(NSRect)rect;

@end

@interface NSTableView (NSViewBasedHooks)
-(BOOL)_isViewBased;
-(NSView *)_delegateViewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row;
-(NSTableRowView *)_delegateRowViewForRow:(NSInteger)row;
-(BOOL)_delegateIsGroupRow:(NSInteger)row;
-(BOOL)_dataSourceHasObjectValues;
-(void)_delegateDidAddRowView:(NSTableRowView *)rowView forRow:(NSInteger)row;
-(void)_delegateDidRemoveRowView:(NSTableRowView *)rowView forRow:(NSInteger)row;
@end

/* An outline view whose content is bound (to a tree
   controller's arranged objects): its items are the tree's nodes, a
   column's value its value binding's key path (after arrangedObjects) on
   the node's object, as on the reference. */
@interface _NSOutlineTreeAdapter : NSObject {
@public
    NSOutlineView *_outline;   /* not retained: the outline holds this */
}
@end

@implementation _NSOutlineTreeAdapter

- (id)_root {
    id binder = [_outline _binderForBinding:@"content"];
    id destination = [binder valueForKey:@"destination"];
    NSString *keyPath = [binder valueForKey:@"keyPath"];

    return (destination != nil && keyPath != nil) ? [destination valueForKeyPath:keyPath] : nil;
}

- (NSArray *)_childrenOf:(id)item {
    id node = item != nil ? item : [self _root];

    return [node respondsToSelector:@selector(childNodes)] ? [node childNodes] : nil;
}

- (NSInteger)outlineView:(NSOutlineView *)outline numberOfChildrenOfItem:(id)item {
    return [[self _childrenOf:item] count];
}

- (id)outlineView:(NSOutlineView *)outline child:(NSInteger)index ofItem:(id)item {
    NSArray *children = [self _childrenOf:item];

    return index < (NSInteger)[children count] ? [children objectAtIndex:index] : nil;
}

- (BOOL)outlineView:(NSOutlineView *)outline isItemExpandable:(id)item {
    return [item respondsToSelector:@selector(isLeaf)] ? ![item isLeaf] : NO;
}

static NSString *columnValueKeyPath(NSTableColumn *column) {
    id binder = [column _binderForBinding:@"value"];
    NSString *keyPath = [binder valueForKey:@"keyPath"];
    NSRange dot;

    if(keyPath == nil)
        return nil;
    dot = [keyPath rangeOfString:@"."];
    return dot.location != NSNotFound ? [keyPath substringFromIndex:NSMaxRange(dot)] : nil;
}

- (id)outlineView:(NSOutlineView *)outline objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item {
    NSString *keyPath = columnValueKeyPath(column);
    id object = [item respondsToSelector:@selector(representedObject)] ? [item representedObject] : item;

    /* A column with no value binding (a view-based outline's: its cell
       views bind objectValue.name...): the node's object itself, as on
       the reference. */
    return keyPath != nil ? [object valueForKeyPath:keyPath] : object;
}

- (void)outlineView:(NSOutlineView *)outline setObjectValue:(id)value forTableColumn:(NSTableColumn *)column byItem:(id)item {
    NSString *keyPath = columnValueKeyPath(column);
    id object = [item respondsToSelector:@selector(representedObject)] ? [item representedObject] : item;

    if(keyPath != nil)
        [object setValue:value forKeyPath:keyPath];
}

@end

static char treeAdapterKey;

/* The data source, or the bound content's adapter. */
@interface NSTableView (MinkarDataSourceStore)
-(void)_storeDataSource:dataSource;
@end

static id outlineSource(NSOutlineView *self) {
    id source = [self dataSource];
    _NSOutlineTreeAdapter *adapter;

    /* Minkar: with its content bound, the outline's items and values
       come from the binding even when it has a data source (which is
       still asked for drag and drop and the rest), as on the reference:
       a tree controller set as the data source answers 0 children. */
    if([self _binderForBinding:@"content"] == nil)
        return source;
    adapter = objc_getAssociatedObject(self, &treeAdapterKey);
    if(adapter == nil) {
        adapter = [[[_NSOutlineTreeAdapter alloc] init] autorelease];
        adapter->_outline = self;
        objc_setAssociatedObject(self, &treeAdapterKey, adapter, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return adapter;
}

@interface NSTableView (NSOutlineViewBindings)
-(void)_establishBindingsWithDestinationIfUnbound:(id)destination;
-(id)_replacementKeyPathForBinding:(id)binding;
@end

/* An outline view's drop target, kept beside the view (see
   setDropItem:dropChildIndex:). */
@interface _NSOutlineDropTarget : NSObject {
@public
    id _proposedItem, _item;
    NSInteger _proposedIndex, _index;
    BOOL _shown;
}
@end

@implementation _NSOutlineDropTarget

-(void)dealloc {
    [_proposedItem release];
    [_item release];
    [super dealloc];
}

-(void)setProposedItem:(id)item index:(NSInteger)index {
    [item retain];
    [_proposedItem release];
    _proposedItem=item;
    _proposedIndex=index;
}

-(void)setItem:(id)item index:(NSInteger)index {
    [item retain];
    [_item release];
    _item=item;
    _index=index;
}

@end

@implementation NSOutlineView

/* Bound to a tree controller (through a column), an outline binds its
   content, sort descriptors and selection by index paths, as on the
   reference (a table binds selectionIndexes, which a tree controller has
   not). */
-(void)_establishBindingsWithDestinationIfUnbound:(id)destination {
   if([destination isKindOfClass:[NSTreeController class]]){
    if([[self _allUsedBinders] count]==0){
     [self bind:@"content" toObject:destination withKeyPath:@"arrangedObjects" options:nil];
     [self bind:@"sortDescriptors" toObject:destination withKeyPath:@"sortDescriptors" options:nil];
     [self bind:NSSelectionIndexPathsBinding toObject:destination withKeyPath:@"selectionIndexPaths" options:nil];
    }
    return;
   }
   [super _establishBindingsWithDestinationIfUnbound:destination];
}

-(id)_replacementKeyPathForBinding:(id)binding {
   if([binding isEqual:NSSelectionIndexPathsBinding])
    return @"_selectionIndexPaths";
   return [super _replacementKeyPathForBinding:binding];
}

+(NSSet *)keyPathsForValuesAffecting_selectionIndexPaths {
   return [NSSet setWithObject:@"selectedRowIndexes"];
}

/* The selected rows' nodes' index paths. */
-(NSArray *)_selectionIndexPaths {
   NSMutableArray *paths=[NSMutableArray array];
   NSIndexSet     *rows=[self selectedRowIndexes];

   for(NSUInteger row=[rows firstIndex];row!=NSNotFound;row=[rows indexGreaterThanIndex:row]){
    id item=[self itemAtRow:row];

    if([item respondsToSelector:@selector(indexPath)])
     [paths addObject:[item indexPath]];
   }
   return paths;
}

/* Each path's node selected, its ancestors expanded to show it. */
-(void)set_selectionIndexPaths:(NSArray *)paths {
   id               binder=[self _binderForBinding:@"content"];
   id               destination=[binder valueForKey:@"destination"];
   NSString        *keyPath=[binder valueForKey:@"keyPath"];
   id               root=(destination!=nil && keyPath!=nil)?[destination valueForKeyPath:keyPath]:nil;
   NSMutableIndexSet *rows=[NSMutableIndexSet indexSet];

   if(![paths isKindOfClass:[NSArray class]])
    paths=nil;
   for(NSIndexPath *path in paths){
    id node=[root respondsToSelector:@selector(descendantNodeAtIndexPath:)]?[root descendantNodeAtIndexPath:path]:nil;
    NSMutableArray *ancestors=[NSMutableArray array];
    NSInteger row;

    if(node==nil)
     continue;
    for(id parent=[node parentNode];parent!=nil && parent!=root;parent=[parent parentNode])
     [ancestors insertObject:parent atIndex:0];
    for(id parent in ancestors)
     [self expandItem:parent];
    if((row=[self rowForItem:node])>=0)
     [rows addIndex:row];
   }
   if(![rows isEqualToIndexSet:[self selectedRowIndexes]])
    [self selectRowIndexes:rows byExtendingSelection:NO];
}


static inline BOOL isItemExpanded(NSOutlineView *self,id item){
   return (BOOL)((unsigned)NSMapGet(self->_itemToExpansionState, item));
}

static inline NSInteger numberOfChildrenOfItemAndReload(NSOutlineView *self,id item,BOOL reload){
   NSInteger result;

   if(!reload)
    result=(int)NSMapGet(self->_itemToNumberOfChildren,item);
   else {
    result=[outlineSource(self) outlineView:self numberOfChildrenOfItem:item];

    NSMapInsert(self->_itemToNumberOfChildren,item,(void *)result);
   }

   return result;
}

static inline id childOfItemAtIndex(NSOutlineView *self,id item,int index){
#if 1
   //NSLog(@"%s %d",__FILE__,__LINE__);
   id result=[outlineSource(self) outlineView:self child:index ofItem:item];

   //NSLog(@"item %@ child %d = %@",item,index,result);

   return result;
#else // broken
   if(item==nil)
    return [outlineSource(self) outlineView:self child:index ofItem:item];
   else {
    int row=(int)NSMapGet(self->_itemToRow,item);

    return (id)NSMapGet(self->_rowToItem,(void *)(row+1+index));
   }
#endif
}

-(void)encodeWithCoder:(NSCoder *)coder {
    NSUnimplementedMethod();
}

-(void)invalidateRowCache {
    _numberOfCachedRows = 0;
}

-initWithCoder:(NSCoder *)coder {
   [super initWithCoder:coder];

   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;

    _rowToItem=NSCreateMapTable(NSIntegerMapKeyCallBacks, NSNonOwnedPointerMapValueCallBacks, 0);
    _itemToRow = NSCreateMapTable(NSNonOwnedPointerOrNullMapKeyCallBacks, NSIntegerMapValueCallBacks, 0);
    _itemToParent=NSCreateMapTable(NSNonOwnedPointerOrNullMapKeyCallBacks, NSNonOwnedPointerMapValueCallBacks, 0);
    _itemToLevel = NSCreateMapTable(NSNonOwnedPointerOrNullMapKeyCallBacks, NSIntegerMapValueCallBacks, 0);
    _itemToExpansionState = NSCreateMapTable(NSNonOwnedPointerOrNullMapKeyCallBacks, NSIntegerMapValueCallBacks, 0);
    _itemToNumberOfChildren = NSCreateMapTable(NSNonOwnedPointerOrNullMapKeyCallBacks, NSIntegerMapValueCallBacks, 0);

    _markerCell = [[NSButtonCell alloc] initImageCell:nil];
    [_markerCell setBezelStyle:NSDisclosureBezelStyle];

    [self setIndentationPerLevel:_standardRowHeight];   // square it off

    [self setIndentationMarkerFollowsCell:YES];
    [self setAutoresizesOutlineColumn:YES];
    [self setAutosaveExpandedItems:NO];

    _editingCellPadding = 10.0;

    [self invalidateRowCache];

    /* Minkar: an outline view archived without columns (the app adds
       them, and sets the outline column, in code: Cyberduck's browser)
       has none yet. */
    if([[self tableColumns] count]>0)
     _outlineTableColumn=[[[self tableColumns] objectAtIndex:0] retain];
   }
    else {
        [NSException raise:NSInvalidArgumentException format:@"-[%@ %s] is not implemented for coder %@",[self class],sel_getName(_cmd),coder];
    }
    return self;
}

-(id)initWithFrame:(NSRect)frame {
   [super initWithFrame:frame];
    _rowToItem = NSCreateMapTable(NSIntegerMapKeyCallBacks, NSNonOwnedPointerMapValueCallBacks, 0);
    _itemToRow = NSCreateMapTable(NSNonOwnedPointerOrNullMapKeyCallBacks, NSIntegerMapValueCallBacks, 0);
    _itemToParent=NSCreateMapTable(NSNonOwnedPointerOrNullMapKeyCallBacks, NSNonOwnedPointerMapValueCallBacks, 0);
    _itemToLevel = NSCreateMapTable(NSNonOwnedPointerOrNullMapKeyCallBacks, NSIntegerMapValueCallBacks, 0);
    _itemToExpansionState = NSCreateMapTable(NSNonOwnedPointerOrNullMapKeyCallBacks, NSIntegerMapValueCallBacks, 0);
    _itemToNumberOfChildren = NSCreateMapTable(NSNonOwnedPointerOrNullMapKeyCallBacks, NSIntegerMapValueCallBacks, 0);

    _markerCell = [[NSButtonCell alloc] initImageCell:nil];
    [_markerCell setBezelStyle:NSDisclosureBezelStyle];

    [self setIndentationPerLevel:_standardRowHeight];   // square it off

    [self setIndentationMarkerFollowsCell:YES];
    [self setAutoresizesOutlineColumn:YES];
    [self setAutosaveExpandedItems:NO];

    _editingCellPadding = 10.0;

    [self invalidateRowCache];

    return self;
}

-(void)dealloc {
    NSFreeMapTable(_rowToItem);
    NSFreeMapTable(_itemToRow);
    NSFreeMapTable(_itemToParent);
    NSFreeMapTable(_itemToLevel);
    NSFreeMapTable(_itemToExpansionState);
    NSFreeMapTable(_itemToNumberOfChildren);

    [_markerCell release];
    [_outlineTableColumn release];

    [super dealloc];
}

- (NSTableColumn *)outlineTableColumn
{
    return _outlineTableColumn;
}

-itemAtRow:(NSInteger)row {
    return (id)NSMapGet(_rowToItem, (void *)row);
}

-(NSInteger)rowForItem:(id)item {
    return (int)NSMapGet(_itemToRow, item);
}

-parentForItem:item {
    return NSMapGet(_itemToParent, item);
}

- (BOOL)isExpandable:(id)item
{
    return [outlineSource(self) outlineView:self isItemExpandable:item];
}

-(NSInteger)levelForItem:(id)item {
    unsigned level = (unsigned)NSMapGet(_itemToLevel, item);
    return level;
}

-(NSInteger)levelForRow:(NSInteger)row {
    return [self levelForItem:[self itemAtRow:row]];
}

- (BOOL)isItemExpanded:(id)item
{
    return isItemExpanded(self,item);
}

-(CGFloat)indentationPerLevel {
    return _indentationPerLevel;
}

- (BOOL)autoresizesOutlineColumn
{
    return _autoresizesOutlineColumn;
}

- (BOOL)indentationMarkerFollowsCell
{
    return _indentationMarkerFollowsCell;
}

-(BOOL)autosaveExpandedItems {
    return _autosaveExpandedItems;
}

- (void)setOutlineTableColumn:(NSTableColumn *)tableColumn
{
    [_outlineTableColumn release];
    _outlineTableColumn = [tableColumn retain];
}

-(void)setIndentationPerLevel:(CGFloat)value {
    _indentationPerLevel = value;
}

- (void)setAutoresizesOutlineColumn:(BOOL)flag
{
    _autoresizesOutlineColumn = flag;
}

- (void)setIndentationMarkerFollowsCell:(BOOL)flag
{
    _indentationMarkerFollowsCell = flag;
}

-(void)setAutosaveExpandedItems:(BOOL)flag {
    _autosaveExpandedItems = flag;
}

-(BOOL)_delayResizeButExpandItem:(id)item expandChildren:(BOOL)expandChildren {
   BOOL noteNumberOfRowsChanged=NO;
    BOOL expandThisItem = (item != nil);

    /* nil is the root: nothing to expand itself, its children may be
       (expandItem:nil expandChildren:YES opens the whole tree, as on the
       reference). */
    if(item != nil && ![self isExpandable:item])
     return YES;

    if ([_delegate respondsToSelector:@selector(outlineView:shouldExpandItem:)])
        if ([_delegate outlineView:self shouldExpandItem:item] == NO)
            expandThisItem = NO;

    if (expandThisItem) {
        NSDictionary *userInfo=[NSDictionary dictionaryWithObjectsAndKeys:item,@"NSObject",nil];
        [[NSNotificationCenter defaultCenter] postNotificationName:NSOutlineViewItemWillExpandNotification
                                                            object:self
                                                          userInfo:userInfo];

        NSMapInsert(_itemToExpansionState, item, (void *)YES);

        [self invalidateRowCache];
        noteNumberOfRowsChanged=YES;

        [[NSNotificationCenter defaultCenter] postNotificationName:NSOutlineViewItemDidExpandNotification
                                                            object:self
                                                          userInfo:userInfo];
    }

    if (expandChildren) {
        int i,numberOfChildren=numberOfChildrenOfItemAndReload(self,item,YES);

        for (i = 0; i < numberOfChildren; ++i) {
            id child = [outlineSource(self) outlineView:self child:i ofItem:item];

            if([self _delayResizeButExpandItem:child expandChildren:YES])
             noteNumberOfRowsChanged=YES;
        }
    }

    return YES;
}

-_objectValueForTableColumn:(NSTableColumn *)column byItem:(id)item {
   if([outlineSource(self) respondsToSelector:@selector(outlineView:objectValueForTableColumn:byItem:)])
    return [outlineSource(self) outlineView:self objectValueForTableColumn:column byItem:item];

// FIXME: Does it actually send this to the delegate too?
   if([_delegate respondsToSelector:@selector(outlineView:objectValueForTableColumn:byItem:)])
   return [_delegate outlineView:self objectValueForTableColumn:column byItem:item];

   return nil;
}

-(void)_tightenUpColumn:(NSTableColumn *)column forItem:(id)item {
   float minWidth=[column width],width;
   int   rootLevel=[self levelForItem:item];
   NSInteger   i=[self rowForItem:item]+1,numberOfRows=[self numberOfRows];

   for(;i<numberOfRows;i++) {
    NSCell *dataCell=[column dataCellForRow:i];
    id      item=[self itemAtRow:i];
    int     level=[self levelForItem:item];

    if(level<=rootLevel)
     break;

    id objectValue=[self _objectValueForTableColumn:column byItem:item];
    if(objectValue!=nil)
     [dataCell setObjectValue:objectValue];

    width=[[dataCell attributedStringValue] size].width+level*_indentationPerLevel;

    if(width>minWidth)
     minWidth=width;
   }
   width = [[[column headerCell] attributedStringValue] size].width;
   if(width>minWidth)
    minWidth=width;

   [column setMinWidth:minWidth];
}

-(void)_tightenUpColumn:(NSTableColumn *)column {
   [self _tightenUpColumn:column forItem:[self itemAtRow:0]];
}


- (void)expandItem:(id)item expandChildren:(BOOL)expandChildren {
   if([self _delayResizeButExpandItem:item expandChildren:expandChildren]){
    [self noteNumberOfRowsChanged];
    if(_autoresizesOutlineColumn){
     [self _tightenUpColumn: _outlineTableColumn forItem:item];
     if([_outlineTableColumn width]<[_outlineTableColumn minWidth])
      [_outlineTableColumn setWidth:[_outlineTableColumn minWidth]];
    }
    [self setNeedsDisplay:YES];
   }
}

- (void)expandItem:(id)item
{
    [self expandItem:item expandChildren:NO];
}

- (void)collapseItem:(id)item collapseChildren:(BOOL)collapseChildren
{
    BOOL collapseThisItem = YES;

    if ([_delegate respondsToSelector:@selector(outlineView:shouldCollapseItem:)])
        if ([_delegate outlineView:self shouldCollapseItem:item] == NO)
            collapseThisItem = NO;

    if (collapseThisItem) {
        NSDictionary *userInfo = [NSDictionary dictionaryWithObjectsAndKeys:
            item, @"NSObject", nil];
        [[NSNotificationCenter defaultCenter] postNotificationName:NSOutlineViewItemWillCollapseNotification
                                                            object:self
                                                          userInfo:userInfo];

        NSMapInsert(_itemToExpansionState, item, (void *)NO);

        [self invalidateRowCache];
        [self noteNumberOfRowsChanged];

        [[NSNotificationCenter defaultCenter] postNotificationName:NSOutlineViewItemDidCollapseNotification
                                                            object:self
                                                          userInfo:userInfo];
    }

    if (collapseChildren) {
        int i,numberOfChildren=numberOfChildrenOfItemAndReload(self,item,YES);

        for (i = 0; i < numberOfChildren; ++i) {
            id child = [outlineSource(self) outlineView:self child:i ofItem:item];

            [self collapseItem:child collapseChildren:YES];
        }
    }

    if (_autoresizesOutlineColumn){
     [self _tightenUpColumn: _outlineTableColumn];
    }
    [self setNeedsDisplay:YES];
}

- (void)collapseItem:(id)item {
    [self collapseItem:item collapseChildren:NO];
}

-(void)_resetMapTables {
    NSResetMapTable(_rowToItem);
    NSResetMapTable(_itemToRow);
    NSResetMapTable(_itemToParent);
    NSResetMapTable(_itemToLevel);
   // NSResetMapTable(_itemToExpansionState);
    NSResetMapTable(_itemToNumberOfChildren);
}

-(void)reloadData {
   [self _resetMapTables];
   [self invalidateRowCache];
   [super reloadData];
}

- (void)reloadItem:(id)item reloadChildren:(BOOL)reloadChildren {
    [self _resetMapTables];
    [self invalidateRowCache];
    [self noteNumberOfRowsChanged];
    [self setNeedsDisplay:YES];
}

-(void)reloadItem:(id)item {
    [self reloadItem:item reloadChildren:NO];
}

/* Minkar: a drop on an outline view goes by item and child index
   (outlineView:validateDrop:proposedItem:proposedChildIndex: and
   outlineView:acceptDrop:item:childIndex:). While the data source
   validates a drop it may change the target (setDropItem:dropChildIndex:),
   and the target it leaves is the one shown and the one accepted. The
   state is kept beside the view, which has no room of its own for it. */

static char dropTargetKey;

static _NSOutlineDropTarget *dropTarget(NSOutlineView *self,BOOL create) {
    _NSOutlineDropTarget *target=objc_getAssociatedObject(self,&dropTargetKey);

    if(target==nil && create){
        target=[[[_NSOutlineDropTarget alloc] init] autorelease];
        objc_setAssociatedObject(self,&dropTargetKey,target,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return target;
}

/* The row an item is on, or -1 if it is not on one (not loaded, or
   inside a collapsed item). */
static NSInteger visibleRowOfItem(NSOutlineView *self,id item) {
    NSInteger row;

    if(item==nil)
        return -1;
    row=[self rowForItem:item];
    return ([self itemAtRow:row]==item)?row:-1;
}

static NSInteger childCountOfItem(NSOutlineView *self,id item) {
    return [outlineSource(self) outlineView:self numberOfChildrenOfItem:item];
}

static NSInteger indexOfChild(NSOutlineView *self,id parent,id child) {
    NSInteger i,count=childCountOfItem(self,parent);

    for(i=0;i<count;i++)
        if(childOfItemAtIndex(self,parent,(int)i)==child)
            return i;
    return count;
}

-(void)setDropItem:(id)item dropChildIndex:(NSInteger)index {
    [dropTarget(self,YES) setItem:item index:index];
    [self setNeedsDisplay:YES];
}

-(BOOL)_validatesOutlineDrops {
    return [[self dataSource] respondsToSelector:@selector(outlineView:validateDrop:proposedItem:proposedChildIndex:)];
}

-(BOOL)_draggingHasRegisteredType:(id <NSDraggingInfo>)info {
    NSArray *types=[[info draggingPasteboard] types];

    for(NSString *type in [self _draggedTypes])
        if([types containsObject:type])
            return YES;
    return NO;
}

/* The drop the pointer proposes: on a row's middle half, on its item;
   on its upper or lower quarter, between it and the row before or after,
   among its parent's children; below the last row, after the top level's
   last item. */
-(void)_proposeOutlineDrop:(id <NSDraggingInfo>)info target:(_NSOutlineDropTarget *)target {
    NSPoint point=[self convertPoint:[info draggingLocation] fromView:nil];
    NSInteger row=[self rowAtPoint:point];

    if(row<0 || row>=[self numberOfRows]){
        [target setProposedItem:nil index:childCountOfItem(self,nil)];
        return;
    }

    NSRect rect=[self rectOfRow:row];
    CGFloat fraction=(NSHeight(rect)>0)?(point.y-NSMinY(rect))/NSHeight(rect):0.5;
    id item=[self itemAtRow:row];

    if(fraction>=0.25 && fraction<=0.75){
        [target setProposedItem:item index:NSOutlineViewDropOnItemIndex];
        return;
    }

    id parent=[self parentForItem:item];
    NSInteger index=indexOfChild(self,parent,item);

    [target setProposedItem:parent index:(fraction<0.25)?index:index+1];
}

-(NSDragOperation)_validateOutlineDrop:(id <NSDraggingInfo>)info {
    _NSOutlineDropTarget *target=dropTarget(self,YES);
    NSDragOperation operation;

    [self _proposeOutlineDrop:info target:target];
    [target setItem:target->_proposedItem index:target->_proposedIndex];
    operation=[[self dataSource] outlineView:self validateDrop:info
        proposedItem:target->_proposedItem proposedChildIndex:target->_proposedIndex];
    target->_shown=(operation!=NSDragOperationNone);
    [self setNeedsDisplay:YES];
    return operation;
}

-(NSDragOperation)draggingEntered:(id <NSDraggingInfo>)info {
    if(![self _validatesOutlineDrops])
        return [super draggingEntered:info];
    if(![self _draggingHasRegisteredType:info])
        return NSDragOperationNone;
    return [self _validateOutlineDrop:info];
}

-(NSDragOperation)draggingUpdated:(id <NSDraggingInfo>)info {
    if(![self _validatesOutlineDrops])
        return [super draggingUpdated:info];
    if(![self _draggingHasRegisteredType:info])
        return NSDragOperationNone;
    return [self _validateOutlineDrop:info];
}

-(void)draggingExited:(id <NSDraggingInfo>)info {
    if(![self _validatesOutlineDrops]){
        [super draggingExited:info];
        return;
    }
    dropTarget(self,YES)->_shown=NO;
    [self setNeedsDisplay:YES];
}

-(BOOL)prepareForDragOperation:(id <NSDraggingInfo>)info {
    if(![self _validatesOutlineDrops])
        return [super prepareForDragOperation:info];
    return dropTarget(self,YES)->_shown;
}

/* The target the data source left when it validated the drop. */
-(BOOL)performDragOperation:(id <NSDraggingInfo>)info {
    _NSOutlineDropTarget *target;
    BOOL accepted=NO;

    if(![self _validatesOutlineDrops])
        return [super performDragOperation:info];
    target=dropTarget(self,YES);
    if(target->_shown && [[self dataSource] respondsToSelector:@selector(outlineView:acceptDrop:item:childIndex:)])
        accepted=[[self dataSource] outlineView:self acceptDrop:info item:target->_item childIndex:target->_index];
    target->_shown=NO;
    [target setItem:nil index:0];
    [target setProposedItem:nil index:0];
    [self setNeedsDisplay:YES];
    return accepted;
}

-(void)concludeDragOperation:(id <NSDraggingInfo>)info {
    _NSOutlineDropTarget *target=dropTarget(self,NO);

    if(target!=nil && target->_shown){
        target->_shown=NO;
        [self setNeedsDisplay:YES];
    }
    [super concludeDragOperation:info];
}

/* The drop's target as the reference shows it: a frame around the item's
   row (or around the whole view for a drop on it), or a line between
   rows, indented to the level the item would go to. */
-(void)_drawOutlineDropTarget {
    _NSOutlineDropTarget *target=dropTarget(self,NO);
    NSColor *color=[NSColor alternateSelectedControlColor];

    if(target==nil || !target->_shown)
        return;
    [color set];
    if(target->_index==NSOutlineViewDropOnItemIndex){
        NSInteger row=visibleRowOfItem(self,target->_item);
        NSRect frame=(target->_item==nil)?[self visibleRect]:(row>=0?[self rectOfRow:row]:NSZeroRect);

        if(!NSIsEmptyRect(frame))
            NSFrameRectWithWidth(NSInsetRect(frame,1,1),2);
        return;
    }

    id parent=target->_item;
    NSInteger parentRow=visibleRowOfItem(self,parent);
    NSInteger count=childCountOfItem(self,parent),index=target->_index;
    NSInteger level=(parent==nil)?0:[self levelForItem:parent]+1;
    CGFloat y;

    if(parent!=nil && (parentRow<0 || ![self isItemExpanded:parent])){
        if(parentRow<0)
            return;
        y=NSMaxY([self rectOfRow:parentRow]);
    }
    else if(index<count){
        NSInteger row=visibleRowOfItem(self,childOfItemAtIndex(self,parent,(int)index));

        if(row<0)
            return;
        y=NSMinY([self rectOfRow:row]);
    }
    else {
        /* After the last child and everything shown below it. */
        NSInteger row=(count>0)?visibleRowOfItem(self,childOfItemAtIndex(self,parent,(int)(count-1))):parentRow;
        NSInteger rows=[self numberOfRows];

        if(row<0)
            y=(rows>0)?NSMaxY([self rectOfRow:rows-1]):0;
        else {
            NSInteger childLevel=[self levelForRow:row];

            while(row+1<rows && [self levelForRow:row+1]>childLevel)
                row++;
            y=NSMaxY([self rectOfRow:row]);
        }
    }

    CGFloat x=NSMinX([self bounds])+level*[self indentationPerLevel];

    NSRectFill(NSMakeRect(x,y-1,NSMaxX([self bounds])-x,2));
}

-(void)drawRect:(NSRect)clipRect {
    [super drawRect:clipRect];
    [self _drawOutlineDropTarget];
}

-(BOOL)shouldCollapseAutoExpandedItemsForDeposited:(BOOL)collapse {
    if (collapse)
        return NO;

    return YES;
}


// override for new outline-related selectors.
// FIX: Cocoa checks for selectors as they are needed, see -[NSTableView setDataSource].
-(void)setDataSource:dataSource {
    SEL requiredSelectors[] = {
        @selector(outlineView:child:ofItem:),
        @selector(outlineView:isItemExpandable:),
        @selector(outlineView:numberOfChildrenOfItem:),
        NULL};
    int i;

    /* Minkar: as on the reference platform, a data source that lacks these
       is logged, not refused, and the object values are not among them (a
       view-based outline takes its cells from its delegate). */
    for (i = 0; requiredSelectors[i] != NULL; ++i)
        if (dataSource!=nil && ![dataSource respondsToSelector:requiredSelectors[i]]) {
            NSLog(@"Illegal NSOutlineView data source (%@). Must implement %@", dataSource, NSStringFromSelector(requiredSelectors[i]));
            break;
        }

    [self _storeDataSource:dataSource];
}

-(void)setDelegate:delegate {
    struct {
        NSString *name;
        SEL selector;
    } notes [] = {
      { NSOutlineViewItemWillExpandNotification, @selector(outlineViewItemWillExpand:) },
      { NSOutlineViewItemDidExpandNotification, @selector(outlineViewItemDidExpand:) },
      { NSOutlineViewItemWillCollapseNotification, @selector(outlineViewItemWillCollapse:) },
      { NSOutlineViewItemDidCollapseNotification, @selector(outlineViewItemDidCollapse:) },
      { NSOutlineViewColumnDidMoveNotification, @selector(outlineViewColumnDidMove:) },
      { NSOutlineViewColumnDidResizeNotification, @selector(outlineViewColumnDidResize:) },
      { NSOutlineViewSelectionIsChangingNotification, @selector(outlineViewSelectionIsChanging:) },
      { NSOutlineViewSelectionDidChangeNotification, @selector(outlineViewSelectionDidChange:) },
      { nil, NULL }
    };
    int i;

    if (_delegate != nil)
        for (i = 0; notes[i].name != nil; ++i)
            [[NSNotificationCenter defaultCenter] removeObserver:_delegate name:notes[i].name object:self];

    _delegate=delegate;

    for (i = 0; notes[i].name != nil; ++i)
        if ([_delegate respondsToSelector:notes[i].selector])
            [[NSNotificationCenter defaultCenter] addObserver:_delegate
                                                     selector:notes[i].selector
                                                         name:notes[i].name
                                                       object:self];
}

/* The items shown, kept until others are loaded: the tables hold plain
   pointers, and a data source may make its items as they are asked for and
   let them go. Beside the instance variables. */
static char keptItemsKey;

static void loadItemIntoMapTables(NSOutlineView *self,id item,unsigned *rowCountPtr,unsigned recursionLevel,NSHashTable *removeItems){
    int i,numberOfChildren=numberOfChildrenOfItemAndReload(self,item,YES);

    for (i = 0; i < numberOfChildren; ++i) {
        id child = [outlineSource(self) outlineView:self child:i ofItem:item];

        if (child != nil)
            [objc_getAssociatedObject(self, &keptItemsKey) addObject:child];
        NSHashRemove(removeItems,child);

     //   NSLog(@"got child %@ for row %d, level %d", child, *rowCountPtr, recursionLevel);

        NSMapInsert(self->_rowToItem, (void *)(*rowCountPtr), child);
        NSMapInsert(self->_itemToRow, child, (void *)(*rowCountPtr));
        NSMapInsert(self->_itemToParent, child, item);
        NSMapInsert(self->_itemToLevel, child, (void *)recursionLevel);

        (*rowCountPtr)++;

       if(isItemExpanded(self,child))
        loadItemIntoMapTables(self,child,rowCountPtr,recursionLevel+1,removeItems);
    }
}

-(void)loadRootItem {
   NSHashTable    *removeItems=NSCreateHashTable(NSNonOwnedPointerHashCallBacks,0);

   {
    NSMapEnumerator state=NSEnumerateMapTable(_itemToExpansionState);
    void           *key,*value;

    while(NSNextMapEnumeratorPair(&state,&key,&value))
     NSHashInsert(removeItems,key);
   }

   /* Those there were live on until this event is over: they may be in use. */
   [[objc_getAssociatedObject(self,&keptItemsKey) retain] autorelease];
   objc_setAssociatedObject(self,&keptItemsKey,[NSMutableArray array],OBJC_ASSOCIATION_RETAIN);
   loadItemIntoMapTables(self,nil,&_numberOfCachedRows,0,removeItems);

   {
    NSHashEnumerator state=NSEnumerateHashTable(removeItems);
    void            *key;

    while((key= NSNextHashEnumeratorItem(&state))!=NULL)
     NSMapRemove(_itemToExpansionState,key);

   }
}

-(NSInteger)numberOfRows {
   if (_numberOfCachedRows == 0) {
    [self loadRootItem];
   }

   return _numberOfCachedRows;
}

-(NSRect)frameOfOutlineCellAtRow:(NSInteger)row {
   NSInteger column=[_tableColumns indexOfObjectIdenticalTo:_outlineTableColumn];
   NSRect    result=[super frameOfCellAtColumn:column row:row];
   NSInteger level=[self levelForRow:row];
    float indentPixels = level * _indentationPerLevel;

   result.size.width = indentPixels;

    if (_indentationMarkerFollowsCell)
    result.origin.x += result.size.width;

   result.size.width = _indentationPerLevel;

   return result;
}

- (NSRect)_adjustedFrameOfCellAtColumn:(NSInteger)column row:(NSInteger)row objectValue:(id)objectValue {
    NSRect cellRect = [super frameOfCellAtColumn:column row:row];
    NSTableColumn *tableColumn = [_tableColumns objectAtIndex:column];

    if (tableColumn == _outlineTableColumn) {
        NSCell *dataCell = [tableColumn dataCellForRow:row];
        float indentPixels = [self levelForRow:row] * _indentationPerLevel;
        float cellWidth;

        cellRect.origin.x += (indentPixels + _standardRowHeight) + _intercellSpacing.width;


        // instead, give the delegate an opportunity to provide the cell width. (i was keying on attributed
        // string value width, but this broke when i tried to use an NSBrowserCell, naturally..

        if([_delegate respondsToSelector:@selector(outlineView:widthOfCell:forTableColumn:byItem:)]){
         cellWidth = [_delegate outlineView:self widthOfCell:dataCell forTableColumn:tableColumn byItem:[self itemAtRow:row]] + _intercellSpacing.width;
        }
        else {
#if 1
         // this is more NSTableView-ish behavior.
         cellWidth=cellRect.size.width -(indentPixels + _standardRowHeight);
#else
         [dataCell setObjectValue:objectValue];

         cellWidth=[dataCell cellSize].width + _intercellSpacing.width;
#endif
        }

        // since we shrink the cell frame to fit the title, when editing occurs, we need to pad
        // the frame slightly so that the entire title will be visible in the editing cell
        // (space permitting in the column)
        if (column == _editedColumn && row == _editedRow)
            cellWidth += _editingCellPadding;

        cellRect.size.width = MIN(cellWidth, cellRect.size.width - (indentPixels + _standardRowHeight));
    }

    return cellRect;
}

-(NSRect)frameOfCellAtColumn:(NSInteger)column row:(NSInteger)row {
   NSTableColumn *tableColumn=[_tableColumns objectAtIndex:column];

   if(tableColumn ==_outlineTableColumn){
    id objectValue=[self _objectValueForTableColumn:tableColumn byItem:[self itemAtRow:row]];

    if(objectValue!=nil)
    return [self _adjustedFrameOfCellAtColumn:column row:row objectValue:objectValue];
   }

   return [super frameOfCellAtColumn:column row:row];
}

-(void)drawHighlightedSelectionForColumn:(NSInteger)column row:(NSInteger)row inRect:(NSRect)rect
{
    if ([_tableColumns objectAtIndex:column] == _outlineTableColumn) {
        NSRect newRect = NSInsetRect(rect,1,0);
        // NSDottedFrameRect is kinda weird
        newRect.origin.y++;
        newRect.size.height--;
        [super drawHighlightedSelectionForColumn:column row:row inRect:newRect];
        NSDottedFrameRect(rect);
    }
    else
        [super drawHighlightedSelectionForColumn:column row:row inRect:rect];
}

-(void)_drawGridForItem:(id)item style:(NSGraphicsStyle *)style level:(NSInteger)level {
    int column = [_tableColumns indexOfObject:_outlineTableColumn];
    int row = [self rowForItem:item];
    NSRect myFrame = [self frameOfCellAtColumn:column row:row];

    if (level > 0) {
        NSRect rect = myFrame;

        // it is safe to assume that all marker cells are the same size.
        rect.origin.x -= rect.size.width/2;
        rect.size.width += rect.size.width/2;
        rect.origin.y += (rect.size.height/2)-1;
        rect.size.height = 1;

        [style drawOutlineViewGridInRect:rect];
    }

   if (isItemExpanded(self,item)) {
    int i,numberOfChildren=numberOfChildrenOfItemAndReload(self,item,NO);
    id  lastChild=nil;

    for(i=0;i<numberOfChildren;i++){
     lastChild=childOfItemAtIndex(self,item,i);
     [self _drawGridForItem:lastChild style:style level:level+1];
    }

    if(lastChild!=nil){
     NSRect rect=myFrame;
     NSRect lastChildRect=[self frameOfCellAtColumn:column row:[self rowForItem:lastChild]];
     float  delta=lastChildRect.origin.y - myFrame.origin.y;

         // it is safe to assume that all rows are the same height.
     rect.origin.x += (rect.size.width/2)-1;
     rect.size.width = 1;
     rect.origin.y += rect.size.height/2;
     rect.size.height = delta;

     [style drawOutlineViewGridInRect:rect];
    }
   }
}

-(void)drawGridInClipRect:(NSRect)clipRect {
    // this doesn't look right at all when the indentation marker isn't set to follow the cell
    NSGraphicsStyle *style=[self graphicsStyle];
    BOOL temp = _indentationMarkerFollowsCell;
    int  i,count=numberOfChildrenOfItemAndReload(self,nil,NO);

    [[NSColor grayColor] setStroke];

    [self setIndentationMarkerFollowsCell:YES];
    for(i=0;i<count;i++)
     [self _drawGridForItem:childOfItemAtIndex(self,nil,i) style:style level:0];
    [self setIndentationMarkerFollowsCell:temp];

    [super drawGridInClipRect:clipRect];
}

-(NSCell *)preparedCellAtColumn:(NSInteger)columnNumber row:(NSInteger)row {
   NSTableColumn *column = [_tableColumns objectAtIndex:columnNumber];
   NSCell *result=[super preparedCellAtColumn:columnNumber row:row];

   if ([_delegate respondsToSelector:@selector(outlineView:willDisplayCell:forTableColumn:item:)])
    [_delegate outlineView:self willDisplayCell:result forTableColumn:column item:[self itemAtRow:row]];

   return result;
}

-(void)drawRow:(NSInteger)row clipRect:(NSRect)rect {
// FIXME: This should be changed to just call super, then draw the markers
// But there are some fine differences with _adjustedFrame in NSTableView
    NSRange visibleColumns = [self columnsInRect:rect];
    NSInteger drawThisColumn = visibleColumns.location;

    if (row < 0 || row >= [self numberOfRows])
        [NSException raise:NSInvalidArgumentException format:@"invalid row in drawRow:clipRect:"];

   for(;drawThisColumn < NSMaxRange(visibleColumns);drawThisColumn++) {
    // Minkar: a view-based outline's cells are views; only its
    // disclosure triangles are drawn here.
    if(![self _isViewBased]){

    if(row == _editedRow && drawThisColumn == _editedColumn && _editingCell!=nil){
     [_backgroundColor setFill];
     NSRectFill(_editingBorder);
     [_editingCell setControlView:self];
     [_editingCell drawWithFrame:_editingFrame inView:self];
     if ([_editingCell focusRingType] != NSFocusRingTypeNone){
      [[NSColor keyboardFocusIndicatorColor] setStroke];
      NSFrameRectWithWidth(_editingBorder, 2.0);
     }
    }
    else {
     NSCell *dataCell=[self preparedCellAtColumn:drawThisColumn row:row];
     [dataCell drawWithFrame:[self frameOfCellAtColumn:drawThisColumn row:row] inView:self];
    }
    }

// Marker cell is drawn after data cell so it is on top

    NSTableColumn *column = [_tableColumns objectAtIndex:drawThisColumn];

            // special outline behavior. we indent the entire cell so as not to rely on a custom
            // NSCell class (who knows what you might want in the outline view?)
    if (column == _outlineTableColumn) {
     id item = [self itemAtRow:row];

                if ([self isExpandable:item]) {
      NSRect outlineCellFrame=[self frameOfOutlineCellAtRow:row];

      if(!NSIsEmptyRect(outlineCellFrame)){
                    if (isItemExpanded(self,item))
                        [_markerCell setState:NSOnState];
                    else
                        [_markerCell setState:NSOffState];

                    if ([_delegate respondsToSelector:@selector(outlineView:willDisplayOutlineCell:forTableColumn:item:)])
                        [_delegate outlineView:self willDisplayOutlineCell:_markerCell forTableColumn:column item:item];

                    [_markerCell setControlView:self];
       [_markerCell drawWithFrame:outlineCellFrame inView:self];
                }
            }
        }

    }
}

// intercept mouse clicks destined for the "dead space" in the indented area or the triangle.
// proper adjustment of the highlighted area in the outline column is performed elsewhere.
/* A view-based outline: the table's delegate calls, asked of the outline's
   delegate and data source by item. */
-(BOOL)_isViewBased {
   return [_delegate respondsToSelector:@selector(outlineView:viewForTableColumn:item:)] || [super _isViewBased];
}

-(NSView *)_delegateViewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
   if([_delegate respondsToSelector:@selector(outlineView:viewForTableColumn:item:)])
    return [_delegate outlineView:self viewForTableColumn:tableColumn item:[self itemAtRow:row]];
   return [super _delegateViewForTableColumn:tableColumn row:row];
}

-(NSTableRowView *)_delegateRowViewForRow:(NSInteger)row {
   if([_delegate respondsToSelector:@selector(outlineView:rowViewForItem:)])
    return [_delegate outlineView:self rowViewForItem:[self itemAtRow:row]];
   return [super _delegateRowViewForRow:row];
}

-(BOOL)_delegateIsGroupRow:(NSInteger)row {
   if([_delegate respondsToSelector:@selector(outlineView:isGroupItem:)])
    return [_delegate outlineView:self isGroupItem:[self itemAtRow:row]];
   return [super _delegateIsGroupRow:row];
}

-(BOOL)_dataSourceHasObjectValues {
   return [outlineSource(self) respondsToSelector:@selector(outlineView:objectValueForTableColumn:byItem:)];
}

-(void)_delegateDidAddRowView:(NSTableRowView *)rowView forRow:(NSInteger)row {
   if([_delegate respondsToSelector:@selector(outlineView:didAddRowView:forRow:)])
    [_delegate outlineView:self didAddRowView:rowView forRow:row];
}

-(void)_delegateDidRemoveRowView:(NSTableRowView *)rowView forRow:(NSInteger)row {
   if([_delegate respondsToSelector:@selector(outlineView:didRemoveRowView:forRow:)])
    [_delegate outlineView:self didRemoveRowView:rowView forRow:row];
}

-(void)mouseDown:(NSEvent *)event {
    NSPoint location = [self convertPoint:[event locationInWindow] fromView:nil];

    _clickedColumn = [self columnAtPoint:location];
    _clickedRow = [self rowAtPoint:location];
    _clickedItem = [self itemAtRow:_clickedRow];

    if (_clickedColumn >= 0 && _clickedRow >= 0 &&
        [_tableColumns objectAtIndex:_clickedColumn] == _outlineTableColumn) {
        if (NSPointInRect(location, [self frameOfOutlineCellAtRow:_clickedRow]) && [self isExpandable:_clickedItem]) {
            if (isItemExpanded(self,_clickedItem) == NO)
                [self expandItem:_clickedItem];
            else
                [self collapseItem:_clickedItem];

            return;
        }
    }

    [super mouseDown:event];
}

//
// NSTableColumn delegate override methods
//
-(BOOL)delegateShouldSelectTableColumn:(NSTableColumn *)tableColumn {
    if ([_delegate respondsToSelector:@selector(outlineView:shouldSelectTableColumn:)])
        return [_delegate outlineView:self shouldSelectTableColumn:tableColumn];

    return YES;
}

-(BOOL)delegateShouldSelectRow:(NSInteger)row
{
    if ([_delegate respondsToSelector:@selector(outlineView:shouldSelectItem:)])
        return [_delegate outlineView:self shouldSelectItem:[self itemAtRow:row]];

    return YES;
}

- (BOOL)delegateShouldEditTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    if ([_delegate respondsToSelector:@selector(outlineView:shouldEditTableColumn:item:)])
        return [_delegate outlineView:self shouldEditTableColumn:tableColumn item:[self itemAtRow:row]];

    return YES;
}

-(BOOL)delegateSelectionShouldChange
{
    if ([_delegate respondsToSelector:@selector(selectionShouldChangeInOutlineView:)])
        return [_delegate selectionShouldChangeInOutlineView:self];

    return YES;
}

-(void)noteSelectionIsChanging {
    [[NSNotificationCenter defaultCenter] postNotificationName:NSOutlineViewSelectionIsChangingNotification
                                                        object:self];
}

-(void)noteSelectionDidChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:NSOutlineViewSelectionDidChangeNotification
                                                        object:self];
}

/* An outline view's columns move with its own notification. */
-(void)_noteColumnDidMoveFrom:(NSInteger)oldIndex to:(NSInteger)newIndex {
    [self _saveTableColumns];
    [[NSNotificationCenter defaultCenter] postNotificationName:NSOutlineViewColumnDidMoveNotification
            object:self
            userInfo:[NSDictionary dictionaryWithObjectsAndKeys:
                [NSNumber numberWithInteger:oldIndex], @"NSOldColumn",
                [NSNumber numberWithInteger:newIndex], @"NSNewColumn", nil]];
}

-(void)noteColumnDidResizeWithOldWidth:(CGFloat)oldWidth
{
    [self _saveTableColumns];
    [[NSNotificationCenter defaultCenter] postNotificationName:NSOutlineViewColumnDidResizeNotification
            object:self
            userInfo:[NSDictionary dictionaryWithObjectsAndKeys:
                [NSNumber numberWithFloat:oldWidth], @"NSOldWidth", nil]];
}

-(BOOL)dataSourceCanSetObjectValue
{
    return [outlineSource(self) respondsToSelector:@selector(outlineView:setObjectValue:forTableColumn:byItem:)];
}

-(void)dataSourceSetObjectValue:(id)object forTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    [outlineSource(self) outlineView:self setObjectValue:object forTableColumn:tableColumn byItem:[self itemAtRow:row]];
}

-(id)dataSourceObjectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    return [outlineSource(self) outlineView:self objectValueForTableColumn:tableColumn byItem:[self itemAtRow:row]];
}

-(void)_willDisplayCell:(NSCell *)cell forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
   if([_delegate respondsToSelector:@selector(outlineView:willDisplayCell:forTableColumn:item:)])
    [_delegate outlineView:self willDisplayCell:cell forTableColumn:column item:[self itemAtRow:row]];
}



/* The parent's children change: they are read again (without animation). */
-(void)insertItemsAtIndexes:(NSIndexSet *)indexes inParent:(id)parent withAnimation:(NSTableViewAnimationOptions)animationOptions {
   if(parent==nil)
    [self reloadData];
   else
    [self reloadItem:parent reloadChildren:YES];
}

-(void)removeItemsAtIndexes:(NSIndexSet *)indexes inParent:(id)parent withAnimation:(NSTableViewAnimationOptions)animationOptions {
   [self insertItemsAtIndexes:indexes inParent:parent withAnimation:animationOptions];
}

-(void)moveItemAtIndex:(NSInteger)fromIndex inParent:(id)oldParent toIndex:(NSInteger)toIndex inParent:(id)newParent {
   if(oldParent==nil || newParent==nil)
    [self reloadData];
   else {
    [self reloadItem:oldParent reloadChildren:YES];
    if(newParent!=oldParent)
     [self reloadItem:newParent reloadChildren:YES];
   }
}

/* Minkar: whether it keeps its items (the data source's) alive, YES as on
   the reference; the items are kept by the rows either way. */
static char stronglyReferencesItemsKey;

-(BOOL)stronglyReferencesItems {
   NSNumber *own=objc_getAssociatedObject(self,&stronglyReferencesItemsKey);
   return (own!=nil)?[own boolValue]:YES;
}

-(void)setStronglyReferencesItems:(BOOL)value {
   objc_setAssociatedObject(self,&stronglyReferencesItemsKey,[NSNumber numberWithBool:value],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@end
