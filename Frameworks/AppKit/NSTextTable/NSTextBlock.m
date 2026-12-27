/* Copyright (c) 2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSTextBlock.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSGraphicsContext.h>
#import <AppKit/NSLayoutManager.h>
#import <AppKit/NSTextContainer.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSNull.h>
#import <AppKit/NSRaise.h>
#import <Foundation/NSSet.h>
#import <Foundation/NSValue.h>
#import <Foundation/NSException.h>
#import "../NSAppKitSecureDecoding.h"

#import "NSTextTable/NSTextBlockLayout.h"

/* Minkar: a block of text as its documentation describes it. Its content
   is surrounded by three layers, from the inside out the padding, the
   border and the margin, each with a width on every edge (in points or a
   percentage of the width the block is given). Its width, height and
   their limits are the content's; a block with no width takes what its
   container gives less the layers. The background color fills the
   padding and the content, each border edge is drawn in its own color.
   In the text container's coordinates the top edge is NSMinYEdge. */

static BOOL validEdge(NSRectEdge edge) {
   return (NSInteger)edge>=0 && edge<=NSMaxYEdge;
}

static BOOL validLayer(NSTextBlockLayer layer) {
   return (NSInteger)layer>=0 && layer<=NSTextBlockMargin;
}

static BOOL validDimension(NSTextBlockDimension dimension) {
   return (NSInteger)dimension>=0 && dimension<=NSTextBlockMaximumHeight;
}

static CGFloat resolve(CGFloat value,NSTextBlockValueType type,CGFloat relativeTo) {
   if(type==NSTextBlockPercentageValueType)
    return (relativeTo>=NSTextBlockUnboundedWidth || relativeTo<=0)?0:value*relativeTo/100.0;
   return value;
}

@implementation NSTextBlock

-init {
   if((self=[super init])!=nil){
    NSNull *none=[NSNull null];

    _borderColors=[[NSMutableArray alloc] initWithObjects:none,none,none,none,nil];
    _verticalAlignment=NSTextBlockTopAlignment;
   }
   return self;
}

-(void)dealloc {
   [_backgroundColor release];
   [_borderColors release];
   [super dealloc];
}

-(NSColor *)backgroundColor {
   return _backgroundColor;
}

-(NSColor *)borderColorForEdge:(NSRectEdge)edge {
   id color;

   if(!validEdge(edge) || (NSUInteger)edge>=[_borderColors count])
    return nil;
   color=[_borderColors objectAtIndex:edge];
   return (color==[NSNull null])?nil:color;
}

-(NSTextBlockVerticalAlignment)verticalAlignment {
   return _verticalAlignment;
}

/* The content's width is its width dimension. */
-(CGFloat)contentWidth {
   return _dimensionValues[NSTextBlockWidth];
}

-(NSTextBlockValueType)contentWidthValueType {
   return (NSTextBlockValueType)_dimensionValueTypes[NSTextBlockWidth];
}

-(CGFloat)valueForDimension:(NSTextBlockDimension)dimension {
   return validDimension(dimension)?_dimensionValues[dimension]:0;
}

-(NSTextBlockValueType)valueTypeForDimension:(NSTextBlockDimension)dimension {
   return validDimension(dimension)?(NSTextBlockValueType)_dimensionValueTypes[dimension]:NSTextBlockAbsoluteValueType;
}

-(CGFloat)widthForLayer:(NSTextBlockLayer)layer edge:(NSRectEdge)edge {
   return (validLayer(layer) && validEdge(edge))?_layerWidths[layer][edge]:0;
}

-(NSTextBlockValueType)widthValueTypeForLayer:(NSTextBlockLayer)layer edge:(NSRectEdge)edge {
   return (validLayer(layer) && validEdge(edge))?(NSTextBlockValueType)_layerValueTypes[layer][edge]:NSTextBlockAbsoluteValueType;
}

-(void)setBackgroundColor:(NSColor *)color {
   color=[color copy];
   [_backgroundColor release];
   _backgroundColor=color;
}

-(void)setBorderColor:(NSColor *)color {
   NSRectEdge edge;

   for(edge=0;edge<=NSMaxYEdge;edge++)
    [self setBorderColor:color forEdge:edge];
}

-(void)setBorderColor:(NSColor *)color forEdge:(NSRectEdge)edge {
   if(!validEdge(edge))
    return;
   if(_borderColors==nil){
    NSNull *none=[NSNull null];

    _borderColors=[[NSMutableArray alloc] initWithObjects:none,none,none,none,nil];
   }
   [_borderColors replaceObjectAtIndex:edge withObject:(color!=nil)?(id)color:(id)[NSNull null]];
}

-(void)setVerticalAlignment:(NSTextBlockVerticalAlignment)alignment {
   _verticalAlignment=alignment;
}

-(void)setContentWidth:(CGFloat)width type:(NSTextBlockValueType)type {
   _contentWidth=width;
   _contentWidthValueType=type;
   [self setValue:width type:type forDimension:NSTextBlockWidth];
}

-(void)setValue:(CGFloat)value type:(NSTextBlockValueType)type forDimension:(NSTextBlockDimension)dimension {
   if(!validDimension(dimension))
    return;
   _dimensionValues[dimension]=value;
   _dimensionValueTypes[dimension]=type;
   if(dimension==NSTextBlockWidth){
    _contentWidth=value;
    _contentWidthValueType=type;
   }
}

-(void)setWidth:(CGFloat)value type:(NSTextBlockValueType)type forLayer:(NSTextBlockLayer)layer {
   NSRectEdge edge;

   for(edge=0;edge<=NSMaxYEdge;edge++)
    [self setWidth:value type:type forLayer:layer edge:edge];
}

-(void)setWidth:(CGFloat)value type:(NSTextBlockValueType)type forLayer:(NSTextBlockLayer)layer edge:(NSRectEdge)edge {
   if(!validLayer(layer) || !validEdge(edge))
    return;
   _layerWidths[layer][edge]=value;
   _layerValueTypes[layer][edge]=type;
}

-(CGFloat)_widthThroughLayer:(NSTextBlockLayer)layer edge:(NSRectEdge)edge relativeTo:(CGFloat)width {
   CGFloat         result=0;
   NSTextBlockLayer each;

   if(!validLayer(layer) || !validEdge(edge))
    return 0;
   for(each=NSTextBlockPadding;each<=layer;each++)
    result+=resolve(_layerWidths[each][edge],(NSTextBlockValueType)_layerValueTypes[each][edge],width);
   return MAX(result,0);
}

/* A value of 0 is a dimension not set. */
-(CGFloat)_valueForDimension:(NSTextBlockDimension)dimension relativeTo:(CGFloat)size {
   if(!validDimension(dimension) || _dimensionValues[dimension]<=0)
    return -1;
   if((NSTextBlockValueType)_dimensionValueTypes[dimension]==NSTextBlockPercentageValueType &&
      (size>=NSTextBlockUnboundedWidth || size<=0))
    return -1;
   return resolve(_dimensionValues[dimension],(NSTextBlockValueType)_dimensionValueTypes[dimension],size);
}

-(NSRect)_contentRectAtPoint:(NSPoint)point inRect:(NSRect)rect {
   CGFloat width=NSWidth(rect);
   CGFloat left=[self _widthThroughLayer:NSTextBlockMargin edge:NSMinXEdge relativeTo:width];
   CGFloat right=[self _widthThroughLayer:NSTextBlockMargin edge:NSMaxXEdge relativeTo:width];
   CGFloat top=[self _widthThroughLayer:NSTextBlockMargin edge:NSMinYEdge relativeTo:width];
   CGFloat value,minimum,maximum;
   NSRect  result;

   result.origin.x=MAX(point.x,NSMinX(rect))+left;
   result.origin.y=point.y+top;
   value=[self _valueForDimension:NSTextBlockWidth relativeTo:width];
   result.size.width=(value>=0)?value:NSMaxX(rect)-right-result.origin.x;
   if((minimum=[self _valueForDimension:NSTextBlockMinimumWidth relativeTo:width])>=0)
    result.size.width=MAX(result.size.width,minimum);
   if((maximum=[self _valueForDimension:NSTextBlockMaximumWidth relativeTo:width])>=0)
    result.size.width=MIN(result.size.width,maximum);
   result.size.width=MAX(result.size.width,1);
   value=[self _valueForDimension:NSTextBlockHeight relativeTo:NSHeight(rect)];
   result.size.height=(value>=0)?value:MAX(NSMaxY(rect)-result.origin.y,0);
   return result;
}

-(NSRect)_boundsRectForContentRect:(NSRect)contentRect inRect:(NSRect)rect {
   CGFloat width=NSWidth(rect);
   CGFloat left=[self _widthThroughLayer:NSTextBlockMargin edge:NSMinXEdge relativeTo:width];
   CGFloat right=[self _widthThroughLayer:NSTextBlockMargin edge:NSMaxXEdge relativeTo:width];
   CGFloat top=[self _widthThroughLayer:NSTextBlockMargin edge:NSMinYEdge relativeTo:width];
   CGFloat bottom=[self _widthThroughLayer:NSTextBlockMargin edge:NSMaxYEdge relativeTo:width];
   CGFloat height=NSHeight(contentRect),value;

   if((value=[self _valueForDimension:NSTextBlockHeight relativeTo:NSHeight(rect)])>=0)
    height=value;
   if((value=[self _valueForDimension:NSTextBlockMinimumHeight relativeTo:NSHeight(rect)])>=0)
    height=MAX(height,value);
   if((value=[self _valueForDimension:NSTextBlockMaximumHeight relativeTo:NSHeight(rect)])>=0)
    height=MIN(height,value);
   return NSMakeRect(NSMinX(contentRect)-left,NSMinY(contentRect)-top,
                     NSWidth(contentRect)+left+right,MAX(height,0)+top+bottom);
}

-(NSRect)rectForLayoutAtPoint:(NSPoint)point inRect:(NSRect)rect textContainer:(NSTextContainer *)textContainer characterRange:(NSRange)range {
   return [self _contentRectAtPoint:point inRect:rect];
}

-(NSRect)boundsRectForContentRect:(NSRect)contentRect inRect:(NSRect)rect textContainer:(NSTextContainer *)textContainer characterRange:(NSRange)range {
   return [self _boundsRectForContentRect:contentRect inRect:rect];
}

/* In the drawing's own coordinates: the top edge is the lower one in a
   context that is not flipped. */
-(void)_drawBackgroundWithFrame:(NSRect)frame {
   BOOL      flipped=[[NSGraphicsContext currentContext] isFlipped];
   CGFloat   width=NSWidth(frame);
   CGFloat   margin[4],border[4];
   NSRect    box;
   NSRectEdge edge;

   for(edge=0;edge<=NSMaxYEdge;edge++){
    margin[edge]=resolve(_layerWidths[NSTextBlockMargin][edge],(NSTextBlockValueType)_layerValueTypes[NSTextBlockMargin][edge],width);
    border[edge]=resolve(_layerWidths[NSTextBlockBorder][edge],(NSTextBlockValueType)_layerValueTypes[NSTextBlockBorder][edge],width);
    margin[edge]=MAX(margin[edge],0);
    border[edge]=MAX(border[edge],0);
   }
   /* The border's box: the frame less the margins. */
   box.origin.x=NSMinX(frame)+margin[NSMinXEdge];
   box.size.width=NSWidth(frame)-margin[NSMinXEdge]-margin[NSMaxXEdge];
   box.origin.y=NSMinY(frame)+(flipped?margin[NSMinYEdge]:margin[NSMaxYEdge]);
   box.size.height=NSHeight(frame)-margin[NSMinYEdge]-margin[NSMaxYEdge];
   if(box.size.width<=0 || box.size.height<=0)
    return;

   if(_backgroundColor!=nil){
    NSRect padding=box;

    padding.origin.x+=border[NSMinXEdge];
    padding.size.width-=border[NSMinXEdge]+border[NSMaxXEdge];
    padding.origin.y+=flipped?border[NSMinYEdge]:border[NSMaxYEdge];
    padding.size.height-=border[NSMinYEdge]+border[NSMaxYEdge];
    if(padding.size.width>0 && padding.size.height>0){
     [_backgroundColor setFill];
     NSRectFillUsingOperation(padding,NSCompositeSourceOver);
    }
   }
   for(edge=0;edge<=NSMaxYEdge;edge++){
    NSColor *color=[self borderColorForEdge:edge];
    NSRect   strip=box;

    if(color==nil || border[edge]<=0)
     continue;
    switch(edge){
     case NSMinXEdge:
      strip.size.width=border[edge];
      break;
     case NSMaxXEdge:
      strip.origin.x=NSMaxX(box)-border[edge];
      strip.size.width=border[edge];
      break;
     default:
      /* The top edge (NSMinYEdge) at the bottom of the box when the
         context is not flipped; the bottom edge at its top. */
      if((edge==NSMinYEdge)==flipped)
       strip.size.height=border[edge];
      else {
       strip.origin.y=NSMaxY(box)-border[edge];
       strip.size.height=border[edge];
      }
      break;
    }
    [color setFill];
    NSRectFillUsingOperation(strip,NSCompositeSourceOver);
   }
}

-(void)drawBackgroundWithFrame:(NSRect)frame inView:(NSView *)view characterRange:(NSRange)range layoutManager:(NSLayoutManager *)layoutManager {
   [self _drawBackgroundWithFrame:frame];
}

/* ---- Archiving (the documentation of NSSecureCoding) --------------------

   MINKAR-INTERFACE-UNSOURCED: the keys a block, a table and a cell are
   archived under. The tree did not archive them and no public source gives
   the reference's keys, so each holds its own name. Every value read is
   checked: the colors with their class, the alignment and the value types
   against their enumerations, each width and value finite and at most
   MAX_DECODED_BLOCK_VALUE (Minkar's own bound; a percentage is a value). */

#define MAX_DECODED_BLOCK_VALUE 1000000.0

static NSString * const edgeKeys[NSMaxYEdge+1]={
   @"NSTextBlockBorderColorMinX",@"NSTextBlockBorderColorMinY",
   @"NSTextBlockBorderColorMaxX",@"NSTextBlockBorderColorMaxY"
};

+(BOOL)supportsSecureCoding {
   return YES;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   NSMutableArray *dimensions=[NSMutableArray array],*layers=[NSMutableArray array];
   NSRectEdge      edge;
   int             i;

   if(![coder allowsKeyedCoding])
    [NSException raise:NSInvalidArgumentException format:@"%@ can not encodeWithCoder:%@",[self class],[coder class]];
   [coder encodeObject:_backgroundColor forKey:@"NSTextBlockBackgroundColor"];
   for(edge=0;edge<=NSMaxYEdge;edge++)
    [coder encodeObject:[self borderColorForEdge:edge] forKey:edgeKeys[edge]];
   [coder encodeInt:_verticalAlignment forKey:@"NSTextBlockVerticalAlignment"];
   /* Each dimension's value and type, in the enumeration's order. */
   for(i=0;i<=NSTextBlockMaximumHeight;i++){
    [dimensions addObject:[NSNumber numberWithDouble:_dimensionValues[i]]];
    [dimensions addObject:[NSNumber numberWithInt:(int)_dimensionValueTypes[i]]];
   }
   [coder encodeObject:dimensions forKey:@"NSTextBlockDimensions"];
   /* Each layer's width and type on each edge: layers in their
      enumeration's order, edges in theirs. */
   for(i=0;i<=NSTextBlockMargin;i++)
    for(edge=0;edge<=NSMaxYEdge;edge++){
     [layers addObject:[NSNumber numberWithDouble:_layerWidths[i][edge]]];
     [layers addObject:[NSNumber numberWithInt:(int)_layerValueTypes[i][edge]]];
    }
   [coder encodeObject:layers forKey:@"NSTextBlockLayers"];
}

/* An array of count numbers, value and type in turns: each value finite
   and within the bound, each type of the enumeration. */
static NSArray *decodeValuesAndTypes(NSCoder *coder,NSString *key,NSUInteger count){
   NSArray   *array=[coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class],[NSNumber class],nil] forKey:key];
   NSUInteger i;

   if(![array isKindOfClass:[NSArray class]] || [array count]!=count)
    return nil;
   for(i=0;i<count;i+=2){
    id value=[array objectAtIndex:i],type=[array objectAtIndex:i+1];

    if(![value isKindOfClass:[NSNumber class]] || ![type isKindOfClass:[NSNumber class]])
     return nil;
    if(!NSAppKitDecodedNumberIsValid([value doubleValue],-MAX_DECODED_BLOCK_VALUE,MAX_DECODED_BLOCK_VALUE))
     return nil;
    if([type integerValue]!=NSTextBlockAbsoluteValueType && [type integerValue]!=NSTextBlockPercentageValueType)
     return nil;
   }
   return array;
}

-initWithCoder:(NSCoder *)coder {
   NSColor   *background,*borders[NSMaxYEdge+1];
   NSInteger  alignment;
   NSArray   *dimensions,*layers;
   NSRectEdge edge;
   int        i,layer;

   if(![coder allowsKeyedCoding]){
    [self release];
    [NSException raise:NSInvalidArgumentException format:@"NSTextBlock can not initWithCoder:%@",[coder class]];
    return nil;
   }
   if((self=[self init])==nil)
    return nil;
   background=[coder decodeObjectOfClass:[NSColor class] forKey:@"NSTextBlockBackgroundColor"];
   for(edge=0;edge<=NSMaxYEdge;edge++)
    borders[edge]=[coder decodeObjectOfClass:[NSColor class] forKey:edgeKeys[edge]];
   alignment=[coder decodeIntegerForKey:@"NSTextBlockVerticalAlignment"];
   dimensions=decodeValuesAndTypes(coder,@"NSTextBlockDimensions",(NSTextBlockMaximumHeight+1)*2);
   layers=decodeValuesAndTypes(coder,@"NSTextBlockLayers",(NSTextBlockMargin+1)*(NSMaxYEdge+1)*2);
   if(dimensions==nil || layers==nil || alignment<NSTextBlockTopAlignment || alignment>NSTextBlockBaselineAlignment ||
      NSAppKitDecodingHasFailed(coder)){
    NSAppKitDecodingFailed(coder,@"The text block could not be read");
    [self release];
    return nil;
   }
   [self setBackgroundColor:background];
   for(edge=0;edge<=NSMaxYEdge;edge++)
    [self setBorderColor:borders[edge] forEdge:edge];
   [self setVerticalAlignment:alignment];
   for(i=0;i<=NSTextBlockMaximumHeight;i++)
    [self setValue:[[dimensions objectAtIndex:i*2] doubleValue] type:[[dimensions objectAtIndex:i*2+1] intValue] forDimension:i];
   for(layer=0;layer<=NSTextBlockMargin;layer++)
    for(edge=0;edge<=NSMaxYEdge;edge++){
     NSUInteger at=(layer*(NSMaxYEdge+1)+edge)*2;

     [self setWidth:[[layers objectAtIndex:at] doubleValue] type:[[layers objectAtIndex:at+1] intValue] forLayer:layer edge:edge];
    }
   return self;
}

@end
