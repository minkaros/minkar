/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
   Modifications Copyright (c) 2026 The Minkar contributors
                 2010 Markus Hitter <mah@jump-ing.de>

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Reviewed for API completeness against 10.6.

#import <AppKit/NSResponder.h>
#import <Foundation/NSNotification.h>
#import <AppKit/NSUserInterfaceLayout.h>
#import <AppKit/NSAppearance.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSAnimation.h>
#import <AppKit/AppKitExport.h>
#import <AppKit/NSTouch.h>
#import <ApplicationServices/ApplicationServices.h>

@class NSWindow, NSMenu, NSMenuItem, NSCursor, NSClipView, NSPasteboard, NSTextInputContext, NSImage, NSBitmapImageRep, NSScrollView, NSTrackingArea, NSShadow, NSScreen, CALayer, CIFilter, CALayerContext;

// See Cocoa Event Handling Guide : Using Tracking-Area Objects : Compatibility Issues
/* An integer, as on the reference (a tracking rectangle's tag, its
   events' trackingNumber); 0 is no tag. */
typedef NSInteger NSTrackingRectTag;
typedef NSTrackingArea *NSToolTipTag;

typedef NS_OPTIONS(NSUInteger, NSAutoresizingMaskOptions) {
    NSViewNotSizable = 0x00,
    NSViewMinXMargin = 0x01,
    NSViewWidthSizable = 0x02,
    NSViewMaxXMargin = 0x04,
    NSViewMinYMargin = 0x08,
    NSViewHeightSizable = 0x10,
    NSViewMaxYMargin = 0x20
};

typedef enum {
    NSNoBorder,
    NSLineBorder,
    NSBezelBorder,
    NSGrooveBorder
} NSBorderType;

typedef NS_ENUM(NSInteger, NSViewLayerContentsPlacement) {
    NSViewLayerContentsPlacementScaleAxesIndependently = 0,
    NSViewLayerContentsPlacementScaleProportionallyToFit,
    NSViewLayerContentsPlacementScaleProportionallyToFill,
    NSViewLayerContentsPlacementCenter,
    NSViewLayerContentsPlacementTop,
    NSViewLayerContentsPlacementTopRight,
    NSViewLayerContentsPlacementRight,
    NSViewLayerContentsPlacementBottomRight,
    NSViewLayerContentsPlacementBottom,
    NSViewLayerContentsPlacementBottomLeft,
    NSViewLayerContentsPlacementLeft,
    NSViewLayerContentsPlacementTopLeft
};

typedef NS_ENUM(NSInteger, NSViewLayerContentsRedrawPolicy) {
    NSViewLayerContentsRedrawNever = 0,
    NSViewLayerContentsRedrawOnSetNeedsDisplay,
    NSViewLayerContentsRedrawDuringViewResize,
    NSViewLayerContentsRedrawBeforeViewResize
};

APPKIT_EXPORT NSNotificationName const NSViewFrameDidChangeNotification NS_SWIFT_NAME(NSView.frameDidChangeNotification);
APPKIT_EXPORT NSNotificationName const NSViewDidUpdateTrackingAreasNotification NS_SWIFT_NAME(NSView.didUpdateTrackingAreasNotification);
APPKIT_EXPORT NSNotificationName const NSViewBoundsDidChangeNotification NS_SWIFT_NAME(NSView.boundsDidChangeNotification);
APPKIT_EXPORT NSNotificationName const NSViewGlobalFrameDidChangeNotification NS_SWIFT_NAME(NSView.globalFrameDidChangeNotification);
APPKIT_EXPORT NSNotificationName const NSViewFocusDidChangeNotification NS_SWIFT_NAME(NSView.focusDidChangeNotification);

/* A name for a view, menu item, window... that state restoration and
   table cell reuse find it by. */
typedef NSString *NSUserInterfaceItemIdentifier NS_TYPED_EXTENSIBLE_ENUM;

@protocol NSUserInterfaceItemIdentification
@property (copy) NSUserInterfaceItemIdentifier identifier;
@property (copy) NSUserInterfaceItemIdentifier userInterfaceItemIdentifier;
@end

@class NSDraggingSession;

@interface NSView : NSResponder <NSAnimatablePropertyContainer, NSUserInterfaceItemIdentification, NSAppearanceCustomization> {
    NSRect _frame;
    NSRect _bounds;
    NSWindow *_window;
    NSMenu *_menu;
    NSView *_superview;
    NSMutableArray *_subviews;
    NSView *_nextKeyView;
    NSView *_previousKeyView;
    BOOL _isHidden;
    BOOL _postsNotificationOnFrameChange;
    BOOL _postsNotificationOnBoundsChange;
    BOOL _autoresizesSubviews;
    BOOL _inLiveResize;
    unsigned _autoresizingMask;
    NSInteger _tag;
    NSArray *_draggedTypes;
    NSMutableArray *_trackingAreas;
    BOOL _needsDisplay;
    NSUInteger _invalidRectCount;
    NSRect *_invalidRects;
    NSRect *_rectsBeingRedrawn;
    NSUInteger _rectsBeingRedrawnCount;
    CGFloat _frameRotation;
    CGFloat _boundsRotation;

    BOOL _validTrackingAreas;
    BOOL _validTransforms;
    CGAffineTransform _transformFromWindow;
    CGAffineTransform _transformToWindow;
    CGAffineTransform _transformToLayer;
    NSRect _visibleRect;
    NSFocusRingType _focusRingType;

    BOOL _wantsLayer;
    CALayer *_layer;
    NSArray *_contentFilters;
    CIFilter *_compositingFilter;
    NSViewLayerContentsPlacement _layerContentsPlacement;
    NSViewLayerContentsRedrawPolicy _layerContentsRedrawPolicy;
    NSShadow *_shadow;
    NSDictionary *_animations;

    CALayerContext *_layerContext;
    id __remove;
}

@property (class, readonly, strong) NSView *focusView;
+ (NSMenu *)defaultMenu;
@property (class, readonly) NSFocusRingType defaultFocusRingType;

- initWithFrame:(NSRect)frame;

@property NSRect frame;
@property CGFloat frameRotation;
@property CGFloat frameCenterRotation;
@property NSRect bounds;
@property CGFloat boundsRotation;
@property (readonly, getter=isRotatedFromBase) BOOL rotatedFromBase;
@property (readonly, getter=isRotatedOrScaledFromBase) BOOL rotatedOrScaledFromBase;
- (void)translateOriginToPoint:(NSPoint)point;
- (void)rotateByAngle:(CGFloat)angle;
@property BOOL postsFrameChangedNotifications;
@property BOOL postsBoundsChangedNotifications;

- (void)scaleUnitSquareToSize:(NSSize)size;

@property (readonly, strong) NSWindow *window;
@property (readonly, strong) NSView *superview;
- (BOOL)isDescendantOf:(NSView *)other;
- (NSView *)ancestorSharedWithView:(NSView *)view;
@property (readonly, strong) NSScrollView *enclosingScrollView;
- (NSRect)adjustScroll:(NSRect)toRect;

@property (copy) NSArray<__kindof NSView *> *subviews;
@property BOOL autoresizesSubviews;
@property NSAutoresizingMaskOptions autoresizingMask;
@property NSFocusRingType focusRingType;

@property (readonly) NSInteger tag;
@property (readonly, getter=isFlipped) BOOL flipped;
@property (readonly, getter=isOpaque) BOOL opaque;
@property CGFloat alphaValue;
- (void)setAlphaValue:(CGFloat)alpha;
- (NSInteger)gState;
@property (readonly) NSRect visibleRect;
@property (readonly) BOOL wantsDefaultClipping;

- (NSBitmapImageRep *)bitmapImageRepForCachingDisplayInRect:(NSRect)rect;
- (void)cacheDisplayInRect:(NSRect)rect toBitmapImageRep:(NSBitmapImageRep *)imageRep;

@property (readonly, getter=isHiddenOrHasHiddenAncestor) BOOL hiddenOrHasHiddenAncestor;
- (void)setHidden:(BOOL)flag;
- (void)viewDidHide;
- (void)viewDidUnhide;

@property (readonly) BOOL canBecomeKeyView;
@property (readonly) BOOL needsPanelToBecomeKey;

@property (strong) NSView *nextKeyView;
@property (readonly, strong) NSView *nextValidKeyView;

@property (readonly, strong) NSView *previousKeyView;
@property (readonly, strong) NSView *previousValidKeyView;

- (NSMenu *)menuForEvent:(NSEvent *)event;
/* A context menu of the view's, about to open and closed. */
- (void)willOpenMenu:(NSMenu *)menu withEvent:(NSEvent *)event;
- (void)didCloseMenu:(NSMenu *)menu withEvent:(NSEvent *)event;
@property (readonly, strong) NSMenuItem *enclosingMenuItem;
@property (copy) NSString *toolTip;

- viewWithTag:(NSInteger)tag;
- (NSView *)hitTest:(NSPoint)point;

- (NSPoint)convertPoint:(NSPoint)point fromView:(NSView *)viewOrNil;
- (NSPoint)convertPoint:(NSPoint)point toView:(NSView *)viewOrNil;
- (NSSize)convertSize:(NSSize)size fromView:(NSView *)viewOrNil;
- (NSSize)convertSize:(NSSize)size toView:(NSView *)viewOrNil;
- (NSPoint)convertPointToBacking:(NSPoint)point;
- (NSPoint)convertPointFromBacking:(NSPoint)point;
- (NSSize)convertSizeToBacking:(NSSize)size;
- (NSSize)convertSizeFromBacking:(NSSize)size;
- (NSRect)convertRectToBacking:(NSRect)rect;
- (NSRect)backingAlignedRect:(NSRect)rect options:(NSAlignmentOptions)options;
- (NSRect)convertRectFromBacking:(NSRect)rect;
- (NSRect)convertRect:(NSRect)rect fromView:(NSView *)viewOrNil;
- (NSRect)convertRect:(NSRect)rect toView:(NSView *)viewOrNil;
- (NSRect)centerScanRect:(NSRect)rect;

- (void)setFrame:(NSRect)frame;
- (void)setFrameSize:(NSSize)size;
- (void)setFrameOrigin:(NSPoint)origin;
- (void)setFrameRotation:(CGFloat)angle;
- (void)setFrameCenterRotation:(CGFloat)angle;

- (void)setBounds:(NSRect)bounds;
- (void)setBoundsSize:(NSSize)size;
- (void)setBoundsOrigin:(NSPoint)origin;
- (void)setBoundsRotation:(CGFloat)angle;

- (void)setFrameRotation:(CGFloat)degrees;
- (void)setBoundsRotation:(CGFloat)degrees;
- (void)rotateByAngle:(CGFloat)degrees;

- (void)setPostsFrameChangedNotifications:(BOOL)flag;
- (void)setPostsBoundsChangedNotifications:(BOOL)flag;

- (void)addSubview:(NSView *)view;
- (void)addSubview:(NSView *)view positioned:(NSWindowOrderingMode)ordering relativeTo:(NSView *)relativeTo;
- (void)replaceSubview:(NSView *)oldView with:(NSView *)newView;
- (void)setSubviews:(NSArray *)newSubviews;
- (void)sortSubviewsUsingFunction:(NSComparisonResult (*)(id, id, void *))compareFunction context:(void *)context;
- (void)didAddSubview:(NSView *)subview;
- (void)willRemoveSubview:(NSView *)subview;
- (void)setAutoresizesSubviews:(BOOL)flag;
- (void)setAutoresizingMask:(NSAutoresizingMaskOptions)mask;
- (void)setFocusRingType:(NSFocusRingType)value;

- (void)setNextKeyView:(NSView *)next;
- (BOOL)acceptsFirstMouse:(NSEvent *)event;
@property BOOL acceptsTouchEvents;
- (void)setAcceptsTouchEvents:(BOOL)accepts;
@property BOOL wantsRestingTouches;
- (void)setWantsRestingTouches:(BOOL)wants;
/* The kinds of touch the view takes (API 19, 10.12.2); indirect (a
   trackpad's) by default. Minkar's events carry no touches. */
@property NSTouchTypeMask allowedTouchTypes API_AVAILABLE(macos(10.12.2));
/* API 25: whether the controls in the view and its subviews take the
   compact sizes; NO by default. */
@property BOOL prefersCompactControlSizeMetrics API_AVAILABLE(macos(26.0));

- (BOOL)performKeyEquivalent:(NSEvent *)event;
- (BOOL)performMnemonic:(NSString *)string;

- (void)setToolTip:(NSString *)string;
- (NSToolTipTag)addToolTipRect:(NSRect)rect owner:object userData:(void *)userData;
- (void)removeToolTip:(NSToolTipTag)tag;
- (void)removeAllToolTips;

- (void)addCursorRect:(NSRect)rect cursor:(NSCursor *)cursor;
- (void)removeCursorRect:(NSRect)rect cursor:(NSCursor *)cursor;
- (void)discardCursorRects;
- (void)resetCursorRects;

@property (readonly, strong) NSArray *trackingAreas;
- (void)addTrackingArea:(NSTrackingArea *)trackingArea;
- (void)removeTrackingArea:(NSTrackingArea *)trackingArea;
- (void)updateTrackingAreas;

- (NSTrackingRectTag)addTrackingRect:(NSRect)rect owner:object userData:(void *)userData assumeInside:(BOOL)assumeInside;
- (void)removeTrackingRect:(NSTrackingRectTag)tag;

@property (readonly, strong) NSTextInputContext *inputContext;

- (void)registerForDraggedTypes:(NSArray *)types;
- (void)unregisterDraggedTypes;
@property (readonly, strong) NSArray *registeredDraggedTypes;

- (void)removeFromSuperview;
- (void)removeFromSuperviewWithoutNeedingDisplay;
- (void)viewWillMoveToSuperview:(NSView *)view;
- (void)viewDidMoveToSuperview;

- (void)viewWillMoveToWindow:(NSWindow *)window;
- (void)viewDidMoveToWindow;
- (void)viewDidChangeBackingProperties;

- (BOOL)shouldDelayWindowOrderingForEvent:(NSEvent *)event;

- (void)resizeSubviewsWithOldSize:(NSSize)oldSize;
- (void)resizeWithOldSuperviewSize:(NSSize)oldSize;

@property (readonly) BOOL inLiveResize;
@property (readonly) BOOL preservesContentDuringLiveResize;
@property (readonly) NSRect rectPreservedDuringLiveResize;
- (void)viewWillStartLiveResize;
- (void)viewDidEndLiveResize;

- (BOOL)enterFullScreenMode:(NSScreen *)screen withOptions:(NSDictionary *)options;
@property (readonly, getter=isInFullScreenMode) BOOL inFullScreenMode;
- (void)exitFullScreenModeWithOptions:(NSDictionary *)options;

- (void)scrollPoint:(NSPoint)point;
- (BOOL)scrollRectToVisible:(NSRect)rect;
- (void)scrollClipView:(NSClipView *)clipView toPoint:(NSPoint)newOrigin;
- (BOOL)mouse:(NSPoint)point inRect:(NSRect)rect;
- (void)reflectScrolledClipView:(NSClipView *)view;

- (void)allocateGState;
- (void)releaseGState;
- (void)setUpGState;
- (void)renewGState;

@property (strong) CALayer *layer;
- (void)setLayer:(CALayer *)newLayer;
@property BOOL wantsLayer;
/* API 10.7: whether an OpenGL surface in the view is made at the screen's
   full resolution; kept (Minkar's surfaces are at the backing scale). */
@property BOOL wantsBestResolutionOpenGLSurface;
/* API 10.7: called before a view a table view keeps is used again; the
   view's own state is a subclass's to reset (this does nothing). */
- (void)prepareForReuse;
/* API 10.11: whether its OpenGL surface may hold extended dynamic range
   values; kept (Minkar's surfaces are standard range). */
@property BOOL wantsExtendedDynamicRangeOpenGLSurface;
- (void)setWantsLayer:(BOOL)wantsLayer;
@property NSViewLayerContentsPlacement layerContentsPlacement;
- (void)setLayerContentsPlacement:(NSViewLayerContentsPlacement)newPlacement;
@property NSViewLayerContentsRedrawPolicy layerContentsRedrawPolicy;
- (void)setLayerContentsRedrawPolicy:(NSViewLayerContentsRedrawPolicy)newPolicy;
- (CALayer *)makeBackingLayer;

@property (strong) NSArray *backgroundFilters;
- (void)setBackgroundFilters:(NSArray *)filters;
@property (strong) NSArray *contentFilters;
- (void)setContentFilters:(NSArray *)filters;
@property (strong) CIFilter *compositingFilter;
- (void)setCompositingFilter:(CIFilter *)filter;
@property (strong) NSShadow *shadow;
- (void)setShadow:(NSShadow *)shadow;

@property BOOL needsDisplay;
- (void)setNeedsDisplay:(BOOL)flag;
- (void)setNeedsDisplayInRect:(NSRect)rect;
- (void)setKeyboardFocusRingNeedsDisplayInRect:(NSRect)rect;
/* The focus ring drawn from a mask (API 10.7): while the view is the key
   window's first responder and its focusRingType is not none, the fills
   of drawFocusRingMask are drawn as the focus ring, inside
   focusRingMaskBounds (empty: no ring, the default). */
- (void)drawFocusRingMask;
@property (readonly) NSRect focusRingMaskBounds;
- (void)translateRectsNeedingDisplayInRect:(NSRect)rect by:(NSSize)delta;

@property (readonly) BOOL canDraw;
@property BOOL canDrawConcurrently;
- (void)viewWillDraw;
- (void)setCanDrawConcurrently:(BOOL)canDraw;
- (void)lockFocus;
- (BOOL)lockFocusIfCanDraw;
- (BOOL)lockFocusIfCanDrawInContext:(NSGraphicsContext *)context;
- (void)unlockFocus;

- (BOOL)needsToDrawRect:(NSRect)rect;
- (void)getRectsBeingDrawn:(const NSRect **)rects count:(NSInteger *)count;
- (void)getRectsExposedDuringLiveResize:(NSRect)rects count:(NSInteger *)count;

- (BOOL)shouldDrawColor;

@property (readonly, strong) NSView *opaqueAncestor;
- (void)display;
- (void)displayIfNeeded;
- (void)displayIfNeededIgnoringOpacity;
- (void)displayIfNeededInRect:(NSRect)rect;
- (void)displayIfNeededInRectIgnoringOpacity:(NSRect)rect;
- (void)displayRect:(NSRect)rect;
- (void)displayRectIgnoringOpacity:(NSRect)rect;
- (void)displayRectIgnoringOpacity:(NSRect)rect inContext:(NSGraphicsContext *)context;
- (void)drawRect:(NSRect)rect;

- (BOOL)autoscroll:(NSEvent *)event;
- (void)scrollRect:(NSRect)rect by:(NSSize)delta;
@property (readonly) BOOL mouseDownCanMoveWindow;

- (void)print:sender;

- (void)beginDocument;
- (void)endDocument;

- (void)beginPageInRect:(NSRect)rect atPlacement:(NSPoint)placement;
- (void)endPage;

@property (readonly, strong) NSAttributedString *pageHeader;
@property (readonly, strong) NSAttributedString *pageFooter;
@property (readonly, copy) NSString *printJobTitle;
- (void)drawSheetBorderWithSize:(NSSize)size;
- (void)drawPageBorderWithSize:(NSSize)size;

@property (readonly) CGFloat widthAdjustLimit;
@property (readonly) CGFloat heightAdjustLimit;
- (void)adjustPageWidthNew:(CGFloat *)adjustedRight left:(CGFloat)left right:(CGFloat)right limit:(CGFloat)limit;
- (void)adjustPageHeightNew:(CGFloat *)adjustedBottom top:(CGFloat)top bottom:(CGFloat)bottom limit:(CGFloat)limit;

- (BOOL)knowsPageRange:(NSRange *)range;
- (NSPoint)locationOfPrintRect:(NSRect)rect;
- (NSRect)rectForPage:(NSInteger)page;

- (NSData *)dataWithEPSInsideRect:(NSRect)rect;
- (NSData *)dataWithPDFInsideRect:(NSRect)rect;

- (void)writeEPSInsideRect:(NSRect)rect toPasteboard:(NSPasteboard *)pasteboard;
- (void)writePDFInsideRect:(NSRect)rect toPasteboard:(NSPasteboard *)pasteboard;

- (void)dragImage:(NSImage *)image at:(NSPoint)location offset:(NSSize)offset event:(NSEvent *)event pasteboard:(NSPasteboard *)pasteboard source:source slideBack:(BOOL)slideBack;
/* Drags the items (written to the drag pasteboard), each shown at its
   dragging frame in this view; the source gets the session's
   callbacks. */
- (NSDraggingSession *)beginDraggingSessionWithItems:(NSArray *)items event:(NSEvent *)event source:(id)source;
- (BOOL)dragFile:(NSString *)path fromRect:(NSRect)rect slideBack:(BOOL)slideBack event:(NSEvent *)event;
- (BOOL)dragPromisedFilesOfTypes:(NSArray *)types fromRect:(NSRect)rect source:(id)source slideBack:(BOOL)slideBack event:(NSEvent *)event;

- (NSPoint)convertPointFromBase:(NSPoint)aPoint;
- (NSPoint)convertPointToBase:(NSPoint)aPoint;
- (NSSize)convertSizeFromBase:(NSSize)aSize;
- (NSSize)convertSizeToBase:(NSSize)aSize;
- (NSRect)convertRectFromBase:(NSRect)aRect;
- (NSRect)convertRectToBase:(NSRect)aRect;

- (void)showDefinitionForAttributedString:(NSAttributedString *)string atPoint:(NSPoint)origin;
// Blocks aren't supported by the compiler yet.
//-(void)showDefinitionForAttributedString:(NSAttributedString *)string range:(NSRange)range options:(NSDictionary *)options baselineOriginProvider:(NSPoint (^)(NSRange adjustedRange))originProvider;

// private,move
- (NSArray *)_draggedTypes;
- (void)_setWindow:(NSWindow *)window;
- (void)_collectTrackingAreasForWindowInto:(NSMutableArray *)collector;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isHidden) BOOL hidden;
/* Minkar: the view's reading direction, the application's unless set. */
@property NSUserInterfaceLayoutDirection userInterfaceLayoutDirection;
/* What the window's title bar covers of the view (API 11). */
@property(readonly) NSEdgeInsets safeAreaInsets;
@property(readonly) NSRect safeAreaRect;
@property(readonly) BOOL wantsUpdateLayer;
- (void)updateLayer;

- (void)noteFocusRingMaskChanged;
@end

@class NSGestureRecognizer;

/* Whether the view's drawing is clipped to its bounds: YES, as API 19
   views draw (the value is kept; a view does not draw outside its bounds
   yet when it is NO). */
@interface NSView (NSClipsToBounds)
@property BOOL clipsToBounds;
@end

/* The gesture recognizers attached to the view (NSGestureRecognizer.h). */
@interface NSView (NSGestureRecognizer)
@property(copy) NSArray *gestureRecognizers;
- (void)addGestureRecognizer:(NSGestureRecognizer *)gestureRecognizer;
- (void)removeGestureRecognizer:(NSGestureRecognizer *)gestureRecognizer;
@end

/* Minkar: the formal protocol of the methods below, with its public name. */
@protocol NSViewToolTipOwner <NSObject>
- (NSString *)view:(NSView *)view stringForToolTip:(NSToolTipTag)tag point:(NSPoint)point userData:(void *)data;
@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSView_toolTipOwner)
- (NSString *)view:(NSView *)view stringForToolTip:(NSToolTipTag)tag point:(NSPoint)point userData:(void *)data;
@end
#endif

/* Minkar (API 23): a display link at the refresh rate of the display the
   view is on. It does not call its target while the view is hidden or
   not in a visible window. Add it to a run loop to start it. */
@class CADisplayLink;
@interface NSView (NSDisplayLink)
- (CADisplayLink *)displayLinkWithTarget:(id)target selector:(SEL)selector API_AVAILABLE(macos(14.0));
@end
