/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSControl.h>
#import <AppKit/NSSliderCell.h>

@interface NSSlider : NSControl

/* A horizontal slider from 0 to 1, or between the values given. */
+ (instancetype)sliderWithTarget:(id)target action:(SEL)action;
+ (instancetype)sliderWithValue:(double)value minValue:(double)minValue maxValue:(double)maxValue target:(id)target action:(SEL)action;

@property double minValue;
@property double maxValue;
@property double altIncrementValue;

@property NSInteger numberOfTickMarks;
@property NSTickMarkPosition tickMarkPosition;
@property BOOL allowsTickMarkValuesOnly;
@property CGFloat knobThickness;

- (void)setMinValue:(double)value;
- (void)setMaxValue:(double)value;
- (void)setAltIncrementValue:(double)value;

- (void)setNumberOfTickMarks:(NSInteger)number;
- (void)setTickMarkPosition:(NSTickMarkPosition)position;
- (void)setAllowsTickMarkValuesOnly:(BOOL)valuesOnly;
- (void)setKnobThickness:(CGFloat)thickness;

@property (readonly, getter=isVertical) NSInteger vertical;
- (void)setVertical:(BOOL)vertical API_AVAILABLE(macos(10.12));

- (NSInteger)indexOfTickMarkAtPoint:(NSPoint)point;

- (double)tickMarkValueAtIndex:(NSInteger)index;
- (double)closestTickMarkValueToValue:(double)value;

- (NSRect)rectOfTickMarkAtIndex:(NSInteger)index;

- (BOOL)acceptsFirstMouse:(NSEvent *)event;

@end

/* The value the slider's fill starts from (API 23); the minimum by default.
   Kept: the fill is drawn from the minimum. */
@interface NSSlider (MinkarNeutralValue)
@property double neutralValue API_AVAILABLE(macos(14.0));
@end
