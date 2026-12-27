/* Copyright (c) 2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSTextTableBlock.h>
#import <AppKit/NSTextTable.h>
#import "NSTextTable/NSTextBlockLayout.h"
#import "../NSAppKitSecureDecoding.h"

/* Minkar: a cell of a table. Where it goes and how its background is
   drawn are its table's to say (rectForBlock:..., boundsRectForBlock:...,
   drawBackgroundForBlock:...). It starts at a row and a column and spans
   one or more of each. */
@implementation NSTextTableBlock

-initWithTable:(NSTextTable *)table startingRow:(NSInteger)startingRow rowSpan:(NSInteger)rowSpan startingColumn:(NSInteger)startingColumn columnSpan:(NSInteger)columnSpan {
   if((self=[super init])==nil)
    return nil;
   _table=[table retain];
   _startingRow=(int)MAX(startingRow,0);
   _rowSpan=(int)MAX(rowSpan,1);
   _startingColumn=(int)MAX(startingColumn,0);
   _columnSpan=(int)MAX(columnSpan,1);
   return self;
}

-(void)dealloc {
   [_table release];
   [super dealloc];
}

-(NSTextTable *)table {
   return _table;
}

-(NSInteger)startingRow {
   return _startingRow;
}

-(NSInteger)rowSpan {
   return _rowSpan;
}

-(NSInteger)startingColumn {
   return _startingColumn;
}

-(NSInteger)columnSpan {
   return _columnSpan;
}

-(NSRect)rectForLayoutAtPoint:(NSPoint)point inRect:(NSRect)rect textContainer:(NSTextContainer *)textContainer characterRange:(NSRange)range {
   if(_table==nil)
    return [super rectForLayoutAtPoint:point inRect:rect textContainer:textContainer characterRange:range];
   return [_table rectForBlock:self layoutAtPoint:point inRect:rect textContainer:textContainer characterRange:range];
}

-(NSRect)boundsRectForContentRect:(NSRect)contentRect inRect:(NSRect)rect textContainer:(NSTextContainer *)textContainer characterRange:(NSRange)range {
   if(_table==nil)
    return [super boundsRectForContentRect:contentRect inRect:rect textContainer:textContainer characterRange:range];
   return [_table boundsRectForBlock:self contentRect:contentRect inRect:rect textContainer:textContainer characterRange:range];
}

-(void)drawBackgroundWithFrame:(NSRect)frame inView:(NSView *)view characterRange:(NSRange)range layoutManager:(NSLayoutManager *)layoutManager {
   if(_table==nil)
    [super drawBackgroundWithFrame:frame inView:view characterRange:range layoutManager:layoutManager];
   else
    [_table drawBackgroundForBlock:self withFrame:frame inView:view characterRange:range layoutManager:layoutManager];
}

/* Archiving: the block's values (NSTextBlock.m), then the cell's.
   MINKAR-INTERFACE-UNSOURCED: the cell's keys; no public source gives the
   reference's, so each holds its own name. The table is read with its
   class; the starting row and column are at least 0, the spans at least
   1, and each start and span together within NSTextTableMaximumExtent. */
-(void)encodeWithCoder:(NSCoder *)coder {
   [super encodeWithCoder:coder];
   [coder encodeObject:_table forKey:@"NSTextTableBlockTable"];
   [coder encodeInteger:_startingRow forKey:@"NSTextTableBlockStartingRow"];
   [coder encodeInteger:_rowSpan forKey:@"NSTextTableBlockRowSpan"];
   [coder encodeInteger:_startingColumn forKey:@"NSTextTableBlockStartingColumn"];
   [coder encodeInteger:_columnSpan forKey:@"NSTextTableBlockColumnSpan"];
}

static BOOL validExtent(NSInteger start,NSInteger span){
   return start>=0 && span>=1 && start<=NSTextTableMaximumExtent && span<=NSTextTableMaximumExtent-start;
}

-initWithCoder:(NSCoder *)coder {
   NSTextTable *table;
   NSInteger    row,rowSpan,column,columnSpan;

   if((self=[super initWithCoder:coder])==nil)
    return nil;
   table=[coder decodeObjectOfClass:[NSTextTable class] forKey:@"NSTextTableBlockTable"];
   row=[coder decodeIntegerForKey:@"NSTextTableBlockStartingRow"];
   rowSpan=[coder decodeIntegerForKey:@"NSTextTableBlockRowSpan"];
   column=[coder decodeIntegerForKey:@"NSTextTableBlockStartingColumn"];
   columnSpan=[coder decodeIntegerForKey:@"NSTextTableBlockColumnSpan"];
   /* A cell is in a table: a table that is not one, or the cell itself
      (an archive whose table is the cell being read), is not read. */
   if(table==nil || (id)table==(id)self || ![table isKindOfClass:[NSTextTable class]] ||
      !validExtent(row,rowSpan) || !validExtent(column,columnSpan) || NSAppKitDecodingHasFailed(coder)){
    NSAppKitDecodingFailed(coder,@"The table cell could not be read");
    [self release];
    return nil;
   }
   _table=[table retain];
   _startingRow=(int)row;
   _rowSpan=(int)rowSpan;
   _startingColumn=(int)column;
   _columnSpan=(int)columnSpan;
   return self;
}

@end
