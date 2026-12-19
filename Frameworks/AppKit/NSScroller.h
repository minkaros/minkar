/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSControl.h>

typedef enum {
    NSScrollerNoPart = 0,
    NSScrollerIncrementLine,
    NSScrollerDecrementLine,
    NSScrollerIncrementPage,
    NSScrollerDecrementPage,
    NSScrollerKnob,
    NSScrollerKnobSlot
} NSScrollerPart;

typedef enum {
    NSScrollerIncrementArrow,
    NSScrollerDecrementArrow
} NSScrollerArrow;

typedef enum {
    NSScrollerArrowsMaxEnd = 0,
    NSScrollerArrowsMinEnd = 1,
    NSScrollerArrowsNone = 2,
    NSScrollerArrowsDefaultSetting = NSScrollerArrowsMaxEnd,
} NSScrollArrowPosition;

enum {
    NSNoScrollerParts = 0,
    NSOnlyScrollerArrows = 1,
    NSAllScrollerParts = 2,
};
typedef NSUInteger NSUsableScrollerParts;

/* Legacy scrollers take room beside the content; overlay scrollers are
   drawn over it while scrolling. Minkar's are legacy. */
typedef NS_ENUM(NSInteger, NSScrollerStyle) {
    NSScrollerStyleLegacy = 0,
    NSScrollerStyleOverlay = 1
};

APPKIT_EXPORT NSNotificationName const NSPreferredScrollerStyleDidChangeNotification NS_SWIFT_NAME(NSScroller.preferredScrollerStyleDidChangeNotification);

typedef NS_ENUM(NSInteger, NSScrollerKnobStyle) {
    NSScrollerKnobStyleDefault = 0,
    NSScrollerKnobStyleDark = 1,
    NSScrollerKnobStyleLight = 2
};

@interface NSScroller : NSControl {
    id _target;
    SEL _action;
    struct {
        unsigned isHoriz : 1;
        NSUsableScrollerParts partsUsable : 2;
    } sFlags;

    float _floatValue;
    CGFloat _knobProportion;
    NSScrollArrowPosition _arrowsPosition;
    NSControlSize _controlSize;

    NSScrollerPart _hitPart;
    BOOL _isEnabled;
    BOOL _isHighlighted;
}

@property (class, readonly) NSScrollerStyle preferredScrollerStyle;
+(BOOL)isCompatibleWithOverlayScrollers;
+(CGFloat)scrollerWidthForControlSize:(NSControlSize)controlSize scrollerStyle:(NSScrollerStyle)scrollerStyle;
@property NSScrollerStyle scrollerStyle;
-(void)setScrollerStyle:(NSScrollerStyle)scrollerStyle;

+ (CGFloat)scrollerWidth;

@property CGFloat knobProportion;
- (void)setKnobProportion:(CGFloat)proportion;
/* The knob's look (API 10.7): the default, dark or light, for content
   that is light or dark behind it. */
@property NSScrollerKnobStyle knobStyle;
@property NSScrollArrowPosition arrowsPosition;
@property NSControlSize controlSize;

- (void)setFloatValue:(float)zeroToOneValue knobProportion:(CGFloat)zeroToOneKnob;
- (void)setArrowsPosition:(NSScrollArrowPosition)position;
- (void)setControlSize:(NSControlSize)value;

- (NSRect)rectForPart:(NSScrollerPart)part;
- (void)checkSpaceForParts;
@property (readonly) NSUsableScrollerParts usableParts;

- (void)highlight:(BOOL)flag;

- (void)drawKnobSlotInRect:(NSRect)rect highlight:(BOOL)flag;
- (void)drawParts;
- (void)drawArrow:(NSScrollerArrow)arrow highlight:(BOOL)flag;
- (void)drawKnob;

@property (readonly) NSScrollerPart hitPart;
- (NSScrollerPart)testPart:(NSPoint)point;
- (void)trackKnob:(NSEvent *)event;
- (void)trackScrollButtons:(NSEvent *)event;

@end
