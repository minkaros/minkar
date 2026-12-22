/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSCell.h>
#import <Foundation/NSNotification.h>
#import <AppKit/NSView.h>
#import <AppKit/NSText.h>
#import <AppKit/NSCell.h>

@class NSCell, NSFont, NSText, NSTextView;

/* API 25: the shape of a control's border (NSControl, "borderShape"). The
   public documentation names the cases in this order, not their values;
   these are the order of that page, written from the session's knowledge of
   it, without network access to fetch it; to be checked by the audit.
   MINKAR-INTERFACE-UNSOURCED */
typedef NS_ENUM(NSInteger, NSControlBorderShape) {
    NSControlBorderShapeAutomatic = 0,
    NSControlBorderShapeCapsule = 1,
    NSControlBorderShapeRoundedRectangle = 2,
    NSControlBorderShapeCircle = 3,
} API_AVAILABLE(macos(26.0));

APPKIT_EXPORT NSNotificationName const NSControlTextDidBeginEditingNotification NS_SWIFT_NAME(NSControl.textDidBeginEditingNotification);
APPKIT_EXPORT NSNotificationName const NSControlTextDidChangeNotification NS_SWIFT_NAME(NSControl.textDidChangeNotification);
APPKIT_EXPORT NSNotificationName const NSControlTextDidEndEditingNotification NS_SWIFT_NAME(NSControl.textDidEndEditingNotification);

@interface NSControl : NSView {
    id _cell;
    NSText *_currentEditor;
    BOOL _allowsExpansionToolTips;
}

+ (Class)cellClass;
+ (void)setCellClass:(Class)aClass;

@property (strong) __kindof NSCell *cell;

@property (assign) id target;
@property SEL action;
@property NSInteger tag;
@property (strong) NSFont *font;
@property (strong) NSImage *image;
@property NSTextAlignment alignment;
- (BOOL)isEnabled;
- (BOOL)isEditable;
- (BOOL)isSelectable;
- (BOOL)isScrollable;
- (BOOL)isBordered;
- (BOOL)isBezeled;
- (BOOL)isContinuous;
@property BOOL refusesFirstResponder;
@property (strong) id formatter;

@property (strong) id objectValue;
@property (copy) NSString *stringValue;
@property (strong) NSAttributedString *attributedStringValue;
@property int intValue;
@property float floatValue;
@property double doubleValue;
@property NSInteger integerValue;

@property (readonly, strong) id selectedCell;
- (NSInteger)selectedTag;

- (void)setCell:(NSCell *)cell;
- (void)setTarget:target;
- (void)setAction:(SEL)action;
- (void)setTag:(NSInteger)tag;
- (void)setFont:(NSFont *)font;
- (void)setImage:(NSImage *)image;
- (void)setAlignment:(NSTextAlignment)alignment;
- (void)setFloatingPointFormat:(BOOL)fpp left:(NSUInteger)left right:(NSUInteger)right;
- (void)setEnabled:(BOOL)flag;
- (void)setEditable:(BOOL)flag;
- (void)setSelectable:(BOOL)flag;
- (void)setScrollable:(BOOL)flag;
- (void)setBordered:(BOOL)flag;
- (void)setBezeled:(BOOL)flag;
- (void)setContinuous:(BOOL)flag;
- (void)setRefusesFirstResponder:(BOOL)flag;
- (void)setFormatter:(NSFormatter *)formatter;

- (void)setObjectValue:(id<NSCopying>)value;
- (void)setStringValue:(NSString *)value;
- (void)setIntValue:(int)value;
- (void)setIntegerValue:(NSInteger)value;
- (void)setFloatValue:(float)value;
- (void)setDoubleValue:(double)value;
- (void)setIntegerValue:(NSInteger)anInteger;
- (void)setAttributedStringValue:(NSAttributedString *)value;

- (void)takeObjectValueFrom:(id)sender;
- (void)takeStringValueFrom:(id)sender;
- (void)takeIntValueFrom:(id)sender;
- (void)takeFloatValueFrom:(id)sender;
- (void)takeDoubleValueFrom:(id)sender;
- (void)takeIntegerValueFrom:(id)sender;

- (void)selectCell:(NSCell *)cell;

- (void)drawCell:(NSCell *)cell;
- (void)drawCellInside:(NSCell *)cell;
- (void)updateCell:(NSCell *)cell;
- (void)updateCellInside:(NSCell *)cell;

- (void)performClick:sender;
- (BOOL)sendAction:(SEL)action to:target;

- (NSText *)currentEditor;
- (void)validateEditing;
- (BOOL)abortEditing;

- (void)calcSize;
- (void)sizeToFit;
/* The size the control's cell needs within size. */
- (NSSize)sizeThatFits:(NSSize)size;

@property NSLineBreakMode lineBreakMode;
@property NSWritingDirection baseWritingDirection;
@property BOOL usesSingleLineMode;
@property NSControlSize controlSize;
@property (getter=isHighlighted) BOOL highlighted;
@property BOOL allowsExpansionToolTips;
- (void)setNeedsDisplay;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isBezeled) BOOL bezeled;
@property (getter=isBordered) BOOL bordered;
@property (getter=isContinuous) BOOL continuous;
@property (getter=isEditable) BOOL editable;
@property (getter=isEnabled) BOOL enabled;
@property (getter=isScrollable) BOOL scrollable;
@property (getter=isSelectable) BOOL selectable;
/* The field editor's notifications, which a control handles. */
- (void)textDidBeginEditing:(NSNotification *)notification;
- (void)textDidChange:(NSNotification *)notification;
- (void)textDidEndEditing:(NSNotification *)notification;

@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSControl_delegate)
- (void)controlTextDidBeginEditing:(NSNotification *)note;
- (void)controlTextDidChange:(NSNotification *)note;
- (void)controlTextDidEndEditing:(NSNotification *)note;
@end
#endif

@protocol NSControlTextEditingDelegate <NSObject>
@optional
- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)selector;
- (BOOL)control:(NSControl *)control textShouldBeginEditing:(NSText *)fieldEditor;
- (BOOL)control:(NSControl *)control textShouldEndEditing:(NSText *)fieldEditor;
- (BOOL)control:(NSControl *)control didFailToFormatString:(NSString *)string errorDescription:(NSString *)error;
- (void)control:(NSControl *)control didFailToValidatePartialString:(NSString *)string errorDescription:(NSString *)error;
- (BOOL)control:(NSControl *)control isValidObject:(id)obj;

/* Minkar: also from the informal protocol. */
@optional
- (void)controlTextDidBeginEditing:(NSNotification *)note;
- (void)controlTextDidChange:(NSNotification *)note;
- (void)controlTextDidEndEditing:(NSNotification *)note;
@end

/* Minkar: the events the control's cell sends its action on. */
@interface NSControl (MinkarControlExtras)
- (NSInteger)sendActionOn:(NSInteger)mask;
@end

/* API 25: the shape of the control's border; automatic (the control's own
   shape for its style) by default. */
@interface NSControl (MinkarBorderShape)
@property NSControlBorderShape borderShape API_AVAILABLE(macos(26.0));
@end

/* API 25: how much of the tint a control shows. Its constants' values have
   no public source yet (UNSOURCED): the value an app sets is kept, and the
   control draws as with the automatic prominence. */
typedef NSInteger NSTintProminence API_AVAILABLE(macos(26.0));

@interface NSControl (MinkarTintProminence)
@property NSTintProminence tintProminence API_AVAILABLE(macos(26.0));
@end
