/* Copyright (c) 2009 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <objc/runtime.h>
#import <AppKit/NSCollectionView.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSScrollView.h>
#import <Foundation/NSKeyedArchiver.h>
#import <Foundation/NSIndexPath.h>
#include <math.h>

#import "NSCollectionViewPrivate.h"

/* Minkar: without a data source (content and itemPrototype, API 10.5),
   an item is made for each object of the content and placed in a grid:
   each item as large as its prototype's view, within minItemSize and
   maxItemSize; as many columns as fit (at most maxNumberOfColumns, and
   enough for maxNumberOfRows), the items widened to share the width up to
   maxItemSize; rows from the top. The view is flipped, its first row at
   the top, as on the reference. */

typedef struct {
    NSInteger columns, rows;
    NSSize item;
    NSSize content;
} NSCollectionViewGrid;

static NSSize availableSize(NSCollectionView *self) {
    NSScrollView *scrollView = [self enclosingScrollView];

    return (scrollView != nil) ? [scrollView contentSize] : [self bounds].size;
}

static NSCollectionViewGrid gridOf(NSCollectionView *self) {
    NSCollectionViewGrid grid;
    NSArray *items = NSCollectionViewStateOf(self)->_contentItems;
    NSInteger count = (NSInteger)[items count];
    NSSize available = availableSize(self);
    NSSize min = [self minItemSize], max = [self maxItemSize], item = NSZeroSize;
    NSCollectionViewItem *model = [self itemPrototype];

    if (model == nil && count > 0)
        model = [items objectAtIndex:0];
    if (model != nil)
        item = [[model view] frame].size;
    item.width = MAX(item.width, min.width);
    item.height = MAX(item.height, min.height);
    if (max.width > 0)
        item.width = MAX(MIN(item.width, max.width), min.width);
    if (max.height > 0)
        item.height = MAX(MIN(item.height, max.height), min.height);
    if (item.width < 1)
        item.width = 1;
    if (item.height < 1)
        item.height = 1;

    grid.columns = MAX(1, (NSInteger)floor(available.width / item.width));
    if ([self maxNumberOfColumns] > 0)
        grid.columns = MIN(grid.columns, (NSInteger)[self maxNumberOfColumns]);
    if ([self maxNumberOfRows] > 0)
        grid.columns = MAX(grid.columns, (count + (NSInteger)[self maxNumberOfRows] - 1) / (NSInteger)[self maxNumberOfRows]);
    grid.rows = (count + grid.columns - 1) / grid.columns;

    /* The width shared among the columns, up to the largest size. */
    CGFloat width = floor(available.width / grid.columns);
    if (max.width > 0)
        width = MIN(width, max.width);
    item.width = MAX(item.width, width);
    grid.item = item;
    grid.content = NSMakeSize(MAX(available.width, grid.columns * item.width),
                              MAX(available.height, grid.rows * item.height));
    return grid;
}

static NSRect gridFrame(NSCollectionViewGrid grid, NSInteger index) {
    return NSMakeRect((index % grid.columns) * grid.item.width, (index / grid.columns) * grid.item.height,
                      grid.item.width, grid.item.height);
}

@implementation NSCollectionView

-initWithCoder:(NSCoder *)coder {
   [super initWithCoder:coder];

   if([coder allowsKeyedCoding]){
    /* Minkar: the nib keys of the collection view's own settings are not
       read: no allowed source gives them (see Docs/Licensing.md). */
   }
   else
    [NSException raise:NSInvalidArgumentException format:@"-[%@ %s] is not implemented for coder %@",[self class],sel_getName(_cmd),coder];

   return self;
}

-(void)dealloc {
   for(NSCollectionViewItem *item in NSCollectionViewStateOf(self)->_contentItems)
    [item _setCollectionView:nil];
   [_content release];
   [_itemPrototype release];
   [_backgroundColors release];
   [_selectionIndexes release];
   [super dealloc];
}

/* Its first row at the top, as the reference's. */
-(BOOL)isFlipped {
   return YES;
}

-(NSArray *)content {
   return _content;
}

-(NSCollectionViewItem *)itemPrototype {
   return _itemPrototype;
}

-(BOOL)isSelectable {
   return _isSelectable;
}

-(NSSize)minItemSize {
   return _minItemSize;
}

-(NSSize)maxItemSize {
   return _maxItemSize;
}

-(NSUInteger)maxNumberOfRows {
   return _maxNumberOfRows;
}

-(NSUInteger)maxNumberOfColumns {
   return _maxNumberOfColumns;
}

-(NSArray *)backgroundColors {
   return _backgroundColors;
}

-(BOOL)allowsMultipleSelection {
   return _allowsMultipleSelection;
}

/* With a data source, the items of its first section that are selected. */
-(NSIndexSet *)selectionIndexes {
   if(NSCollectionViewUsesDataSource(self)){
    NSMutableIndexSet *indexes=[NSMutableIndexSet indexSet];

    for(NSIndexPath *path in [self selectionIndexPaths])
     if([path section]==0 && [path item]>=0)
      [indexes addIndex:(NSUInteger)[path item]];
    return indexes;
   }
   return (_selectionIndexes!=nil)?_selectionIndexes:[NSIndexSet indexSet];
}

/* An item for each object of the new content: the one it had if the
   object was there before, else a new one. */
-(void)_makeContentItems {
   _NSCollectionViewDataSourceState *state=NSCollectionViewStateOf(self);
   NSMutableArray *old=[NSMutableArray arrayWithArray:state->_contentItems];
   NSMutableArray *items=[NSMutableArray arrayWithCapacity:[_content count]];

   for(id object in _content){
    NSCollectionViewItem *item=nil;
    NSUInteger i,count=[old count];

    for(i=0;i<count;i++)
     if([[old objectAtIndex:i] representedObject]==object){
      item=[[old objectAtIndex:i] retain];
      [old removeObjectAtIndex:i];
      break;
     }
    if(item==nil)
     item=[self newItemForRepresentedObject:object];
    if(item!=nil){
     [item _setCollectionView:self];
     [items addObject:item];
     [item release];
    }
   }
   for(NSCollectionViewItem *item in old){
    [[item view] removeFromSuperview];
    [item _setCollectionView:nil];
   }
   [state->_contentItems setArray:items];
   [self _tileItems];
}

-(void)setContent:(NSArray *)value {
   value=[value retain];
   [_content release];
   _content=value;
   if(!NSCollectionViewUsesDataSource(self))
    [self _makeContentItems];
}

/* A new prototype makes every item again. */
-(void)setItemPrototype:(NSCollectionViewItem *)value {
   _NSCollectionViewDataSourceState *state=NSCollectionViewStateOf(self);

   value=[value retain];
   [_itemPrototype release];
   _itemPrototype=value;
   if(!NSCollectionViewUsesDataSource(self)){
    for(NSCollectionViewItem *item in state->_contentItems){
     [[item view] removeFromSuperview];
     [item _setCollectionView:nil];
    }
    [state->_contentItems removeAllObjects];
    [self _makeContentItems];
   }
}

-(void)setSelectable:(BOOL)value {
   _isSelectable=value;
}

-(void)setMinItemSize:(NSSize)value {
   _minItemSize=value;
   [self _tileItems];
}

-(void)setMaxItemSize:(NSSize)value {
   _maxItemSize=value;
   [self _tileItems];
}

-(void)setMaxNumberOfRows:(NSUInteger)value {
   _maxNumberOfRows=value;
   [self _tileItems];
}

-(void)setMaxNumberOfColumns:(NSUInteger)value {
   _maxNumberOfColumns=value;
   [self _tileItems];
}

-(void)setBackgroundColors:(NSArray *)value {
   value=[value copy];
   [_backgroundColors release];
   _backgroundColors=value;
   [self setNeedsDisplay:YES];
}

-(void)setAllowsMultipleSelection:(BOOL)value {
   _allowsMultipleSelection=value;
}

-(BOOL)allowsEmptySelection {
   return !NSCollectionViewStateOf(self)->_disallowsEmptySelection;
}

/* What the user may do: with NO, a click in the empty space and a
   Command-click on the only item selected leave the selection as it is
   (NSCollectionViewSelection.m). The program may still empty it. */
-(void)setAllowsEmptySelection:(BOOL)value {
   NSCollectionViewStateOf(self)->_disallowsEmptySelection=!value;
}

/* With a data source, the items of its first section; without one, the
   content's items, each told whether it is selected. */
-(void)setSelectionIndexes:(NSIndexSet *)value {
   NSArray   *items;
   NSUInteger i,count;

   if(NSCollectionViewUsesDataSource(self)){
    NSMutableSet *paths=[NSMutableSet set];

    for(NSUInteger index=[value firstIndex];index!=NSNotFound;index=[value indexGreaterThanIndex:index])
     [paths addObject:[NSIndexPath indexPathForItem:(NSInteger)index inSection:0]];
    [self setSelectionIndexPaths:paths];
    return;
   }
   value=[value copy];
   [_selectionIndexes release];
   _selectionIndexes=value;
   items=NSCollectionViewStateOf(self)->_contentItems;
   count=[items count];
   for(i=0;i<count;i++){
    NSCollectionViewItem *item=[items objectAtIndex:i];
    BOOL selected=[_selectionIndexes containsIndex:i];

    if([item isSelected]!=selected)
     [item setSelected:selected];
   }
}

-(BOOL)isFirstResponder {
   return ([[self window] firstResponder]==self)?YES:NO;
}

/* A copy of the prototype showing the object; the caller owns it. */
-(NSCollectionViewItem *)newItemForRepresentedObject:object {
   NSCollectionViewItem *item;

   if(_itemPrototype==nil){
    NSLog(@"-[NSCollectionView newItemForRepresentedObject:]: %@ has no item prototype",self);
    return nil;
   }
   item=[_itemPrototype copy];
   [item setRepresentedObject:object];
   return item;
}

/* ---- Where the items are ---- */

-(NSRect)_frameForItemAtIndexPath:(NSIndexPath *)path {
   if(NSCollectionViewUsesDataSource(self))
    return [[NSCollectionViewStateOf(self)->_layout layoutAttributesForItemAtIndexPath:path] frame];
   if(path==nil || [path length]!=2 || [path section]!=0 || [path item]<0 || [path item]>=(NSInteger)[NSCollectionViewStateOf(self)->_contentItems count])
    return NSZeroRect;
   return gridFrame(gridOf(self),[path item]);
}

-(NSSet *)_indexPathsOfItemsInRect:(NSRect)rect {
   NSMutableSet *result=[NSMutableSet set];

   if(NSCollectionViewUsesDataSource(self)){
    for(NSCollectionViewLayoutAttributes *attributes in [NSCollectionViewStateOf(self)->_layout layoutAttributesForElementsInRect:rect])
     if([attributes representedElementCategory]==NSCollectionElementCategoryItem && ![attributes isHidden] &&
        NSIntersectsRect([attributes frame],rect))
      [result addObject:[attributes indexPath]];
   }
   else {
    NSCollectionViewGrid grid=gridOf(self);
    NSInteger i,count=[NSCollectionViewStateOf(self)->_contentItems count];

    for(i=0;i<count;i++)
     if(NSIntersectsRect(gridFrame(grid,i),rect))
      [result addObject:[NSIndexPath indexPathForItem:i inSection:0]];
   }
   return result;
}

-(NSIndexPath *)_indexPathForItemAtPoint:(NSPoint)point {
   NSSet *paths=[self _indexPathsOfItemsInRect:NSMakeRect(point.x,point.y,1,1)];

   for(NSIndexPath *path in paths)
    if(NSMouseInRect(point,[self _frameForItemAtIndexPath:path],YES))
     return path;
   return nil;
}

/* The content's items placed in the grid, the view sized to it. */
-(void)_tileContentItems {
   _NSCollectionViewDataSourceState *state=NSCollectionViewStateOf(self);
   NSArray  *items=state->_contentItems;
   NSInteger i,count=[items count];
   NSCollectionViewGrid grid;

   if(state->_tiling)
    return;
   state->_tiling=YES;
   grid=gridOf(self);
   if(!NSEqualSizes(grid.content,[self frame].size))
    [self setFrameSize:grid.content];
   for(i=0;i<count;i++){
    NSCollectionViewItem *item=[items objectAtIndex:i];
    NSView *view=[item view];
    BOOL    selected=[_selectionIndexes containsIndex:(NSUInteger)i];

    [view setFrame:gridFrame(grid,i)];
    if([view superview]!=self)
     [self addSubview:view positioned:NSWindowBelow relativeTo:state->_marquee];
    if([item isSelected]!=selected)
     [item setSelected:selected];
   }
   state->_tiledRect=[self visibleRect];
   state->_tiledWidth=availableSize(self).width;
   state->_tiling=NO;
   [self setNeedsDisplay:YES];
}

-(void)_tileItems {
   if(NSCollectionViewUsesDataSource(self))
    [self _tileDataSourceItems];
   else
    [self _tileContentItems];
}

/* Placed again when the space it is given changes width, or (with a data
   source, which makes only the items in view) when another part of it
   comes into view. */
-(void)_tileItemsIfNeeded {
   _NSCollectionViewDataSourceState *state=NSCollectionViewStateOf(self);
   NSSize available=availableSize(self);
   NSRect visible=[self visibleRect];

   if(state->_tiling)
    return;
   if(fabs(available.width-state->_tiledWidth)>0.5 ||
      (NSCollectionViewUsesDataSource(self) && !NSIsEmptyRect(visible) && !NSContainsRect(state->_tiledRect,visible)))
    [self _tileItems];
}

-(void)viewWillDraw {
   [self _tileItemsIfNeeded];
   [super viewWillDraw];
}

-(void)viewDidMoveToSuperview {
   [super viewDidMoveToSuperview];
   [self _tileItems];
}

/* The background: its first color, or its colors in turn row by row
   without a data source; the control background without colors. */
-(void)drawRect:(NSRect)rect {
   NSArray  *colors=_backgroundColors;
   NSInteger count=[colors count];

   if(count==0){
    [[NSColor controlBackgroundColor] setFill];
    NSRectFill(rect);
    return;
   }
   if(count==1 || NSCollectionViewUsesDataSource(self)){
    [[colors objectAtIndex:0] setFill];
    NSRectFill(rect);
    return;
   }
   {
    CGFloat   height=gridOf(self).item.height;
    NSInteger row=(NSInteger)floor(NSMinY(rect)/height);
    NSInteger last=(NSInteger)ceil(NSMaxY(rect)/height);

    for(;row<=last;row++){
     [[colors objectAtIndex:row%count] setFill];
     NSRectFill(NSIntersectionRect(rect,NSMakeRect(NSMinX([self bounds]),row*height,NSWidth([self bounds]),height)));
    }
   }
}

@end
