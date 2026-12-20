/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSView.h>
#import <Foundation/NSNotification.h>
#import <AppKit/NSScroller.h>

@class NSClipView, NSScroller, NSColor, NSRulerView;

typedef NS_ENUM(NSInteger, NSScrollElasticity) {
    NSScrollElasticityAutomatic = 0,
    NSScrollElasticityNone = 1,
    NSScrollElasticityAllowed = 2
};

typedef NS_ENUM(NSInteger, NSScrollViewFindBarPosition) {
    NSScrollViewFindBarPositionAboveHorizontalRuler = 0,
    NSScrollViewFindBarPositionAboveContent = 1,
    NSScrollViewFindBarPositionBelowContent = 2
};

@interface NSScrollView : NSView {
    NSClipView *_clipView;
    NSClipView *_headerClipView;
    NSView *_cornerView;
    NSScroller *_verticalScroller;
    NSScroller *_horizontalScroller;
    NSRulerView *_horizontalRuler;
    NSRulerView *_verticalRuler;
    NSColor *_backgroundColor;
    CGFloat _verticalLineScroll;
    CGFloat _verticalPageScroll;
    CGFloat _horizontalLineScroll;
    CGFloat _horizontalPageScroll;
    int _borderType;
    BOOL _drawsBackground;
    BOOL _hasVerticalScroller;
    BOOL _hasHorizontalScroller;
    BOOL _hasHorizontalRuler;
    BOOL _hasVerticalRuler;
    BOOL _rulersVisible;
    BOOL _scrollsDynamically;
    BOOL _autohidesScrollers;
    NSCursor *_documentCursor;
}

+ (NSSize)frameSizeForContentSize:(NSSize)contentSize hasHorizontalScroller:(BOOL)hasHorizontalScroller hasVerticalScroller:(BOOL)hasVerticalScroller borderType:(NSBorderType)borderType;
+ (NSSize)contentSizeForFrameSize:(NSSize)fSize hasHorizontalScroller:(BOOL)hasHorizontalScroller hasVerticalScroller:(BOOL)hasVerticalScroller borderType:(NSBorderType)borderType;
+ (NSSize)frameSizeForContentSize:(NSSize)cSize horizontalScrollerClass:(Class)horizontalScrollerClass verticalScrollerClass:(Class)verticalScrollerClass borderType:(NSBorderType)type controlSize:(NSControlSize)controlSize scrollerStyle:(NSScrollerStyle)scrollerStyle API_AVAILABLE(macos(10.7));
+ (NSSize)contentSizeForFrameSize:(NSSize)fSize horizontalScrollerClass:(Class)horizontalScrollerClass verticalScrollerClass:(Class)verticalScrollerClass borderType:(NSBorderType)type controlSize:(NSControlSize)controlSize scrollerStyle:(NSScrollerStyle)scrollerStyle API_AVAILABLE(macos(10.7));

+ (void)setRulerViewClass:(Class)aClass;
+ (Class)rulerViewClass;

@property (readonly) NSSize contentSize;

@property (strong) id documentView;
@property (strong) NSClipView *contentView;
@property (readonly) NSRect documentVisibleRect;

@property BOOL drawsBackground;
@property (strong) NSColor *backgroundColor;
@property NSBorderType borderType;
@property (strong) NSScroller *verticalScroller;
@property (strong) NSScroller *horizontalScroller;
- (void)setVerticalRulerView:(NSRulerView *)ruler;
@property (strong) NSRulerView *verticalRulerView;
- (void)setHorizontalRulerView:(NSRulerView *)ruler;
@property (strong) NSRulerView *horizontalRulerView;
@property BOOL hasVerticalScroller;
@property BOOL hasHorizontalScroller;
@property BOOL hasVerticalRuler;
@property BOOL hasHorizontalRuler;
@property BOOL rulersVisible;
@property CGFloat verticalLineScroll;
@property CGFloat horizontalLineScroll;
@property CGFloat verticalPageScroll;
@property CGFloat horizontalPageScroll;
@property CGFloat lineScroll;
@property CGFloat pageScroll;
@property BOOL scrollsDynamically;
@property BOOL autohidesScrollers;
@property BOOL usesPredominantAxisScrolling;
- (void)flashScrollers;

@property (strong) NSCursor *documentCursor;

- (void)setDocumentView:(NSView *)view;
- (void)setContentView:(NSClipView *)clipView;
- (void)setDrawsBackground:(BOOL)value;
- (void)setBackgroundColor:(NSColor *)color;
- (void)setBorderType:(NSBorderType)borderType;
- (void)setVerticalScroller:(NSScroller *)scroller;
- (void)setHorizontalScroller:(NSScroller *)scroller;
- (void)setHasVerticalScroller:(BOOL)flag;
- (void)setHasHorizontalScroller:(BOOL)flag;
- (void)setHasVerticalRuler:(BOOL)flag;
- (void)setHasHorizontalRuler:(BOOL)flag;
- (void)setRulersVisible:(BOOL)flag;
- (void)setVerticalLineScroll:(CGFloat)value;
- (void)setHorizontalLineScroll:(CGFloat)value;
- (void)setVerticalPageScroll:(CGFloat)value;
- (void)setHorizontalPageScroll:(CGFloat)value;
- (void)setLineScroll:(CGFloat)value;
- (void)setPageScroll:(CGFloat)value;
- (void)setScrollsDynamically:(BOOL)flag;
- (void)setDocumentCursor:(NSCursor *)cursor;
- (void)setAutohidesScrollers:(BOOL)value;

- (void)tile;
- (void)reflectScrolledClipView:(NSClipView *)clipView;


@property NSEdgeInsets contentInsets;
@property NSEdgeInsets scrollerInsets;
@property BOOL automaticallyAdjustsContentInsets;
@property NSScrollerKnobStyle scrollerKnobStyle;
@property NSScrollerStyle scrollerStyle;
@property NSScrollViewFindBarPosition findBarPosition;
- (void)addFloatingSubview:(NSView *)view forAxis:(NSEventGestureAxis)axis;
@property NSScrollElasticity verticalScrollElasticity;
@property NSScrollElasticity horizontalScrollElasticity;

/* Magnification (API 10.8): the content view's bounds scaled from its
   frame, the document view's frame as it is. */
@property BOOL allowsMagnification;
@property CGFloat magnification;
@property CGFloat maxMagnification;
@property CGFloat minMagnification;
- (void)magnifyToFitRect:(NSRect)rect;
- (void)setMagnification:(CGFloat)magnification centeredAtPoint:(NSPoint)point;

@end

APPKIT_EXPORT NSNotificationName const NSScrollViewWillStartLiveMagnifyNotification NS_SWIFT_NAME(NSScrollView.willStartLiveMagnifyNotification);
APPKIT_EXPORT NSNotificationName const NSScrollViewDidEndLiveMagnifyNotification NS_SWIFT_NAME(NSScrollView.didEndLiveMagnifyNotification);
APPKIT_EXPORT NSNotificationName const NSScrollViewWillStartLiveScrollNotification NS_SWIFT_NAME(NSScrollView.willStartLiveScrollNotification);
APPKIT_EXPORT NSNotificationName const NSScrollViewDidLiveScrollNotification NS_SWIFT_NAME(NSScrollView.didLiveScrollNotification);
APPKIT_EXPORT NSNotificationName const NSScrollViewDidEndLiveScrollNotification NS_SWIFT_NAME(NSScrollView.didEndLiveScrollNotification);
