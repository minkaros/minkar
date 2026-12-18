/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSView.h>
#import <Foundation/NSNotification.h>

APPKIT_EXPORT NSNotificationName const NSSplitViewDidResizeSubviewsNotification NS_SWIFT_NAME(NSSplitView.didResizeSubviewsNotification);
APPKIT_EXPORT NSNotificationName const NSSplitViewWillResizeSubviewsNotification NS_SWIFT_NAME(NSSplitView.willResizeSubviewsNotification);

typedef NS_ENUM(NSInteger, NSSplitViewDividerStyle) {
    NSSplitViewDividerStyleThick = 1,
    NSSplitViewDividerStyleThin = 2,
    NSSplitViewDividerStylePaneSplitter = 3,
};

@interface NSSplitView : NSView {
    id _delegate;
    BOOL _isVertical;
    NSSplitViewDividerStyle _dividerStyle;
    BOOL _arrangesAllSubviews;
    NSMutableArray *_arrangedSubviews;
    NSMutableArray *_holdingPriorities;
    NSString *_autosaveName;
}

/* With arrangesAllSubviews (the default) every subview is a pane;
   otherwise only the arranged ones are. */
@property BOOL arrangesAllSubviews;
@property (readonly, copy) NSArray<NSView *> *arrangedSubviews;
- (void)addArrangedSubview:(NSView *)view;
- (void)insertArrangedSubview:(NSView *)view atIndex:(NSInteger)index;
- (void)removeArrangedSubview:(NSView *)view;
/* A pane with a lower holding priority takes the size the split view
   gains or loses first. */
- (float)holdingPriorityForSubviewAtIndex:(NSInteger)subviewIndex;
- (void)setHoldingPriority:(float)priority forSubviewAtIndex:(NSInteger)subviewIndex;
@property (copy) NSString *autosaveName;

@property (assign) id delegate;
- (BOOL)isVertical;

- (void)setDelegate:(id)delegate;
- (void)setVertical:(BOOL)flag;

- (void)adjustSubviews;

@property (readonly) CGFloat dividerThickness;
- (void)drawDividerInRect:(NSRect)rect;

- (BOOL)isSubviewCollapsed:(NSView *)subview;

- (void)setDividerStyle:(NSSplitViewDividerStyle)style;
@property NSSplitViewDividerStyle dividerStyle;

/* Get the minimum or maximum possible position of a divider */
- (CGFloat)minPossiblePositionOfDividerAtIndex:(NSInteger)index;
- (CGFloat)maxPossiblePositionOfDividerAtIndex:(NSInteger)index;

/** Set the position of a divider */
- (void)setPosition:(CGFloat)position ofDividerAtIndex:(NSInteger)index;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isVertical) BOOL vertical;
@end

/* The formal delegate protocol of API 19 (all optional). */
@protocol NSSplitViewDelegate <NSObject>
@optional
- (BOOL)splitView:(NSSplitView *)splitView canCollapseSubview:(NSView *)subview;
- (BOOL)splitView:(NSSplitView *)splitView shouldCollapseSubview:(NSView *)subview forDoubleClickOnDividerAtIndex:(NSInteger)dividerIndex;
- (CGFloat)splitView:(NSSplitView *)splitView constrainMinCoordinate:(CGFloat)proposedMinimumPosition ofSubviewAt:(NSInteger)dividerIndex;
- (CGFloat)splitView:(NSSplitView *)splitView constrainMaxCoordinate:(CGFloat)proposedMaximumPosition ofSubviewAt:(NSInteger)dividerIndex;
- (CGFloat)splitView:(NSSplitView *)splitView constrainSplitPosition:(CGFloat)proposedPosition ofSubviewAt:(NSInteger)dividerIndex;
- (void)splitView:(NSSplitView *)splitView resizeSubviewsWithOldSize:(NSSize)oldSize;
- (BOOL)splitView:(NSSplitView *)splitView shouldAdjustSizeOfSubview:(NSView *)view;
- (BOOL)splitView:(NSSplitView *)splitView shouldHideDividerAtIndex:(NSInteger)dividerIndex;
- (void)splitViewWillResizeSubviews:(NSNotification *)notification;
- (void)splitViewDidResizeSubviews:(NSNotification *)notification;

/* Minkar: also from the informal protocol. */
@optional
- (void)splitView:(NSSplitView *)splitView constrainMinCoordinate:(CGFloat *)min maxCoordinate:(CGFloat *)max ofSubviewAt:(NSInteger)index;
- (NSRect)splitView:(NSSplitView *)splitView effectiveRect:(NSRect)proposedEffectiveRect forDrawnRect:(NSRect)drawnRect ofDividerAtIndex:(NSInteger)index;
- (NSRect)splitView:(NSSplitView *)splitView additionalEffectiveRectOfDividerAtIndex:(NSInteger)index;
@end

// nb. it looks like the API for this is changed in MacOS X, replacing splitView:constrainMix:max:ofSubviewAt
// with two individual methods for each.
#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSSplitView_delegate)
- (BOOL)splitView:(NSSplitView *)splitView canCollapseSubview:(NSView *)subview;
- (BOOL)splitView:(NSSplitView *)splitView shouldCollapseSubview:(NSView *)subview forDoubleClickOnDividerAtIndex:(NSInteger)index;
- (CGFloat)splitView:(NSSplitView *)splitView constrainMinCoordinate:(CGFloat)proposedMinimumPosition ofSubviewAt:(NSInteger)index;
- (CGFloat)splitView:(NSSplitView *)splitView constrainMaxCoordinate:(CGFloat)proposedMaximumPosition ofSubviewAt:(NSInteger)index;

- (void)splitView:(NSSplitView *)splitView constrainMinCoordinate:(CGFloat *)min maxCoordinate:(CGFloat *)max ofSubviewAt:(NSInteger)index;
- (CGFloat)splitView:(NSSplitView *)splitView constrainSplitPosition:(CGFloat)pos ofSubviewAt:(NSInteger)index;
- (void)splitView:(NSSplitView *)splitView resizeSubviewsWithOldSize:(NSSize)size;

- (BOOL)splitView:(NSSplitView *)splitView shouldAdjustSizeOfSubview:(NSView *)view;
- (BOOL)splitView:(NSSplitView *)splitView shouldHideDividerAtIndex:(NSInteger)index;

- (NSRect)splitView:(NSSplitView *)splitView effectiveRect:(NSRect)proposedEffectiveRect forDrawnRect:(NSRect)drawnRect ofDividerAtIndex:(NSInteger)index;
- (NSRect)splitView:(NSSplitView *)splitView additionalEffectiveRectOfDividerAtIndex:(NSInteger)index;

- (void)splitViewDidResizeSubviews:(NSNotification *)note;
- (void)splitViewWillResizeSubviews:(NSNotification *)note;
@end
#endif
