/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSControl.h>
#import <AppKit/NSButtonCell.h>

@class NSImageSymbolConfiguration;

@interface NSButton : NSControl

/* A push button (rounded bezel), with a title, an image, or both; a
   checkbox; a radio button. Sized to fit. */
+ (instancetype)buttonWithTitle:(NSString *)title image:(NSImage *)image target:(id)target action:(SEL)action;
+ (instancetype)buttonWithTitle:(NSString *)title target:(id)target action:(SEL)action;
+ (instancetype)buttonWithImage:(NSImage *)image target:(id)target action:(SEL)action;
+ (instancetype)checkboxWithTitle:(NSString *)title target:(id)target action:(SEL)action;
+ (instancetype)radioButtonWithTitle:(NSString *)title target:(id)target action:(SEL)action;

- (BOOL)isTransparent;
@property (copy) NSString *keyEquivalent;
@property NSUInteger keyEquivalentModifierMask;
@property (strong) NSImage *image;
@property NSCellImagePosition imagePosition;
@property (copy) NSString *title;
@property NSControlStateValue state;
@property BOOL allowsMixedState;
@property (strong) NSSound *sound;

@property NSBezelStyle bezelStyle;
@property (copy) NSString *alternateTitle;
@property (strong) NSImage *alternateImage;
@property (strong) NSAttributedString *attributedTitle;
@property (strong) NSAttributedString *attributedAlternateTitle;
@property BOOL showsBorderOnlyWhileMouseInside;
- (void)getPeriodicDelay:(float *)delay interval:(float *)interval;

- (void)setTransparent:(BOOL)value;
- (void)setKeyEquivalent:(NSString *)value;
- (void)setKeyEquivalentModifierMask:(NSUInteger)value;
- (void)setImage:(NSImage *)value;
- (void)setImagePosition:(NSCellImagePosition)value;
- (void)setTitle:(NSString *)value;
- (void)setState:(NSControlStateValue)value;
- (void)setNextState;
- (void)setAllowsMixedState:(BOOL)value;
- (void)setSound:(NSSound *)value;

- (void)setBezelStyle:(NSBezelStyle)value;
- (void)setAlternateTitle:(NSString *)value;
- (void)setAlternateImage:(NSImage *)value;
- (void)setAttributedTitle:(NSAttributedString *)value;
- (void)setAttributedAlternateTitle:(NSAttributedString *)value;
- (void)setShowsBorderOnlyWhileMouseInside:(BOOL)value;
- (void)setPeriodicDelay:(float)delay interval:(float)interval;

- (void)setButtonType:(NSButtonType)value;
- (void)setTitleWithMnemonic:(NSString *)value;

- (void)highlight:(BOOL)value;
- (BOOL)performKeyEquivalent:(NSEvent *)event;
- (void)performClick:sender;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isTransparent) BOOL transparent;
@end

/* Minkar: the image's scaling, the cell's (API 10.5). */
/* API 19: the levels a multi-level accelerator button has (2 to 5). Without
   a pressure-sensitive trackpad a click is level 1; the value is kept. */
@interface NSButton (MinkarAcceleratorLevel)
@property NSInteger maxAcceleratorLevel API_AVAILABLE(macos(10.10.3));
@end

@interface NSButton (MinkarImageScaling)
@property NSImageScaling imageScaling;
@end

/* API 10.14: the color the button's template image is drawn in; nil for
   the default. */
@interface NSButton (MinkarContentTint)
@property (copy) NSColor *contentTintColor;
@end

/* API 19 (10.12.2): the color of the button's bezel, for the bordered
   styles that draw a face; nil for the style's own. */
@interface NSButton (MinkarBezelColor)
@property (copy) NSColor *bezelColor API_AVAILABLE(macos(10.12.2));
/* API 20: the point size, weight and scale a system symbol is sized and
   drawn with; nil, the button's font sizes it. */
@property (copy) NSImageSymbolConfiguration *symbolConfiguration API_AVAILABLE(macos(11.0));
@end

/* API 10.12: whether the image, to the left or right of the title, sits
   next to it, the two placed together as the title's alignment says (YES),
   or at the edge of the button as the image position says (NO, the
   default). */
@interface NSButton (MinkarImageHugsTitle)
@property BOOL imageHugsTitle API_AVAILABLE(macos(10.12));
@end

/* API 19 (10.15): whether the button's action is destructive; NO by
   default. */
@interface NSButton (MinkarDestructiveAction)
@property BOOL hasDestructiveAction API_AVAILABLE(macos(10.15));
@end
