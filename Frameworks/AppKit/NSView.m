/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
                 2009-2010 Markus Hitter <mah@jump-ing.de>
Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSView.h>
#import <AppKit/NSText.h>
#import <AppKit/NSTextInputContext.h>
#import <AppKit/NSDraggingItem.h>
#import <AppKit/NSPasteboard.h>
#import <AppKit/NSBitmapImageRep.h>
#import <AppKit/NSViewController.h>
#import <objc/runtime.h>
#include <objc/message.h>
#include <IOSurface/IOSurface.h>
#import <AppKit/NSVisualEffectView.h>
#import <AppKit/NSGlassEffectView.h>
#import <AppKit/NSColorSpace.h>

@interface NSVisualEffectView (MinkarMaterial)
-(NSColor *)_materialColor;
@end
#include <SkyLight/SkyLight.h>
#include <math.h>
#import "NSLayout/NSLayoutInternal.h"
#import "NSLayoutProfile.h"
#import "NSAnimation/NSAnimator.h"
#import <Foundation/NSSet.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSWindow-Private.h>
#import <AppKit/NSCursor.h>
#import <AppKit/NSCursorRect.h>
#import <AppKit/NSTrackingArea.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSScrollView.h>
#import <AppKit/NSClipView.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSGraphicsContextFunctions.h>
#import <AppKit/NSDraggingManager.h>
#import <AppKit/NSDragging.h>
#import <AppKit/NSPrintOperation.h>
#import <AppKit/NSPrintInfo.h>
#import <Foundation/NSKeyedArchiver.h>
#import <AppKit/NSPasteboard.h>
#import <AppKit/NSObject+BindingSupport.h>
#import <Onyx2D/O2Context.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSViewBackingLayer.h>
#import <CoreGraphics/CGWindow.h>
#import <QuartzCore/CALayerContext.h>
#import <QuartzCore/CATransaction.h>
#import <AppKit/NSPanel.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSScreen.h>
#import <AppKit/NSFont.h>
#import <QuartzCore/CAMetalLayerPrivate.h>

NSString * const NSViewFrameDidChangeNotification=@"NSViewFrameDidChangeNotification";
NSString * const NSViewDidUpdateTrackingAreasNotification=@"NSViewDidUpdateTrackingAreasNotification";
NSString * const NSViewBoundsDidChangeNotification=@"NSViewBoundsDidChangeNotification";
NSString * const NSViewGlobalFrameDidChangeNotification=@"NSViewGlobalFrameDidChangeNotification";

/* The views with OpenGL surfaces (not retained: a view leaves as it goes). */
static NSHashTable *surfaceViews;
NSString * const NSViewFocusDidChangeNotification=@"NSViewFocusDidChangeNotification";

@interface NSView(NSView_forward)
-(CGAffineTransform)transformFromWindow;
-(CGAffineTransform)transformToWindow;
-(CGAffineTransform)transformToLayer;
-(void)_trackingAreasChanged;
@end

/* NSPasteboard.m and NSDraggingItem.m: the drag's writers, one item each,
   and the image of all of a session's items. */
@interface NSPasteboard (NSDraggingWriters)
-(NSArray *)_writeObjectsGivingIndexes:(NSArray *)objects;
@end

@interface NSDraggingSession (NSDraggingSessionImage)
-(NSImage *)_compositeImageWithFrame:(NSRect *)frame flipped:(BOOL)flipped;
@end

void _NSDraggingItemSetPasteboardIndex(NSDraggingItem *item, NSInteger index);

/* The session's source gets the old source callbacks as session ones. */
@interface NSDraggingSessionSource : NSObject {
@public
   id                 _source;
   NSDraggingSession *_session;
   BOOL               _flipped;   /* the source view's */
}
@end

@implementation NSDraggingSessionSource
-(void)dealloc {
   [_session release];
   [super dealloc];
}
-(NSDragOperation)draggingSourceOperationMaskForLocal:(BOOL)flag {
   if([_source respondsToSelector:@selector(draggingSession:sourceOperationMaskForDraggingContext:)])
    return [_source draggingSession:_session sourceOperationMaskForDraggingContext:flag?NSDraggingContextWithinApplication:NSDraggingContextOutsideApplication];
   return NSDragOperationEvery;
}
-(void)draggedImage:(NSImage *)image beganAt:(NSPoint)point {
   if([_source respondsToSelector:@selector(draggingSession:willBeginAtPoint:)])
    [_source draggingSession:_session willBeginAtPoint:point];
}
/* The items' image again, for the dragging manager after the source was
   told the drag began (it may have set the items' images then). */
-(NSImage *)_draggingImageAfterBegin {
   return [_session _compositeImageWithFrame:NULL flipped:_flipped];
}
-(void)draggedImage:(NSImage *)image movedTo:(NSPoint)point {
   if([_source respondsToSelector:@selector(draggingSession:movedToPoint:)])
    [_source draggingSession:_session movedToPoint:point];
}
-(void)draggedImage:(NSImage *)image endedAt:(NSPoint)point operation:(NSDragOperation)operation {
   if([_source respondsToSelector:@selector(draggingSession:endedAtPoint:operation:)])
    [_source draggingSession:_session endedAtPoint:point operation:operation];
}
@end

@interface NSScrollView(NSLiveScroll)
-(void)_liveScrollWillChange:(NSEvent *)event;
-(void)_liveScrollDidChange:(NSEvent *)event;
@end

/* Minkar: the Look Up window of showDefinitionForAttributedString:atPoint:
   (the documentation: the view shows a window with the definition of the
   string from the system's dictionaries, at the string's place). Minkar
   has no dictionaries, so the window shows the term and says that no
   definition was found; it never makes one up. One window for the whole
   application: a new request replaces the one shown. It goes away with
   Escape, a click elsewhere, or when the application is no longer active. */
@interface _NSMinkarLookUpPanel : NSPanel
@end

@implementation _NSMinkarLookUpPanel

-(BOOL)canBecomeKeyWindow {
   return YES;
}

-(void)cancelOperation:sender {
   [self orderOut:nil];
}

-(void)resignKeyWindow {
   [super resignKeyWindow];
   [self orderOut:nil];
}

@end

/* Minkar's own measures for the window. */
#define LOOKUP_WIDTH	280.0
#define LOOKUP_MARGIN	12.0
#define LOOKUP_TERM_MAX	60

/* The term as one short line: line breaks and controls become spaces. */
static NSString *lookUpTerm(NSAttributedString *string) {
   NSString        *text=[string isKindOfClass:[NSAttributedString class]]?[string string]:nil;
   NSMutableString *term=[NSMutableString string];
   NSCharacterSet  *breaks=[NSCharacterSet whitespaceAndNewlineCharacterSet];
   NSCharacterSet  *controls=[NSCharacterSet controlCharacterSet];
   NSUInteger       i,length=MIN([text length],(NSUInteger)1024),count=0;
   BOOL             space=NO;

   for(i=0;i<length;){
    NSRange  r=[text rangeOfComposedCharacterSequenceAtIndex:i];
    unichar  c=[text characterAtIndex:i];

    if(r.length==0)
     r.length=1;
    i=NSMaxRange(r);
    if([breaks characterIsMember:c] || [controls characterIsMember:c]){
     space=([term length]>0);
     continue;
    }
    if(count==LOOKUP_TERM_MAX){
     [term appendString:@"…"];
     break;
    }
    if(space)
     [term appendString:@" "];
    space=NO;
    [term appendString:[text substringWithRange:NSMakeRange(r.location,MIN(r.length,length-r.location))]];
    count++;
   }
   return term;
}

static NSTextField *lookUpLabel(NSString *text,NSFont *font,NSColor *color) {
   NSTextField *field=[[[NSTextField alloc] initWithFrame:NSMakeRect(LOOKUP_MARGIN,0,LOOKUP_WIDTH-2*LOOKUP_MARGIN,20)] autorelease];

   [field setStringValue:text];
   [field setEditable:NO];
   [field setSelectable:NO];
   [field setBordered:NO];
   [field setDrawsBackground:NO];
   [field setFont:font];
   [field setTextColor:color];
   [[field cell] setWraps:YES];
   [field setFrameSize:NSMakeSize(LOOKUP_WIDTH-2*LOOKUP_MARGIN,ceil([[field cell] cellSizeForBounds:NSMakeRect(0,0,LOOKUP_WIDTH-2*LOOKUP_MARGIN,100000)].height))];
   return field;
}

static _NSMinkarLookUpPanel *lookUpPanel=nil;

/* The window for the term, its top left just under the point (in the
   screen's coordinates), kept on that screen. */
static void showLookUp(NSString *term,NSPoint point,NSScreen *screen) {
   NSBundle    *bundle=[NSBundle bundleForClass:[NSView class]];
   NSTextField *title=lookUpLabel(term,[NSFont boldSystemFontOfSize:13],[NSColor labelColor]);
   NSTextField *note=lookUpLabel(NSLocalizedStringFromTableInBundle(@"No definition found.",nil,bundle,@"Look Up, without dictionaries"),
      [NSFont systemFontOfSize:11],[NSColor secondaryLabelColor]);
   CGFloat      height=LOOKUP_MARGIN+NSHeight([note frame])+6+NSHeight([title frame])+LOOKUP_MARGIN;
   NSRect       visible=[(screen?screen:[NSScreen mainScreen]) visibleFrame];
   NSRect       frame=NSMakeRect(point.x,point.y-4-height,LOOKUP_WIDTH,height);

   if(lookUpPanel==nil){
    lookUpPanel=[[_NSMinkarLookUpPanel alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless
       backing:NSBackingStoreBuffered defer:NO];
    [lookUpPanel setReleasedWhenClosed:NO];
    [lookUpPanel setHidesOnDeactivate:YES];
    [lookUpPanel setHasShadow:YES];
    [lookUpPanel setLevel:NSFloatingWindowLevel];
    [lookUpPanel setBackgroundColor:[NSColor windowBackgroundColor]];
   }
   [lookUpPanel orderOut:nil];
   if(!NSIsEmptyRect(visible)){
    frame.origin.x=MAX(NSMinX(visible),MIN(NSMinX(frame),NSMaxX(visible)-NSWidth(frame)));
    frame.origin.y=MAX(NSMinY(visible),MIN(NSMinY(frame),NSMaxY(visible)-NSHeight(frame)));
   }
   [lookUpPanel setFrame:frame display:NO];
   NSView *content=[lookUpPanel contentView];
   while([[content subviews] count]>0)
    [[[content subviews] lastObject] removeFromSuperview];
   [note setFrameOrigin:NSMakePoint(LOOKUP_MARGIN,LOOKUP_MARGIN)];
   [title setFrameOrigin:NSMakePoint(LOOKUP_MARGIN,LOOKUP_MARGIN+NSHeight([note frame])+6)];
   [content addSubview:title];
   [content addSubview:note];
   [lookUpPanel makeKeyAndOrderFront:nil];
}

@implementation NSView

static char identifierKey;
static char appearanceKey;

-(NSAppearance *)appearance {
   return objc_getAssociatedObject(self,&appearanceKey);
}

-(void)setAppearance:(NSAppearance *)appearance {
   objc_setAssociatedObject(self,&appearanceKey,appearance,OBJC_ASSOCIATION_RETAIN);
   [self setNeedsDisplay:YES];
}

/* The view's, or its superview's, window's or application's. */
-(NSAppearance *)effectiveAppearance {
   NSAppearance *appearance=[self appearance];

   if(appearance!=nil)
    return appearance;
   if(_superview!=nil)
    return [_superview effectiveAppearance];
   if(_window!=nil)
    return [_window effectiveAppearance];
   return [NSApp effectiveAppearance];
}

-(NSUserInterfaceItemIdentifier)identifier {
   return objc_getAssociatedObject(self,&identifierKey);
}

/* The same identifier, under the name some code asks it by. */
-(NSUserInterfaceItemIdentifier)userInterfaceItemIdentifier {
   return [self identifier];
}

-(void)setUserInterfaceItemIdentifier:(NSUserInterfaceItemIdentifier)identifier {
   [self setIdentifier:identifier];
}

-(void)setIdentifier:(NSUserInterfaceItemIdentifier)identifier {
   objc_setAssociatedObject(self,&identifierKey,identifier,OBJC_ASSOCIATION_COPY);
}

static BOOL NSViewLayersEnabled=NO;

+(void)initialize {
   NSViewLayersEnabled=[[NSUserDefaults standardUserDefaults] boolForKey:@"NSViewLayersEnabled"];
}

+(NSView *)focusView {
   return [NSCurrentFocusStack() lastObject];
}

+(NSMenu *)defaultMenu {
   return nil;
}

+(NSFocusRingType)defaultFocusRingType {
   NSUnimplementedMethod();
   return 0;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   NSUnimplementedMethod();
}

-initWithCoder:(NSCoder *)coder {
   [super initWithCoder:coder];

   if([coder allowsKeyedCoding]){
    NSKeyedUnarchiver *keyed=(NSKeyedUnarchiver *)coder;
    unsigned           vFlags=[keyed decodeIntForKey:@"NSvFlags"];

    _frame=NSZeroRect;
    if([keyed containsValueForKey:@"NSFrame"])
     _frame=[keyed decodeRectForKey:@"NSFrame"];
    else if([keyed containsValueForKey:@"NSFrameSize"])
     _frame.size=[keyed decodeSizeForKey:@"NSFrameSize"];

    _bounds.origin=NSMakePoint(0,0);
    _bounds.size=_frame.size;
    _window=nil;
    _superview=nil;
    _subviews=[NSMutableArray new];
    _postsNotificationOnFrameChange=YES;
    _postsNotificationOnBoundsChange=YES;
    _autoresizingMask=vFlags&0x3F;
    if([keyed containsValueForKey:@"NSvFlags"])
     _autoresizesSubviews=(vFlags&0x100)?YES:NO;
// Despite the fact it appears _autoresizesSubviews is encoded in the flags, it should always be ON
// *** Do not turn off or base on the flags unless you have an alternative for enabling it when it
// should be.
     _autoresizesSubviews=YES;
    _isHidden=(vFlags&0x80000000)?YES:NO;
    _tag= 0; // IB assigns a default tag id of 0 - which is different from the default in the docs.
    if([keyed containsValueForKey:@"NSTag"])
     _tag=[keyed decodeIntForKey:@"NSTag"];
    /* The identifier set in the nib (what code finds a view by). */
    if([keyed containsValueForKey:@"NSReuseIdentifierKey"])
     [self setIdentifier:[keyed decodeObjectForKey:@"NSReuseIdentifierKey"]];

    // Subviews come in from the nib in back to front order
    [_subviews addObjectsFromArray:[keyed decodeObjectForKey:@"NSSubviews"]];
    [_subviews makeObjectsPerformSelector:@selector(viewWillMoveToSuperview:) withObject:self];
    [_subviews makeObjectsPerformSelector:@selector(_setSuperview:) withObject:self];
    [_subviews makeObjectsPerformSelector:@selector(viewDidMoveToSuperview)];

    // Minkar: Auto Layout from a nib: the view's own constraints (its
    // subviews are in it now) and whether its autoresizing mask is one.
    if([keyed decodeBoolForKey:@"NSDoNotTranslateAutoresizingMask"])
     [self setTranslatesAutoresizingMaskIntoConstraints:NO];
    /* Priorities the nib editor set: "{horizontal, vertical}". */
    {
     NSString *hugging=[keyed decodeObjectForKey:@"NSHuggingPriority"];
     NSString *resistance=[keyed decodeObjectForKey:@"NSAntiCompressionPriority"];

     if([hugging isKindOfClass:[NSString class]]){
      NSSize p=NSSizeFromString(hugging);
      [self setContentHuggingPriority:p.width forOrientation:NSLayoutConstraintOrientationHorizontal];
      [self setContentHuggingPriority:p.height forOrientation:NSLayoutConstraintOrientationVertical];
     }
     if([resistance isKindOfClass:[NSString class]]){
      NSSize p=NSSizeFromString(resistance);
      [self setContentCompressionResistancePriority:p.width forOrientation:NSLayoutConstraintOrientationHorizontal];
      [self setContentCompressionResistancePriority:p.height forOrientation:NSLayoutConstraintOrientationVertical];
     }
    }
    /* Its layout guides, before the constraints that name them (Interface
       Builder archives a view's safe area and margins guides here). A
       constraint does not retain its items: a guide no view owns would be
       freed and leave the constraint naming it. */
    for(NSLayoutGuide *guide in [keyed decodeObjectForKey:@"NSViewLayoutGuides"])
     if([guide isKindOfClass:[NSLayoutGuide class]])
      [self addLayoutGuide:guide];
    {
     NSArray *constraints=[keyed decodeObjectForKey:@"NSViewConstraints"];

     if([constraints count]>0)
      [self addConstraints:constraints];
    }

    _needsDisplay=YES;
    _invalidRectCount=0;
    _invalidRects=NULL;
    _trackingAreas=[[NSMutableArray alloc] init];
    [self setWantsLayer:[keyed decodeBoolForKey:@"NSViewIsLayerTreeHost"]];

    _layerContentsRedrawPolicy=[keyed decodeIntegerForKey:@"NSViewLayerContentsRedrawPolicy"];

    _contentFilters=[[keyed decodeObjectForKey:@"NSViewContentFilters"] retain];
   }
   else {
    [NSException raise:NSInvalidArgumentException format:@"%@ can not initWithCoder:%@",[self class], [coder class]];
   }

   return self;
}

-init {
   return [self initWithFrame:NSMakeRect(0,0,1,1)];
}

-initWithFrame:(NSRect)frame {
   _frame=frame;
   _bounds.origin=NSMakePoint(0,0);
   _bounds.size=frame.size;
   _window=nil;
   _menu=nil;
   _superview=nil;
   _subviews=[NSMutableArray new];
   _postsNotificationOnFrameChange=YES;
   _postsNotificationOnBoundsChange=YES;
   _autoresizesSubviews=YES;
   _autoresizingMask=NSViewNotSizable;
   _tag=-1; // according to the docs - loading from a nib gets a default of 0.
   _needsDisplay=YES;
   _invalidRectCount=0;
   _invalidRects=NULL;
   _trackingAreas=[[NSMutableArray alloc] init];

   _validTransforms=NO;
   _transformFromWindow=CGAffineTransformIdentity;
   _transformToWindow=CGAffineTransformIdentity;
   _transformToLayer=CGAffineTransformIdentity;

   return self;
}

-(void)dealloc {

    // Do this first?
    [self _unbindAllBindings];

   @synchronized([NSView class]){
    [surfaceViews removeObject:self];
   }

   _window=nil;
   [_menu release];

   _superview=nil;
   [_subviews makeObjectsPerformSelector:@selector(_setSuperview:) withObject:nil];

   [_subviews release];
   [_draggedTypes release];
   [_trackingAreas release];
   [_contentFilters release];

   if(_invalidRects!=NULL)
    NSZoneFree(NULL,_invalidRects);

    if (_rectsBeingRedrawn!=NULL) {
        NSZoneFree(NULL, _rectsBeingRedrawn);
    }
   [_layer release];

   [_layerContext invalidate];
   [_layerContext release];

   [super dealloc];
}

static void invalidateTransform(NSView *self){
   self->_validTransforms=NO;
   self->_validTrackingAreas=NO;

   for(NSView *check in self->_subviews)
    invalidateTransform(check);

}

/* For a view whose flipping follows something else (a clip view's, its
   document view's): its and its subviews' transforms are made again. */
-(void)_invalidateTransforms {
   invalidateTransform(self);
}

static CGAffineTransform concatViewTransform(CGAffineTransform result,NSView *view,NSView *superview,BOOL doFrame,BOOL flip){
   NSRect bounds=[view bounds];
   NSRect frame=[view frame];

   if(doFrame)
   result=CGAffineTransformTranslate(result,frame.origin.x,frame.origin.y);

    // Apply bounds scaling to fit in the frame. Minkar: an empty frame or
    // bounds has no scale (1): 0/0 made the transform NaN, and a view that
    // was ever empty kept NaN bounds and frame from then on.
    CGFloat sx=(NSWidth(frame)!=0 && NSWidth(bounds)!=0)?NSWidth(frame)/NSWidth(bounds):1;
    CGFloat sy=(NSHeight(frame)!=0 && NSHeight(bounds)!=0)?NSHeight(frame)/NSHeight(bounds):1;
    CGAffineTransform scale = CGAffineTransformMakeScale(sx,sy);
    result=CGAffineTransformConcat(scale,result);

   if(flip){
    CGAffineTransform flip=CGAffineTransformMake(1,0,0,-1,0,bounds.size.height);

    result=CGAffineTransformConcat(flip,result);
   }
   result=CGAffineTransformTranslate(result,-bounds.origin.x,-bounds.origin.y);

   return result;
}

-(CGAffineTransform)createTransformToWindow {
   CGAffineTransform result;
   NSView *superview=[self superview];
   BOOL    doFrame=YES;
   BOOL    flip;

   if(superview==nil){
    result=CGAffineTransformIdentity;
    flip=[self isFlipped];
   }
   else {
    result=[superview transformToWindow];
    flip=([self isFlipped]!=[superview isFlipped]);
   }

   result=concatViewTransform(result,self,superview,doFrame,flip);

   return result;
}

-(CGAffineTransform)createTransformToLayer {
   CGAffineTransform result=CGAffineTransformIdentity;
   NSRect bounds=[self bounds];

   if([self isFlipped]){
    CGAffineTransform flip=CGAffineTransformMake(1,0,0,-1,0,bounds.size.height);

    result=CGAffineTransformConcat(flip,result);
   }
   result=CGAffineTransformTranslate(result,-bounds.origin.x,-bounds.origin.y);

   return result;
}

-(NSRect)calculateVisibleRect {
   if([self isHiddenOrHasHiddenAncestor])
    return NSZeroRect;

   if([self superview]==nil)
    return [self bounds];
   else {
    NSRect result=[[self superview] visibleRect];

    result=[self convertRect:result fromView:[self superview]];

    result=NSIntersectionRect(result,[self bounds]);

    return result;
   }
}

static inline void configureLayerGeometry(NSView *self){
   CALayer *layer=self->_layer;

   if(layer==nil)
    return;

   [CATransaction begin];
   [CATransaction setDisableActions:YES];

   [layer setAnchorPoint:CGPointMake(0,0)];

   if([layer superlayer]==nil)
    [layer setPosition:CGPointMake(0,0)];
   else
    [layer setPosition:self->_frame.origin];

   [layer setBounds:self->_bounds];
   [CATransaction commit];
}

/*
  A CAMetalLayer shows its own drawables in its view's rectangle of the
  window, with or without layer-backed views: it is told the window and the
  rectangle (pixels from the window's top left) whenever they change.
 */
/* Whether the view's class draws (overrides drawRect:). */
static BOOL drawsItself(NSView *view) {
   return [view methodForSelector:@selector(drawRect:)]!=[NSView instanceMethodForSelector:@selector(drawRect:)];
}

static BOOL isSurfaceLayer(CALayer *layer) {
   return [layer isKindOfClass:[CAMetalLayer class]];
}

/* Minkar: the layer setWantsLayer: made for the view (a layer-backed
   view's, not one the app hosts with setLayer: alone). */
static char backingLayerKey;

/* Set while the view redraws because its tree changed (new contents):
   the layer is not marked again, or it would display forever. */
static BOOL treeDidChange;

/* A layer-backed view marked for display marks its layer, as AppKit does,
   when the layer's delegate fills it itself (displayLayer:, Qt's view):
   the layer is displayed before the view draws the tree it hosts. */
static void markBackingLayer(NSView *self) {
   CALayer *layer=self->_layer;

   if(treeDidChange || layer==nil || isSurfaceLayer(layer) ||
      objc_getAssociatedObject(self,&backingLayerKey)!=layer)
    return;
   if([layer delegate]==(id)self && [self respondsToSelector:@selector(displayLayer:)])
    [layer setNeedsDisplay];
}

static void updateSurfaceLayer(NSView *self) {
   CALayer *layer=self->_layer;

   if(!isSurfaceLayer(layer))
    return;
   uint32_t window=0;
   CGRect rect=CGRectZero;
   if(self->_window!=nil && [self->_window respondsToSelector:@selector(_skyLightWindowID)]){
    window=[(id)self->_window _skyLightWindowID];
    NSRect r=[self convertRect:self->_bounds toView:nil];
    CGFloat height=[self->_window frame].size.height;
    rect=CGRectMake(r.origin.x,height-(r.origin.y+r.size.height),r.size.width,r.size.height);
    rect=NSIntegralRect(rect);
   }
   [(CAMetalLayer *)layer _minkarSetWindow:window rect:rect];
}

/*
 * Minkar: a hosted layer tree that is only surfaces and the bounds that
 * clip them (Firefox's tiles) is composed by the window server: the view
 * leaves that part of the window clear and gives the server the surfaces,
 * which it draws under the window's pixels at every frame
 * (SLSWindowSetLayers). The app's drawing into a surface shows without
 * this process drawing anything. A tree with anything else (opacity,
 * transforms, colors, borders, masks, shadows, images, its own drawing)
 * is drawn here as before.
 */
static char serverLayersKey;	/* the list sent last, as NSData */

static CATransform3D layerTransform(CALayer *layer) {
   return [layer transform];
}

static BOOL isIdentity3D(CATransform3D t) {
   return memcmp(&t,&CATransform3DIdentity,sizeof(t))==0;
}

/* A move only (scrolled content): drawn one to one, moved in the parent. */
static BOOL isTranslation3D(CATransform3D t) {
   t.m41=t.m42=t.m43=0;
   return isIdentity3D(t);
}

/* A scale (either way up) and a move only, and not too small: a video's
   frame drawn larger than the surface. */
static BOOL isScale3D(CATransform3D t) {
   if(t.m11<=1e-3 || fabs(t.m22)<=1e-3)
    return NO;
   t.m11=t.m22=1;
   return isTranslation3D(t);
}

/* An IOSurface the server composes: BGRA, or 4:2:0 YCbCr it converts. */
static BOOL serverSurfaceFormat(OSType format) {
   return format=='BGRA' || format==0 || format=='420v' || format=='420f';
}

/* rect: the layer's drawn rectangle in window coordinates (from the
   window's top left); yDown: its sublayers' space runs down; clip: what
   is seen; flipped: drawn upside down (a scale turning it over). */
static BOOL flattenLayer(CALayer *layer,CGRect rect,BOOL yDown,BOOL flipped,CGRect clip,NSMutableData *out) {
   if([layer isHidden])
    return YES;
   CATransform3D transform=layerTransform(layer);
   /* Scaled only when it is a surface alone (a video's frame). */
   BOOL scaled=!isTranslation3D(transform);
   if([layer class]!=[CALayer class] || [layer opacity]!=1 || [layer mask]!=nil ||
      (scaled && (!isScale3D(transform) || [layer contents]==nil || [[layer sublayers] count]>0)) ||
      !isIdentity3D([layer sublayerTransform]) ||
      [layer backgroundColor]!=NULL || [layer borderWidth]!=0 || [layer cornerRadius]!=0 ||
      [layer shadowOpacity]!=0 || !CGRectEqualToRect([layer contentsRect],CGRectMake(0,0,1,1)))
    return NO;
   if([layer masksToBounds])
    clip=CGRectIntersection(clip,rect);

   id contents=[layer contents];
   if(contents!=nil){
    if(CFGetTypeID((CFTypeRef)contents)!=IOSurfaceGetTypeID())
     return NO;
    IOSurfaceRef surface=(IOSurfaceRef)contents;
    size_t       w=IOSurfaceGetWidth(surface),h=IOSurfaceGetHeight(surface);
    CGRect       drawn=rect;
    if(!serverSurfaceFormat(IOSurfaceGetPixelFormat(surface)))
     return NO;
    if(scaled){
     /* The whole surface fills the bounds, scaled with them. */
     CGFloat scale=[layer contentsScale];
     CGSize  size=[layer bounds].size;
     if(w!=(size_t)lround(size.width*scale) || h!=(size_t)lround(size.height*scale))
      return NO;
     drawn=CGRectMake(round(rect.origin.x),round(rect.origin.y),round(rect.size.width),round(rect.size.height));
    }
    /* Else drawn one to one, as the server shows it. */
    else if(w!=(size_t)rect.size.width || h!=(size_t)rect.size.height ||
            rect.origin.x!=floor(rect.origin.x) || rect.origin.y!=floor(rect.origin.y))
     return NO;
    if([out length]/sizeof(SLSWindowLayer)>=kSLSMaxWindowLayers || drawn.size.width<1 || drawn.size.height<1)
     return NO;
    CGRect seen=CGRectIntegral(CGRectIntersection(clip,drawn));
    if(!CGRectIsEmpty(seen)){
     SLSWindowLayer l={ IOSurfaceGetID(surface),(uint32_t)w,(uint32_t)h,
                        (int32_t)drawn.origin.x,(int32_t)drawn.origin.y,
                        (int32_t)seen.origin.x,(int32_t)seen.origin.y,
                        (int32_t)seen.size.width,(int32_t)seen.size.height,
                        (uint32_t)drawn.size.width,(uint32_t)drawn.size.height,
                        flipped?kSLSWindowLayerFlipped:0 };
     [out appendBytes:&l length:sizeof(l)];
    }
   }

   CGRect bounds=[layer bounds];
   for(CALayer *sub in [layer sublayers]){
    CGRect frame=[sub frame];
    CATransform3D t=layerTransform(sub);
    /* The sublayer's bounds through its transform (a move, or a scale
       about its anchor point): its extent in this layer's space. */
    CGPoint anchor=[sub anchorPoint],position=[sub position];
    CGSize  size=frame.size;
    CGFloat ax=position.x+t.m11*(-anchor.x*size.width)+t.m41;
    CGFloat ay0=position.y+t.m22*(-anchor.y*size.height)+t.m42;
    CGFloat ay1=ay0+t.m22*size.height;
    CGSize  extent=CGSizeMake(fabs(t.m11)*size.width,fabs(t.m22)*size.height);
    CGFloat dx=ax-bounds.origin.x,dy=MIN(ay0,ay1)-bounds.origin.y;
    CGRect  child=CGRectMake(rect.origin.x+dx,
                             yDown?rect.origin.y+dy:rect.origin.y+rect.size.height-dy-extent.height,
                             extent.width,extent.height);
    if(!flattenLayer(sub,child,yDown!=[sub isGeometryFlipped],flipped!=(t.m22<0),clip,out))
     return NO;
   }
   return YES;
}

/* The material color of the visual effect or glass view the view is in, else the
   window's background color (nil when clear). An app may leave parts of
   its surfaces clear for the window's background to show: Firefox does
   so where its windows' background is (-moz-mac-window), and its dialogs
   showed what was behind the window there. */
static NSColor *backdropColorForView(NSView *view) {
   for(NSView *v=[view superview];v!=nil;v=[v superview])
    if(([v isKindOfClass:[NSVisualEffectView class]] || [v isKindOfClass:[NSGlassEffectView class]]) &&
       [v respondsToSelector:@selector(_materialColor)])
     return [(id)v _materialColor];
   return [[view window] backgroundColor];
}

/* A surface of one color, w x h, kept for the view while its size and
   color stay. */
static char backdropSurfaceKey;

static IOSurfaceRef backdropSurface(NSView *view,size_t w,size_t h,NSColor *color) {
   NSColor *rgb=[color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
   CGFloat  r=0,g=0,b=0,a=1;

   if(rgb==nil)
    return NULL;
   [rgb getRed:&r green:&g blue:&b alpha:&a];
   /* BGRA, premultiplied. */
   uint32_t pixel=((uint32_t)lround(a*255)<<24)|((uint32_t)lround(r*a*255)<<16)|((uint32_t)lround(g*a*255)<<8)|
                  (uint32_t)lround(b*a*255);
   NSArray *kept=objc_getAssociatedObject(view,&backdropSurfaceKey);
   if(kept!=nil && [[kept objectAtIndex:1] unsignedLongValue]==w && [[kept objectAtIndex:2] unsignedLongValue]==h &&
      [[kept objectAtIndex:3] unsignedIntValue]==pixel)
    return (IOSurfaceRef)[kept objectAtIndex:0];

   NSDictionary *p=@{ (id)kIOSurfaceWidth: @(w), (id)kIOSurfaceHeight: @(h),
                      (id)kIOSurfaceBytesPerElement: @4, (id)kIOSurfacePixelFormat: @((uint32_t)'BGRA') };
   IOSurfaceRef surface=IOSurfaceCreate((CFDictionaryRef)p);
   if(surface==NULL)
    return NULL;
   IOSurfaceLock(surface,0,NULL);
   uint8_t *base=IOSurfaceGetBaseAddress(surface);
   size_t   row=IOSurfaceGetBytesPerRow(surface);
   for(size_t y=0;y<h;y++){
    uint32_t *line=(uint32_t *)(base+y*row);
    for(size_t x=0;x<w;x++)
     line[x]=pixel;
   }
   IOSurfaceUnlock(surface,0,NULL);
   objc_setAssociatedObject(view,&backdropSurfaceKey,
      @[ (id)surface, @(w), @(h), @(pixel) ],OBJC_ASSOCIATION_RETAIN);
   CFRelease(surface);
   return surface;
}

/* The layers with what is behind them first: a visual effect view's
   material (Firefox's tooltips, menus and panels draw on one). The view
   leaves the window clear under its layers, which took that material away:
   a tooltip's text showed on nothing (found on PC 1). */
static NSData *prependBackdrop(NSView *self,CGRect rect,NSData *layers) {
   NSColor *color=backdropColorForView(self);

   if(color==nil || [color alphaComponent]<=0 || rect.size.width<1 || rect.size.height<1 ||
      [layers length]/sizeof(SLSWindowLayer)>=kSLSMaxWindowLayers)
    return layers;
   size_t       w=(size_t)ceil(rect.size.width),h=(size_t)ceil(rect.size.height);
   IOSurfaceRef surface=backdropSurface(self,w,h,color);
   if(surface==NULL)
    return layers;
   SLSWindowLayer l={ IOSurfaceGetID(surface),(uint32_t)w,(uint32_t)h,
                      (int32_t)floor(rect.origin.x),(int32_t)floor(rect.origin.y),
                      (int32_t)floor(rect.origin.x),(int32_t)floor(rect.origin.y),(int32_t)w,(int32_t)h };
   NSMutableData *out=[NSMutableData dataWithBytes:&l length:sizeof(l)];
   [out appendData:layers];
   return out;
}

/* The surfaces of the view's tree for the server, or nil when the tree
   must be drawn here. */
static NSData *serverLayersForView(NSView *self) {
   CALayer *root=self->_layer;

   if(root==nil || self->_window==nil || ![self->_window respondsToSelector:@selector(_skyLightWindowID)] ||
      [(id)self->_window _skyLightWindowID]==0)
    return nil;
   if(!CGSizeEqualToSize([root bounds].size,NSSizeToCGSize(self->_bounds.size)) ||
      !isIdentity3D(layerTransform(root)))
    return nil;
   NSRect  r=[self convertRect:self->_bounds toView:nil];
   CGFloat height=[self->_window frame].size.height;
   CGRect  rect=CGRectMake(r.origin.x,height-(r.origin.y+r.size.height),r.size.width,r.size.height);
   NSMutableData *out=[NSMutableData data];
   BOOL           flat;

   /* Layers marked to display (an OpenGL layer's frame) first. */
   [root _minkarDisplayTreeIfNeeded];

   /* The root's space runs up (a flipped view is turned back for it),
      unless the root flips it. The app changes the tree from its own
      threads: it is read under the tree's lock. */
   [CALayer _minkarLockTree];
   flat=flattenLayer(root,rect,[root isGeometryFlipped],NO,rect,out);
   [CALayer _minkarUnlockTree];
   if(!flat || [out length]==0)
    return nil;
   return prependBackdrop(self,rect,out);
}

/* Every view's surfaces in a window, by owner (a view's layer tree, an
   OpenGL context's surface): the server takes one list a window, so the
   window's is all its owners' together, in the order they were given (an
   owner's list replaces its own). Owners on any thread (an OpenGL context
   presents on its own) change it under the window's lock. */
static char windowServerLayersKey;

static void sendWindowServerLayers(NSWindow *window,const void *owner,NSData *list) {
   if(window==nil || ![window respondsToSelector:@selector(_skyLightWindowID)])
    return;
   @synchronized(window){
    NSMutableArray *all=objc_getAssociatedObject(window,&windowServerLayersKey);
    NSValue        *key=[NSValue valueWithPointer:owner];
    NSUInteger      i;

    if(all==nil){
     all=[NSMutableArray array];
     objc_setAssociatedObject(window,&windowServerLayersKey,all,OBJC_ASSOCIATION_RETAIN);
    }
    for(i=0;i<[all count];i+=2)
     if([[all objectAtIndex:i] isEqual:key])
      break;
    if(list!=nil && [list length]>0){
     if(i<[all count])
      [all replaceObjectAtIndex:i+1 withObject:list];
     else {
      [all addObject:key];
      [all addObject:list];
     }
    }
    else if(i<[all count])
     [all removeObjectsInRange:NSMakeRange(i,2)];

    NSMutableData *joined=[NSMutableData data];
    for(i=1;i<[all count];i+=2){
     NSData *part=[all objectAtIndex:i];
     NSUInteger room=kSLSMaxWindowLayers*sizeof(SLSWindowLayer)-[joined length];
     [joined appendBytes:[part bytes] length:MIN([part length],room)];
    }
    /* The same surfaces again: their pixels changed, the server shows
       them again only when told. */
    SLSWindowSetLayers([(id)window _skyLightWindowID],(const SLSWindowLayer *)[joined bytes],
       (uint32_t)([joined length]/sizeof(SLSWindowLayer)));
   }
}

/* For NSOpenGLContext: its surface in the window's list (nil takes it). */
void _NSWindowSetServerLayers(NSWindow *window,const void *owner,NSData *list) {
   sendWindowServerLayers(window,owner,list);
}

/* A view whose OpenGL surface the server shows under the window: the
   view leaves its rectangle of the window clear for it. */
static char clearsForSurfaceKey;

void _NSViewSetClearsForSurface(NSView *view,BOOL clears) {
   objc_setAssociatedObject(view,&clearsForSurfaceKey,clears?@YES:nil,OBJC_ASSOCIATION_RETAIN);
   @synchronized([NSView class]){
    if(surfaceViews==nil)
     surfaceViews=[[NSHashTable alloc] initWithOptions:NSPointerFunctionsOpaqueMemory|NSPointerFunctionsOpaquePersonality capacity:4];
    if(clears)
     [surfaceViews addObject:view];
    else
     [surfaceViews removeObject:view];
   }
   [view setNeedsDisplay:YES];
}

/* A view's place in its window changed: the views with surfaces in it (or
   it) are told (NSViewGlobalFrameDidChangeNotification), so that their
   OpenGL contexts follow. */
static void globalFrameChanged(NSView *changed) {
   NSArray *views;

   @synchronized([NSView class]){
    if([surfaceViews count]==0)
     return;
    views=[surfaceViews allObjects];
   }
   for(NSView *view in views)
    if(view==changed || [view isDescendantOf:changed])
     [[NSNotificationCenter defaultCenter] postNotificationName:NSViewGlobalFrameDidChangeNotification object:view];
}

/* Sends the list when it changed (an empty one takes the layers away). */
static void sendServerLayers(NSView *self,NSWindow *window,NSData *list) {
   NSData *last=objc_getAssociatedObject(self,&serverLayersKey);

   if(window==nil || ![window respondsToSelector:@selector(_skyLightWindowID)])
    return;
   if(list==nil && last==nil)
    return;
   sendWindowServerLayers(window,self,list);
   objc_setAssociatedObject(self,&serverLayersKey,list,OBJC_ASSOCIATION_RETAIN);
}

/* Minkar: the layer tree the view hosts, in the view's coordinates: the
   root layer's bounds fill the view, y up as Core Animation's (a flipped
   view is flipped back). */
static void drawHostedLayerTree(NSView *self,CGContextRef context) {
   CALayer *layer=self->_layer;

   if([self wantsUpdateLayer]){
    /* The root fills the view (changed only when it must: a change asks
       for another drawing). */
    if(!CGRectEqualToRect([layer bounds],NSRectToCGRect(self->_bounds)))
     [layer setBounds:NSRectToCGRect(self->_bounds)];
    [self updateLayer];
   }
   NSData *server=serverLayersForView(self);
   if(server!=nil){
    /* The window clear where the server shows the surfaces. */
    CGFloat height=[self->_window frame].size.height;
    const SLSWindowLayer *l=[server bytes];
    for(NSUInteger i=0;i<[server length]/sizeof(SLSWindowLayer);i++){
     NSRect base=NSMakeRect(l[i].clipX,height-(l[i].clipY+l[i].clipHeight),l[i].clipWidth,l[i].clipHeight);
     CGContextClearRect(context,NSRectToCGRect([self convertRect:base fromView:nil]));
    }
    sendServerLayers(self,self->_window,server);
    return;
   }
   sendServerLayers(self,self->_window,nil);

   CGRect   bounds=[layer bounds];

   /* An opaque view is drawn without what is behind it: the layers it
      hosts replace its pixels, also where they leave them clear. */
   if([self isOpaque])
    CGContextClearRect(context,NSRectToCGRect(self->_bounds));
   CGContextSaveGState(context);
   if([self isFlipped]){
    CGContextTranslateCTM(context,0,NSMaxY(self->_bounds)+NSMinY(self->_bounds));
    CGContextScaleCTM(context,1,-1);
   }
   CGContextTranslateCTM(context,NSMinX(self->_bounds),NSMinY(self->_bounds));
   if(bounds.size.width>0 && bounds.size.height>0)
    CGContextScaleCTM(context,self->_bounds.size.width/bounds.size.width,self->_bounds.size.height/bounds.size.height);
   CGContextTranslateCTM(context,-bounds.origin.x,-bounds.origin.y);
   [layer renderInContext:context];
   CGContextRestoreGState(context);
}

static inline void buildTransformsIfNeeded(NSView *self) {
   if(!self->_validTransforms){
    self->_transformToWindow=[self createTransformToWindow];
    self->_transformFromWindow=CGAffineTransformInvert(self->_transformToWindow);
    self->_transformToLayer=[self createTransformToLayer];
    self->_validTransforms=YES;

    self->_visibleRect=[self calculateVisibleRect];
    configureLayerGeometry(self);
    updateSurfaceLayer(self);
   }
}

-(CGAffineTransform)transformFromWindow {
   buildTransformsIfNeeded(self);

   return _transformFromWindow;
}

-(CGAffineTransform)transformToWindow {
   buildTransformsIfNeeded(self);

   return _transformToWindow;
}


-(CGAffineTransform)transformToLayer {
   buildTransformsIfNeeded(self);

   return _transformToLayer;
}

-(NSRect)frame {
   return _frame;
}

-(CGFloat)frameRotation {
   return _frameRotation;
}

-(CGFloat)frameCenterRotation {
   NSUnimplementedMethod();
   return 0.;
}

-(NSRect)bounds {
   return _bounds;
}

-(CGFloat)boundsRotation {
   return _boundsRotation;
}

-(BOOL)isRotatedFromBase {
   NSUnimplementedMethod();
   return NO;
}

-(BOOL)isRotatedOrScaledFromBase {
   NSUnimplementedMethod();
   return NO;
}

-(void)translateOriginToPoint:(NSPoint)point {
   NSUnimplementedMethod();
}

-(void)rotateByAngle:(CGFloat)angle {
   [self setBoundsRotation:[self boundsRotation]+angle];
}

-(BOOL)postsFrameChangedNotifications {
   return _postsNotificationOnFrameChange;
}

-(BOOL)postsBoundsChangedNotifications {
   return _postsNotificationOnBoundsChange;
}

-(void)scaleUnitSquareToSize:(NSSize)size {
   NSUnimplementedMethod();
}

-(NSWindow *)window {
   return _window;
}

-(NSView *)superview {
   return _superview;
}

-(BOOL)isDescendantOf:(NSView *)other {
   NSView *check=self;

   do {
    if(check==other)
     return YES;

    check=[check superview];
   }while(check!=nil);

   return NO;
}

/* The documentation: the closest view both are in (either of the two, if
   one is inside the other); nil when they have none, as views of two
   windows do. */
-(NSView *)ancestorSharedWithView:(NSView *)view {
   NSView *check;

   for(check=self;check!=nil;check=[check superview])
    if(view!=nil && [view isDescendantOf:check])
     return check;
   return nil;
}

-(NSScrollView *)enclosingScrollView {
   id result=[self superview];

   for(;result!=nil;result=[result superview])
    if([result isKindOfClass:[NSScrollView class]])
     return result;

   return nil;
}

-(NSRect)adjustScroll:(NSRect)toRect {
   NSUnimplementedMethod();
   return NSZeroRect;
}

-(NSArray *)subviews {
   /* A copy, as the reference gives it: callers change the list while
      going through it (Transmission takes items out of a menu so). */
   return [[_subviews copy] autorelease];
}

-(BOOL)autoresizesSubviews {
   return _autoresizesSubviews;
}

-(NSAutoresizingMaskOptions)autoresizingMask {
   return _autoresizingMask;
}

-(NSFocusRingType)focusRingType {
   return _focusRingType;
}

-(void)drawFocusRingMask {
}

-(NSRect)focusRingMaskBounds {
   return NSZeroRect;
}

/* The ring of a view that draws it from a mask, after the view's drawing. */
static void drawFocusRingFromMask(NSView *view) {
   NSWindow *window=[view window];
   if([view focusRingType]==NSFocusRingTypeNone || ![window isKeyWindow] || [window firstResponder]!=view)
      return;
   if(NSIsEmptyRect([view focusRingMaskBounds]))
      return;
   [NSGraphicsContext saveGraphicsState];
   NSSetFocusRingStyle(NSFocusRingOnly);
   [view drawFocusRingMask];
   [NSGraphicsContext restoreGraphicsState];
}

-(NSInteger)tag {
   return _tag;
}

-(BOOL)isFlipped {
   return NO;
}

-(BOOL)isOpaque {
   return NO;
}

/* Minkar: a view's opacity (it was unimplemented: it read 0 and kept
   nothing). Applied when drawing as the view's and its superviews'
   opacities together; a view that is not opaque at all is not drawn,
   nor are its subviews. */
static char alphaValueKey;

-(CGFloat)alphaValue {
   NSNumber *value=objc_getAssociatedObject(self,&alphaValueKey);

   return (value!=nil)?[value doubleValue]:1.0;
}

-(void)setAlphaValue:(CGFloat)alpha {
   alpha=MAX(0,MIN(1,alpha));
   if(alpha==[self alphaValue])
    return;
   objc_setAssociatedObject(self,&alphaValueKey,(alpha==1.0)?nil:[NSNumber numberWithDouble:alpha],OBJC_ASSOCIATION_RETAIN_NONATOMIC);
   [self setNeedsDisplay:YES];
}

static CGFloat effectiveAlpha(NSView *view) {
   CGFloat alpha=1.0;

   for(;view!=nil && alpha>0;view=[view superview])
    alpha*=[view alphaValue];
   return alpha;
}

-(NSInteger)gState {
   return 0;
}

-(NSRect)visibleRect {
   buildTransformsIfNeeded(self);

   return _visibleRect;
}

-(BOOL)wantsDefaultClipping {
   NSUnimplementedMethod();
   return NO;
}

/* A bitmap of rect's size, transparent, to cache the view's drawing in. */
-(NSBitmapImageRep *)bitmapImageRepForCachingDisplayInRect:(NSRect)rect {
   NSInteger width=MAX(1,(NSInteger)ceil(NSWidth(rect)));
   NSInteger height=MAX(1,(NSInteger)ceil(NSHeight(rect)));

   return [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:width pixelsHigh:height bitsPerSample:8
      samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:32] autorelease];
}

static void cacheDisplayOfView(NSView *view,NSRect windowRect,CGAffineTransform toBitmap,NSGraphicsContext *context){
   CGContextRef port=[context graphicsPort];
   NSRect       rect;

   if([view isHidden])
    return;
   /* The transforms, not convertRect:, which wants a window. */
   rect=NSIntersectionRect(CGRectApplyAffineTransform(windowRect,[view transformFromWindow]),[view bounds]);
   if(NSIsEmptyRect(rect))
    return;
   CGContextSaveGState(port);
   CGContextSetCTM(port,CGAffineTransformConcat([view transformToWindow],toBitmap));
   CGContextClipToRect(port,rect);
   /* The view has the focus while it draws, as when it draws in its
      window: the context then knows whether it is flipped (text laid out
      upside down in a flipped view otherwise). */
   [[context focusStack] addObject:view];
   [view drawRect:rect];
   [[context focusStack] removeLastObject];
   CGContextRestoreGState(port);

   for(NSView *child in [view subviews])
    cacheDisplayOfView(child,windowRect,toBitmap,context);
}

/* The view and its subviews drawn into the bitmap, rect filling it. */
-(void)cacheDisplayInRect:(NSRect)rect toBitmapImageRep:(NSBitmapImageRep *)imageRep {
   NSGraphicsContext *context=[NSGraphicsContext graphicsContextWithBitmapImageRep:imageRep];
   NSRect             windowRect=CGRectApplyAffineTransform(rect,[self transformToWindow]);
   CGFloat            scaleX=(NSWidth(rect)>0)?[imageRep pixelsWide]/NSWidth(rect):1;
   CGFloat            scaleY=(NSHeight(rect)>0)?[imageRep pixelsHigh]/NSHeight(rect):1;
   CGAffineTransform  toBitmap=CGAffineTransformMakeScale(scaleX,scaleY);

   if(context==nil)
    return;
   toBitmap=CGAffineTransformTranslate(toBitmap,-NSMinX(windowRect),-NSMinY(windowRect));
   [NSGraphicsContext saveGraphicsState];
   [NSGraphicsContext setCurrentContext:context];
   cacheDisplayOfView(self,windowRect,toBitmap,context);
   [context flushGraphics];
   [NSGraphicsContext restoreGraphicsState];
}

-(BOOL)isHidden {
   return _isHidden;
}

-(BOOL)isHiddenOrHasHiddenAncestor {
   return _isHidden || [_superview isHiddenOrHasHiddenAncestor];
}

-(void)setHidden:(BOOL)flag {
    flag=flag?YES:NO;

    if (_isHidden != flag) {
        invalidateTransform(self);
        if ((_isHidden = flag)) {
            id view=[_window firstResponder];

            if ([view isKindOfClass:[NSView class]])
                for (; view; view = [view superview]) {
                    if (self==view) {
                        [_window makeFirstResponder:[self nextValidKeyView]];
                        break;
                    }
                }
        }

        [[self superview] setNeedsDisplay:YES];
        NSLayoutViewDidChangeVisibility(self);

        if(_isHidden)
            [self viewDidHide];
        else
            [self viewDidUnhide];
   }
}

-(void)viewDidHide {
    // do nothing?
}

-(void)viewDidUnhide {
    // do nothing?
}

-(BOOL)canBecomeKeyView {
   return [self acceptsFirstResponder] && ![self isHiddenOrHasHiddenAncestor];
}

// Cocoa does that for views, despite the "The default implementation returns NO" from the documentation
-(BOOL)needsPanelToBecomeKey {
    return [self acceptsFirstResponder];
}

-(NSView *)nextKeyView {
   return _nextKeyView;
}

-(NSView *)nextValidKeyView {
   NSView *result=[self nextKeyView];

    while(result!=nil && ![result canBecomeKeyView]) {
        // prevent an infinite loop
        if(result==self)
            return nil;

        result=[result nextKeyView];
    }


   return result;
}

-(NSView *)previousKeyView {
   return _previousKeyView;
}

-(NSView *)previousValidKeyView {
    NSView *result=[self previousKeyView];

    while(result!=nil && ![result canBecomeKeyView]) {
        // prevent an infinite loop
        if(result==self)
            return nil;
        result=[result previousKeyView];
    }

    return result;
}

-(NSMenu *)menu {
   return _menu;
}

-(NSMenu *)menuForEvent:(NSEvent *)event {
   NSMenu *result=[self menu];

   if(result==nil) {
    result=[[self class] defaultMenu];

    if(result) {
     NSArray *itemArray=[result itemArray];
     int i,count=[itemArray count];
     for(i=0;i<count;i++) {
      NSMenuItem *item = [itemArray objectAtIndex:i];
      [item setTarget:self];
     }
    }
   }

   return result;
}

/* The menu item whose view a view is (NSMenuItem's setView: says so, and
   takes it back when the item lets the view go or goes away). The item
   keeps its view; the view does not keep its item. */
static char enclosingMenuItemKey;

void _NSViewSetEnclosingMenuItem(NSView *view,NSMenuItem *item) {
   if(view!=nil)
    objc_setAssociatedObject(view,&enclosingMenuItemKey,item,OBJC_ASSOCIATION_ASSIGN);
}

NSMenuItem *_NSViewOwnMenuItem(NSView *view) {
   return (view!=nil)?objc_getAssociatedObject(view,&enclosingMenuItemKey):nil;
}

/* The documentation: the menu item that holds this view or one of its
   superviews; nil for a view outside a menu item. */
-(NSMenuItem *)enclosingMenuItem {
   NSView *view;

   for(view=self;view!=nil;view=[view superview]){
    NSMenuItem *item=_NSViewOwnMenuItem(view);

    if(item!=nil && [item view]==view)
     return item;
   }
   return nil;
}

-(NSString *)toolTip {
   NSUInteger i,count=[_trackingAreas count];
   NSString *toolTip=nil;

   // In case there's more than one ToolTip the behavior
   // is undocumented. Return the first one.
   for(i=0;i<count;i++){
    NSTrackingArea *area=[_trackingAreas objectAtIndex:i];

    if([area _isToolTip]==YES){
     toolTip=[area owner];
     break;
    }
   }

   return toolTip;
}

-viewWithTag:(NSInteger)tag {
   int i,count=[_subviews count];

   if(_tag==tag)
    return self;

   for(i=0;i<count;i++){
    NSView *view=[[_subviews objectAtIndex:i] viewWithTag:tag];

    if(view!=nil)
     return view;
   }

   return nil;
}

-(NSView *)hitTest:(NSPoint)point
{
    if(_isHidden) {
        return nil;
    }

    point = [self convertPoint:point fromView:[self superview]];

    if(NSMouseInRect(point, [self visibleRect], [self isFlipped]) == NO){
        return nil;
    } else {
        // Subviews are ordered back to front so we need to go
        // front to back in order to hit test correctly.
        NSArray *subviews = [self subviews];
        int      count = [subviews count];

        while (--count >= 0) {
            NSView *check = [subviews objectAtIndex: count];
            NSView *hit = [check hitTest: point];

            if (hit != nil) {
                return hit;
            }
        }
    }
    return self;
}

-(NSPoint)convertPoint:(NSPoint)point fromView:(NSView *)viewOrNil {
   NSView           *fromView=(viewOrNil!=nil)?viewOrNil:[[self window] _backgroundView];
   CGAffineTransform toWindow=[fromView transformToWindow];
   CGAffineTransform fromWindow=[self transformFromWindow];

   return CGPointApplyAffineTransform(CGPointApplyAffineTransform(point,toWindow),fromWindow);
}

-(NSPoint)convertPoint:(NSPoint)point toView:(NSView *)viewOrNil {
   NSView           *toView=(viewOrNil!=nil)?viewOrNil:[[self window] _backgroundView];
   CGAffineTransform toWindow=[self transformToWindow];
   CGAffineTransform fromWindow=[toView transformFromWindow];

   return CGPointApplyAffineTransform(CGPointApplyAffineTransform(point,toWindow),fromWindow);
}

-(NSSize)convertSize:(NSSize)size fromView:(NSView *)viewOrNil {
   NSView           *fromView=(viewOrNil!=nil)?viewOrNil:[[self window] _backgroundView];
   CGAffineTransform toWindow=[fromView transformToWindow];
   CGAffineTransform fromWindow=[self transformFromWindow];

   return CGSizeApplyAffineTransform(CGSizeApplyAffineTransform(size,toWindow),fromWindow);
}

/* The backing store's coordinates (as the reference's): the distance from
   the bounds' origin as the window sees it (y up, also for a flipped
   view), in the backing's pixels; nothing rounded. */
static CGFloat backingScale(NSView *self) {
   NSWindow *window=[self window];

   return (window!=nil)?[window backingScaleFactor]:1.0;
}

-(NSPoint)convertPointToBacking:(NSPoint)point {
   NSPoint at=[self convertPoint:point toView:nil];
   NSPoint origin=[self convertPoint:[self bounds].origin toView:nil];
   CGFloat scale=backingScale(self);

   return NSMakePoint((at.x-origin.x)*scale,(at.y-origin.y)*scale);
}

-(NSPoint)convertPointFromBacking:(NSPoint)point {
   NSPoint origin=[self convertPoint:[self bounds].origin toView:nil];
   CGFloat scale=backingScale(self);

   return [self convertPoint:NSMakePoint(origin.x+point.x/scale,origin.y+point.y/scale) fromView:nil];
}

-(NSSize)convertSizeToBacking:(NSSize)size {
   NSSize  result=[self convertSize:size toView:nil];
   CGFloat scale=backingScale(self);

   return NSMakeSize(fabs(result.width)*scale,fabs(result.height)*scale);
}

-(NSSize)convertSizeFromBacking:(NSSize)size {
   CGFloat scale=backingScale(self);
   NSSize  result=[self convertSize:NSMakeSize(size.width/scale,size.height/scale) fromView:nil];

   return NSMakeSize(fabs(result.width),fabs(result.height));
}

/* Minkar: one axis of a rectangle on whole backing pixels, as the
   NSAlignmentOptions say for its edges and its size: inward rounds towards
   the inside, outward towards the outside, nearest to the closest pixel. */
static CGFloat NSAlignValue(CGFloat value,NSAlignmentOptions options,NSAlignmentOptions inward,NSAlignmentOptions outward,NSAlignmentOptions nearest,BOOL isMinimum) {
   if(options&nearest) return round(value);
   if(options&inward) return isMinimum?ceil(value):floor(value);
   if(options&outward) return isMinimum?floor(value):ceil(value);
   return value;
}

static void NSAlignAxis(CGFloat *minimum,CGFloat *size,NSAlignmentOptions options,int shift) {
   NSAlignmentOptions minIn=NSAlignMinXInward<<shift,minOut=NSAlignMinXOutward<<shift,minNear=NSAlignMinXNearest<<shift;
   NSAlignmentOptions maxIn=NSAlignMaxXInward<<shift,maxOut=NSAlignMaxXOutward<<shift,maxNear=NSAlignMaxXNearest<<shift;
   NSAlignmentOptions sizeIn=NSAlignWidthInward<<shift,sizeOut=NSAlignWidthOutward<<shift,sizeNear=NSAlignWidthNearest<<shift;
   BOOL     hasMin=(options&(minIn|minOut|minNear))!=0,hasMax=(options&(maxIn|maxOut|maxNear))!=0;
   CGFloat  lo=*minimum,hi=*minimum+*size;

   if(hasMin) lo=NSAlignValue(lo,options,minIn,minOut,minNear,YES);
   if(hasMax) hi=NSAlignValue(hi,options,maxIn,maxOut,maxNear,NO);
   if(hasMin && !hasMax) hi=lo+NSAlignValue(*size,options,sizeIn,sizeOut,sizeNear,NO);
   if(hasMax && !hasMin) lo=hi-NSAlignValue(*size,options,sizeIn,sizeOut,sizeNear,NO);
   *minimum=lo;
   *size=MAX(0,hi-lo);
}

NSRect NSMinkarAlignRectToPixels(NSRect rect,NSAlignmentOptions options) {
   /* MinY and MaxY options are one bit above the X ones, the sizes too. */
   NSAlignAxis(&rect.origin.x,&rect.size.width,options,0);
   NSAlignAxis(&rect.origin.y,&rect.size.height,options,1);
   return rect;
}

-(NSRect)backingAlignedRect:(NSRect)rect options:(NSAlignmentOptions)options {
   NSRect backing=[self convertRectToBacking:rect];

   return [self convertRectFromBacking:NSMinkarAlignRectToPixels(backing,options)];
}

-(NSRect)convertRectToBacking:(NSRect)rect {
   NSRect  at=[self convertRect:rect toView:nil];
   NSPoint origin=[self convertPoint:[self bounds].origin toView:nil];
   CGFloat scale=backingScale(self);

   return NSMakeRect((NSMinX(at)-origin.x)*scale,(NSMinY(at)-origin.y)*scale,NSWidth(at)*scale,NSHeight(at)*scale);
}

-(NSRect)convertRectFromBacking:(NSRect)rect {
   NSPoint origin=[self convertPoint:[self bounds].origin toView:nil];
   CGFloat scale=backingScale(self);
   NSRect  window=NSMakeRect(origin.x+NSMinX(rect)/scale,origin.y+NSMinY(rect)/scale,NSWidth(rect)/scale,NSHeight(rect)/scale);

   return [self convertRect:window fromView:nil];
}

-(NSSize)convertSize:(NSSize)size toView:(NSView *)viewOrNil {
   NSView           *toView=(viewOrNil!=nil)?viewOrNil:[[self window] _backgroundView];
   CGAffineTransform toWindow=[self transformToWindow];
   CGAffineTransform fromWindow=[toView transformFromWindow];

   return CGSizeApplyAffineTransform(CGSizeApplyAffineTransform(size,toWindow),fromWindow);
}

-(NSRect)convertRect:(NSRect)rect fromView:(NSView *)viewOrNil {
   NSView           *fromView=(viewOrNil!=nil)?viewOrNil:[[self window] _backgroundView];
   CGAffineTransform toWindow=[fromView transformToWindow];
   CGAffineTransform fromWindow=[self transformFromWindow];
   NSPoint           point1=rect.origin;
   NSPoint           point2=NSMakePoint(NSMaxX(rect),NSMaxY(rect));

   point1= CGPointApplyAffineTransform(CGPointApplyAffineTransform(point1,toWindow),fromWindow);
   point2= CGPointApplyAffineTransform(CGPointApplyAffineTransform(point2,toWindow),fromWindow);
   if(point2.y<point1.y){
    float temp=point2.y;
    point2.y=point1.y;
    point1.y=temp;
   }

   return NSMakeRect(point1.x,point1.y,point2.x-point1.x,point2.y-point1.y);
}

-(NSRect)convertRect:(NSRect)rect toView:(NSView *)viewOrNil {
   NSView           *toView=(viewOrNil!=nil)?viewOrNil:[[self window] _backgroundView];
   CGAffineTransform toWindow=[self transformToWindow];
   CGAffineTransform fromWindow=[toView transformFromWindow];
   NSPoint           point1=rect.origin;
   NSPoint           point2=NSMakePoint(NSMaxX(rect),NSMaxY(rect));

   point1= CGPointApplyAffineTransform(CGPointApplyAffineTransform(point1,toWindow),fromWindow);
   point2= CGPointApplyAffineTransform(CGPointApplyAffineTransform(point2,toWindow),fromWindow);
   if(point2.y<point1.y){
    float temp=point2.y;
    point2.y=point1.y;
    point1.y=temp;
   }

   return NSMakeRect(point1.x,point1.y,point2.x-point1.x,point2.y-point1.y);
}

-(NSRect)centerScanRect:(NSRect)rect {
   float minx=floor(NSMinX(rect)+0.5);
   float miny=floor(NSMinY(rect)+0.5);
   float maxx=floor(NSMaxX(rect)+0.5);
   float maxy=floor(NSMaxY(rect)+0.5);

   return NSMakeRect(minx,miny,maxx-minx,maxy-miny);
}

static CGFloat boundsLength(CGFloat bounds,CGFloat oldFrame,CGFloat newFrame) {
   CGFloat result=(bounds!=0 && oldFrame!=0)?newFrame*bounds/oldFrame:newFrame;

   return isfinite(result)?result:newFrame;
}

/* The view setFrame: is setting through setFrameOrigin: and setFrameSize:
   (it posts the one notification itself). */
static NSView *framingView;

/* As the reference does: through setFrameOrigin: and setFrameSize:, always
   (a subclass that overrides either one hears of every new frame), one
   NSViewFrameDidChangeNotification when the frame changed. */
-(void)setFrame:(NSRect)frame {
   NSRect  oldFrame=_frame;
   NSView *outer=framingView;

   framingView=self;
   [self setFrameOrigin:frame.origin];
   [self setFrameSize:frame.size];
   framingView=outer;
   if(NSEqualRects(oldFrame,_frame))
    return;
   if(_postsNotificationOnFrameChange)
    [[NSNotificationCenter defaultCenter] postNotificationName:NSViewFrameDidChangeNotification object:self];
   globalFrameChanged(self);
}

-(void)_applyFrame:(NSRect)frame {
  // Cocoa does not post the notification if the frames are equal
   // Possible that resizeSubviewsWithOldSize is not called if the sizes are equal
   if(NSEqualRects(_frame,frame))
    return;

   NSSize oldSize=_bounds.size;
   NSRect oldFrame=_frame;

    // The bounds keep their scale to the frame, axis by axis; with no scale
    // to keep (an empty frame or bounds), or one that is not a number, they
    // follow the frame. Minkar: inverting the transform of an empty frame
    // made the bounds NaN.
    _bounds.size.width=boundsLength(_bounds.size.width,_frame.size.width,frame.size.width);
    _bounds.size.height=boundsLength(_bounds.size.height,_frame.size.height,frame.size.height);
    _frame=frame;

    [_window invalidateCursorRectsForView:self]; // this also invalidates tracking areas

   if(_autoresizesSubviews){
    [self resizeSubviewsWithOldSize:oldSize];
   }

    NSRect layerFrame=_frame;

    if(_superview!=nil)
        layerFrame=[_superview convertRect:layerFrame toView:nil];

    [_layerContext setFrame:layerFrame];

   invalidateTransform(self);

   // A new size may move what constraints hold inside the view.
   if(!NSEqualSizes(oldSize,_bounds.size))
    NSLayoutViewDidResize(self);

   // What the view covered and what it covers now are drawn again, and
   // the view itself when its size changed: a moved or resized view
   // showed its old drawing until something else asked for a display.
   if(![self isHidden]){
    if(_superview!=nil)
     [_superview setNeedsDisplayInRect:NSUnionRect(oldFrame,_frame)];
    if(!NSEqualSizes(oldFrame.size,_frame.size))
     [self setNeedsDisplay:YES];
   }

   if(framingView==self)
    return;
   if(_postsNotificationOnFrameChange)
    [[NSNotificationCenter defaultCenter] postNotificationName:NSViewFrameDidChangeNotification object:self];
   if(!NSEqualRects(oldFrame,_frame))
    globalFrameChanged(self);
}

-(void)setFrameSize:(NSSize)size {
   NSRect frame=_frame;

   frame.size=size;
   [self _applyFrame:frame];
}

-(void)setFrameOrigin:(NSPoint)origin {
   NSRect frame=_frame;

   frame.origin=origin;
   [self _applyFrame:frame];
}

-(void)setFrameRotation:(CGFloat)angle {
   NSUnimplementedMethod();
}

-(void)setFrameCenterRotation:(CGFloat)angle {
   NSUnimplementedMethod();
}

-(void)setBounds:(NSRect)bounds {
    if (!NSEqualRects(bounds, _bounds)) {
        _bounds=bounds;
        invalidateTransform(self);

        [_window invalidateCursorRectsForView:self]; // this also invalidates tracking areas

        if(_postsNotificationOnBoundsChange)
            [[NSNotificationCenter defaultCenter] postNotificationName:NSViewBoundsDidChangeNotification object:self];
    }
}

-(void)setBoundsSize:(NSSize)size {
   NSRect bounds=[self bounds];

   bounds.size=size;

   [self setBounds:bounds];
}

-(void)setBoundsOrigin:(NSPoint)origin {
   NSRect bounds=[self bounds];

   bounds.origin=origin;

   [self setBounds:bounds];
}

-(void)setBoundsRotation:(CGFloat)angle {
   NSUnimplementedMethod();
}

-(void)setPostsFrameChangedNotifications:(BOOL)flag {
   _postsNotificationOnFrameChange=flag;
}

-(void)setPostsBoundsChangedNotifications:(BOOL)flag {
   _postsNotificationOnBoundsChange=flag;
}

-(void)_setWindow:(NSWindow *)window {
    if (_window != window) {
        BOOL windowRecalulatesKeyViewLoop = [window autorecalculatesKeyViewLoop];
        if (windowRecalulatesKeyViewLoop)
            [self setNextKeyView:nil];

        NSViewController *controller=_NSViewControllerForView(self);

        // A view appears with a window on the screen (NSWindow tells the
        // rest when it orders the window in or out).
        BOOL wasShown=[_window isVisible],willShow=[window isVisible];

        if(controller!=nil){
            if(wasShown)
                [controller viewWillDisappear];
            if(willShow)
                [controller viewWillAppear];
        }

        [self viewWillMoveToWindow:window];

        /* Surfaces the server showed for this view leave with it. */
        if(objc_getAssociatedObject(self,&serverLayersKey)!=nil)
         sendServerLayers(self,_window,nil);

        NSWindow *was=_window;
        _window=window;

        [_subviews makeObjectsPerformSelector:_cmd withObject:window];
        _validTrackingAreas=NO;
        /* A view with a surface moved to another window. */
        if(objc_getAssociatedObject(self,&clearsForSurfaceKey)!=nil)
         [[NSNotificationCenter defaultCenter] postNotificationName:NSViewGlobalFrameDidChangeNotification object:self];
        [_window invalidateCursorRectsForView:self]; // this also invalidates tracking areas

        if (windowRecalulatesKeyViewLoop)
            [_window recalculateKeyViewLoop];

        if(isSurfaceLayer(_layer)){
            invalidateTransform(self);
            if(_window==nil)
                updateSurfaceLayer(self);
            else
                buildTransformsIfNeeded(self);
        }

        [self viewDidMoveToWindow];

        if(controller!=nil){
            if(wasShown)
                [controller viewDidDisappear];
            if(willShow)
                [controller viewDidAppear];
        }
    }
}

-(void)_setSuperview:superview {
   _superview=superview;

   [_window invalidateCursorRectsForView:self]; // this also invalidates tracking areas

   /* A view controller comes between its view and the superview. */
   NSViewController *controller=_NSViewControllerForView(self);

   if(controller!=nil){
    [controller setNextResponder:superview];
    [self setNextResponder:controller];
   }
   else
    [self setNextResponder:superview];
}

-(void)_insertSubview:(NSView *)view atIndex:(NSUInteger)index {

   [view retain];
   if([view superview]==self)
    [_subviews removeObjectIdenticalTo:view];
   else{
    [view removeFromSuperview];

    [view _setWindow:_window];

    [view viewWillMoveToSuperview:self];
    [view _setSuperview:self];
   }

   if(index==NSNotFound)
    [_subviews addObject:view];
   else
    [_subviews insertObject:view atIndex:index];
   [view release];

   invalidateTransform(view);

   [self setNeedsDisplayInRect:[view frame]];

   [view viewDidMoveToSuperview];
   NSLayoutViewDidMove(view);

   if(_wantsLayer)
    [view setWantsLayer:YES];

   /* As documented: told after every subview added (it was never sent). */
   [self didAddSubview:view];
}

-(void)addSubview:(NSView *)view {
   if(view==nil) // yes, this is silently ignored
    return;

   [self _insertSubview:view atIndex:NSNotFound];
}

-(void)addSubview:(NSView *)view positioned:(NSWindowOrderingMode)ordering relativeTo:(NSView *)relativeTo {
   NSUInteger index=[_subviews indexOfObjectIdenticalTo:relativeTo];

   if(index==NSNotFound)
    index=(ordering==NSWindowBelow)?0:NSNotFound;
   else
    index=(ordering==NSWindowBelow)?index:((index+1==[_subviews count])?NSNotFound:index+1);

   [self _insertSubview:view atIndex:index];
}

-(void)replaceSubview:(NSView *)oldView with:(NSView *)newView {
   NSUInteger index=[_subviews indexOfObjectIdenticalTo:oldView];

   [oldView retain];
   [oldView removeFromSuperview];
   [self _insertSubview:newView atIndex:index];
   [oldView release];
}

-(void)setSubviews:(NSArray *)array {
// This method marks as needing display per doc.s

   while([_subviews count])
    [[_subviews lastObject] removeFromSuperview];

   for(NSView *view in array){
    [self addSubview:view];
    [view setNeedsDisplay:YES];
}
}

/* The subviews in the order compareFunction gives (back to front), as the
   documentation describes; a layer-backed view's sublayers follow them.
   The view is drawn again. */
-(void)sortSubviewsUsingFunction:(NSComparisonResult (*)(id, id, void *))compareFunction context:(void *)context {
   if(compareFunction==NULL || [_subviews count]<2)
    return;
   [_subviews sortUsingFunction:compareFunction context:context];
   if(_layer!=nil){
    for(NSView *view in _subviews){
     CALayer *layer=[view layer];

     if(layer!=nil && [layer superlayer]==_layer){
      [layer retain];
      [layer removeFromSuperlayer];
      [_layer addSublayer:layer];
      [layer release];
     }
    }
   }
   [self setNeedsDisplay:YES];
}

/* Hooks for subclasses: a subview was added, or is about to go. */
-(void)didAddSubview:(NSView *)subview {
}

-(void)willRemoveSubview:(NSView *)subview {
}

-(void)setAutoresizesSubviews:(BOOL)flag {
   _autoresizesSubviews=flag;
}

-(void)setAutoresizingMask:(NSAutoresizingMaskOptions)mask {
   _autoresizingMask=mask;
}

-(void)setFocusRingType:(NSFocusRingType)value {
   _focusRingType=value;
   [self setNeedsDisplay:YES];
}

-(void)setTag:(NSInteger)tag {
   _tag=tag;
}

-(void)_setPreviousKeyView:(NSView *)previous {
    _previousKeyView = previous;
}

/* Whether the app (a nib's connection or code) set this view's next key
   view, rather than AppKit when it calculated the window's loop: a window
   whose loop is the app's own leaves Tab to it (NSWindow). */
int _NSCalculatingKeyViewLoop;
static char explicitNextKeyViewKey;

-(BOOL)_hasExplicitNextKeyView {
    return objc_getAssociatedObject(self,&explicitNextKeyViewKey)!=nil;
}

-(void)setNextKeyView:(NSView *)next {
    if (!_NSCalculatingKeyViewLoop)
        objc_setAssociatedObject(self,&explicitNextKeyViewKey,next!=nil?(id)kCFBooleanTrue:nil,OBJC_ASSOCIATION_RETAIN);
    if (next)
        [next _setPreviousKeyView:self];
    else
        [_nextKeyView _setPreviousKeyView:nil];

    _nextKeyView = next;
}

-(BOOL)acceptsFirstMouse:(NSEvent *)event {
   NSUnimplementedMethod();
   return NO;
}

/* Kept beside the view and given back (NO until set). Minkar's events
   carry no touches (NSTouch.h): the view keeps getting its mouse and
   trackpad events as before, and no touch, resting or not, is delivered;
   so the setters, which store without their effect, say so once, as a
   stub does. */
static char acceptsTouchEventsKey;
static char wantsRestingTouchesKey;

-(BOOL)acceptsTouchEvents {
   return objc_getAssociatedObject(self,&acceptsTouchEventsKey)!=nil;
}

-(void)setAcceptsTouchEvents:(BOOL)accepts {
   objc_setAssociatedObject(self,&acceptsTouchEventsKey,accepts?(id)kCFBooleanTrue:nil,OBJC_ASSOCIATION_RETAIN);
   NSUnimplementedMethod();
}

-(BOOL)wantsRestingTouches {
   return objc_getAssociatedObject(self,&wantsRestingTouchesKey)!=nil;
}

-(void)setWantsRestingTouches:(BOOL)wants {
   objc_setAssociatedObject(self,&wantsRestingTouchesKey,wants?(id)kCFBooleanTrue:nil,OBJC_ASSOCIATION_RETAIN);
   NSUnimplementedMethod();
}

/* Kept beside the view, so that NSView's instance variables (and the
   layout of every subclass, the apps' included) do not change. */
static char allowedTouchTypesKey;
static char prefersCompactControlSizeMetricsKey;

-(NSTouchTypeMask)allowedTouchTypes {
   NSNumber *mask=objc_getAssociatedObject(self,&allowedTouchTypesKey);

   return (mask!=nil)?[mask unsignedIntegerValue]:NSTouchTypeMaskIndirect;
}

/* Kept and given back; Minkar's events carry no touches of either kind,
   so it changes no event the view gets. */
-(void)setAllowedTouchTypes:(NSTouchTypeMask)mask {
   objc_setAssociatedObject(self,&allowedTouchTypesKey,[NSNumber numberWithUnsignedInteger:mask],OBJC_ASSOCIATION_RETAIN);
}

/* Set on the view, or else its superview's: the documentation applies it to
   the view's subviews too. Atlas's controls keep one set of sizes, the
   compact ones the property asks for, so nothing is laid out again. */
-(BOOL)prefersCompactControlSizeMetrics {
   NSNumber *prefers=objc_getAssociatedObject(self,&prefersCompactControlSizeMetricsKey);

   if(prefers!=nil)
    return [prefers boolValue];
   return [[self superview] prefersCompactControlSizeMetrics];
}

-(void)setPrefersCompactControlSizeMetrics:(BOOL)flag {
   objc_setAssociatedObject(self,&prefersCompactControlSizeMetricsKey,[NSNumber numberWithBool:flag],OBJC_ASSOCIATION_RETAIN);
}

-(void)setToolTip:(NSString *)string {
   [self removeAllToolTips];
   if(string!=nil && ![string isEqualToString:@""])
    [self addToolTipRect:[self bounds] owner:string userData:NULL];
}

-(NSToolTipTag)addToolTipRect:(NSRect)rect owner:object userData:(void *)userData {
   NSTrackingArea *area=nil;

   area=[[NSTrackingArea alloc] _initWithRect:rect options:0 owner:object userData:userData retainUserData:NO isToolTip:YES isLegacy:NO];
   [_trackingAreas addObject:area];
   [area release];

   [self _trackingAreasChanged];

   return area;
}

-(void)removeToolTip:(NSToolTipTag)tag {
   [self removeTrackingArea:tag];
}

-(void)removeAllToolTips {
   NSInteger count=[_trackingAreas count];

   while(--count>=0){
    if([[_trackingAreas objectAtIndex:count] _isToolTip]==YES)
     [_trackingAreas removeObjectAtIndex:count];
   }

   [self _trackingAreasChanged];
}

-(void)addCursorRect:(NSRect)rect cursor:(NSCursor *)cursor {
   NSCursorRect *cursorRect=[[NSCursorRect alloc] initWithCursor:cursor];
   NSTrackingArea *area=nil;

   area=[[NSTrackingArea alloc] _initWithRect:rect options:NSTrackingCursorUpdate|NSTrackingActiveInKeyWindow owner:cursorRect userData:NULL retainUserData:NO isToolTip:NO isLegacy:YES];
   [_trackingAreas addObject:area];
   [area release];
   [cursorRect release];

   [self _trackingAreasChanged];
}

-(void)removeCursorRect:(NSRect)rect cursor:(NSCursor *)cursor {
   NSInteger count=[_trackingAreas count];

   while(--count>=0){
    NSTrackingArea *area=[_trackingAreas objectAtIndex:count];
    NSObject *candidate=[area owner];

    if([area _isLegacy]==YES &&
       [candidate isKindOfClass:[NSCursorRect class]]==YES &&
       [(NSCursorRect *)candidate cursor]==cursor){
     [_trackingAreas removeObjectAtIndex:count];
     break;
    }
   }

   [self _trackingAreasChanged];
}

-(void)discardCursorRects {
   NSInteger count=[_trackingAreas count];

   while(--count>=0){
    NSTrackingArea *area=[_trackingAreas objectAtIndex:count];

    if([area _isLegacy]==YES && ([area options]&NSTrackingCursorUpdate)){
     [_trackingAreas removeObjectAtIndex:count];
    }
   }

   [[self subviews] makeObjectsPerformSelector:_cmd];

   [self _trackingAreasChanged];
}

-(void)resetCursorRects {
   // do nothing
}

-(void)_collectTrackingAreasForWindowInto:(NSMutableArray *)collector {
   if(_isHidden==NO){
    NSUInteger  i,count;

    if(!_validTrackingAreas){
     /* We don't clear the tracking areas, they are managed by the view with add/remove
      */
     [self updateTrackingAreas];
     _validTrackingAreas=YES;
     /* Each time the view is asked to update them, as on the reference. */
     [[NSNotificationCenter defaultCenter] postNotificationName:NSViewDidUpdateTrackingAreasNotification object:self];
    }

    count=[_trackingAreas count];
    for(i=0;i<count;i++){
     NSTrackingArea *area=[_trackingAreas objectAtIndex:i];
     NSRect          rectOfInterest;

     rectOfInterest=NSIntersectionRect([area rect], [self bounds]);

     if(rectOfInterest.size.width>0. && rectOfInterest.size.height>0.){
      [area _setView:self];

      [area _setRectInWindow:[self convertRect:rectOfInterest toView:nil]];

      [collector addObject:[_trackingAreas objectAtIndex:i]];
     }
    }

    NSArray *subviews=[self subviews];
    // Collect subviews' areas _after_ collecting our own.
    count=[subviews count];
    for(i=0;i<count;i++)
     [(NSView *)[subviews objectAtIndex:i] _collectTrackingAreasForWindowInto:collector];
   }
}

-(NSArray *)trackingAreas {
   return _trackingAreas;
}

-(void)_trackingAreasChanged {
   [[self window] _invalidateTrackingAreas];
}

-(void)addTrackingArea:(NSTrackingArea *)trackingArea {
   [_trackingAreas addObject:trackingArea];
   [self _trackingAreasChanged];
}

-(void)removeTrackingArea:(NSTrackingArea *)trackingArea {
   [_trackingAreas removeObjectIdenticalTo:trackingArea];
   [self _trackingAreasChanged];
}

-(void)updateTrackingAreas {
   [self _trackingAreasChanged];
}

-(NSTrackingRectTag)addTrackingRect:(NSRect)rect owner:owner userData:(void *)userData assumeInside:(BOOL)assumeInside {
   NSTrackingAreaOptions options=NSTrackingMouseEnteredAndExited|NSTrackingActiveAlways;
   NSTrackingArea *area=nil;

   if(assumeInside==YES)
    options|=NSTrackingAssumeInside;

   area=[[NSTrackingArea alloc] _initWithRect:rect options:options owner:owner userData:userData retainUserData:NO isToolTip:NO isLegacy:NO];
   [_trackingAreas addObject:area];
   [area release];

   [self _trackingAreasChanged];

   /* Its tag is the area's address, as its events' trackingNumber is:
      positive, never 0. */
   return (NSTrackingRectTag)(intptr_t)area;
}

/* Only an area of this view's: another tag does nothing. */
-(void)removeTrackingRect:(NSTrackingRectTag)tag {
   for(NSTrackingArea *area in [[_trackingAreas copy] autorelease])
    if((NSTrackingRectTag)(intptr_t)area==tag){
     [self removeTrackingArea:area];
     return;
    }
}

static char inputContextKey;

/* A text input client's context, made on first use; nil for other views. */
-(NSTextInputContext *)inputContext {
   NSTextInputContext *context=objc_getAssociatedObject(self,&inputContextKey);

   if(context==nil && [self respondsToSelector:@selector(insertText:replacementRange:)]){
    context=[[[NSTextInputContext alloc] initWithClient:(id<NSTextInputClient>)self] autorelease];
    objc_setAssociatedObject(self,&inputContextKey,context,OBJC_ASSOCIATION_RETAIN);
   }
   return context;
}

-(void)registerForDraggedTypes:(NSArray *)types {
   types=[types copy];
   [_draggedTypes release];
   _draggedTypes=types;
}

-(void)unregisterDraggedTypes {
   [_draggedTypes release];
   _draggedTypes=nil;
}

-(NSArray *)registeredDraggedTypes {
   return _draggedTypes;
}

-(void)_deepResignFirstResponder {
   id responder=[_window firstResponder];

   /* A field this view is being edited in: the editing ends and the
      window takes the focus (as the reference, when an edited control
      leaves its window). */
   if([responder isKindOfClass:[NSText class]] && [(NSText *)responder isFieldEditor] && [(NSText *)responder delegate]==(id)self)
    [_window endEditingFor:_window];
   if([_window firstResponder]==self)
    [_window makeFirstResponder:nil];

   [[self subviews] makeObjectsPerformSelector:_cmd];
}

-(void)removeFromSuperview {
   [_superview setNeedsDisplayInRect:[self frame]];
   [self removeFromSuperviewWithoutNeedingDisplay];
}

-(void)_removeViewWithoutDisplay:(NSView *)view  {
   [_subviews removeObjectIdenticalTo:view];
}

-(void)removeFromSuperviewWithoutNeedingDisplay {
   NSView *removeFrom=_superview;
   NSWindow *window=[self window];

   if(removeFrom==nil)
    return;
   [removeFrom willRemoveSubview:self];
   NSLayoutViewWillLeaveSuperview(self,removeFrom);
   [self _deepResignFirstResponder];
   [self _setSuperview:nil];
   [self _setWindow:nil];

   [removeFrom _removeViewWithoutDisplay:self];
   [window _invalidateTrackingAreas];
}

-(void)viewWillMoveToSuperview:(NSView *)view {
   // Intentionally empty.
}

-(void)viewDidMoveToSuperview {
   // Intentionally empty.
}

-(void)viewWillMoveToWindow:(NSWindow *)window {
   // Intentionally empty.
}

-(void)viewDidMoveToWindow {
   // Default implementation does nothing
}

/* Told when its window's scale or color space changes; nothing by
   default. */
-(void)viewDidChangeBackingProperties {
}

-(void)_viewDidChangeBackingPropertiesTree {
   [self viewDidChangeBackingProperties];
   for(NSView *subview in [[_subviews copy] autorelease])
    [subview _viewDidChangeBackingPropertiesTree];
}

/* The documentation: NO, a click brings the window forward at once; a
   view that can be dragged from without that returns YES (and may then
   call NSApplication's preventWindowOrdering in its mouseDown:). */
-(BOOL)shouldDelayWindowOrderingForEvent:(NSEvent *)event {
   return NO;
}

-(void)resizeSubviewsWithOldSize:(NSSize)oldSize {
   int i,count=[_subviews count];

   for(i=0;i<count;i++)
    [[_subviews objectAtIndex:i] resizeWithOldSuperviewSize:oldSize];
}

-(void)resizeWithOldSuperviewSize:(NSSize)oldSize {
   NSRect superFrame=[_superview frame];
   NSRect frame=[self frame];
   BOOL   originChanged=NO,sizeChanged=NO;

   if(_autoresizingMask&NSViewMinXMargin){
    if(_autoresizingMask&NSViewWidthSizable){
     if(_autoresizingMask&NSViewMaxXMargin){
      frame.origin.x+=((superFrame.size.width-oldSize.width)/3);
      frame.size.width+=((superFrame.size.width-oldSize.width)/3);
     }
     else {
      frame.origin.x+=((superFrame.size.width-oldSize.width)/2);
      frame.size.width+=((superFrame.size.width-oldSize.width)/2);
     }
     originChanged=YES;
     sizeChanged=YES;
    }
    else if(_autoresizingMask&NSViewMaxXMargin){
     frame.origin.x+=((superFrame.size.width-oldSize.width)/2);
     originChanged=YES;
    }
    else{
     frame.origin.x+=superFrame.size.width-oldSize.width;
     originChanged=YES;
    }
   }
   else if(_autoresizingMask&NSViewWidthSizable){
    if(_autoresizingMask&NSViewMaxXMargin)
     frame.size.width+=((superFrame.size.width-oldSize.width)/2);
    else
     frame.size.width+=superFrame.size.width-oldSize.width;
    sizeChanged=YES;
   }
   else if(_autoresizingMask&NSViewMaxXMargin){
    // don't move or resize
   }


   if(_autoresizingMask& NSViewMinYMargin){
    if(_autoresizingMask& NSViewHeightSizable){
     if(_autoresizingMask& NSViewMaxYMargin){
      frame.origin.y+=((superFrame.size.height-oldSize.height)/3);
      frame.size.height+=((superFrame.size.height-oldSize.height)/3);
     }
     else {
      frame.origin.y+=((superFrame.size.height-oldSize.height)/2);
      frame.size.height+=((superFrame.size.height-oldSize.height)/2);
     }
     originChanged=YES;
     sizeChanged=YES;
    }
    else if(_autoresizingMask& NSViewMaxYMargin){
     frame.origin.y+=((superFrame.size.height-oldSize.height)/2);
     originChanged=YES;
    }
    else {
     frame.origin.y+=superFrame.size.height-oldSize.height;
     originChanged=YES;
    }
   }
   else if(_autoresizingMask&NSViewHeightSizable){
    if(_autoresizingMask& NSViewMaxYMargin)
     frame.size.height+=((superFrame.size.height-oldSize.height)/2);
    else
     frame.size.height+=superFrame.size.height-oldSize.height;
    sizeChanged=YES;
   }

   if(originChanged || sizeChanged)
    [self setFrame:frame];
}

-(BOOL)inLiveResize {
   return _inLiveResize;
}

-(BOOL)preservesContentDuringLiveResize {
   NSUnimplementedMethod();
   return NO;
}

-(NSRect)rectPreservedDuringLiveResize {
   NSUnimplementedMethod();
   return NSZeroRect;
}

-(void)viewWillStartLiveResize {
    _inLiveResize=YES;
   [_subviews makeObjectsPerformSelector:_cmd];
}

-(void)viewDidEndLiveResize {
   _inLiveResize=NO;
   [_subviews makeObjectsPerformSelector:_cmd];
}

-(BOOL)enterFullScreenMode:(NSScreen *)screen withOptions:(NSDictionary *)options {
   NSUnimplementedMethod();
   return NO;
}

-(BOOL)isInFullScreenMode {
// dont issue warning
   return NO;
}

-(void)exitFullScreenModeWithOptions:(NSDictionary *)options {
   NSUnimplementedMethod();
}

-(NSClipView *)_enclosingClipView {
   id result=[self superview];

   for(;result!=nil;result=[result superview])
    if([result isKindOfClass:[NSClipView class]])
     return result;

   return nil;
}

-(void)scrollPoint:(NSPoint)point {
   NSClipView *clipView=[self _enclosingClipView];

   if(clipView!=nil){
    NSPoint origin=[self convertPoint:point toView:clipView];

    [clipView scrollToPoint:origin];
   }
}

-(BOOL)scrollRectToVisible:(NSRect)rect {
    NSClipView *clipView = [self _enclosingClipView];
    NSView *documentView = [clipView documentView];
    // Current the document view visible rect in document view space
    NSRect vRect = [clipView documentVisibleRect];
    // Convert what we want in the document view space
    rect = [documentView convertRect:rect fromView:self];

    // Do the minimal amount of scrolling to show the rect

    // Missing amount on the four directions
    float missingLeft = NSMinX(vRect) - NSMinX(rect);
    float missingRight = NSMaxX(rect) - NSMaxX(vRect);

    float missingTop = NSMinY(vRect) - NSMinY(rect);
    float missingBottom = NSMaxY(rect) - NSMaxY(vRect);

    float dx = 0.;
    float dy = 0.;

    if (missingLeft * missingRight < 0) {
        // We need to scroll in one direction - no need to scroll if we're missing bits both ways or
        // if everything is visible

        // Let's do the minimal amount of scrolling
        if (fabs(missingLeft) < fabs(missingRight)) {
            dx = -missingLeft;
        } else {
            dx = missingRight;
        }
    }

    if (missingTop * missingBottom < 0) {
        // We need to scroll in one direction - no need to scroll if we're missing bits both ways or
        // if everything is visible

        // Let's do the minimal amount of scrolling
        if (fabs(missingTop) < fabs(missingBottom)) {
            dy = -missingTop;
        } else {
            dy = missingBottom;
        }
    }
    if (dx != 0 || dy != 0) {
        NSPoint pt = vRect.origin;
        pt.x += dx;
        pt.y += dy;
        pt = [documentView convertPoint:pt toView:clipView];
        [clipView scrollToPoint:pt];
        return YES;
    }
    return NO;
}

-(void)scrollClipView:(NSClipView *)clipView toPoint:(NSPoint)newOrigin {
   NSUnimplementedMethod();
}

-(BOOL)mouse:(NSPoint)point inRect:(NSRect)rect {
   return NSMouseInRect(point, rect, [self isFlipped]);
}

/* Minkar: NSView does nothing here, as the documentation of
   reflectScrolledClipView: says: a clip view tells its superview that it
   scrolled, and only a view that shows the position (NSScrollView, which
   updates its scrollers) has anything to do. */
-(void)reflectScrolledClipView:(NSClipView *)view {
}

-(void)allocateGState {
   // unimplemented
}

-(void)releaseGState {
   // unimplemented
}

-(void)setUpGState {
   // do nothing
}

-(void)renewGState {
   // do nothing
}

-(BOOL)wantsLayer {
   return _wantsLayer;
}

-(CALayer *)layer {
   return _layer;
}

-(CALayer *)makeBackingLayer {
   return [NSViewBackingLayer layer];
}

-(void)_removeLayerFromSuperlayer {
   [_layer removeFromSuperlayer];
   [_layerContext invalidate];
   [_layerContext release];
   _layerContext=nil;
}

-(void)_createLayerContextIfNeeded {
   if([_superview layer]==nil){
    _layerContext=[[CALayerContext alloc] initWithFrame:[self frame]];
    [_layerContext setLayer:_layer];
   }
}

-(void)_addLayerToSuperlayer {
   [[_superview layer] addSublayer:_layer];
   [self _createLayerContextIfNeeded];
}

/*
  When turning off layering, we only turn off layers below us which did not want a layer
  Layers which did want a layer are not touched, nor are their children.
 */
-(void)_removeLayerBackedViewsFromTree {
   if(_wantsLayer)
    [self _createLayerContextIfNeeded];
   else {
    [self _removeLayerFromSuperlayer];

// A backing layer is removed regardless of whether it was set implicitly or explicitly
// The distinction appears to be based on the layers class, not how it was set (host vs. backing)
    if([_layer isKindOfClass:[NSViewBackingLayer class]]){
     [_layer release];
     _layer=nil;
    }

    [_subviews makeObjectsPerformSelector:_cmd];
   }
}

-(void)_createLayersInTreeIfNeeded {
   if(!NSViewLayersEnabled)
    return;

   if(_layer==nil){
    _layer=[[self makeBackingLayer] retain];
    configureLayerGeometry(self);
   }

   [self _addLayerToSuperlayer];

   [_subviews makeObjectsPerformSelector:_cmd];
}

-(void)setWantsLayer:(BOOL)value {
   /* Without layer-backed views, only a layer that shows its own surfaces. */
   if(!NSViewLayersEnabled){
    if(value && _layer==nil){
     CALayer *layer=[self makeBackingLayer];
     if(isSurfaceLayer(layer))
      [self setLayer:layer];
     /* Minkar: a view that fills its layer itself (wantsUpdateLayer), or
        one that draws nothing of its own (no drawRect:, as a view that
        holds a player's or other layers), gets a layer tree it hosts,
        flipped as the view is. */
     else if([self wantsUpdateLayer] || !drawsItself(self)){
      if([layer isKindOfClass:[NSViewBackingLayer class]])
       layer=[CALayer layer];
      [layer setGeometryFlipped:[self isFlipped]];
      [layer setBounds:NSRectToCGRect(_bounds)];
      [self setLayer:layer];
      /* What setLayer: kept (an app may wrap the layer). */
      objc_setAssociatedObject(self,&backingLayerKey,_layer,OBJC_ASSOCIATION_ASSIGN);
     }
    }
    _wantsLayer=value;
    return;
   }
   if(!value){
    if(_wantsLayer){
     _wantsLayer=NO;
     [self _removeLayerBackedViewsFromTree];
    }
   }
   else {
    if(!_wantsLayer){
     _wantsLayer=YES;
     [self _createLayersInTreeIfNeeded];
    }
   }
}

-(void)setLayer:(CALayer *)value {
   if(!NSViewLayersEnabled){
    /* Without layer-backed views, only a layer that shows its own
       surfaces: kept, told its view's geometry, not composited. */
    /* Minkar: any other layer is a tree the view hosts and draws
       itself, in place of drawRect: (as a layer-hosting view). */
    if(value!=_layer && value!=nil && !isSurfaceLayer(value)){
     if(isSurfaceLayer(_layer)){
      [(CAMetalLayer *)_layer _minkarSetWindow:0 rect:CGRectZero];
      if([_layer delegate]==self)
       [_layer setDelegate:nil];
     }
     [_layer _minkarSetHostView:nil];
     [value retain];
     [_layer release];
     _layer=value;
     [_layer _minkarSetHostView:self];
     [self setNeedsDisplay:YES];
     return;
    }
    if(value!=_layer && (value==nil || isSurfaceLayer(value))){
     if(!isSurfaceLayer(_layer))
      [_layer _minkarSetHostView:nil];
     if(isSurfaceLayer(_layer)){
      [(CAMetalLayer *)_layer _minkarSetWindow:0 rect:CGRectZero];
      if([_layer delegate]==self)
       [_layer setDelegate:nil];
     }
     [value retain];
     [_layer release];
     _layer=value;
     if(_layer!=nil){
      [_layer setDelegate:self];
      invalidateTransform(self);
      buildTransformsIfNeeded(self);
     }
    }
    return;
   }

   if(value!=_layer){
    [_subviews makeObjectsPerformSelector:@selector(_removeLayerFromSuperlayer)];

    value=[value retain];

    if(_layer==nil){
     if(value!=nil){
      _layer=value;
      [self _addLayerToSuperlayer];
     }
    }
    else if(value==nil){
     [self _removeLayerFromSuperlayer];
     [_layer release];
     _layer=nil;
    }
    else {
     [[_superview layer] replaceSublayer:_layer with:value];
     [_layer release];
      _layer=value;
    }

    [_subviews makeObjectsPerformSelector:@selector(_addLayerToSuperlayer)];
   }
}

-(NSViewLayerContentsPlacement)layerContentsPlacement {
   return _layerContentsPlacement;
}

-(void)setLayerContentsPlacement:(NSViewLayerContentsPlacement)value {
   _layerContentsPlacement=value;
}

-(NSViewLayerContentsRedrawPolicy)layerContentsRedrawPolicy {
   return _layerContentsRedrawPolicy;
}

-(void)setLayerContentsRedrawPolicy:(NSViewLayerContentsRedrawPolicy)value {
   _layerContentsRedrawPolicy=value;
}


-(NSArray *)backgroundFilters {
   NSUnimplementedMethod();
   return nil;
}

-(void)setBackgroundFilters:(NSArray *)filters {
// FIXME: implement but dont warn
//   NSUnimplementedMethod();
}

-(NSArray *)contentFilters {
   return _contentFilters;
}

-(void)setContentFilters:(NSArray *)filters {
   filters=[filters copy];
   [_contentFilters release];
   _contentFilters=filters;
}

-(CIFilter *)compositingFilter {
   return _compositingFilter;
}

-(void)setCompositingFilter:(CIFilter *)filter {
   filter=[filter copy];
   [_compositingFilter release];
   _compositingFilter=filter;
}

-(NSShadow *)shadow {
   return _shadow;
}

-(void)setShadow:(NSShadow *)shadow {
   shadow=[shadow copy];
   [_shadow release];
   _shadow=shadow;
}

-(BOOL)needsDisplay {
   return _needsDisplay;
}

/*
   If _needsDisplay is YES and there are no _invalidRects, invalid rect is bounds
   If _needsDisplay is YES and there are _invalidRects, invalid rect is union
   You can't just keep a running invalid rect because setting YES then changing the
   bounds should redraw the new bounds, but changing the bounds should not alter the
   invalidated rects.
 */

 static NSRect unionOfInvalidRects(NSView *self){
   NSRect result;

   if(self->_invalidRectCount==0)
    result=[self visibleRect];
   else {
    int i;

    result=self->_invalidRects[0];

    for(i=1;i<self->_invalidRectCount;i++)
     result=NSUnionRect(result,self->_invalidRects[i]);
   }

   return result;
}

static void removeRectFromInvalidInVisibleRect(NSView *self,NSRect rect,NSRect visibleRect) {
   int count=self->_invalidRectCount;

   while(--count>=0){
    self->_invalidRects[count]=NSIntersectionRect(self->_invalidRects[count],visibleRect);

    if(NSContainsRect(rect,self->_invalidRects[count])){
     int i;

     self->_invalidRectCount--;
     for(i=count;i<self->_invalidRectCount;i++)
      self->_invalidRects[i]=self->_invalidRects[i+1];
    }
   }
    if(self->_invalidRectCount==0){
        if(self->_invalidRects!=NULL) {
            NSZoneFree(NULL,self->_invalidRects);
            self->_invalidRects=NULL;
            // We killed the last invalidRect - we're clean now
            self->_needsDisplay=NO;
        } else if (NSContainsRect(rect, visibleRect)) {
            // We had no invalidRect, which means the full visibleRect was dirty
            // We're now clean
            self->_needsDisplay=NO;
        }
    }
}

static void clearRectsBeingRedrawn(NSView *self){
    if (self->_rectsBeingRedrawn) {
        NSZoneFree(NULL, self->_rectsBeingRedrawn);
        self->_rectsBeingRedrawn = NULL;
        self->_rectsBeingRedrawnCount = 0;
    }
}

static void clearInvalidRects(NSView *self){
   if(self->_invalidRects!=NULL)
    NSZoneFree(NULL,self->_invalidRects);
   self->_invalidRects=NULL;
   self->_invalidRectCount=0;
    clearRectsBeingRedrawn(self);

}

static void clearNeedsDisplay(NSView *self){
    if ([NSGraphicsContext inQuartzDebugMode]) {
        return;
    }
   clearInvalidRects(self);
   self->_needsDisplay=NO;
}

-(void)setNeedsDisplay:(BOOL)flag {
   _needsDisplay=flag;

// We removed them for YES to indicate entire view, and NO for obvious reasons
   clearInvalidRects(self);

   if(_needsDisplay){
    markBackingLayer(self);
    [[self window] setViewsNeedDisplay:YES];
   }
}

-(void)setNeedsDisplayInRect:(NSRect)rect {
// We only add rects if its not the entire view
   if(!_needsDisplay || _invalidRects!=NULL){
       NSRect visibleRect = [self visibleRect];
       rect = NSIntersectionRect(visibleRect, rect);
       if (NSContainsRect(rect, visibleRect)) {
           clearInvalidRects(self); // Everything is dirty
       } else {
           // All of our clipping done by the context is rounded - so we need to do the same
           // here else we might get some artifact on clipping borders
           rect = [self convertRect:rect toView:nil];
           rect = NSIntegralRect(rect);
           rect = [self convertRect:rect fromView:nil];
           _invalidRectCount++;
           _invalidRects=NSZoneRealloc(NULL,_invalidRects,sizeof(NSRect)*_invalidRectCount);
           _invalidRects[_invalidRectCount-1]=rect;
       }
       clearRectsBeingRedrawn(self);

       // We also needs to be sure all of our superviews will properly redraw this area,
       // even if they are smart about what to redraw (using needsDisplayInRect:)
       NSView *opaqueAncestor = [self opaqueAncestor];
       if (opaqueAncestor != self) {
            NSRect dirtyRect = [self convertRect:rect toView:opaqueAncestor];
            [opaqueAncestor setNeedsDisplayInRect:dirtyRect];
       }
   }

   _needsDisplay=YES;
   markBackingLayer(self);
   [[self window] setViewsNeedDisplay:YES];
}

-(void)setKeyboardFocusRingNeedsDisplayInRect:(NSRect)rect {
   NSUnimplementedMethod();
}

-(void)translateRectsNeedingDisplayInRect:(NSRect)rect by:(NSSize)delta {
   NSUnimplementedMethod();
}

-(BOOL)canDraw {
   return _window!=nil && ![self isHiddenOrHasHiddenAncestor];
}

-(BOOL)canDrawConcurrently {
   NSUnimplementedMethod();
   return NO;
}

-(void)viewWillDraw {
    [_subviews makeObjectsPerformSelector:_cmd];
}

-(void)setCanDrawConcurrently:(BOOL)canDraw {
   NSUnimplementedMethod();
}

static NSGraphicsContext *graphicsContextForView(NSView *view){
   /* Minkar: a layer tree the view hosts is drawn into the window; only
      layer-backed views (and surface layers) draw into a bitmap. */
   if(view->_layer!=nil && (NSViewLayersEnabled || isSurfaceLayer(view->_layer))){
    NSRect             frame=[view frame];
    size_t             width=frame.size.width;
    size_t             height=frame.size.height;
    CGColorSpaceRef    colorSpace=CGColorSpaceCreateDeviceRGB();
    CGContextRef       context=CGBitmapContextCreate(NULL,width,height,8,0,colorSpace,kCGImageAlphaPremultipliedFirst|kCGBitmapByteOrder32Host);
    NSGraphicsContext *result=[NSGraphicsContext graphicsContextWithGraphicsPort:context flipped:NO];

    CGColorSpaceRelease(colorSpace);
    CGContextRelease(context);

    return result;
   }

   return [[view window] graphicsContext];
}

-(void)_lockFocusInContext:(NSGraphicsContext *)context {
    CGContextRef graphicsPort=[context graphicsPort];

    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:context];

    [[context focusStack] addObject:self];

    CGContextSaveGState(graphicsPort);
    CGContextResetClip(graphicsPort);

    /* Minkar: in the view's own bitmap only when it has one (see
       graphicsContextForView); a layer tree the view hosts is drawn into
       the window, where the view is (it was drawn at the window's corner). */
    if(_layer!=nil && (NSViewLayersEnabled || isSurfaceLayer(_layer)))
     CGContextSetCTM(graphicsPort,[self transformToLayer]);
    else
     CGContextSetCTM(graphicsPort,[self transformToWindow]);

    CGContextClipToRect(graphicsPort,[self visibleRect]);

    [self setUpGState];
}

/* Drawing outside -display (an app's own lockFocus): what the view shows
   may change, so the window sends it at its next flush. */
-(void)lockFocus {
   [_window _addDamageRect:[self convertRect:[self visibleRect] toView:nil]];
   [self _lockFocusInContext:graphicsContextForView(self)];
}

-(BOOL)lockFocusIfCanDraw {
   if([self canDraw]){
    [self lockFocus];
    return YES;
   }
   return NO;
}

-(BOOL)lockFocusIfCanDrawInContext:(NSGraphicsContext *)context {
   if(context!=nil){
    [self _lockFocusInContext:context];
    return YES;
   }
   return NO;
}


-(void)unlockFocus {
   NSGraphicsContext *graphicsContext=[NSGraphicsContext currentContext];
   CGContextRef       context=[graphicsContext graphicsPort];

   /* Only a view that drew into a bitmap of its own (layer-backed, or a
      surface layer: graphicsContextForView) gives it to its layer. A layer
      tree the view hosts was drawn into the window: the whole window's
      bitmap became the app's root layer's contents, a copy every frame
      that the next frame drew again. */
   if(_layer!=nil && (NSViewLayersEnabled || isSurfaceLayer(_layer))){
    CGImageRef image=CGBitmapContextCreateImage(context);

    [_layer setContents:image];
    CGImageRelease(image);
   }

   CGContextRestoreGState(context);

   [[graphicsContext focusStack] removeLastObject];
   [NSGraphicsContext restoreGraphicsState];
}

-(BOOL)needsToDrawRect:(NSRect)rect {
    BOOL needsToDrawRect = NO;

    if (NSIntersectsRect(rect, _visibleRect)) {
        const NSRect *rects;
        NSUInteger count;
        [self getRectsBeingDrawn:&rects count:&count];
        if (count) {
            for(int i=0; i<count && needsToDrawRect == NO;i++) {
                needsToDrawRect = NSIntersectsRect(rect, rects[i]);
            }
        }
    }
    return needsToDrawRect;
}

/* The view whose drawRect: runs, and the rect it was given: the rects
   being drawn lie within it, and there is at least that one while it
   draws (iTerm2 builds its rows from these rects and has nothing to draw
   with none). */
static NSView *drawingView;
static NSRect  drawingRect;

/* On the reference every view of an app built with the 10.14 SDK or later
   is layer-backed: what a view draws is its own layer's, so clearing a
   rect clears that view's drawing and nothing of the views behind it.
   Here the views of a window draw into one surface, and clearing it would
   cut a hole through them all (iTerm2's text view clears itself over the
   views with the terminal's background and text). A view that clears is
   drawn in a transparency layer of its own from then on: only the views
   that clear pay for one. The window's content view has nothing behind it
   but the window's background, and keeps clearing the window. */
static char clearsOwnDrawingKey;

static BOOL drawsInOwnLayer(NSView *view) {
   return objc_getAssociatedObject(view,&clearsOwnDrawingKey)!=nil;
}

BOOL _NSViewKeepsWhatIsBehind(CGContextRef context) {
   NSView *view;

   /* Views draw in the main thread; what another thread fills is an image
      of its own. */
   if(![NSThread isMainThread])
    return NO;
   view=drawingView;
   if(view==nil || drawsInOwnLayer(view) || _NSLayoutProfileCurrent()<NSLayoutProfile20)
    return NO;
   if([view superview]==nil || view==[[view window] contentView])
    return NO;
   if(context!=[graphicsContextForView(view) graphicsPort])
    return NO;
   objc_setAssociatedObject(view,&clearsOwnDrawingKey,@YES,OBJC_ASSOCIATION_RETAIN);
   /* This time it has not cleared: again, in its layer, if it had drawn
      something before. */
   [view performSelector:@selector(_minkarRedraw) withObject:nil afterDelay:0];
   return YES;
}

-(void)_minkarRedraw {
   [self setNeedsDisplay:YES];
}

static void clipRectsBeingDrawn(NSView *self,const NSRect **rects,NSInteger *count);

-(void)getRectsBeingDrawn:(const NSRect **)rects count:(NSInteger *)count {
    [self _getRectsBeingDrawn:rects count:count];
    if (self == drawingView)
        clipRectsBeingDrawn(self, rects, count);
}

-(void)_getRectsBeingDrawn:(const NSRect **)rects count:(NSInteger *)count {
    *rects = NULL;
    *count = 0;
    // This method returns all the rects being drawn concerning the view
    // That's all of the dirty rects from the view, but also all the ones
    // from the superview that might have caused the redraw.
    // Since invalidating a rect also invalidates the first opaque superview,
    // only the opaque views need to be checked
    *rects = _rectsBeingRedrawn;
    *count = _rectsBeingRedrawnCount;

    if  (_rectsBeingRedrawn == NULL) {
        NSView *opaqueAncestor = [self opaqueAncestor];
        if (opaqueAncestor != self) {
            // Ask our opaque ancestor what to draw
            const NSRect *ancestorRects;
            [opaqueAncestor getRectsBeingDrawn:&ancestorRects count:&_rectsBeingRedrawnCount];
            if (_rectsBeingRedrawnCount) {
                _rectsBeingRedrawn = NSZoneCalloc(NULL, _rectsBeingRedrawnCount, sizeof(NSRect));
                int rectsCount = 0;
                for (int i = 0; i < _rectsBeingRedrawnCount; ++i) {
                    NSRect r = [opaqueAncestor convertRect:ancestorRects[i] toView:self];
                    // No need for the rects that are outside of the visibleRect
                    if (NSIntersectsRect(r, _visibleRect)) {
                        _rectsBeingRedrawn[rectsCount++] = r;
                    }
                }
                *rects = _rectsBeingRedrawn;
                *count = rectsCount;
            }
        } else {
            // We're opaque - concatenate our invalid rect with the one from the previous opaque view
            NSView *view = [self superview];
            if (view) {
                NSView *opaqueAncestor = [view opaqueAncestor];
                const NSRect *ancestorRects;
                NSUInteger ancestorRectsCount;
                [opaqueAncestor getRectsBeingDrawn:&ancestorRects count:&ancestorRectsCount];
                if (ancestorRectsCount || _invalidRectCount) {
                    _rectsBeingRedrawn = NSZoneCalloc(NULL, _invalidRectCount + ancestorRectsCount, sizeof(NSRect));
                    int rectsCount = 0;
                    for (int i = 0; i < ancestorRectsCount; ++i) {
                        NSRect r = [opaqueAncestor convertRect:ancestorRects[i] toView:self];
                        // No need for the rects that are outside of the visibleRect
                        if (NSIntersectsRect(r, _visibleRect)) {
                            _rectsBeingRedrawn[rectsCount++] = r;
                        }
                    }
                    for (int i = 0; i < _invalidRectCount; ++i) {
                        _rectsBeingRedrawn[rectsCount++] = _invalidRects[i];
                    }
                    _rectsBeingRedrawnCount = rectsCount;
                    *rects = _rectsBeingRedrawn;
                    *count = _rectsBeingRedrawnCount;
                }
            }
        }
    }
    // We had no info and no opaque ancestor gave us any useful rect - just use our invalid rects
    if (*rects == NULL) {
        if (_invalidRects == NULL) {
            if (_needsDisplay) {
                *rects = &_visibleRect;
                *count = 1;
            }
        } else {
            *rects = _invalidRects;
            *count = _invalidRectCount;
        }
    }
}

static void clipRectsBeingDrawn(NSView *self,const NSRect **rects,NSInteger *count){
    NSInteger i,kept=0,n=(*rects!=NULL)?*count:0;
    NSRect   *clipped;

    if(NSIsEmptyRect(drawingRect))
        return;
    clipped=NSZoneCalloc(NULL,n>0?n:1,sizeof(NSRect));
    for(i=0;i<n;i++){
        NSRect r=NSIntersectionRect((*rects)[i],drawingRect);

        if(!NSIsEmptyRect(r))
            clipped[kept++]=r;
    }
    if(kept==0)
        clipped[kept++]=drawingRect;
    clearRectsBeingRedrawn(self);
    self->_rectsBeingRedrawn=clipped;
    self->_rectsBeingRedrawnCount=kept;
    *rects=clipped;
    *count=kept;
}

-(void)getRectsExposedDuringLiveResize:(NSRect)rects count:(NSInteger *)count {
   NSUnimplementedMethod();
}

-(BOOL)shouldDrawColor {
   NSUnimplementedMethod();
   return YES;
}

-(NSView *)opaqueAncestor {
   if([self isOpaque])
    return self;

   return [[self superview] opaqueAncestor];
}

-(void)display {
   [self displayRect:[self visibleRect]];
}

- (NSEnumerator*)_subviewsInDisplayOrderEnumerator
{
    // Subviews are ordered back to front -
    return [_subviews objectEnumerator];
}

-(void)_displayIfNeededWithoutViewWillDraw {
   if([self needsDisplay]){
    [self displayRect:unionOfInvalidRects(self)];
    clearNeedsDisplay(self);
   }

    NSEnumerator* viewEnumerator = [self _subviewsInDisplayOrderEnumerator];

    NSView* subView = nil;
    while ((subView = [viewEnumerator nextObject])) {
        [subView _displayIfNeededWithoutViewWillDraw];
    }
}

-(void)displayIfNeeded {
   [self viewWillDraw];
   [self _displayIfNeededWithoutViewWillDraw];
}

-(void)displayIfNeededInRect:(NSRect)rect {

   rect=NSIntersectionRect(unionOfInvalidRects(self), rect);

   if([self needsDisplay])
    [self displayRect:rect];

    NSEnumerator* viewEnumerator = [self _subviewsInDisplayOrderEnumerator];

    NSView* child = nil;
    while ((child = [viewEnumerator nextObject])) {
        NSRect converted=NSIntersectionRect([self convertRect:rect toView:child],[child bounds]);
        if(!NSIsEmptyRect(converted)) {
         [child displayIfNeededInRect:converted];
        }
    }
}

-(void)displayIfNeededInRectIgnoringOpacity:(NSRect)rect {

   rect=NSIntersectionRect(unionOfInvalidRects(self), rect);

   if([self needsDisplay])
    [self displayRectIgnoringOpacity:rect];

    NSEnumerator* viewEnumerator = [self _subviewsInDisplayOrderEnumerator];

    NSView* child = nil;
    while ((child = [viewEnumerator nextObject])) {
        NSRect  converted=NSIntersectionRect([self convertRect:rect toView:child],[child bounds]);

        if(!NSIsEmptyRect(converted)) {
            [child displayIfNeededInRectIgnoringOpacity:converted];
        }
   }
}

-(void)displayIfNeededIgnoringOpacity {

   if([self needsDisplay])
    [self displayRectIgnoringOpacity:unionOfInvalidRects(self)];

    NSEnumerator* viewEnumerator = [self _subviewsInDisplayOrderEnumerator];

    NSView* child = nil;
    while ((child = [viewEnumerator nextObject])) {
        [child displayIfNeededIgnoringOpacity];
    }
}

-(void)displayRect:(NSRect)rect {
   NSView *opaque=[self opaqueAncestor];

   if(opaque!=self)
    rect=[self convertRect:rect toView:opaque];
   [opaque displayRectIgnoringOpacity:rect];
}

-(void)displayRectIgnoringOpacity:(NSRect)rect {
   NSRect visibleRect=[self visibleRect];

   rect=NSIntersectionRect(rect,visibleRect);

   /* Minkar: nothing outside the window is drawn. A view thousands of
      points tall (a document view with many rows) that no clip view
      bounds would otherwise clip, and Onyx2D rasterize, all of itself. */
   if(_window!=nil){
    NSRect frame=[_window frame];

    rect=NSIntersectionRect(rect,[self convertRect:NSMakeRect(0,0,NSWidth(frame),NSHeight(frame)) fromView:nil]);
   }

   /* Minkar: a rect that is not finite (a frame with NaN or infinity in
      it) cannot be drawn, and its clip would make Onyx2D's rasterizer
      grow without end: the view is left undrawn, and said once. */
   if(!isfinite(rect.origin.x) || !isfinite(rect.origin.y) ||
      !isfinite(rect.size.width) || !isfinite(rect.size.height)){
    static BOOL said=NO;

    if(!said){
     said=YES;
     NSLog(@"%@ not drawn: its visible rect %@ is not finite (frame %@)",
       [self class],NSStringFromRect(visibleRect),NSStringFromRect([self frame]));
    }
    return;
   }

   if(NSIsEmptyRect(rect))
    return;

   if ([self canDraw]) {
      // This view must be locked/unlocked prior to drawing subviews otherwise gState changes may affect subviews.
      // The rect drawn is what the window sends to the server.
      [_window _addDamageRect:[self convertRect:rect toView:nil]];
      [self _lockFocusInContext:graphicsContextForView(self)];

      NSGraphicsContext *context=[NSGraphicsContext currentContext];
      CGContextRef       graphicsPort=[context graphicsPort];

       CGContextClipToRect(graphicsPort,rect);

       CGFloat alpha=effectiveAlpha(self);

       if(alpha<=0){
        [self unlockFocus];
        goto drawn;
       }
       if(alpha<1)
        CGContextSetAlpha(graphicsPort,alpha);

       const NSRect *rects;
       NSUInteger rectsCount;
       [self getRectsBeingDrawn:&rects count:&rectsCount];
       // If there is only one rect, it's the visible rect - it's already clipped
       /* Minkar: rects that cover most of what they span are drawn as their
        * union: a clip of several rectangles costs Onyx2D a coverage mask
        * of the whole surface, more than drawing the little in between. */
       if (rectsCount > 1) {
           CGFloat area = 0;
           NSRect  span = rects[0];

           for (NSUInteger i = 0; i < rectsCount; i++) {
               area += NSWidth(rects[i]) * NSHeight(rects[i]);
               span = NSUnionRect(span, rects[i]);
           }
           if (area < 0.75 * NSWidth(span) * NSHeight(span))
               CGContextClipToRects(graphicsPort, rects, rectsCount);
       }

      // [_window dirtyRect:[self convertRect:rect toView:nil]];
       if ([NSGraphicsContext inQuartzDebugMode]) {
           [[NSColor yellowColor] set];
           NSRectFill(rect);
       }
      /* A layer whose delegate is the view, which draws itself (Tk made
         its layer, then asked for one): the view's drawing is the layer's,
         as a layer-backed view's (drawLayer:inContext: on the reference),
         with the view in focus. */
      else if(!NSViewLayersEnabled && _layer!=nil && !isSurfaceLayer(_layer) &&
              !([_layer delegate]==(id)self && drawsItself(self)))
           drawHostedLayerTree(self,graphicsPort);
      else {
           /* An OpenGL surface shows here from under the window. */
           if(objc_getAssociatedObject(self,&clearsForSurfaceKey)!=nil)
            CGContextClearRect(graphicsPort,NSRectToCGRect(rect));
           {
            NSView *outerView=drawingView;
            NSRect  outerRect=drawingRect;
            BOOL    ownLayer=drawsInOwnLayer(self);

            drawingView=self;
            drawingRect=NSIntersectionRect(rect,visibleRect);
            if(ownLayer)
             CGContextBeginTransparencyLayer(graphicsPort,NULL);
            [self drawRect:rect];
            if(ownLayer)
             CGContextEndTransparencyLayer(graphicsPort);
            drawingView=outerView;
            drawingRect=outerRect;
           }
           drawFocusRingFromMask(self);
      }

      [self unlockFocus];

       NSEnumerator *viewEnumerator = [self _subviewsInDisplayOrderEnumerator];

       NSView *child = nil;
       while ((child = [viewEnumerator nextObject])) {
           NSRect check=[self convertRect:rect toView:child];

           check=NSIntersectionRect(check,[child bounds]);

           if(!NSIsEmptyRect(check))
               [child displayRectIgnoringOpacity:check];
       }
   }
drawn:

   [_layerContext render];

    // Don't do anything to interfere with what will be drawn in non-debug mode
    if ([NSGraphicsContext inQuartzDebugMode] == NO) {
        removeRectFromInvalidInVisibleRect(self,rect,visibleRect);

        // Rects being drawn are only valid while we redraw
        clearRectsBeingRedrawn(self);
    }

   // We do the flushWindow here. If any of the display* methods are being used, you want it to update on screen immediately.
   // If the view hierarchy is being displayed as needed at the end of an event, flushing will be disabled and this will just
   // mark the window as needing flushing which will happen when all the views have finished being displayed
   [[self window] flushWindow];
}

/* The view and its subviews drawn into another context, in that context's
   current coordinates: the view's bounds origin at the context's origin,
   turned over when the view and the context differ in being flipped
   (LibreOffice draws its toolbars' backgrounds with an NSBox this way). */
-(void)displayRectIgnoringOpacity:(NSRect)rect inContext:(NSGraphicsContext *)context {
   CGContextRef       port=[context graphicsPort];
   NSRect             bounds=[self bounds];
   CGAffineTransform  toContext=CGAffineTransformMakeTranslation(-NSMinX(bounds),-NSMinY(bounds));
   CGAffineTransform  windowToContext;

   if(context==nil || port==NULL)
    return;
   if([self isFlipped]!=[context isFlipped])
    toContext=CGAffineTransformConcat(toContext,CGAffineTransformMake(1,0,0,-1,0,NSHeight(bounds)));
   windowToContext=CGAffineTransformConcat(CGAffineTransformInvert([self transformToWindow]),toContext);
   windowToContext=CGAffineTransformConcat(windowToContext,CGContextGetCTM(port));
   [NSGraphicsContext saveGraphicsState];
   [NSGraphicsContext setCurrentContext:context];
   CGContextSaveGState(port);
   cacheDisplayOfView(self,CGRectApplyAffineTransform(NSIntersectionRect(rect,bounds),[self transformToWindow]),windowToContext,context);
   CGContextRestoreGState(port);
   [NSGraphicsContext restoreGraphicsState];
}

-(void)drawRect:(NSRect)rect {
   // do nothing
}

-(BOOL)autoscroll:(NSEvent *)event {
   return [[self superview] autoscroll:event];
}

-(void)scrollRect:(NSRect)rect by:(NSSize)delta {
   NSPoint point=rect.origin;

   point.x+=delta.width;
   point.y+=delta.height;

   if([self lockFocusIfCanDraw]){
    NSCopyBits([self gState],rect,point);
    [self unlockFocus];
   }
}

/* As documented: an opaque view handles its clicks; a transparent one lets
   them through to what is behind it, so a window movable by its background
   moves from there. */
-(BOOL)mouseDownCanMoveWindow {
   return ![self isOpaque];
}

-(void)print:sender {
   [[NSPrintOperation printOperationWithView:self] runOperation];
}

-(void)beginDocument {
}

-(void)endDocument {
}

-(void)beginPageInRect:(NSRect)rect atPlacement:(NSPoint)placement {
   CGContextRef      graphicsPort=NSCurrentGraphicsPort();
   NSPrintOperation *operation=[NSPrintOperation currentOperation];
   NSPrintInfo      *printInfo=[operation printInfo];
   CGAffineTransform transform=CGAffineTransformIdentity;
   /* Minkar: a copying operation (a PDF or EPS of a rect) has the rect's
      size; printing has the paper's, the page's content inside the
      margins (as on the reference: the left and top margins from the
      paper's left and top edges). */
   BOOL              copying=operation==nil || [operation isCopyingOperation];
   NSSize            paper=[printInfo paperSize];
   CGRect            mediaBox=copying ? NSMakeRect(0,0,rect.size.width,rect.size.height)
                                      : NSMakeRect(0,0,paper.width,paper.height);
   CGFloat           left=copying ? 0 : [printInfo leftMargin];
   CGFloat           top=copying ? 0 : [printInfo topMargin];
   CGFloat           height=copying ? rect.size.height : paper.height;

   [NSCurrentFocusStack() addObject:self];

    CGContextBeginPage(graphicsPort,&mediaBox);
    CGContextSaveGState(graphicsPort);

   transform=CGAffineTransformIdentity;
   if([self isFlipped]){
       transform=CGAffineTransformMake(1,0,0,-1,left,height-top);
   } else {
       transform=CGAffineTransformMake(1,0,0,1,left,height-top-rect.size.height);
   }

   transform=CGAffineTransformTranslate(transform,-rect.origin.x,-rect.origin.y);

   CGContextConcatCTM(graphicsPort,transform);

   [self setUpGState];
}

-(void)endPage {
   CGContextRef graphicsPort=NSCurrentGraphicsPort();

   CGContextRestoreGState(graphicsPort);
   CGContextEndPage(graphicsPort);
   [NSCurrentFocusStack() removeLastObject];
}

-(NSAttributedString *)pageHeader {
   NSUnimplementedMethod();
   return nil;
}

-(NSAttributedString *)pageFooter {
   NSUnimplementedMethod();
   return nil;
}

-(NSString *)printJobTitle {
   NSUnimplementedMethod();
   return nil;
}

-(void)drawSheetBorderWithSize:(NSSize)size {
   NSUnimplementedMethod();
}

-(void)drawPageBorderWithSize:(NSSize)size {
   NSUnimplementedMethod();
}


-(CGFloat)widthAdjustLimit {
   return 0.5;
}

-(CGFloat)heightAdjustLimit {
   return 0.5;
}

-(void)adjustPageWidthNew:(CGFloat *)adjusted left:(CGFloat)left right:(CGFloat)right limit:(CGFloat)limit {
// FIX, give subviews a chance
}

-(void)adjustPageHeightNew:(CGFloat *)adjust top:(CGFloat)top bottom:(CGFloat)bottom limit:(CGFloat)limit {
// FIX, give subviews a chance
}

-(BOOL)knowsPageRange:(NSRange *)range {
   return NO;
}

-(NSPoint)locationOfPrintRect:(NSRect)rect {
   return NSZeroPoint;
}

-(NSRect)rectForPage:(NSInteger)page {
   return NSZeroRect;
}

-(NSData *)dataWithEPSInsideRect:(NSRect)rect {
   NSMutableData    *result=[NSMutableData data];
   NSPrintOperation *operation=[NSPrintOperation EPSOperationWithView:self insideRect:rect toData:result];

   [operation runOperation];

   return result;
}

-(NSData *)dataWithPDFInsideRect:(NSRect)rect {
   NSMutableData    *result=[NSMutableData data];
   NSPrintOperation *operation=[NSPrintOperation PDFOperationWithView:self insideRect:rect toData:result];

   [operation runOperation];

   return result;
}

-(void)writeEPSInsideRect:(NSRect)rect toPasteboard:(NSPasteboard *)pasteboard {
   NSData *data=[self dataWithEPSInsideRect:rect];

   [pasteboard declareTypes:[NSArray arrayWithObject:NSPostScriptPboardType] owner:nil];
   [pasteboard setData:data forType:NSPostScriptPboardType];
}

-(void)writePDFInsideRect:(NSRect)rect toPasteboard:(NSPasteboard *)pasteboard {
   NSData *data=[self dataWithPDFInsideRect:rect];

   [pasteboard declareTypes:[NSArray arrayWithObject:NSPDFPboardType] owner:nil];
   [pasteboard setData:data forType:NSPDFPboardType];
}

-(void)dragImage:(NSImage *)image at:(NSPoint)location offset:(NSSize)offset event:(NSEvent *)event pasteboard:(NSPasteboard *)pasteboard source:source slideBack:(BOOL)slideBack {
    location = [self convertPoint:location toView:nil];
   [[NSDraggingManager draggingManager] dragImage:image at:location offset:offset event:event pasteboard:pasteboard source:source slideBack:slideBack];
}


/* Each item's writer an item of the drag pasteboard, in order; the image
   is every item's, where their frames are. */
-(NSDraggingSession *)beginDraggingSessionWithItems:(NSArray *)items event:(NSEvent *)event source:(id)source {
   NSPasteboard           *pasteboard=[NSPasteboard pasteboardWithName:NSPasteboardNameDrag];
   NSDraggingSession      *session=[[[NSDraggingSession alloc] init] autorelease];
   NSDraggingSessionSource *adapter=[[[NSDraggingSessionSource alloc] init] autorelease];
   NSMutableArray         *writers=[NSMutableArray array];
   NSMutableArray         *written=[NSMutableArray array];
   NSRect                  frame=NSZeroRect;
   NSImage                *image;

   [pasteboard clearContents];
   for(NSDraggingItem *item in items)
    if([item item]!=nil){
     [writers addObject:[item item]];
     [written addObject:item];
    }
   NSArray *indexes=[pasteboard _writeObjectsGivingIndexes:writers];
   for(NSUInteger i=0;i<[written count] && i<[indexes count];i++)
    _NSDraggingItemSetPasteboardIndex([written objectAtIndex:i],[[indexes objectAtIndex:i] integerValue]);
   [session _setPasteboard:pasteboard items:items];
   adapter->_source=source;
   adapter->_session=[session retain];
   adapter->_flipped=[self isFlipped];
   image=[session _compositeImageWithFrame:&frame flipped:[self isFlipped]];
   if(image==nil){
    frame=([items count]>0)?[(NSDraggingItem *)[items objectAtIndex:0] draggingFrame]:NSZeroRect;
    image=[[[NSImage alloc] initWithSize:NSMakeSize(MAX(NSWidth(frame),1),MAX(NSHeight(frame),1))] autorelease];
   }
   [self dragImage:image at:[self isFlipped]?NSMakePoint(NSMinX(frame),NSMaxY(frame)):frame.origin offset:NSZeroSize event:event
      pasteboard:pasteboard source:adapter slideBack:YES];
   return session;
}

-(BOOL)dragFile:(NSString *)path fromRect:(NSRect)rect slideBack:(BOOL)slideBack event:(NSEvent *)event {
   NSUnimplementedMethod();
   return NO;
}

-(BOOL)acceptsFirstResponder {
   return NO;
}

-(void)scrollWheel:(NSEvent *)event {
    NSScrollView *scrollView=[self enclosingScrollView];

    if(scrollView==nil) {
        /* If we can't handle it, pass up responder chain, yep, it does this. */
        [super scrollWheel:event];
    }
    else {
        NSView *documentView=[scrollView documentView];
        NSRect bounds=[documentView bounds];
        NSRect visible=[documentView visibleRect];
        float  direction=[documentView isFlipped]?-1:1;
        CGFloat dx=[event deltaX],dy=[event deltaY];

        /* Scrolling mostly along one axis moves along that one only. */
        if([scrollView usesPredominantAxisScrolling]){
            if(fabs(dx)>fabs(dy))
                dy=0;
            else
                dx=0;
        }
        visible.origin.x+=dx*[scrollView horizontalLineScroll]*3;
        visible.origin.y+=dy*direction*[scrollView verticalLineScroll]*3;

        // Something equivalent to this should be in scrollRectToVisible:
        if(visible.origin.y<bounds.origin.y)
            visible.origin.y=bounds.origin.y;
        if(visible.origin.x<bounds.origin.x)
            visible.origin.x=bounds.origin.x;
        if(NSMaxY(visible)>NSMaxY(bounds))
            visible.origin.y=NSMaxY(bounds)-visible.size.height;
        if(NSMaxX(visible)>NSMaxX(bounds))
            visible.origin.x=NSMaxX(bounds)-visible.size.width;

        [scrollView _liveScrollWillChange:event];
        [documentView scrollRectToVisible:visible];
        [scrollView _liveScrollDidChange:event];
    }
}

-(BOOL)performKeyEquivalent:(NSEvent *)event {
   int i,count=[_subviews count];

   for(i=0;i<count;i++){
    NSView *check=[_subviews objectAtIndex:i];

    if([check performKeyEquivalent:event])
     return YES;
   }
   return NO;
}

-(BOOL)performMnemonic:(NSString *)string {
   NSUnimplementedMethod();
   return NO;
}

-(void)setMenu:(NSMenu *)menu {
   menu=[menu retain];
   [_menu release];
   _menu=menu;
}

-(void)willOpenMenu:(NSMenu *)menu withEvent:(NSEvent *)event {
}

-(void)didCloseMenu:(NSMenu *)menu withEvent:(NSEvent *)event {
}

-(void)rightMouseDown:(NSEvent *)event {
   NSMenu *menu=[self menuForEvent:event];

   if(menu!=nil)
    [NSMenu popUpContextMenu:menu withEvent:event forView:self];
   else
    [super rightMouseDown:event];
}


// default NSDraggingDestination
-(NSDragOperation)draggingEntered:(id <NSDraggingInfo>)sender {
   return NSDragOperationNone;
}

-(NSDragOperation)draggingUpdated:(id <NSDraggingInfo>)sender {
   return [sender draggingSourceOperationMask];
}

-(void)draggingExited:(id <NSDraggingInfo>)sender {
   // do nothing
}

-(BOOL)prepareForDragOperation:(id <NSDraggingInfo>)sender {
   return YES;
}

-(BOOL)performDragOperation:(id <NSDraggingInfo>)sender {
   return NO;
}

-(void)concludeDragOperation:(id <NSDraggingInfo>)sender {
   // do nothing
}

-(NSArray *)_draggedTypes {
   return _draggedTypes;
}

- (BOOL)dragPromisedFilesOfTypes:(NSArray *)types fromRect:(NSRect)rect source:(id)source slideBack:(BOOL)slideBack event:(NSEvent *)event {
   NSUnimplementedMethod();
   return NO;
}

-(NSPoint)convertPointFromBase:(NSPoint)aPoint; {
   return aPoint;
}

-(NSPoint)convertPointToBase:(NSPoint)aPoint; {
   return aPoint;
}

-(NSSize)convertSizeFromBase:(NSSize)aSize {
   return aSize;
}

-(NSSize)convertSizeToBase:(NSSize)aSize {
   return aSize;
}

-(NSRect)convertRectFromBase:(NSRect)aRect {
   return aRect;
}

-(NSRect)convertRectToBase:(NSRect)aRect {
   return aRect;
}

/* The documentation: the view shows a window with the string's definition
   from the system's dictionaries, at origin, the baseline origin of the
   string's first glyph in the view's coordinates. Minkar has no
   dictionaries: the window shows the term and that no definition was found
   (_NSMinkarLookUpPanel, above). The missing dictionaries are reported once
   for the whole application, as a noisy stub; a string with nothing to
   look up, or a view outside a window, shows nothing. */
-(void)showDefinitionForAttributedString:(NSAttributedString *)string atPoint:(NSPoint)origin {
   static BOOL said=NO;
   NSString   *term=lookUpTerm(string);
   NSWindow   *window=[self window];

   if(!said){
    said=YES;
    _minkar_stub("-[NSView showDefinitionForAttributedString:atPoint:] (no dictionaries)",__builtin_return_address(0));
   }
   if([term length]==0 || window==nil)
    return;
   NSPoint inWindow=[self convertPoint:origin toView:nil];
   showLookUp(term,[window convertBaseToScreen:inWindow],[window screen]);
}

/* The keys a view animates through its animator: those the documentation
   of NSView and NSAnimatablePropertyContainer names for a view, whose
   values are numbers or geometry. A subclass adds its own by overriding
   this. */
+defaultAnimationForKey:(NSString *)key {
   static NSSet *keys=nil;

   if(keys==nil)
    keys=[[NSSet alloc] initWithObjects:@"alphaValue",@"frame",@"frameOrigin",@"frameSize",@"bounds",nil];
   if(key!=nil && [keys containsObject:key])
    return NSAnimatorDefaultAnimationForKey(key);
   return nil;
}

/* Changes through the proxy are animated (NSAnimator.m). */
-animator {
   return NSAnimatorProxyForObject(self);
}

-(NSDictionary *)animations {
   return _animations;
}

/* The view's own animation for the key, else its class's default. */
-animationForKey:(NSString *)key {
   id animation=[_animations objectForKey:key];

   return (animation!=nil)?animation:[[self class] defaultAnimationForKey:key];
}

-(void)setAnimations:(NSDictionary *)dictionary {
   dictionary=[dictionary copy];
   [_animations release];
   _animations=dictionary;
}

// Blocks aren't supported by the compiler yet.
//-(void)showDefinitionForAttributedString:(NSAttributedString *)string range:(NSRange)range options:(NSDictionary *)options baselineOriginProvider:(NSPoint (^)(NSRange adjustedRange))originProvider {
//   NSUnimplementedMethod();
//}

-(NSString *)description {
    return [NSString stringWithFormat:@"<%@[0x%lx] frame: %@>", [self class], self, NSStringFromRect(_frame)];
}

/* Minkar: the focus ring (drawn around the view's mask) drawn again. */
-(void)noteFocusRingMaskChanged {
   [self setKeyboardFocusRingNeedsDisplayInRect:[self bounds]];
}

@end

/* Minkar: a view's reading direction (API 10.8), kept beside the view;
   the application's until one is set. */
static char layoutDirectionKey;

@implementation NSView (MinkarLayoutDirection)

/* The part of the view under the window's title bar and toolbar, when the
   content reaches up there (a full-size content view). */
-(NSEdgeInsets)safeAreaInsets {
   NSWindow *window=[self window];
   NSEdgeInsets insets=NSEdgeInsetsZero;

   if(window==nil)
    return insets;
   NSRect layout=[window contentLayoutRect];
   NSRect mine=[self convertRect:[self bounds] toView:nil];
   CGFloat topCovered=NSMaxY(mine)-NSMaxY(layout);

   if(topCovered>0)
    insets.top=topCovered;
   return insets;
}

-(NSRect)safeAreaRect {
   NSEdgeInsets insets=[self safeAreaInsets];
   NSRect       bounds=[self bounds];

   bounds.origin.x+=insets.left;
   bounds.size.width-=insets.left+insets.right;
   bounds.size.height-=insets.top+insets.bottom;
   if(![self isFlipped])
    bounds.origin.y+=insets.bottom;
   else
    bounds.origin.y+=insets.top;
   return bounds;
}

-(NSUserInterfaceLayoutDirection)userInterfaceLayoutDirection {
   NSNumber *value=objc_getAssociatedObject(self,&layoutDirectionKey);

   if(value!=nil)
    return [value integerValue];
   return (NSApp!=nil)?[NSApp userInterfaceLayoutDirection]:NSUserInterfaceLayoutDirectionLeftToRight;
}

-(void)setUserInterfaceLayoutDirection:(NSUserInterfaceLayoutDirection)direction {
   if(direction==[self userInterfaceLayoutDirection] && objc_getAssociatedObject(self,&layoutDirectionKey)!=nil)
    return;
   objc_setAssociatedObject(self,&layoutDirectionKey,[NSNumber numberWithInteger:direction],OBJC_ASSOCIATION_RETAIN);
   [self setNeedsLayout:YES];
   [self setNeedsDisplay:YES];
}

@end

@implementation NSView (MinkarHostedLayers)

/* Whether the view fills its layer in updateLayer, not drawRect: (API 10.8). */
-(BOOL)wantsUpdateLayer {
   return NO;
}

-(void)updateLayer {
}

/* The hosted layer tree changed: draw it again. */
-(void)_minkarLayerTreeDidChange {
   /* Composed by the server: told the surfaces again, nothing drawn here,
      unless what it is to draw changed (where the window is clear). */
   NSData *last=objc_getAssociatedObject(self,&serverLayersKey);
   if(last!=nil){
    NSData *now=serverLayersForView(self);
    BOOL    sameRects=(now!=nil && [now length]==[last length]);
    if(sameRects){
     const SLSWindowLayer *a=[now bytes],*b=[last bytes];
     for(NSUInteger i=0;i<[now length]/sizeof(SLSWindowLayer) && sameRects;i++)
      sameRects=(a[i].clipX==b[i].clipX && a[i].clipY==b[i].clipY &&
                 a[i].clipWidth==b[i].clipWidth && a[i].clipHeight==b[i].clipHeight);
    }
    if(sameRects){
     sendServerLayers(self,_window,now);
     return;
    }
   }
   treeDidChange=YES;
   [self setNeedsDisplay:YES];
   treeDidChange=NO;
}

@end

static char wantsBestResolutionKey;

static char wantsExtendedDynamicRangeKey;

@implementation NSView (MinkarBestResolutionOpenGLSurface)
-(BOOL)wantsExtendedDynamicRangeOpenGLSurface {
   return [objc_getAssociatedObject(self,&wantsExtendedDynamicRangeKey) boolValue];
}

-(void)setWantsExtendedDynamicRangeOpenGLSurface:(BOOL)value {
   objc_setAssociatedObject(self,&wantsExtendedDynamicRangeKey,value?[NSNumber numberWithBool:YES]:nil,OBJC_ASSOCIATION_RETAIN);
}

-(BOOL)wantsBestResolutionOpenGLSurface {
   return [objc_getAssociatedObject(self,&wantsBestResolutionKey) boolValue];
}

-(void)setWantsBestResolutionOpenGLSurface:(BOOL)value {
   objc_setAssociatedObject(self,&wantsBestResolutionKey,value?[NSNumber numberWithBool:YES]:nil,OBJC_ASSOCIATION_RETAIN);
}
@end

@implementation NSView (MinkarReuse)
-(void)prepareForReuse {
}
@end
