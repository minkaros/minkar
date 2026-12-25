/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <AppKit/NSBox.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSBezierPath.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSStringDrawer.h>
#import <AppKit/NSCell.h>
#import <AppKit/NSTextFieldCell.h>
#import <Foundation/NSKeyedArchiver.h>
#import <AppKit/NSGraphicsStyle.h>
#import <AppKit/NSRaise.h>

@interface NSBox (NSBoxLayout)
-(NSRect)_grooveRect;
-(void)_tileContentView;
@end


@implementation NSBox

-(void)encodeWithCoder:(NSCoder *)coder {
   [super encodeWithCoder:coder];
   [coder encodeInt:_borderType forKey:@"NSBox borderType"];
   [coder encodeInt:_titlePosition forKey:@"NSBox titlePosition"];
   [coder encodeSize:_contentViewMargins forKey:@"NSBox contentViewMargins"];
   [coder encodeObject:_titleCell forKey:@"NSBox titleCell"];
}

-initWithCoder:(NSCoder *)coder {
   [super initWithCoder:coder];

   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;

    _boxType=[keyed decodeIntForKey:@"NSBoxType"];
    _borderType=[keyed decodeIntForKey:@"NSBorderType"];
    _titlePosition=[keyed decodeIntForKey:@"NSTitlePosition"];
    _contentViewMargins=[keyed decodeSizeForKey:@"NSOffsets"];
    _titleCell=[[keyed decodeObjectForKey:@"NSTitleCell"] retain];
    // There is a key NSTransparent, but as far as I can tell it is always NO
    _isTransparent=[keyed decodeBoolForKey:@"NSFullyTransparent"];

    [[_subviews lastObject] setAutoresizingMask: NSViewWidthSizable| NSViewHeightSizable];
    [[_subviews lastObject] setAutoresizesSubviews:YES];

    if (_boxType == NSBoxCustom)
        {
                id obj;
                _customData = [[NSMutableDictionary alloc] init];

                obj = [keyed decodeObjectForKey:@"NSBorderWidth2"];
                if (obj == nil) obj = [NSNumber numberWithDouble:1];
                [_customData setObject:obj forKey:@"NSBorderWidth2"];

                obj = [keyed decodeObjectForKey:@"NSCornerRadius2"];
                if (obj == nil) obj = [NSNumber numberWithDouble:0];

                [_customData setObject:obj forKey:@"NSCornerRadius2"];

                obj = [keyed decodeObjectForKey:@"NSBorderColor2"];
                if (obj == nil) obj = [NSColor colorWithGenericGamma22White:0.000 alpha:0.420];
                [_customData setObject:obj forKey:@"NSBorderColor2"];

                obj = [keyed decodeObjectForKey:@"NSFillColor2"];
                if (obj == nil) obj = [NSColor colorWithGenericGamma22White:0.000 alpha:0.000];
                [_customData setObject:obj forKey:@"NSFillColor2"];
   }
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"%@ can not initWithCoder:%@",[self class],[coder class]];
   }
   return self;
}

-initWithFrame:(NSRect) frame {
  NSView *contentview;

  [super initWithFrame: frame];

   /* As one made in Interface Builder: a primary box titled "Title" in
      the small system font, its content inside the border. */
   _isTransparent = NO;
   _titleCell = [[NSTextFieldCell alloc] initTextCell:@"Title"];
   [_titleCell setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
   _borderType = NSBezelBorder;
   _titlePosition = NSAtTop;
   _contentViewMargins = NSMakeSize(5,5);
   _customData = [[NSMutableDictionary alloc] init];

  contentview = [[NSView alloc] initWithFrame:NSMakeRect(0,0,NSWidth(frame),NSHeight(frame))];
  [contentview  setAutoresizingMask: NSViewWidthSizable| NSViewHeightSizable];
  [self addSubview: contentview];
  [contentview release];
  [self setAutoresizesSubviews:YES];
  [self _tileContentView];
  return self;
}

-(void)dealloc {
   [_customData release];
   [_titleCell release];
   [super dealloc];
}

-(NSBoxType)boxType {
   return _boxType;
}

-(NSBorderType)borderType {
   return _borderType;
}

-(NSString *)title {
   return [_titleCell stringValue];
}

-(NSFont *)titleFont {
   return [_titleCell font];
}

-(__kindof NSView *)contentView {
   return [[self subviews] lastObject];
}

-(NSSize)contentViewMargins {
   return _contentViewMargins;
}

-(NSTitlePosition)titlePosition {
   return _titlePosition;
}

-(BOOL)isTransparent {
   return _isTransparent;
}

-(void)setBoxType:(NSBoxType)value {
   _boxType=value;
   [self _tileContentView];
   [self setNeedsDisplay:YES];
}

-(void)setBorderType:(NSBorderType)value {
   _borderType=value;
   [self setNeedsDisplay:YES];
}

-(void)setTitle:(NSString *)title {
   [_titleCell setStringValue:title];
   [self _tileContentView];
   [self setNeedsDisplay:YES];
}

-(void)setTitleFont:(NSFont *)font {
   [_titleCell setFont:font];
}

-(void)setContentView:(NSView *)view {
   if(![[self subviews] containsObject:view]){
    [[self subviews] makeObjectsPerformSelector:@selector(removeFromSuperview)];
    [self addSubview:view];
    [self _tileContentView];
   }
}

-(void)setContentViewMargins:(NSSize)value {
   _contentViewMargins=value;
   [self _tileContentView];
   [self setNeedsDisplay:YES];
}

-(void)setTitlePosition:(NSTitlePosition)value {
   _titlePosition=value;
   [self _tileContentView];
   [self setNeedsDisplay:YES];
}

-(void)setTransparent:(BOOL)value {
   _isTransparent=value;
   [self setNeedsDisplay:YES];
}

-(void)setTitleWithMnemonic:(NSString *)value {
   NSUnimplementedMethod();
}

-(NSAttributedString *)_attributedTitle {
   NSMutableDictionary *attributes=[NSMutableDictionary dictionary];
   NSMutableParagraphStyle *paraStyle=[[[NSParagraphStyle defaultParagraphStyle] mutableCopy] autorelease];
   NSFont              *font=[_titleCell font];

   if(font!=nil)
    [attributes setObject:font forKey:NSFontAttributeName];

   [paraStyle setLineBreakMode:NSLineBreakByClipping];
   [paraStyle setAlignment:NSLeftTextAlignment];
   [attributes setObject:paraStyle forKey:NSParagraphStyleAttributeName];

   [attributes setObject:[NSColor controlTextColor]
                  forKey: NSForegroundColorAttributeName];

   [attributes setObject:[NSColor windowBackgroundColor]
                  forKey:NSBackgroundColorAttributeName];

   return [[[NSAttributedString alloc] initWithString:[_titleCell stringValue] attributes:attributes] autorelease];
}

#define TEXTGAP 4

-(NSRect)titleRect {
   // Obtain the size the title cell prefers
   NSSize size = [_titleCell cellSize];
   NSRect bounds=[self bounds];
   NSRect result=NSZeroRect;

   result.origin.x=TEXTGAP+2;
   result.size.height=ceil(size.height);

    //result.size.width=ceil(size.width); // // NSTextField cell must be bugged we get too low values for the width here
    result.size.width = bounds.size.width - result.origin.x;  // use the whole width until the text field cell size is fixed

   switch(_titlePosition){

    case NSNoTitle:
     break;

    case NSAboveTop:
     result.origin.y=bounds.size.height-result.size.height;
     break;

    case NSAtTop:
     result.origin.y=bounds.size.height-result.size.height;
     break;

    case NSBelowTop:
     result.origin.y=bounds.size.height-(result.size.height+TEXTGAP);
     break;

    case NSAboveBottom:
     result.origin.y=TEXTGAP;
     break;

    case NSAtBottom:
     break;

    case NSBelowBottom:
     result.origin.y=0;
     break;
   }


   return result;
}

-(NSRect)borderRect {
   NSUnimplementedMethod();
   return NSMakeRect(0,0,0,0);
}

-titleCell {
   return _titleCell;
}

-(void)setFrameFromContentFrame:(NSRect)content {
// FIX, adjust content frame size to accomodate border/title
   [self setFrame:content];
}

/* Minkar: as the documentation of sizeToFit says, the content view is moved
   and resized to just enclose its subviews, and the box then resized to fit
   the content view, its margins, border and title. The subviews keep their
   place in the window: the box moves by what the content view loses on its
   left and bottom. With no subviews the content view is empty. */
-(void)sizeToFit {
   NSView *content=[self contentView];
   NSRect  inner,enclosing=NSZeroRect,frame;
   NSSize  chrome;
   BOOL    autoresizes;

   if(content==nil)
    return;
   for(NSView *view in [content subviews])
    enclosing=NSIsEmptyRect(enclosing)?[view frame]:NSUnionRect(enclosing,[view frame]);

   /* What the box adds around its content view does not depend on its size. */
   inner=NSInsetRect([self _grooveRect],_contentViewMargins.width,_contentViewMargins.height);
   if(_boxType==NSBoxCustom)
    inner=NSInsetRect(inner,[self borderWidth],[self borderWidth]);
   chrome=NSMakeSize(NSWidth(_bounds)-NSWidth(inner),NSHeight(_bounds)-NSHeight(inner));

   autoresizes=[content autoresizesSubviews];
   [content setAutoresizesSubviews:NO];
   for(NSView *view in [content subviews]){
    NSPoint origin=[view frame].origin;

    [view setFrameOrigin:NSMakePoint(origin.x-NSMinX(enclosing),origin.y-NSMinY(enclosing))];
   }

   frame=[self frame];
   frame.origin.x+=NSMinX(enclosing);
   frame.origin.y+=NSMinY(enclosing);
   frame.size=NSMakeSize(NSWidth(enclosing)+chrome.width,NSHeight(enclosing)+chrome.height);
   [self setFrame:frame];
   [content setFrame:NSMakeRect(NSMinX(inner),NSMinY(inner),NSWidth(enclosing),NSHeight(enclosing))];
   [self _tileContentView];
   [content setAutoresizesSubviews:autoresizes];
   [self setNeedsDisplay:YES];
}

/* The border's rectangle: the bounds less the title's room. A title at
   the top is drawn above the border, as Atlas draws group boxes. */
-(NSRect)_grooveRect {
   NSRect grooveRect=_bounds;
   NSRect titleRect=[self titleRect];

   /* A custom box has no title: as in the reference, one made by code keeps
      "Title" but neither shows it nor makes room for it (Sparkle's release
      notes lie on one, 24 Nov 2026). */
   if(_boxType==NSBoxCustom)
    return grooveRect;
   switch(_titlePosition){

    case NSNoTitle:
    case NSBelowTop:
    case NSAboveBottom:
     break;

    case NSAboveTop:
    case NSAtTop:
     grooveRect.size.height-=titleRect.size.height+TEXTGAP;
     break;

    case NSAtBottom:
    case NSBelowBottom:
     grooveRect.origin.y+=titleRect.size.height+TEXTGAP;
     grooveRect.size.height-=titleRect.size.height+TEXTGAP;
     break;
   }
   return grooveRect;
}

/* The content view, inside the border by the margins. */
-(void)_tileContentView {
   NSView *content=[self contentView];
   NSRect  frame=NSInsetRect([self _grooveRect],_contentViewMargins.width,_contentViewMargins.height);

   /* Within a custom box's border as well (the reference: 6 points in one
      of the default margins). */
   if(_boxType==NSBoxCustom)
    frame=NSInsetRect(frame,[self borderWidth],[self borderWidth]);

   if(content!=nil && NSWidth(frame)>0 && NSHeight(frame)>0)
    [content setFrame:frame];
}

-(void)drawRect:(NSRect)rect {
   NSRect              grooveRect=[self _grooveRect];
   NSRect              titleRect=[self titleRect];
   /* A separator is a line: its title is not shown (a nib can keep one). */
   BOOL                drawTitle=(_titlePosition!=NSNoTitle && _boxType!=NSBoxSeparator && _boxType!=NSBoxCustom);

   if([self isTransparent])
    return;

        if (_boxType == NSBoxCustom){

                // Ignoring corner radius for now.
                [[self fillColor] set];
                NSRectFill(rect);

                if (_borderType != NSNoBorder && [self borderColor] != nil && [self borderWidth] > 0)
                {
                        [[self borderColor] set];
                        /* Over the fill: a clear border leaves it (Sparkle's). */
                        NSFrameRectWithWidthUsingOperation(_bounds,[self borderWidth],NSCompositingOperationSourceOver);
                }
        } else if (_boxType == NSBoxSeparator) {
                // These are just the simple divider lines
                [[NSColor grayColor] set];
                NSBezierPath* line = [NSBezierPath bezierPath];
                if (NSWidth(grooveRect) > NSHeight(grooveRect)) {
                        [line moveToPoint: NSMakePoint(NSMinX(grooveRect), NSMidY(grooveRect))];
                        [line lineToPoint: NSMakePoint(NSMaxX(grooveRect), NSMidY(grooveRect))];
                } else {
                        [line moveToPoint: NSMakePoint(NSMidX(grooveRect), NSMinY(grooveRect))];
                        [line lineToPoint: NSMakePoint(NSMidX(grooveRect), NSMaxY(grooveRect))];
                }
                [line stroke];
        }
        else{
   switch(_borderType){
    case NSNoBorder:
     break;

    case NSLineBorder:
     [[self graphicsStyle] drawBoxWithLineInRect:grooveRect];
     break;

    case NSBezelBorder:
     [[self graphicsStyle] drawBoxWithBezelInRect:grooveRect clipRect:rect];
     break;

    case NSGrooveBorder:
     [[self graphicsStyle] drawBoxWithGrooveInRect:grooveRect clipRect:rect];
     break;
   }
        }
   if(drawTitle){
#if 0
    [[NSColor windowBackgroundColor] setFill];
    titleRect.origin.x-=TEXTGAP;
    titleRect.size.width+=TEXTGAP*2;
    NSRectFill(titleRect);
#endif
    titleRect.origin.x+=TEXTGAP;

        // Ask the cell to draw itself now
        // TODO: Should we be doing some sort of clipping setup here?
    [_titleCell setControlView:self];
    [_titleCell drawWithFrame: titleRect inView: self];
   }
}

/* 1 unless set (the documented default; a nib's custom box stores its own). */
- (CGFloat)borderWidth
{
        NSNumber *width=[_customData objectForKey:@"NSBorderWidth2"];
        return (width!=nil)?[width doubleValue]:1.0;
}

- (CGFloat)cornerRadius;
{
        return [[_customData objectForKey:@"NSCornerRadius2"] doubleValue];
}

- (NSColor *)borderColor;
{
   return [_customData objectForKey:@"NSBorderColor2"];
}

- (NSColor *)fillColor;
{
   return [_customData objectForKey:@"NSFillColor2"];
}


- (void)setBorderWidth:(CGFloat)value
{
        [_customData setObject:[NSNumber numberWithDouble:value] forKey:@"NSBorderWidth2"];
        [self _tileContentView];
        [self setNeedsDisplay:YES];
}

- (void)setCornerRadius:(CGFloat)value
{
        [_customData setObject:[NSNumber numberWithDouble:value] forKey:@"NSCornerRadius2"];
}

- (void)setBorderColor:(NSColor *)value
{
   [_customData setObject:value forKey:@"NSBorderColor2"];
}

- (void)setFillColor:(NSColor *)value
{
   [_customData setObject:value forKey:@"NSFillColor2"];
}

-(void)updateCell:(NSCell *)cell
{
    [self setNeedsDisplay:YES];
}

@end
