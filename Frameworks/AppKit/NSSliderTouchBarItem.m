// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

#import <AppKit/NSSliderTouchBarItem.h>
#import <AppKit/NSSlider.h>

/* The item's value is its slider's; the slider is made with the item. */
@implementation NSSliderTouchBarItem {
    NSSlider *_slider;
    CGFloat _minimumSliderWidth, _maximumSliderWidth, _valueAccessoryWidth;
    NSString *_label, *_customizationLabel;
    id _minimumValueAccessory, _maximumValueAccessory;
    id _target;
    SEL _action;
}

- (instancetype)initWithIdentifier:(NSTouchBarItemIdentifier)identifier {
    if ((self = [super initWithIdentifier:identifier]) != nil)
        _slider = [[NSSlider alloc] initWithFrame:NSZeroRect];
    return self;
}

- (void)dealloc {
    [_slider release];
    [_label release];
    [_customizationLabel release];
    [_minimumValueAccessory release];
    [_maximumValueAccessory release];
    [super dealloc];
}

- (NSSlider *)slider { return _slider; }
- (void)setSlider:(NSSlider *)value {
    [value retain];
    [_slider release];
    _slider = value;
}

- (double)doubleValue { return [_slider doubleValue]; }
- (void)setDoubleValue:(double)value { [_slider setDoubleValue:value]; }

- (CGFloat)minimumSliderWidth { return _minimumSliderWidth; }
- (void)setMinimumSliderWidth:(CGFloat)value { _minimumSliderWidth = value; }
- (CGFloat)maximumSliderWidth { return _maximumSliderWidth; }
- (void)setMaximumSliderWidth:(CGFloat)value { _maximumSliderWidth = value; }
- (CGFloat)valueAccessoryWidth { return _valueAccessoryWidth; }
- (void)setValueAccessoryWidth:(CGFloat)value { _valueAccessoryWidth = value; }

- (NSString *)label { return _label; }
- (void)setLabel:(NSString *)value {
    value = [value copy];
    [_label release];
    _label = value;
}

- (id)minimumValueAccessory { return _minimumValueAccessory; }
- (void)setMinimumValueAccessory:(id)value {
    [value retain];
    [_minimumValueAccessory release];
    _minimumValueAccessory = value;
}

- (id)maximumValueAccessory { return _maximumValueAccessory; }
- (void)setMaximumValueAccessory:(id)value {
    [value retain];
    [_maximumValueAccessory release];
    _maximumValueAccessory = value;
}

- (id)target { return _target; }
- (void)setTarget:(id)value { _target = value; }
- (SEL)action { return _action; }
- (void)setAction:(SEL)value { _action = value; }

/* Unset, it is the label, or empty. */
- (NSString *)customizationLabel { return _customizationLabel ?: (_label ?: @""); }
- (void)setCustomizationLabel:(NSString *)value {
    value = [value copy];
    [_customizationLabel release];
    _customizationLabel = value;
}

@end
