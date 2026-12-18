/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSActionCell.h>
#import <Foundation/NSDate.h>

@class NSColor, NSCalendar, NSLocale, NSTimeZone;

typedef NS_OPTIONS(NSUInteger, NSDatePickerElementFlags) {
    NSHourMinuteDatePickerElementFlag NS_SWIFT_UNAVAILABLE("Use NSDatePickerElementFlagHourMinute") = 0x000c,
    NSHourMinuteSecondDatePickerElementFlag NS_SWIFT_UNAVAILABLE("Use NSDatePickerElementFlagHourMinuteSecond") = 0x000e,
    NSTimeZoneDatePickerElementFlag NS_SWIFT_UNAVAILABLE("Use NSDatePickerElementFlagTimeZone") = 0x0010,
    NSYearMonthDatePickerElementFlag NS_SWIFT_UNAVAILABLE("Use NSDatePickerElementFlagYearMonth") = 0x00c0,
    NSYearMonthDayDatePickerElementFlag NS_SWIFT_UNAVAILABLE("Use NSDatePickerElementFlagYearMonthDay") = 0x00e0,
    NSEraDatePickerElementFlag NS_SWIFT_UNAVAILABLE("Use NSDatePickerElementFlagEra") = 0x0100,
    /* The names since API 12 (10.12). */
    NSDatePickerElementFlagHourMinute = NSHourMinuteDatePickerElementFlag,
    NSDatePickerElementFlagHourMinuteSecond = NSHourMinuteSecondDatePickerElementFlag,
    NSDatePickerElementFlagTimeZone = NSTimeZoneDatePickerElementFlag,
    NSDatePickerElementFlagYearMonth = NSYearMonthDatePickerElementFlag,
    NSDatePickerElementFlagYearMonthDay = NSYearMonthDayDatePickerElementFlag,
    NSDatePickerElementFlagEra = NSEraDatePickerElementFlag,
} NS_SWIFT_NAME(NSDatePicker.ElementFlags);

typedef NS_ENUM(NSUInteger, NSDatePickerMode) {
    NSSingleDateMode NS_SWIFT_UNAVAILABLE("Use NSDatePickerModeSingle") = 0,
    NSRangeDateMode NS_SWIFT_UNAVAILABLE("Use NSDatePickerModeRange") = 1,
    NSDatePickerModeSingle = NSSingleDateMode,
    NSDatePickerModeRange = NSRangeDateMode,
} NS_SWIFT_NAME(NSDatePicker.Mode);

typedef NS_ENUM(NSUInteger, NSDatePickerStyle) {
    NSTextFieldAndStepperDatePickerStyle NS_SWIFT_UNAVAILABLE("Use NSDatePickerStyleTextFieldAndStepper") = 0,
    NSClockAndCalendarDatePickerStyle NS_SWIFT_UNAVAILABLE("Use NSDatePickerStyleClockAndCalendar") = 1,
    NSTextFieldDatePickerStyle NS_SWIFT_UNAVAILABLE("Use NSDatePickerStyleTextField") = 2,
    NSDatePickerStyleTextFieldAndStepper = NSTextFieldAndStepperDatePickerStyle,
    NSDatePickerStyleClockAndCalendar = NSClockAndCalendarDatePickerStyle,
    NSDatePickerStyleTextField = NSTextFieldDatePickerStyle,
} NS_SWIFT_NAME(NSDatePicker.Style);

@interface NSDatePickerCell : NSActionCell {
    id _delegate;
    NSDatePickerElementFlags _elements;
    NSDatePickerMode _mode;
    NSDatePickerStyle _style;
    NSCalendar *_calendar;
    NSLocale *_locale;
    NSDate *_minDate;
    NSDate *_maxDate;
    NSTimeZone *_timeZone;
    BOOL _drawsBackground;
    NSColor *_backgroundColor;
    NSColor *_textColor;
    NSTimeInterval _timeInterval;
    NSUInteger _selectedUnit;
    BOOL _isUpHighlighted;
    BOOL _isDownHighlighted;
}

@property (assign) id delegate;

@property NSDatePickerElementFlags datePickerElements;
@property NSDatePickerMode datePickerMode;
@property NSDatePickerStyle datePickerStyle;

@property (strong) NSCalendar *calendar;
@property (strong) NSLocale *locale;
@property (strong) NSDate *minDate;
@property (strong) NSDate *maxDate;

@property (strong) NSDate *dateValue;
@property NSTimeInterval timeInterval;
@property (strong) NSTimeZone *timeZone;

@property BOOL drawsBackground;
@property (strong) NSColor *backgroundColor;
@property (strong) NSColor *textColor;

- (void)setDelegate:delegate;

- (void)setDatePickerElements:(NSDatePickerElementFlags)elements;
- (void)setDatePickerMode:(NSDatePickerMode)mode;
- (void)setDatePickerStyle:(NSDatePickerStyle)style;

- (void)setCalendar:(NSCalendar *)calendar;
- (void)setLocale:(NSLocale *)locale;
- (void)setMinDate:(NSDate *)date;
- (void)setMaxDate:(NSDate *)date;

- (void)setDateValue:(NSDate *)date;
- (void)setTimeInterval:(NSTimeInterval)interval;
- (void)setTimeZone:(NSTimeZone *)timeZone;

- (void)setDrawsBackground:(BOOL)flag;
- (void)setBackgroundColor:(NSColor *)color;
- (void)setTextColor:(NSColor *)color;

@end

/* Minkar: the formal protocol of the methods below, with its public name. */
@protocol NSDatePickerCellDelegate <NSObject>
@optional
- (void)datePickerCell:(NSDatePickerCell *)datePickerCell validateProposedDateValue:(NSDate **)dateValue timeInterval:(NSTimeInterval *)timeInterval;
@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSDatePickerCellDelegate)
- (void)datePickerCell:(NSDatePickerCell *)datePickerCell validateProposedDateValue:(NSDate **)dateValue timeInterval:(NSTimeInterval *)timeInterval;
@end
#endif
