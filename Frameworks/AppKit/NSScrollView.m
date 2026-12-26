/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <objc/runtime.h>
#import <AppKit/NSScrollView.h>
#import <AppKit/NSScroller.h>
#import <AppKit/NSClipView.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSRulerView.h>
#import <Foundation/NSKeyedArchiver.h>
#import <AppKit/NSCursor.h>
#import <AppKit/NSRaise.h>

NSString *const NSScrollViewWillStartLiveMagnifyNotification=@"NSScrollViewWillStartLiveMagnifyNotification";
NSString *const NSScrollViewDidEndLiveMagnifyNotification=@"NSScrollViewDidEndLiveMagnifyNotification";
/* Modifications Copyright (c) 2026 The Minkar contributors (BSD-2-Clause).
   MINKAR-INTERFACE-UNSOURCED: the strings of the three live scroll
   notifications; the documentation gives the names, not the strings. Each
   holds its own name. See Docs/Licensing.md. */
NSString *const NSScrollViewWillStartLiveScrollNotification=@"NSScrollViewWillStartLiveScrollNotification";
NSString *const NSScrollViewDidLiveScrollNotification=@"NSScrollViewDidLiveScrollNotification";
NSString *const NSScrollViewDidEndLiveScrollNotification=@"NSScrollViewDidEndLiveScrollNotification";

static char liveScrollKey;

@implementation NSScrollView

static Class _rulerViewClass = nil;

+(void)initialize
{
    if (self == [NSScrollView class]) {
        _rulerViewClass = [NSRulerView class];
    }
}

/* The room a border takes on each side: what -insetBounds takes off the
   scroll view's bounds. */
static CGFloat borderInset(NSBorderType borderType) {
   switch(borderType){
    case NSLineBorder:
    case NSBezelBorder:
     return 1;
    case NSGrooveBorder:
     return 2;
    case NSNoBorder:
    default:
     return 0;
   }
}

/* The room a scroller of that class takes beside the content: its width
   for the control size and style, as the class gives it; none without a
   class. Minkar's scroll views always lay their scrollers out beside the
   content (legacy), so an overlay style takes the same room. */
static CGFloat scrollerRoom(Class scrollerClass,NSControlSize controlSize,NSScrollerStyle scrollerStyle) {
   if(scrollerClass==Nil)
    return 0;
   return [scrollerClass scrollerWidthForControlSize:controlSize scrollerStyle:NSScrollerStyleLegacy];
}

/* API 19 (10.7): the size of a scroll view whose content view (clip view)
   is contentSize, with these scrollers and border, laid out as
   -clipViewFrame does; and the other way round. */
+(NSSize)frameSizeForContentSize:(NSSize)contentSize horizontalScrollerClass:(Class)horizontalScrollerClass verticalScrollerClass:(Class)verticalScrollerClass borderType:(NSBorderType)borderType controlSize:(NSControlSize)controlSize scrollerStyle:(NSScrollerStyle)scrollerStyle {
   CGFloat border=borderInset(borderType)*2;

   contentSize.width+=scrollerRoom(verticalScrollerClass,controlSize,scrollerStyle)+border;
   contentSize.height+=scrollerRoom(horizontalScrollerClass,controlSize,scrollerStyle)+border;
   return contentSize;
}

+(NSSize)contentSizeForFrameSize:(NSSize)frameSize horizontalScrollerClass:(Class)horizontalScrollerClass verticalScrollerClass:(Class)verticalScrollerClass borderType:(NSBorderType)borderType controlSize:(NSControlSize)controlSize scrollerStyle:(NSScrollerStyle)scrollerStyle {
   CGFloat border=borderInset(borderType)*2;

   frameSize.width-=scrollerRoom(verticalScrollerClass,controlSize,scrollerStyle)+border;
   frameSize.height-=scrollerRoom(horizontalScrollerClass,controlSize,scrollerStyle)+border;
   return frameSize;
}

/* The older forms: NSScroller's scrollers, regular size. Until 19 Dec
   2026 they took 1 point for a line border and 2 for a groove, while the
   scroll view's layout takes 2 and 4. */
+(NSSize)frameSizeForContentSize:(NSSize)contentSize hasHorizontalScroller:(BOOL)hasHorizontalScroller hasVerticalScroller:(BOOL)hasVerticalScroller borderType:(NSBorderType)borderType {
   return [self frameSizeForContentSize:contentSize horizontalScrollerClass:hasHorizontalScroller?[NSScroller class]:Nil
      verticalScrollerClass:hasVerticalScroller?[NSScroller class]:Nil borderType:borderType controlSize:NSRegularControlSize scrollerStyle:NSScrollerStyleLegacy];
}

+(NSSize)contentSizeForFrameSize:(NSSize)frameSize hasHorizontalScroller:(BOOL)hasHorizontalScroller hasVerticalScroller:(BOOL)hasVerticalScroller borderType:(NSBorderType)borderType {
   return [self contentSizeForFrameSize:frameSize horizontalScrollerClass:hasHorizontalScroller?[NSScroller class]:Nil
      verticalScrollerClass:hasVerticalScroller?[NSScroller class]:Nil borderType:borderType controlSize:NSRegularControlSize scrollerStyle:NSScrollerStyleLegacy];
}

+(void)setRulerViewClass:(Class)class
{
    _rulerViewClass = class;
}

+(Class)rulerViewClass
{
    return _rulerViewClass;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   NSUnimplementedMethod();
}

-initWithCoder:(NSCoder *)coder {
   [super initWithCoder:coder];

   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;
    unsigned           flags=[keyed decodeIntForKey:@"NSsFlags"];
    
    _hasVerticalScroller=(flags&0x10)?YES:NO;
    _hasHorizontalScroller=(flags&0x20)?YES:NO;
    _autohidesScrollers=(flags&0x200)?YES:NO;
    _borderType=flags&0x03;
    _clipView=[[keyed decodeObjectForKey:@"NSContentView"] retain];
    _verticalScroller=[[keyed decodeObjectForKey:@"NSVScroller"] retain];
    _horizontalScroller=[[keyed decodeObjectForKey:@"NSHScroller"] retain];
    [_verticalScroller setTarget:self];
    [_verticalScroller setAction:@selector(_verticalScroll:)];
    [_horizontalScroller setTarget:self];
    [_horizontalScroller setAction:@selector(_horizontalScroll:)];
    _headerClipView=[[keyed decodeObjectForKey:@"NSHeaderClipView"] retain];
    _cornerView=[[keyed decodeObjectForKey:@"NSCornerView"] retain];
    _backgroundColor=[[NSColor controlBackgroundColor] copy];
    
    BOOL copyOnScroll=(flags&0x80)?YES:NO;
    if (copyOnScroll) {
        _drawsBackground = YES;
        [_clipView setDrawsBackground:YES];
        [_clipView setCopiesOnScroll:YES];
    } else {
        _drawsBackground = [_clipView drawsBackground];
    }

    _verticalLineScroll=10.0;  // the default value in IB is 10
    _verticalPageScroll=10.0;
    _horizontalLineScroll=10.0;
    _verticalLineScroll=10.0;
    id scrollAmts = [keyed decodeObjectForKey:@"NSScrollAmts"];
    if ([scrollAmts isKindOfClass:[NSData class]] && [scrollAmts length] == 4*sizeof(NSSwappedFloat)) {
        NSSwappedFloat *amts = (NSSwappedFloat *)[scrollAmts bytes];
        _horizontalPageScroll = NSSwapBigFloatToHost(amts[0]);
        _verticalPageScroll = NSSwapBigFloatToHost(amts[1]);
        _horizontalLineScroll = NSSwapBigFloatToHost(amts[2]);
        _verticalLineScroll = NSSwapBigFloatToHost(amts[3]);
    }
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"-[%@ %s] is not implemented for coder %@",[self class], sel_getName(_cmd),coder];
   }

   return self;
}

-(void)postAwakeFromNib {
   if(!_hasVerticalScroller)
    [_verticalScroller removeFromSuperview];
   if(!_hasHorizontalScroller)
    [_horizontalScroller removeFromSuperview];
}

-(NSRect)insetBounds {
   CGFloat inset=borderInset(_borderType);

   return NSInsetRect([self bounds],inset,inset);
}

-(NSView *)_headerView {
   NSView *document=[self documentView];

   if([document respondsToSelector:@selector(headerView)])
    return [document performSelector:@selector(headerView)];

   return nil;
}

-(NSView *)_cornerView {
   id document=[self documentView];

   if([document respondsToSelector:@selector(cornerView)])
    return [document performSelector:@selector(cornerView)];

   return nil;
}

-(NSRect)headerClipViewFrame {
    NSView *headerView=[self _headerView];

    if (headerView == nil)
        return NSZeroRect;

    NSRect  result=[self insetBounds];
    result.size.height=[headerView bounds].size.height;
    result.size.width-=[NSScroller scrollerWidth];

    return result;
}

-(NSRect)cornerViewFrame {
    NSView *headerView = [self _headerView];

    if (headerView == nil)
        return NSZeroRect;

    NSRect bounds = [self insetBounds];
    NSRect frame;
    frame.origin.x = bounds.origin.x+bounds.size.width-[NSScroller scrollerWidth];
    frame.origin.y = bounds.origin.y;
    frame.size.width = [NSScroller scrollerWidth];
    frame.size.height = [headerView bounds].size.height;

    return frame;
}

-(NSRect)horizontalRulerFrame {
    NSRect result=[self insetBounds];
    
    result.size.height = [_horizontalRuler requiredThickness];

    // The horizontal ruler spans the entire width of the scrollview
    
    return result;
}

-(NSRect)verticalRulerFrame {
    NSRect result=[self insetBounds];
    
    result.size.width = [_verticalRuler requiredThickness];
    if ([self rulersVisible] && [self hasHorizontalRuler]) {
        // The vertical ruler is positioned below the horizontal ruler
        result.origin.y += [_horizontalRuler requiredThickness];
        result.size.height -= [_horizontalRuler requiredThickness];
    }
    
    return result;
}

-(NSRect)clipViewFrame {
   NSRect bounds=[self insetBounds];
   NSRect result;

   result.origin.x=bounds.origin.x;
   result.origin.y=bounds.origin.y;

   result.size.width=bounds.size.width;
   if([self hasVerticalScroller] && ![_verticalScroller isHidden])
    result.size.width-=[NSScroller scrollerWidth];
   if([self rulersVisible] && [self hasVerticalRuler]) {
    result.origin.x+=[self verticalRulerFrame].size.width;
    result.size.width-=[self verticalRulerFrame].size.width;
   }

   result.size.height=bounds.size.height;
   if([self hasHorizontalScroller] && ![_horizontalScroller isHidden]){
    result.size.height-=[NSScroller scrollerWidth];
   }
   if([self rulersVisible] && [self hasHorizontalRuler]) {
    result.origin.y+=[self horizontalRulerFrame].size.height;
    result.size.height-=[self horizontalRulerFrame].size.height;
   }

   if ([self _headerView] != nil) {
       result.origin.y+=[self headerClipViewFrame].size.height;
       result.size.height-=[self headerClipViewFrame].size.height;
   }

   return result;
}

-(NSRect)verticalScrollerFrame {
   NSRect bounds=[self insetBounds];
   NSRect result;

   result.origin.x=bounds.origin.x+bounds.size.width-[NSScroller scrollerWidth];
   result.origin.y=bounds.origin.y;
   result.size.width=[NSScroller scrollerWidth];
   result.size.height=bounds.size.height;
    if([self hasHorizontalScroller] && ![_horizontalScroller isHidden])
        result.size.height-=[NSScroller scrollerWidth];

    if ([self _headerView] != nil) {
       result.origin.y+=[self headerClipViewFrame].size.height;
       result.size.height-=[self headerClipViewFrame].size.height;
   }
    if([self rulersVisible] && [self hasHorizontalRuler]) {
       result.origin.y+=[_horizontalRuler requiredThickness];
       result.size.height-=[_horizontalRuler requiredThickness];
   }

   return result;
}

-(NSRect)horizontalScrollerFrame {
   NSRect bounds=[self insetBounds];
   NSRect result;

   result.origin.x=bounds.origin.x;
   result.origin.y=(bounds.origin.y+bounds.size.height)-[NSScroller scrollerWidth];
   result.size.width=bounds.size.width;
   if([self hasVerticalScroller] && ![_verticalScroller isHidden])
    result.size.width-=[NSScroller scrollerWidth];

   result.size.height=[NSScroller scrollerWidth];

    if([self rulersVisible] && [self hasVerticalRuler]) {
       result.origin.x+=[_verticalRuler requiredThickness];
       result.size.width-=[_verticalRuler requiredThickness];
   }

   return result;
}

-(void)createVerticalScrollerIfNeeded {
   if(_verticalScroller==nil){
    _verticalScroller=[[NSScroller alloc] initWithFrame:[self verticalScrollerFrame]];
    [_verticalScroller setAutoresizingMask: NSViewMinXMargin |NSViewHeightSizable];
    [_verticalScroller setTarget:self];
    [_verticalScroller setAction:@selector(_verticalScroll:)];
   }
}

-(void)createHorizontalScrollerIfNeeded {
   if(_horizontalScroller==nil){
    _horizontalScroller=[[NSScroller alloc] initWithFrame:[self horizontalScrollerFrame]];
    [_horizontalScroller setAutoresizingMask: NSViewMaxYMargin|NSViewWidthSizable];
    [_horizontalScroller setTarget:self];
    [_horizontalScroller setAction:@selector(_horizontalScroll:)];
   }
}

-initWithFrame:(NSRect)frame {
   [super initWithFrame:frame];

   _clipView=[[NSClipView alloc] initWithFrame:[self clipViewFrame]];
   [_clipView setAutoresizingMask:NSViewWidthSizable|NSViewHeightSizable];

   _hasVerticalScroller=NO;
   _hasHorizontalScroller=NO;
   _drawsBackground=YES;
   _borderType=NSNoBorder;
   _backgroundColor=[[NSColor controlBackgroundColor] copy];

   [self setLineScroll:1.0];
   [self setPageScroll:10.0];		//entirely arbitrary
   [self setAutoresizesSubviews:YES];

   [self addSubview:_clipView];

   return self;
}

-(void)dealloc {
   [_clipView release];
   [_verticalScroller release];
   [_horizontalScroller release];
   [_headerClipView release];
   [_cornerView release];
   [_horizontalRuler release];
   [_verticalRuler release];
   [_backgroundColor release];
   [super dealloc];
}

-(BOOL)isOpaque {
   return _drawsBackground;
}

-(BOOL)isFlipped {
   return YES;
}

-(NSSize)contentSize {
   return [_clipView frame].size;
}

-(void)createHeaderAndCornerViewsIfNeeded {

   if([self _headerView]==nil){
    [_headerClipView removeFromSuperview];
    [_headerClipView autorelease];
    _headerClipView=nil;
   }
   else if([self _headerView]!=nil && _headerClipView==nil) {
    _headerClipView = [[NSClipView alloc] initWithFrame:[self headerClipViewFrame]];
    [_headerClipView setDocumentView:[self _headerView]];

    [self addSubview:_headerClipView];
    [_headerClipView setAutoresizingMask:NSViewWidthSizable|NSViewHeightSizable];
    [_headerClipView setAutoresizesSubviews:YES];
   }

    if([self _cornerView]==nil){
        [_cornerView removeFromSuperview];
        [_cornerView release];
        _cornerView = nil;
    }
    else if ([self _cornerView] != nil && _cornerView == nil) {
        // Use the document corner view - and it's a retained property
        _cornerView = [[self _cornerView] retain];
        [self addSubview:_cornerView];
    }
}    

-(void)createRulerViewsIfNeeded {
    if ([_horizontalRuler superview] != nil)
        [_horizontalRuler removeFromSuperview];
    if ([_verticalRuler superview] != nil)
        [_verticalRuler removeFromSuperview];

    if (_rulersVisible) {
        if (_hasHorizontalRuler) {
            if (_horizontalRuler == nil)
                _horizontalRuler = [[[[self class] rulerViewClass] alloc] initWithScrollView:self orientation:NSHorizontalRuler];

            [self addSubview:_horizontalRuler];
        }
        if (_hasVerticalRuler) {
            if (_verticalRuler == nil)
                _verticalRuler = [[[[self class] rulerViewClass] alloc] initWithScrollView:self orientation:NSVerticalRuler];
            
            [self addSubview:_verticalRuler];
        }
    }
}

-documentView {
   return [_clipView documentView];
}

-(NSClipView *)contentView {
   return _clipView;
}

-(NSRect)documentVisibleRect {
    return [_clipView documentVisibleRect];
}

-(BOOL)drawsBackground {
   return [_clipView drawsBackground];
}

-(NSColor *)backgroundColor {
   return [_clipView backgroundColor];
}

-(NSBorderType)borderType {
   return _borderType;
}

-(NSScroller *)verticalScroller {
   return _verticalScroller;
}

-(NSScroller *)horizontalScroller {
   return _horizontalScroller;
}

-(NSRulerView *)verticalRulerView
{
    return _verticalRuler;
}

- (void)setVerticalRulerView:(NSRulerView *)ruler
{
    ruler = [ruler retain];
    if (_verticalRuler) {
        [_verticalRuler removeFromSuperview];
        [_verticalRuler release];
    }
    _verticalRuler = ruler;
    if (_verticalRuler) {
        [_verticalRuler setScrollView:self];
        [_verticalRuler setOrientation:NSVerticalRuler];
        [self addSubview:_verticalRuler];
    }
    _hasVerticalRuler = _verticalRuler != nil;
    [self tile];
}

- (void)setHorizontalRulerView:(NSRulerView *)ruler
{
    ruler = [ruler retain];
    if (_horizontalRuler) {
        [_horizontalRuler removeFromSuperview];
        [_horizontalRuler release];
    }
    _horizontalRuler = ruler;
    if (_horizontalRuler) {
        [_horizontalRuler setScrollView:self];
        [_horizontalRuler setOrientation:NSHorizontalRuler];
        [self addSubview:_horizontalRuler];
    }
    _hasHorizontalRuler = _horizontalRuler != nil;
    [self tile];
}

-(NSRulerView *)horizontalRulerView
{
    return _horizontalRuler;
}

-(BOOL)hasVerticalScroller {
   return _hasVerticalScroller;
}

-(BOOL)hasHorizontalScroller {
   return _hasHorizontalScroller;
}

-(BOOL)hasVerticalRuler
{
    return _hasVerticalRuler;
}

-(BOOL)hasHorizontalRuler
{
    return _hasHorizontalRuler;
}

-(BOOL)rulersVisible
{
    return _rulersVisible;
}

-(CGFloat)verticalLineScroll {
    return _verticalLineScroll;
}

-(CGFloat)horizontalLineScroll {
    return _horizontalLineScroll;
}

-(CGFloat)verticalPageScroll {
    return _verticalPageScroll;
}

-(CGFloat)horizontalPageScroll {
    return _horizontalPageScroll;
}

-(CGFloat)lineScroll {
    return [self verticalLineScroll];
}

-(CGFloat)pageScroll {
    return [self verticalPageScroll];
}

-(BOOL)scrollsDynamically {
    return _scrollsDynamically;
}

static char predominantAxisKey;

/* Scrolling mostly along one axis moves along that one only (YES unless
   set otherwise). */
-(BOOL)usesPredominantAxisScrolling {
   NSNumber *value=objc_getAssociatedObject(self,&predominantAxisKey);
   return value!=nil?[value boolValue]:YES;
}

-(void)setUsesPredominantAxisScrolling:(BOOL)flag {
   objc_setAssociatedObject(self,&predominantAxisKey,flag?nil:[NSNumber numberWithBool:NO],OBJC_ASSOCIATION_RETAIN);
}

/* The documentation: flashes the overlay scrollers, so the user sees them
   for a moment. Atlas's scrollers are of the legacy style
   (+[NSScroller preferredScrollerStyle]) and always shown, so there is
   nothing to flash: nothing to do, which is what the call asks for. */
-(void)flashScrollers {
}

-(BOOL)autohidesScrollers {
   return _autohidesScrollers;
}

-(NSCursor *)documentCursor {
   return _documentCursor;
}

-(void)setDocumentView:(NSView *)view {
   [_clipView setDocumentView:view];
   [self reflectScrolledClipView:_clipView];
}

-(void)setContentView:(NSClipView *)clipView {
   [_clipView removeFromSuperview];
   [_clipView autorelease];

   _clipView=[clipView retain];
   [self addSubview:_clipView];
   [_clipView setAutoresizingMask:NSViewWidthSizable|NSViewHeightSizable];
   [_clipView setAutoresizesSubviews:YES];
   [self tile];
}

/* The scroll view's background is its clip view's: drawsBackground
   answers from it, and setting it sets the clip view's. Without this the
   clip view went on filling its background over what lies under the
   scroll view (iTerm2 draws its terminal in a view under it). */
-(void)setDrawsBackground:(BOOL)value {
   _drawsBackground=value;
   [_clipView setDrawsBackground:value];
   if(!_drawsBackground)
    [_clipView setCopiesOnScroll:NO];
}

-(void)setBackgroundColor:(NSColor *)color {
   [_clipView setBackgroundColor:color];
}

-(void)setBorderType:(NSBorderType)borderType {
   if(_borderType!=borderType){
    _borderType=borderType;
    [self tile];
   }
}

-(void)setVerticalScroller:(NSScroller *)scroller {
   scroller=[scroller retain];
   [_verticalScroller removeFromSuperview];
   [_verticalScroller release];
   _verticalScroller=scroller;
   [_verticalScroller setTarget:self];
   [_verticalScroller setAction:@selector(_verticalScroll:)];

   if(_hasVerticalScroller)
    [self addSubview:_verticalScroller];
   
   [self tile];
}

-(void)setHorizontalScroller:(NSScroller *)scroller {
   scroller=[scroller retain];
   [_horizontalScroller removeFromSuperview];
   [_horizontalScroller release];
   _horizontalScroller=scroller;
   [_horizontalScroller setTarget:self];
   [_horizontalScroller setAction:@selector(_horizontalScroll:)];

   if(_hasHorizontalScroller)
    [self addSubview:_horizontalScroller];
    
   [self tile];
}

-(void)setHasVerticalScroller:(BOOL)flag {
   if(flag){
    if(!_hasVerticalScroller){
     _hasVerticalScroller=flag;
     [self createVerticalScrollerIfNeeded];
     [self addSubview:_verticalScroller];
     [self tile];
    }
   }
   else {
    if(_hasVerticalScroller){
     _hasVerticalScroller=flag;
     [_verticalScroller removeFromSuperview];
     [self tile];
    }
   }
}

-(void)setHasHorizontalScroller:(BOOL)flag {
   if(flag){
    if(!_hasHorizontalScroller){
     _hasHorizontalScroller=flag;
     [self createHorizontalScrollerIfNeeded];
     [self addSubview:_horizontalScroller];
     [self tile];
    }
   }
   else {
    if(_hasHorizontalScroller){
     _hasHorizontalScroller=flag;
     [_horizontalScroller removeFromSuperview];
     [self tile];
    }
   }
}

-(void)setHasVerticalRuler:(BOOL)flag
{
    if (_hasVerticalRuler != flag) {
        _hasVerticalRuler = flag;
        [self tile];
        [_verticalRuler setNeedsDisplay:flag];
    }
}

-(void)setHasHorizontalRuler:(BOOL)flag
{
    if (_hasHorizontalRuler != flag) {
        _hasHorizontalRuler = flag;
        [self tile];
        [_horizontalRuler setNeedsDisplay:flag];
    }
}

-(void)setRulersVisible:(BOOL)flag
{
    if (_rulersVisible != flag) {
        _rulersVisible = flag;
        [self tile];
    }
}

-(void)setVerticalLineScroll:(CGFloat)value {
    if (value > 0.0)
        _verticalLineScroll = value;
}

-(void)setHorizontalLineScroll:(CGFloat)value {
    if (value > 0.0)
        _horizontalLineScroll = value;
}

-(void)setVerticalPageScroll:(CGFloat)value {
    if (value > 0.0)
        _verticalPageScroll = value;
}

-(void)setHorizontalPageScroll:(CGFloat)value {
    if (value > 0.0)
        _horizontalPageScroll = value;
}

-(void)setLineScroll:(CGFloat)value {
    [self setHorizontalLineScroll:value];
    [self setVerticalLineScroll:value];
}

-(void)setPageScroll:(CGFloat)value {
    [self setHorizontalPageScroll:value];
    [self setVerticalPageScroll:value];
}

-(void)setScrollsDynamically:(BOOL)flag {
    _scrollsDynamically = flag;
}

/* The clip view's document cursor (NSClipView keeps its rectangle). */
-(void)setDocumentCursor:(NSCursor *)cursor {
   [_documentCursor release];
   _documentCursor=[cursor retain];
   [_clipView setDocumentCursor:cursor];
}

-(void)setAutohidesScrollers:(BOOL)value {
   _autohidesScrollers=value;
// FIXME: tile or hide/show scrollers?
}

-(void)tile {
   NSRect frame;

   [self createHeaderAndCornerViewsIfNeeded];
   [self createRulerViewsIfNeeded];

   frame=[self headerClipViewFrame];
   [_headerClipView setFrame:frame];

   frame=[self cornerViewFrame];
   [_cornerView setFrame:frame];

    frame = [self verticalScrollerFrame];
   [_verticalScroller setFrame:frame];

    frame = [self horizontalScrollerFrame];
   [_horizontalScroller setFrame:frame];
    
    frame = [self clipViewFrame];
   /* Minkar: the content insets keep the document clear of what lies over
      the scroll view's edges (TextMate's file browser header lay over its
      first row). The reference lets the content scroll under them; here the
      clip view is inset. */
   {
    NSEdgeInsets insets=[self contentInsets];

    frame.origin.x+=insets.left;
    frame.origin.y+=insets.top;
    frame.size.width=MAX(0,frame.size.width-insets.left-insets.right);
    frame.size.height=MAX(0,frame.size.height-insets.top-insets.bottom);
   }
   [_clipView setFrame:frame];

   frame=[self horizontalRulerFrame];
   [_horizontalRuler setFrame:frame];
   
   frame=[self verticalRulerFrame];
   [_verticalRuler setFrame:frame];

   frame=[_clipView bounds];
   if(![self hasVerticalScroller])
    frame.origin.y=0;
   if(![self hasHorizontalScroller])
    frame.origin.x=0;
   [_clipView setBoundsOrigin:frame.origin];

   [self reflectScrolledClipView:_clipView];
   /* The clip view's cursor rectangle follows its new visible part. */
   if([_clipView documentCursor]!=nil)
    [[self window] invalidateCursorRectsForView:_clipView];
}

/* Live scrolling (AppKit's documentation of the three notifications): it
   starts with a scroll the user makes, goes on with each change of the
   content view's origin it causes, and ends when the gesture ends (its
   momentum, if any, is not tracked). A mouse wheel, which gives no phases,
   makes each step a live scroll of its own. */
-(void)_liveScrollWillChange:(NSEvent *)event {
   if(objc_getAssociatedObject(self,&liveScrollKey)!=nil)
    return;
   if([event phase]==NSEventPhaseNone && [event momentumPhase]!=NSEventPhaseNone)
    return;
   objc_setAssociatedObject(self,&liveScrollKey,[NSNumber numberWithBool:YES],OBJC_ASSOCIATION_RETAIN);
   [[NSNotificationCenter defaultCenter] postNotificationName:NSScrollViewWillStartLiveScrollNotification object:self];
}

-(void)_liveScrollDidChange:(NSEvent *)event {
   NSEventPhase phase=[event phase],momentum=[event momentumPhase];
   BOOL         ended;

   if(objc_getAssociatedObject(self,&liveScrollKey)==nil)
    return;
   [[NSNotificationCenter defaultCenter] postNotificationName:NSScrollViewDidLiveScrollNotification object:self];
   if(phase==NSEventPhaseNone && momentum==NSEventPhaseNone)
    ended=YES;
   else
    ended=(phase&(NSEventPhaseEnded|NSEventPhaseCancelled))!=0;
   if(ended){
    objc_setAssociatedObject(self,&liveScrollKey,nil,OBJC_ASSOCIATION_RETAIN);
    [[NSNotificationCenter defaultCenter] postNotificationName:NSScrollViewDidEndLiveScrollNotification object:self];
   }
}

-(void)reflectScrolledClipView:(NSClipView *)clipView {

   if(_clipView==clipView){
    NSView *docView=[self documentView];
    NSRect headerClipRect=[_headerClipView frame];

    if(docView==nil){
     [_verticalScroller setEnabled:NO];
     [_verticalScroller setHidden:_autohidesScrollers];
     [_horizontalScroller setEnabled:NO];
     [_horizontalScroller setHidden:_autohidesScrollers];
    }
    else {
     NSRect docRect=[docView frame];
     NSRect clipRect=[_clipView bounds];
     float  heightDiff=docRect.size.height-clipRect.size.height;
     float  widthDiff=docRect.size.width-clipRect.size.width;

     if(heightDiff<=0){
      [_verticalScroller setEnabled:NO];
      [_verticalScroller setHidden:_autohidesScrollers];
     }
     else {
      float  value=(heightDiff<=0)?0:(clipRect.origin.y-docRect.origin.y)/heightDiff;

      if(![docView isFlipped])
       value=1.0-value;

      [_verticalScroller setEnabled:YES];
      [_verticalScroller setHidden:NO];
      [_verticalScroller setFloatValue:value knobProportion:clipRect.size.height/docRect.size.height];
     }

     if(widthDiff<=0){
      [_horizontalScroller setEnabled:NO];
      [_horizontalScroller setHidden:_autohidesScrollers];
     }
     else {
      float value=(widthDiff<=0)?0:(clipRect.origin.x-docRect.origin.x)/widthDiff;

      [_horizontalScroller setEnabled:YES];
      [_horizontalScroller setHidden:NO];
      [_horizontalScroller setFloatValue:value knobProportion:clipRect.size.width/docRect.size.width];
     }
    }

    // Can't do sublayout in here because it messes with the tile method
       
    [_horizontalRuler invalidateHashMarks];
    [_verticalRuler invalidateHashMarks];
       
    // keep the header in line with the document
    // using scrollToPoint: ran into some ordering issues, since scrollToPoint calls
    // constrainScrollPoint *and* this method.
    headerClipRect.origin.x = [_clipView frame].origin.x;
    headerClipRect.size.width = [_clipView frame].size.width;
    [_headerClipView setFrame:headerClipRect];
    [_headerClipView setNeedsDisplay:YES];
   }
}

-(void)drawRect:(NSRect)rect {

   if(_drawsBackground){
    [[self backgroundColor] setFill];
    NSRectFill(rect);
   }
   
   switch(_borderType){
    case NSNoBorder:
     break;

    case NSLineBorder:
     [[NSColor blackColor] set];
     NSFrameRect(_bounds);
     break;

    case NSBezelBorder:
     NSDrawGrayBezel(_bounds,rect);
     break;

    case NSGrooveBorder:
     NSDrawGroove(_bounds,rect);
     break;
   }
}

-(void)_verticalScroll:(NSScroller *)scroller {
   float   value=[scroller floatValue];
   NSView *docView=[self documentView];
   NSRect  docRect=[docView frame];
   NSRect  clipRect=[_clipView bounds];
   float lineScroll=_verticalLineScroll;
   float pageScroll=_verticalPageScroll;

   if (![docView isFlipped]) {
       lineScroll=0.0-lineScroll;
       pageScroll=0.0-pageScroll;
   }

   switch([scroller hitPart]) {
       case NSScrollerIncrementLine:
           clipRect.origin.y+=lineScroll;
           break;
           
       case NSScrollerDecrementLine:
           clipRect.origin.y-=lineScroll;
           break;

       case NSScrollerIncrementPage:
           clipRect.origin.y+=pageScroll;
           break;
           
       case NSScrollerDecrementPage:
           clipRect.origin.y-=pageScroll;           
           break;

       case NSScrollerKnobSlot:
       case NSScrollerKnob:
       default:
           if(![docView isFlipped])
               value=1.0-value;

           value*=(docRect.size.height-clipRect.size.height);
           clipRect.origin.y=docRect.origin.y+floor(value);
           break;
   }

   [_clipView scrollToPoint:clipRect.origin];
   [[self superview] setNeedsDisplay:YES];
}

-(void)_horizontalScroll:(NSScroller *)scroller {
   float   value=[scroller floatValue];
   NSView *docView=[self documentView];
   NSRect  docRect=[docView frame];
   NSRect  clipRect=[_clipView bounds];
   NSRect  headerClipRect=[_headerClipView bounds];

   switch([scroller hitPart]) {
       case NSScrollerIncrementLine:
           clipRect.origin.x += _horizontalLineScroll;
           break;
           
       case NSScrollerDecrementLine:
           clipRect.origin.x -= _horizontalLineScroll;
          break;
           
       case NSScrollerIncrementPage:
           clipRect.origin.x += _horizontalPageScroll;
           break;
           
       case NSScrollerDecrementPage:
           clipRect.origin.x -= _horizontalPageScroll;
           break;

       case NSScrollerKnobSlot:
       case NSScrollerKnob:
       default:
           value*=(docRect.size.width-clipRect.size.width);
           clipRect.origin.x=docRect.origin.x+floor(value);
           break;
   }

   headerClipRect.origin.x = clipRect.origin.x;
   [_clipView scrollToPoint:clipRect.origin];
   [_headerClipView scrollToPoint:headerClipRect.origin];
   [[self superview] setNeedsDisplay:YES];
}

-(void)resizeSubviewsWithOldSize:(NSSize)oldSize {
   [self tile];

   if([self hasVerticalScroller])
    [self _verticalScroll:_verticalScroller];
   if([self hasHorizontalScroller])
    [self _horizontalScroll:_horizontalScroller];
}


/* Kept and applied by tile (insetting the clip view); there is no
   elastic scrolling. */
static char contentInsetsKey;
-(NSEdgeInsets)contentInsets {
   NSValue *value=objc_getAssociatedObject(self,&contentInsetsKey);
   NSEdgeInsets insets={0,0,0,0};
   if(value!=nil)
    [value getValue:&insets];
   return insets;
}
-(void)setContentInsets:(NSEdgeInsets)insets {
   objc_setAssociatedObject(self,&contentInsetsKey,[NSValue valueWithBytes:&insets objCType:@encode(NSEdgeInsets)],OBJC_ASSOCIATION_RETAIN);
   [self tile];
}
-(NSEdgeInsets)scrollerInsets {
   return NSEdgeInsetsMake(0,0,0,0);
}
-(void)setScrollerInsets:(NSEdgeInsets)insets {
}

static char adjustsInsetsKey;
-(BOOL)automaticallyAdjustsContentInsets {
   id value=objc_getAssociatedObject(self,&adjustsInsetsKey);
   return (value!=nil)?[value boolValue]:YES;
}
-(void)setAutomaticallyAdjustsContentInsets:(BOOL)value {
   objc_setAssociatedObject(self,&adjustsInsetsKey,[NSNumber numberWithBool:value],OBJC_ASSOCIATION_RETAIN);
}

static char knobStyleKey;
-(NSScrollerKnobStyle)scrollerKnobStyle {
   id value=objc_getAssociatedObject(self,&knobStyleKey);
   return (value!=nil)?(NSScrollerKnobStyle)[value integerValue]:0;
}
-(void)setScrollerKnobStyle:(NSScrollerKnobStyle)value {
   objc_setAssociatedObject(self,&knobStyleKey,[NSNumber numberWithInteger:(NSInteger)value],OBJC_ASSOCIATION_RETAIN);
}

static char verticalElasticityKey;
-(NSScrollElasticity)verticalScrollElasticity {
   id value=objc_getAssociatedObject(self,&verticalElasticityKey);
   return (value!=nil)?(NSScrollElasticity)[value integerValue]:0;
}
-(void)setVerticalScrollElasticity:(NSScrollElasticity)value {
   objc_setAssociatedObject(self,&verticalElasticityKey,[NSNumber numberWithInteger:(NSInteger)value],OBJC_ASSOCIATION_RETAIN);
}

static char horizontalElasticityKey;
-(NSScrollElasticity)horizontalScrollElasticity {
   id value=objc_getAssociatedObject(self,&horizontalElasticityKey);
   return (value!=nil)?(NSScrollElasticity)[value integerValue]:0;
}
-(void)setHorizontalScrollElasticity:(NSScrollElasticity)value {
   objc_setAssociatedObject(self,&horizontalElasticityKey,[NSNumber numberWithInteger:(NSInteger)value],OBJC_ASSOCIATION_RETAIN);
}

/* ---- magnification (Minkar, as on the reference) ---- */

static char minMagnificationKey,maxMagnificationKey,allowsMagnificationKey;

-(BOOL)allowsMagnification {
   return [objc_getAssociatedObject(self,&allowsMagnificationKey) boolValue];
}

-(void)setAllowsMagnification:(BOOL)allows {
   objc_setAssociatedObject(self,&allowsMagnificationKey,[NSNumber numberWithBool:allows],OBJC_ASSOCIATION_RETAIN);
}

-(CGFloat)minMagnification {
   NSNumber *value=objc_getAssociatedObject(self,&minMagnificationKey);

   return (value!=nil)?[value doubleValue]:0.25;
}

-(void)setMinMagnification:(CGFloat)value {
   objc_setAssociatedObject(self,&minMagnificationKey,[NSNumber numberWithDouble:value],OBJC_ASSOCIATION_RETAIN);
}

-(CGFloat)maxMagnification {
   NSNumber *value=objc_getAssociatedObject(self,&maxMagnificationKey);

   return (value!=nil)?[value doubleValue]:4.0;
}

-(void)setMaxMagnification:(CGFloat)value {
   objc_setAssociatedObject(self,&maxMagnificationKey,[NSNumber numberWithDouble:value],OBJC_ASSOCIATION_RETAIN);
}

-(CGFloat)magnification {
   NSClipView *clip=[self contentView];
   CGFloat     width=[clip bounds].size.width;

   return (width>0)?[clip frame].size.width/width:1;
}

-(CGFloat)_clampedMagnification:(CGFloat)magnification {
   return MAX([self minMagnification],MIN([self maxMagnification],magnification));
}

/* The content view's bounds: size at magnification, origin kept within the
   document (its start when the document is smaller). */
-(void)_setClipBoundsWithOrigin:(NSPoint)origin magnification:(CGFloat)magnification {
   NSClipView *clip=[self contentView];
   NSRect      frame=[clip frame];
   NSRect      document=[[self documentView] frame];
   NSSize      size=NSMakeSize(frame.size.width/magnification,frame.size.height/magnification);

   if(size.width>=NSWidth(document))
    origin.x=NSMinX(document);
   else
    origin.x=MAX(NSMinX(document),MIN(origin.x,NSMaxX(document)-size.width));
   if(size.height>=NSHeight(document))
    origin.y=NSMinY(document);
   else
    origin.y=MAX(NSMinY(document),MIN(origin.y,NSMaxY(document)-size.height));
   [clip setBoundsSize:size];
   [clip setBoundsOrigin:origin];
   [self reflectScrolledClipView:clip];
   [clip setNeedsDisplay:YES];
}

/* The visible center kept. */
-(void)setMagnification:(CGFloat)magnification {
   NSRect bounds=[[self contentView] bounds];
   NSSize frame=[[self contentView] frame].size;

   magnification=[self _clampedMagnification:magnification];
   [self _setClipBoundsWithOrigin:NSMakePoint(NSMidX(bounds)-frame.width/magnification/2,NSMidY(bounds)-frame.height/magnification/2)
                    magnification:magnification];
}

/* point, in the document view, kept where it is. */
-(void)setMagnification:(CGFloat)magnification centeredAtPoint:(NSPoint)point {
   NSRect  bounds=[[self contentView] bounds];
   CGFloat old=[self magnification];

   magnification=[self _clampedMagnification:magnification];
   [self _setClipBoundsWithOrigin:NSMakePoint(point.x-(point.x-NSMinX(bounds))*old/magnification,point.y-(point.y-NSMinY(bounds))*old/magnification)
                    magnification:magnification];
}

/* The magnification that fits rect, rect in the middle. */
-(void)magnifyToFitRect:(NSRect)rect {
   NSSize  frame=[[self contentView] frame].size;
   CGFloat magnification;

   if(NSWidth(rect)<=0 || NSHeight(rect)<=0)
    return;
   magnification=[self _clampedMagnification:MIN(frame.width/NSWidth(rect),frame.height/NSHeight(rect))];
   [self _setClipBoundsWithOrigin:NSMakePoint(NSMidX(rect)-frame.width/magnification/2,NSMidY(rect)-frame.height/magnification/2)
                    magnification:magnification];
}

/* Minkar: its scrollers' style (the preferred one until set: legacy,
   Minkar's own); set, it is given to both. */
-(NSScrollerStyle)scrollerStyle {
   NSScroller *scroller=[self verticalScroller];

   if(scroller==nil)
    scroller=[self horizontalScroller];
   return (scroller!=nil)?[scroller scrollerStyle]:[NSScroller preferredScrollerStyle];
}

-(void)setScrollerStyle:(NSScrollerStyle)style {
   [[self verticalScroller] setScrollerStyle:style];
   [[self horizontalScroller] setScrollerStyle:style];
   [self tile];
}

/* Where a find bar goes: above the content, as on the reference. */
static char findBarPositionKey;

-(NSScrollViewFindBarPosition)findBarPosition {
   NSNumber *own=objc_getAssociatedObject(self,&findBarPositionKey);
   return (own!=nil)?[own integerValue]:NSScrollViewFindBarPositionAboveContent;
}

-(void)setFindBarPosition:(NSScrollViewFindBarPosition)position {
   objc_setAssociatedObject(self,&findBarPositionKey,[NSNumber numberWithInteger:position],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

/* A view that stays put along an axis while the content scrolls: kept
   in the scroll view itself, over the clip view. */
-(void)addFloatingSubview:(NSView *)view forAxis:(NSEventGestureAxis)axis {
   [self addSubview:view positioned:NSWindowAbove relativeTo:[self contentView]];
}

@end
