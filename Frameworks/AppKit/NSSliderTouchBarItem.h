// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

#import <AppKit/NSTouchBar.h>

@class NSSlider, NSImage;

NS_ASSUME_NONNULL_BEGIN

/* A Touch Bar item holding a slider: its value, label, widths and what
   it sends. Minkar shows no Touch Bar; the item keeps its data. */
@interface NSSliderTouchBarItem : NSTouchBarItem
@property (strong) NSSlider *slider;
@property double doubleValue;
@property CGFloat minimumSliderWidth;
@property CGFloat maximumSliderWidth;
@property (nullable, copy) NSString *label;
@property (nullable, strong) id minimumValueAccessory;
@property (nullable, strong) id maximumValueAccessory;
@property CGFloat valueAccessoryWidth;
@property (nullable, weak) id target;
@property (nullable) SEL action;
@property (readwrite, copy, null_resettable) NSString *customizationLabel;
@end

NS_ASSUME_NONNULL_END
