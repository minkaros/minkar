/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSTabView.h>
#import <AppKit/NSTabViewItem.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSMatrix.h>
#import <AppKit/NSPopUpButton.h>    // for indexOfSelectedItem definition
#import <Foundation/NSKeyedArchiver.h>
#import <AppKit/NSGraphicsStyle.h>
#import <AppKit/NSBezierPath.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSGraphicsContext.h>

@interface NSTabViewItem (NSTabViewLabel)
-(NSDictionary *)labelAttributes;
@end
#import <AppKit/NSRaise.h>

@interface NSTabViewItem(NSTabViewItem_private)
-(void)setTabView:(NSTabView *)tabView;
-(void)setTabState:(NSTabState)tabState;
@end

@implementation NSTabView

/* The formal protocol exists at run time. */
+(void)initialize {
   if(self==[NSTabView class])
    (void)@protocol(NSTabViewDelegate);
}

-initWithCoder:(NSCoder *)coder {
   [super initWithCoder:coder];

   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;
    unsigned flags=[keyed decodeIntForKey:@"NSTvFlags"];

    _items=[[NSMutableArray alloc] initWithArray:[keyed decodeObjectForKey:@"NSTabViewItems"]];
    _selectedItem=[keyed decodeObjectForKey:@"NSSelectedTabViewItem"];
    _allowsTruncatedLabels=[keyed decodeBoolForKey:@"NSAllowTruncatedLabels"];
    _drawsBackground=[keyed decodeBoolForKey:@"NSDrawsBackground"];
    _controlSize=(flags&0x18000000)>>27;
    if (_font==nil)
     _font=[[NSFont systemFontOfSize:13-_controlSize*2] retain];
    _type=(flags&0x7);

   switch (_type) {
       case NSTopTabsBezelBorder:
       case NSLeftTabsBezelBorder:
       case NSBottomTabsBezelBorder:
       case NSRightTabsBezelBorder: {
    // adjust the layout rectangle
    NSRect frame=[self frame];
    frame.origin.x += 8;
    frame.size.width -= 15;
    switch(_controlSize)
    {
     case NSRegularControlSize:
      frame.origin.y += 12;
      frame.size.height -= 16;
      break;
     case NSSmallControlSize:
      frame.origin.y += 9;
      frame.size.height -= 13;
      break;
     case NSMiniControlSize:
      frame.origin.y += 8;
      frame.size.height -= 12;
      break;
    }
    [self setFrame:frame];
   }

       case NSNoTabsBezelBorder:
       case NSNoTabsLineBorder:
       case NSNoTabsNoBorder:
       default:
           break;
   }
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"-[%@ %s] is not implemented for coder %@",[self class],sel_getName(_cmd),coder];
   }

   return self;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   NSUnimplementedMethod();
}

-initWithFrame:(NSRect)frame {
   [super initWithFrame:frame];
   _items=[NSMutableArray new];
   _selectedItem=nil;
   _font=[[NSFont systemFontOfSize:0] retain];
   _type=NSTopTabsBezelBorder;
   _allowsTruncatedLabels=NO;
   return self;
}

-(void)dealloc {
   [_items release];
   _selectedItem=nil;
   [_font release];
   [super dealloc];
}

-delegate {
   return _delegate;
}

-(NSSize)minimumSize {
    switch (_type) {
        case NSTopTabsBezelBorder:
        case NSLeftTabsBezelBorder:
        case NSBottomTabsBezelBorder:
        case NSRightTabsBezelBorder: {
            NSSize finalSize;
            int i, count=[_items count];

            if (count == 0)
                break;

            finalSize = [[_items objectAtIndex:0] sizeOfLabel:_allowsTruncatedLabels];
            for (i = 1; i < count; ++i)
                finalSize.width += [[_items objectAtIndex:i] sizeOfLabel:_allowsTruncatedLabels].width;

            return finalSize;
        }

        case NSNoTabsBezelBorder:
        case NSNoTabsLineBorder:
        case NSNoTabsNoBorder:
        default:
            break;
    }

    return NSMakeSize(0,0); // correct?
}

-(NSRect)rectForBorder {
    NSRect result=[self bounds];

    switch (_type) {
        case NSTopTabsBezelBorder:
            /* The pane's top runs through the middle of the tab strip; it
               stands 7 points in from the sides and bottom. */
            result=NSInsetRect(result,7,0);
            result.origin.y+=7;
            result.size.height-=7+floor([self _stripHeight]/2)+1;
            break;

        case NSLeftTabsBezelBorder:
        case NSBottomTabsBezelBorder:
        case NSRightTabsBezelBorder:
            result.size.height-=24;
            break;

        case NSNoTabsBezelBorder:
        case NSNoTabsLineBorder:
        case NSNoTabsNoBorder:
        default:
            break;
    }

    return result;
}

-(NSRect)contentRect {
   NSRect result=[self rectForBorder];

    switch (_type) {
        case NSTopTabsBezelBorder:
            /* As the reference platform's: 10 points in from the sides and
               bottom, 36 below the top (a 760x564 tab view gives 740x518). */
            result=[self bounds];
            return NSMakeRect(NSMinX(result)+10,NSMinY(result)+10,NSWidth(result)-20,NSHeight(result)-46);

        case NSLeftTabsBezelBorder:
        case NSBottomTabsBezelBorder:
        case NSRightTabsBezelBorder:
        case NSNoTabsBezelBorder:
            return NSInsetRect(result,2,2);

        case NSNoTabsLineBorder:
            return NSInsetRect(result,1,1);

        case NSNoTabsNoBorder:
        default:
            return result;
    }
}

-(NSFont *)font {
   return _font;
}

-(NSTabViewType)tabViewType {
    return _type;
}

-(BOOL)drawsBackground {
    return _drawsBackground;
}

-(BOOL)allowsTruncatedLabels {
    return _allowsTruncatedLabels;
}

-(void)setDelegate:delegate {
   _delegate=delegate;
}

-(void)setFont:(NSFont *)font {
   font=[font retain];
   [_font release];
   _font=font;
}

-(void)setTabViewType:(NSTabViewType)type {
    _type = type;
    [self setNeedsDisplay:YES];
}

-(void)setDrawsBackground:(BOOL)flag {
    _drawsBackground = flag;
    [self setNeedsDisplay:YES];
}

-(void)setAllowsTruncatedLabels:(BOOL)flag {
    _allowsTruncatedLabels = flag;
    [self setNeedsDisplay:YES];
}

-(NSInteger)numberOfTabViewItems {
    return [_items count];
}

-(NSArray *)tabViewItems {
    /* A copy, as the reference gives it: callers change the list while
      going through it (Transmission takes items out of a menu so). */
   return [[_items copy] autorelease];
}

-(NSTabViewItem *)tabViewItemAtIndex:(NSInteger)index {
    return [_items objectAtIndex:index];
}

/* A segment's shape in a rounded strip: its outer corners rounded at the
   strip's ends, square inside (no clip to a curved path needed). */
static NSBezierPath *_NSSegmentPath(NSRect r,CGFloat radius,BOOL left,BOOL right){
   NSBezierPath *path=[NSBezierPath bezierPath];
   CGFloat       rl=left?radius:0,rr=right?radius:0;

   [path moveToPoint:NSMakePoint(NSMinX(r)+rl,NSMinY(r))];
   [path lineToPoint:NSMakePoint(NSMaxX(r)-rr,NSMinY(r))];
   if(rr>0)
    [path appendBezierPathWithArcFromPoint:NSMakePoint(NSMaxX(r),NSMinY(r)) toPoint:NSMakePoint(NSMaxX(r),NSMinY(r)+rr) radius:rr];
   [path lineToPoint:NSMakePoint(NSMaxX(r),NSMaxY(r)-rr)];
   if(rr>0)
    [path appendBezierPathWithArcFromPoint:NSMakePoint(NSMaxX(r),NSMaxY(r)) toPoint:NSMakePoint(NSMaxX(r)-rr,NSMaxY(r)) radius:rr];
   [path lineToPoint:NSMakePoint(NSMinX(r)+rl,NSMaxY(r))];
   if(rl>0)
    [path appendBezierPathWithArcFromPoint:NSMakePoint(NSMinX(r),NSMaxY(r)) toPoint:NSMakePoint(NSMinX(r),NSMaxY(r)-rl) radius:rl];
   [path lineToPoint:NSMakePoint(NSMinX(r),NSMinY(r)+rl)];
   if(rl>0)
    [path appendBezierPathWithArcFromPoint:NSMakePoint(NSMinX(r),NSMinY(r)) toPoint:NSMakePoint(NSMinX(r)+rl,NSMinY(r)) radius:rl];
   [path closePath];
   return path;
}

/* Top tabs are one strip of joined segments, centered on the pane's top
   edge: each segment its label and 10 points each side. */
#define TAB_PADDING 10.0

-(CGFloat)_stripHeight {
   return 22-_controlSize*2;
}

-(CGFloat)_segmentWidthAtIndex:(NSUInteger)index {
   NSTabViewItem *item=[_items objectAtIndex:index];

   return ceil([[item label] sizeWithAttributes:[item labelAttributes]].width)+2*TAB_PADDING;
}

-(NSRect)_segmentRectAtIndex:(NSUInteger)index {
   unsigned i,count=[_items count];
   CGFloat  total=0,x;

   for(i=0;i<count;i++)
    total+=[self _segmentWidthAtIndex:i];
   x=MAX(0,floor((NSWidth([self bounds])-total)/2));
   for(i=0;i<index;i++)
    x+=[self _segmentWidthAtIndex:i];
   return NSMakeRect(x,NSHeight([self bounds])-[self _stripHeight]-1,[self _segmentWidthAtIndex:index],[self _stripHeight]);
}

-(NSRect)rectForItemLabelAtIndex:(NSUInteger)index {
   if(_type==NSTopTabsBezelBorder){
    NSRect        segment=[self _segmentRectAtIndex:index];
    NSTabViewItem *item=[_items objectAtIndex:index];
    NSSize        size=[[item label] sizeWithAttributes:[item labelAttributes]];

    /* -drawLabel:inRect: moves the label 2 points right. */
    return NSMakeRect(floor(NSMidX(segment)-size.width/2)-2,floor(NSMidY(segment)-size.height/2),
       ceil(size.width)+4,ceil(size.height));
   }

   int            i,count=[_items count];
    NSPoint        base=NSMakePoint(0,[self bounds].size.height-22);
   NSSize         size;

    base.x+=6;
    for(i=0;i<count && i<index;i++){
     size=[[_items objectAtIndex:i] sizeOfLabel:NO];

     base.x+=size.width;
     base.x+=8;
    }

    size=[[_items objectAtIndex:index] sizeOfLabel:NO];

    return NSMakeRect(base.x,base.y,size.width,size.height);
}

-(NSTabViewItem *)tabViewItemAtPoint:(NSPoint)point {
   int i,count=[_items count];

   for(i=0;i<count;i++){
    NSTabViewItem *item=[_items objectAtIndex:i];
    /* The whole tab as drawn, not only its label's text. */
    NSRect         rect=[self rectForItemBorderAtIndex:i];

    if(NSMouseInRect(point,rect,[self isFlipped]))
     return item;
   }

   return nil;
}

-(NSInteger)indexOfTabViewItem:(NSTabViewItem *)item {
    return [_items indexOfObject:item];
}

-(NSInteger)indexOfTabViewItemWithIdentifier:identifier {
    int i, count=[_items count];

    for (i = 0; i < count; ++i)
        if ([[(NSTabViewItem *)[_items objectAtIndex:i] identifier] isEqual:identifier])
            return i;

    return NSNotFound;
}

-(void)addTabViewItem:(NSTabViewItem *)item {
   [_items addObject:item];
   if(_selectedItem==nil)
    [self selectTabViewItem:item];
   [item setTabView:self];

   if ([_delegate respondsToSelector:@selector(tabViewDidChangeNumberOfTabViewItems:)])
       [_delegate tabViewDidChangeNumberOfTabViewItems:self];

   [self setNeedsDisplay:YES];
}

-(void)removeTabViewItem:(NSTabViewItem *)item {
    /* NSInteger: NSNotFound does not fit an int (removing the last item). */
    NSInteger selectedIndex = [self indexOfTabViewItem:_selectedItem];
    if (item == _selectedItem) {
        NSInteger newIndex = selectedIndex - 1;

        if (newIndex < 0) {
            newIndex = selectedIndex + 1;

            if (newIndex >= [self numberOfTabViewItems]) {
                newIndex = NSNotFound;
            }
        }

        if (newIndex == NSNotFound) {
            [[_selectedItem view] removeFromSuperview];
            _selectedItem = nil;
        } else {
            [self selectTabViewItemAtIndex:newIndex];
        }
    }

    [_items removeObject:item];

    if ([_delegate respondsToSelector:@selector(tabViewDidChangeNumberOfTabViewItems:)])
        [_delegate tabViewDidChangeNumberOfTabViewItems:self];

    [self setNeedsDisplay:YES];
}

-(void)insertTabViewItem:(NSTabViewItem *)item atIndex:(NSInteger)index {
    [_items insertObject:item atIndex:index];
    if (_selectedItem==nil)
        [self selectTabViewItem:item];
    [item setTabView:self];

    if ([_delegate respondsToSelector:@selector(tabViewDidChangeNumberOfTabViewItems:)])
        [_delegate tabViewDidChangeNumberOfTabViewItems:self];

    [self setNeedsDisplay:YES];
}

-(NSTabViewItem *)selectedTabViewItem {
   return _selectedItem;
}

-(void)setFrame:(NSRect)frame {
/* A tab view will autoresize the selected view regardless of whether autoresizesSubviews is enabled
   We do it here because resizeSubviewsWithOldSize: won't be called if autoresizesSubviews is off. */

   [super setFrame:frame];
   if(_selectedItem!=nil)
    [[_selectedItem view] setFrame:[self contentRect]];
}

- (void)_itemViewDidChange:(NSTabViewItem *)item
{
    if(item == _selectedItem){
        NSView  *itemView = [item view];

        if(itemView != nil){
            [self addSubview:itemView];
            [itemView setFrame:[self contentRect]];
        }
     [self setNeedsDisplay:YES];
    }
}

// delegate methods go here
-(void)selectTabViewItem:(NSTabViewItem *)item {
    if(item!=_selectedItem) {
        BOOL selectItem=YES;

        if ([_delegate respondsToSelector:@selector(tabView:shouldSelectTabViewItem:)])
            selectItem=[_delegate tabView:self shouldSelectTabViewItem:item];

        if (selectItem) {
            if ([_delegate respondsToSelector:@selector(tabView:willSelectTabViewItem:)])
                [_delegate tabView:self willSelectTabViewItem:item];

            [[_selectedItem view] removeFromSuperview];
            if([item view]!=nil){
             [self addSubview:[item view]];
             [[item view] setFrame:[self contentRect]];
            }
           [self setNeedsDisplay:YES];
            _selectedItem=item;

            if ([item initialFirstResponder])
                [[self window] makeFirstResponder:[item initialFirstResponder]];

            if ([_delegate respondsToSelector:@selector(tabView:didSelectTabViewItem:)])
                [_delegate tabView:self didSelectTabViewItem:item];
        }
// Since we're not opaque, we need to redraw the superview too
// Shouldn't the view machinery do this automatically?? it might now
       [[self superview] setNeedsDisplay:YES];
    }
}

-(void)selectTabViewItemAtIndex:(NSInteger)index {
    [self selectTabViewItem:[_items objectAtIndex:index]];
}

-(void)selectTabViewItemWithIdentifier:identifier {
    [self selectTabViewItemAtIndex:[self indexOfTabViewItemWithIdentifier:identifier]];
}

-(void)selectFirstTabViewItem:sender {
   [self selectTabViewItem:([_items count]==0)?nil:[_items objectAtIndex:0]];
}

-(void)selectLastTabViewItem:sender {
   [self selectTabViewItem:[_items lastObject]];
}

/* The next or previous item; nothing past either end. */
-(void)selectNextTabViewItem:sender {
   NSUInteger index=(_selectedItem==nil)?NSNotFound:[_items indexOfObjectIdenticalTo:_selectedItem];

   if(index!=NSNotFound && index+1<[_items count])
    [self selectTabViewItem:[_items objectAtIndex:index+1]];
}

-(void)selectPreviousTabViewItem:sender {
   NSUInteger index=(_selectedItem==nil)?NSNotFound:[_items indexOfObjectIdenticalTo:_selectedItem];

   if(index!=NSNotFound && index>0)
    [self selectTabViewItem:[_items objectAtIndex:index-1]];
}

-(NSControlSize)controlSize {
   return _controlSize;
}

/* The labels follow the size, as a tab view decoded from a nib does. */
-(void)setControlSize:(NSControlSize)size {
   _controlSize=size;
   [_font release];
   _font=[[NSFont systemFontOfSize:[NSFont systemFontSizeForControlSize:size]] retain];
   [self setNeedsDisplay:YES];
}

/* The position and the border are the two halves of the tab view type. */
-(NSTabPosition)tabPosition {
   switch(_type){
    case NSTopTabsBezelBorder: return NSTabPositionTop;
    case NSLeftTabsBezelBorder: return NSTabPositionLeft;
    case NSBottomTabsBezelBorder: return NSTabPositionBottom;
    case NSRightTabsBezelBorder: return NSTabPositionRight;
    default: return NSTabPositionNone;
   }
}

-(NSTabViewBorderType)tabViewBorderType {
   switch(_type){
    case NSNoTabsLineBorder: return NSTabViewBorderTypeLine;
    case NSNoTabsNoBorder: return NSTabViewBorderTypeNone;
    default: return NSTabViewBorderTypeBezel;
   }
}

-(void)setTabPosition:(NSTabPosition)position {
   NSTabViewBorderType border=[self tabViewBorderType];

   switch(position){
    case NSTabPositionTop: [self setTabViewType:NSTopTabsBezelBorder]; break;
    case NSTabPositionLeft: [self setTabViewType:NSLeftTabsBezelBorder]; break;
    case NSTabPositionBottom: [self setTabViewType:NSBottomTabsBezelBorder]; break;
    case NSTabPositionRight: [self setTabViewType:NSRightTabsBezelBorder]; break;
    default:
     [self setTabViewType:(border==NSTabViewBorderTypeLine)?NSNoTabsLineBorder:
      (border==NSTabViewBorderTypeNone)?NSNoTabsNoBorder:NSNoTabsBezelBorder];
     break;
   }
}

/* Tabs are drawn with a bezel; without tabs the border is the one asked. */
-(void)setTabViewBorderType:(NSTabViewBorderType)border {
   if([self tabPosition]!=NSTabPositionNone)
    return;
   [self setTabViewType:(border==NSTabViewBorderTypeLine)?NSNoTabsLineBorder:
    (border==NSTabViewBorderTypeNone)?NSNoTabsNoBorder:NSNoTabsBezelBorder];
}

-(void)takeSelectedTabViewItemFromSender:sender {
    if ([sender respondsToSelector:@selector(indexOfSelectedItem)])
        [self selectTabViewItemAtIndex:[sender indexOfSelectedItem]];
    else if ([sender isKindOfClass:[NSMatrix class]])
        [self selectTabViewItemAtIndex:[[sender cells] indexOfObject:[sender selectedCell]]];
}

-(NSRect)rectForItemBorderAtIndex:(NSUInteger)index {
   if(_type==NSTopTabsBezelBorder)
    return [self _segmentRectAtIndex:index];

   NSRect result=[self rectForItemLabelAtIndex:index];

   result=NSInsetRect(result,-4,0);
   result.origin.y=[self bounds].size.height-24-_controlSize;
   result.size.height=24-_controlSize;

   return result;
}

/* The strip: white segments in one rounded outline, thin separators,
   the selected one in the accent color with a white label. */
-(void)_drawTabStripInRect:(NSRect)rect {
   unsigned i,count=[_items count];
   NSInteger selected=[_items indexOfObjectIdenticalTo:_selectedItem];

   if(count==0)
    return;
   NSRect strip=NSUnionRect([self _segmentRectAtIndex:0],[self _segmentRectAtIndex:count-1]);
   if(!NSIntersectsRect(NSInsetRect(strip,-1,-1),rect))
    return;
   NSBezierPath *shape=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(strip,0.5,0.5) xRadius:5 yRadius:5];

   [_NSControlGray(1) setFill];
   [shape fill];
   if(selected!=NSNotFound){
    [[NSColor controlAccentColor] setFill];
    [_NSSegmentPath(NSInsetRect([self _segmentRectAtIndex:selected],0,0.5),4.5,selected==0,(unsigned)selected==count-1) fill];
   }
   [_NSControlGray(0.82) setFill];
   for(i=1;i<count;i++){
    if((NSInteger)i==selected || (NSInteger)i-1==selected)
     continue;
    NSRect segment=[self _segmentRectAtIndex:i];
    NSRectFill(NSMakeRect(NSMinX(segment),NSMinY(segment)+4,1,NSHeight(segment)-8));
   }
   [_NSControlGray(0.72) setStroke];
   [shape setLineWidth:1];
   [shape stroke];
   for(i=0;i<count;i++)
    [[_items objectAtIndex:i] drawLabel:_allowsTruncatedLabels inRect:[self rectForItemLabelAtIndex:i]];
}

-(void)drawRect:(NSRect)rect {
    NSGraphicsStyle *style=[self graphicsStyle];

    switch (_type) {
        case NSTopTabsBezelBorder:
            [style drawTabPaneInRect:[self rectForBorder]];
            [self _drawTabStripInRect:rect];
            break;

        case NSLeftTabsBezelBorder:
        case NSBottomTabsBezelBorder:
        case NSRightTabsBezelBorder: {
            int    i,count=[_items count];

            for(i=0;i<count;i++){
                NSTabViewItem *item=[_items objectAtIndex:i];

                // defer selected item for overlap; a tab outside the rect to draw is skipped
                if (item != _selectedItem && NSIntersectsRect([self rectForItemBorderAtIndex:i],rect)) {
                    [style drawTabInRect:[self rectForItemBorderAtIndex:i] clipRect:rect color:[item color] selected:NO];
                    [item drawLabel:_allowsTruncatedLabels inRect:[self rectForItemLabelAtIndex:i]];
                }
            }

            [style drawTabPaneInRect:[self rectForBorder]];

            if((i=[_items indexOfObjectIdenticalTo:_selectedItem])!=NSNotFound &&
               NSIntersectsRect([self rectForItemBorderAtIndex:i],rect)) {
               // now do selected item
               i = [_items indexOfObject:_selectedItem];
               /* The item's view is drawn with the tab view as its subview; marking
                  it dirty here redrew the whole tab after each small change in it. */
               [style drawTabInRect:[self rectForItemBorderAtIndex:i] clipRect:rect color:[_selectedItem color] selected:YES];

               NSRect labelRect=[self rectForItemLabelAtIndex:i];
               labelRect.origin.y+=2;

               [_selectedItem drawLabel:_allowsTruncatedLabels inRect: labelRect];

               /* Minkar: no dotted rectangle round the selected tab's
                  label (Cocotron's); the reference draws none. */
            }
            break;
        }

        case NSNoTabsBezelBorder:
            NSDrawButton([self rectForBorder],rect);
            break;

        case NSNoTabsLineBorder:
            [[NSColor blackColor] setStroke];
            NSFrameRect([self rectForBorder]);
            break;

        case NSNoTabsNoBorder:
            if (_drawsBackground) {
                [[NSColor controlColor] setFill];
                NSRectFill([self rectForBorder]);
            }
            break;

        default:
            break;
    }
}

-(void)mouseDown:(NSEvent *)event {
    NSPoint point=[self convertPoint:[event locationInWindow] fromView:nil];
    NSTabViewItem *item=[self tabViewItemAtPoint:point];

    if(item!=nil) {
        [_selectedItem setTabState:NSBackgroundTab];
        [self selectTabViewItem:item];

        // item is "pressed" until mouse up. this correct? docs unclear
        // IB 4.x "selects" immediately (at least visually)
        [_selectedItem setTabState:NSPressedTab];

// Since we're not opaque, we need to redraw the superview too
// Shouldn't the view machinery do this automatically?? it might now
       [[self superview] setNeedsDisplay:YES];
        do {
            event=[[self window] nextEventMatchingMask:NSLeftMouseUpMask|NSLeftMouseDraggedMask];
        } while([event type]!=NSLeftMouseUp);

        [_selectedItem setTabState:NSSelectedTab];
    }
    [[self superview] setNeedsDisplay:YES];
}

@end


@implementation NSTabView (Bindings)

-(NSInteger)_selectedIndex {
    return [self indexOfTabViewItem:_selectedItem];
}
-(void)_setSelectedIndex:(NSInteger)selectedIndex {
    [self selectTabViewItemAtIndex:selectedIndex];
}

@end
