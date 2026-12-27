/* Copyright (c) 2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSTextTable.h>
#import <AppKit/NSTextTableBlock.h>
#import <AppKit/NSLayoutManager.h>
#import <AppKit/NSTextContainer.h>
#import <AppKit/NSTextStorage.h>
#import <Foundation/NSCharacterSet.h>

#import "NSTextTable/NSTextBlockLayout.h"
#import "../NSAppKitSecureDecoding.h"

/* Minkar: a table of text, as its documentation describes it. Its cells
   are NSTextTableBlocks; the typesetter works out its columns when it lays
   the table out (NSTypesetterTextBlocks.m): with the automatic algorithm
   each column is as wide as its widest content and the table as wide as
   its columns, up to the width it is given (or the width it is set to,
   the columns then sharing what is left in proportion); with the fixed
   algorithm the columns share the table's width equally unless its cells
   set their widths. With collapsed borders the cells' margins are left
   out and a cell's left and top borders lie over its neighbours'; with
   empty cells hidden a cell with no text draws no background or border. */
@implementation NSTextTable

-init {
   if((self=[super init])!=nil)
    _layoutAlgorithm=NSTextTableAutomaticLayoutAlgorithm;
   return self;
}

-(NSUInteger)numberOfColumns {
   return _numberOfColumns;
}

-(BOOL)collapsesBorders {
   return _collapsesBorders;
}

-(BOOL)hidesEmptyCells {
   return _hidesEmptyCells;
}

-(NSTextTableLayoutAlgorithm)layoutAlgorithm {
   return _layoutAlgorithm;
}

-(void)setNumberOfColumns:(NSUInteger)numberOfColumns {
   _numberOfColumns=(unsigned)MIN(numberOfColumns,(NSUInteger)NSTextTableMaximumExtent);
}

-(void)setCollapsesBorders:(BOOL)yorn {
   _collapsesBorders=yorn;
}

-(void)setHidesEmptyCells:(BOOL)yorn {
   _hidesEmptyCells=yorn;
}

-(void)setLayoutAlgorithm:(NSTextTableLayoutAlgorithm)algorithm {
   _layoutAlgorithm=algorithm;
}

/* The rectangle a cell's columns take: from the columns laid out, or,
   when the table has not been laid out in that container, rect's width
   shared equally. */
static NSRect cellColumnsRect(NSTextTable *self,NSTextTableBlock *block,NSRect rect,NSTextContainer *container) {
   _NSTextTableColumns *columns=[[container layoutManager] _columnsForTextTable:self];
   NSInteger first=[block startingColumn],last=first+[block columnSpan]-1,i;
   NSRect    result=rect;

   if(columns!=nil && columns->_count>0){
    first=MIN(first,columns->_count-1);
    last=MIN(MAX(last,first),columns->_count-1);
    result.origin.x=columns->_x[first];
    result.size.width=0;
    for(i=first;i<=last;i++)
     result.size.width+=columns->_width[i];
   }
   else {
    NSInteger count=MAX((NSInteger)self->_numberOfColumns,last+1);
    CGFloat   width=NSWidth(rect)/MAX(count,1);

    result.origin.x=NSMinX(rect)+first*width;
    result.size.width=width*(last-first+1);
   }
   return result;
}

/* Collapsed borders: no margins, the left and top borders over the
   neighbours' (a cell in the first column or row keeps its own). */
static NSRect collapse(NSTextTable *self,NSTextTableBlock *block,NSRect rect,CGFloat sign) {
   CGFloat width=NSWidth(rect);

   if(!self->_collapsesBorders)
    return rect;
   if([block startingColumn]>0){
    CGFloat left=[block _widthThroughLayer:NSTextBlockBorder edge:NSMinXEdge relativeTo:width];

    rect.origin.x-=sign*left;
    rect.size.width+=sign*left;
   }
   if([block startingRow]>0){
    CGFloat top=[block _widthThroughLayer:NSTextBlockBorder edge:NSMinYEdge relativeTo:width];

    rect.origin.y-=sign*top;
    rect.size.height+=sign*top;
   }
   return rect;
}

-(NSRect)rectForBlock:(NSTextTableBlock *)block layoutAtPoint:(NSPoint)point inRect:(NSRect)rect textContainer:(NSTextContainer *)textContainer characterRange:(NSRange)range {
   NSRect columns=cellColumnsRect(self,block,rect,textContainer);
   NSRect cell=NSMakeRect(NSMinX(columns),point.y,NSWidth(columns),MAX(NSMaxY(rect)-point.y,0));
   NSRect content;

   cell=collapse(self,block,cell,1);
   if(_collapsesBorders){
    CGFloat width=NSWidth(cell);
    CGFloat left=[block _widthThroughLayer:NSTextBlockBorder edge:NSMinXEdge relativeTo:width];
    CGFloat right=[block _widthThroughLayer:NSTextBlockBorder edge:NSMaxXEdge relativeTo:width];
    CGFloat top=[block _widthThroughLayer:NSTextBlockBorder edge:NSMinYEdge relativeTo:width];

    content=NSMakeRect(NSMinX(cell)+left,NSMinY(cell)+top,MAX(NSWidth(cell)-left-right,1),MAX(NSHeight(cell)-top,0));
    return content;
   }
   return [block _contentRectAtPoint:cell.origin inRect:cell];
}

-(NSRect)boundsRectForBlock:(NSTextTableBlock *)block contentRect:(NSRect)contentRect inRect:(NSRect)rect textContainer:(NSTextContainer *)textContainer characterRange:(NSRange)range {
   if(_collapsesBorders){
    CGFloat width=NSWidth(rect);
    CGFloat left=[block _widthThroughLayer:NSTextBlockBorder edge:NSMinXEdge relativeTo:width];
    CGFloat right=[block _widthThroughLayer:NSTextBlockBorder edge:NSMaxXEdge relativeTo:width];
    CGFloat top=[block _widthThroughLayer:NSTextBlockBorder edge:NSMinYEdge relativeTo:width];
    CGFloat bottom=[block _widthThroughLayer:NSTextBlockBorder edge:NSMaxYEdge relativeTo:width];

    return NSMakeRect(NSMinX(contentRect)-left,NSMinY(contentRect)-top,NSWidth(contentRect)+left+right,NSHeight(contentRect)+top+bottom);
   }
   return [block _boundsRectForContentRect:contentRect inRect:rect];
}

/* Whether a cell holds no text: nothing in its range but the ends of its
   paragraphs and spaces. */
static BOOL cellIsEmpty(NSLayoutManager *layoutManager,NSRange range) {
   NSString       *string=[[layoutManager textStorage] string];
   NSCharacterSet *blank=[NSCharacterSet whitespaceAndNewlineCharacterSet];
   NSUInteger      i,limit=MIN(NSMaxRange(range),[string length]);

   for(i=range.location;i<limit;i++)
    if(![blank characterIsMember:[string characterAtIndex:i]])
     return NO;
   return YES;
}

-(void)drawBackgroundForBlock:(NSTextTableBlock *)block withFrame:(NSRect)frame inView:(NSView *)view characterRange:(NSRange)range layoutManager:(NSLayoutManager *)layoutManager {
   if(_hidesEmptyCells && cellIsEmpty(layoutManager,range))
    return;
   [block _drawBackgroundWithFrame:frame];
}

/* Archiving: the block's values (NSTextBlock.m), then the table's.
   MINKAR-INTERFACE-UNSOURCED: the table's keys; no public source gives the
   reference's, so each holds its own name. The number of columns is at
   most NSTextTableMaximumExtent, the layout algorithm one of its
   enumeration. */
-(void)encodeWithCoder:(NSCoder *)coder {
   [super encodeWithCoder:coder];
   [coder encodeInteger:_numberOfColumns forKey:@"NSTextTableNumberOfColumns"];
   [coder encodeBool:_collapsesBorders forKey:@"NSTextTableCollapsesBorders"];
   [coder encodeBool:_hidesEmptyCells forKey:@"NSTextTableHidesEmptyCells"];
   [coder encodeInt:_layoutAlgorithm forKey:@"NSTextTableLayoutAlgorithm"];
}

-initWithCoder:(NSCoder *)coder {
   NSInteger columns;
   NSInteger algorithm;

   if((self=[super initWithCoder:coder])==nil)
    return nil;
   columns=[coder decodeIntegerForKey:@"NSTextTableNumberOfColumns"];
   algorithm=[coder decodeIntegerForKey:@"NSTextTableLayoutAlgorithm"];
   if(columns<0 || columns>NSTextTableMaximumExtent ||
      (algorithm!=NSTextTableAutomaticLayoutAlgorithm && algorithm!=NSTextTableFixedLayoutAlgorithm) ||
      NSAppKitDecodingHasFailed(coder)){
    NSAppKitDecodingFailed(coder,@"The text table could not be read");
    [self release];
    return nil;
   }
   _numberOfColumns=(unsigned)columns;
   _collapsesBorders=[coder decodeBoolForKey:@"NSTextTableCollapsesBorders"];
   _hidesEmptyCells=[coder decodeBoolForKey:@"NSTextTableHidesEmptyCells"];
   _layoutAlgorithm=algorithm;
   return self;
}

@end
