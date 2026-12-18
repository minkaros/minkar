/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSActionCell.h>
#import <AppKit/NSImageCell.h>

@class NSSound;

enum {
    NSNoCellMask = 0x00,
    NSContentsCellMask = 0x01,
    NSPushInCellMask = 0x02,
    NSChangeGrayCellMask = 0x04,
    NSChangeBackgroundCellMask = 0x08,
};

typedef NS_ENUM(NSUInteger, NSButtonType) {
    NSButtonTypeMomentaryLight = 0,
    NSButtonTypePushOnPushOff = 1,
    NSButtonTypeToggle = 2,
    NSButtonTypeSwitch = 3,
    NSButtonTypeRadio = 4,
    NSButtonTypeMomentaryChange = 5,
    NSButtonTypeOnOff = 6,
    NSButtonTypeMomentaryPushIn = 7,
    NSButtonTypeAccelerator = 8,
    NSButtonTypeMultiLevelAccelerator = 9,
    NSMomentaryLightButton NS_SWIFT_UNAVAILABLE("Use NSButtonTypeMomentaryLight") = 0,
    NSPushOnPushOffButton NS_SWIFT_UNAVAILABLE("Use NSButtonTypePushOnPushOff") = 1,
    NSToggleButton NS_SWIFT_UNAVAILABLE("Use NSButtonTypeToggle") = 2,
    NSSwitchButton NS_SWIFT_UNAVAILABLE("Use NSButtonTypeSwitch") = 3,
    NSRadioButton NS_SWIFT_UNAVAILABLE("Use NSButtonTypeRadio") = 4,
    NSMomentaryChangeButton NS_SWIFT_UNAVAILABLE("Use NSButtonTypeMomentaryChange") = 5,
    NSOnOffButton NS_SWIFT_UNAVAILABLE("Use NSButtonTypeOnOff") = 6,
    NSMomentaryPushInButton NS_SWIFT_UNAVAILABLE("Use NSButtonTypeMomentaryPushIn") = 7,
    // deprecated values
    NSMomentaryPushButton NS_SWIFT_UNAVAILABLE("Use NSButtonTypeMomentaryLight") = 0,
    NSMomentaryLight NS_SWIFT_UNAVAILABLE("Use NSButtonTypeMomentaryPushIn") = 7
} NS_SWIFT_NAME(NSButton.ButtonType);

typedef NS_ENUM(NSUInteger, NSBezelStyle) {
    NSRoundedBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleRounded") = 1,
    NSRegularSquareBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleRegularSquare") = 2,
    NSThickSquareBezelStyle NS_SWIFT_NAME(thickSquare) = 3,
    NSThickerSquareBezelStyle NS_SWIFT_NAME(thickerSquare) = 4,
    NSDisclosureBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleDisclosure") = 5,
    NSShadowlessSquareBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleShadowlessSquare") = 6,
    NSCircularBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleCircular") = 7,
    NSTexturedSquareBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleTexturedSquare") = 8,
    NSHelpButtonBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleHelpButton") = 9,
    NSSmallSquareBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleSmallSquare") = 10,
    NSTexturedRoundedBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleTexturedRounded") = 11,
    NSRoundRectBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleRoundRect") = 12,
    NSRecessedBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleRecessed") = 13,
    NSRoundedDisclosureBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleRoundedDisclosure") = 14,
    NSInlineBezelStyle NS_SWIFT_UNAVAILABLE("Use NSBezelStyleInline") = 15,
    /* The names of API 19. */
    NSBezelStyleRounded = 1,
    NSBezelStyleRegularSquare = 2,
    NSBezelStyleDisclosure = 5,
    NSBezelStyleShadowlessSquare = 6,
    NSBezelStyleCircular = 7,
    NSBezelStyleTexturedSquare = 8,
    NSBezelStyleHelpButton = 9,
    NSBezelStyleSmallSquare = 10,
    NSBezelStyleTexturedRounded = 11,
    NSBezelStyleRoundRect = 12,
    NSBezelStyleRecessed = 13,
    NSBezelStyleRoundedDisclosure = 14,
    NSBezelStyleInline = 15,
    /* API 23's names for two of them (the public documentation's renames). */
    NSBezelStylePush = NSBezelStyleRounded,
    NSBezelStyleFlexiblePush = NSBezelStyleRegularSquare,
} NS_SWIFT_NAME(NSButton.BezelStyle);

typedef enum {
    NSGradientNone = 0,
    NSGradientConcaveWeak = 1,
    NSGradientConcaveStrong = 2,
    NSGradientConvexWeak = 3,
    NSGradientConvexStrong = 4,
} NSGradientType;

@interface NSButtonCell : NSActionCell {
    NSImage *_normalImage;
    NSString *_alternateTitle;
    NSImage *_alternateImage;
    int _imagePosition;
    unsigned _highlightsBy : 4;
    unsigned _showsStateBy : 4;
    NSBezelStyle _bezelStyle;
    BOOL _isTransparent;
    BOOL _imageDimsWhenDisabled;
    NSString *_keyEquivalent;
    unsigned _keyEquivalentModifierMask;
    BOOL _showsBorderOnlyWhileMouseInside;
    NSSound *_sound;
    NSGradientType _gradientType;
    NSImageScaling _imageScaling;
    NSFont *_keyEquivalentFont;
    NSColor *_backgroundColor;
    float _periodicDelay, _periodicInterval;
}

- (BOOL)isTransparent;
@property (copy) NSString *keyEquivalent;
@property NSCellImagePosition imagePosition;
@property (copy) NSString *title;
@property (copy) NSString *alternateTitle;
@property (strong) NSImage *alternateImage;
@property (strong) NSAttributedString *attributedTitle;
@property (strong) NSAttributedString *attributedAlternateTitle;
@property NSInteger highlightsBy;
@property NSInteger showsStateBy;
@property BOOL imageDimsWhenDisabled;
@property NSEventModifierFlags keyEquivalentModifierMask;
@property NSBezelStyle bezelStyle;
@property BOOL showsBorderOnlyWhileMouseInside;
@property (strong) NSSound *sound;
@property NSGradientType gradientType;
@property NSImageScaling imageScaling;
@property (readonly, getter=isOpaque) BOOL opaque;
@property (strong) NSFont *keyEquivalentFont;
@property (strong) NSColor *backgroundColor;
- (void)getPeriodicDelay:(float *)delay interval:(float *)interval;

- (void)setTransparent:(BOOL)flag;
- (void)setKeyEquivalent:(NSString *)keyEquivalent;
- (void)setImagePosition:(NSCellImagePosition)position;
- (void)setTitle:(NSString *)title;
- (void)setAlternateTitle:(NSString *)title;
- (void)setAlternateImage:(NSImage *)image;
- (void)setAttributedTitle:(NSAttributedString *)title;
- (void)setAttributedAlternateTitle:(NSAttributedString *)title;
- (void)setHighlightsBy:(NSInteger)type;
- (void)setShowsStateBy:(NSInteger)type;
- (void)setImageDimsWhenDisabled:(BOOL)flag;
- (void)setKeyEquivalentModifierMask:(NSEventModifierFlags)mask;
- (void)setBezelStyle:(NSBezelStyle)bezelStyle;
- (void)setButtonType:(NSButtonType)buttonType;
- (void)setShowsBorderOnlyWhileMouseInside:(BOOL)show;
- (void)setSound:(NSSound *)sound;
- (void)setGradientType:(NSGradientType)value;
- (void)setBackgroundColor:(NSColor *)value;
- (void)setImageScaling:(NSImageScaling)value;
- (void)setKeyEquivalentFont:(NSFont *)value;
- (void)setKeyEquivalentFont:(NSString *)value size:(CGFloat)size;
- (void)setPeriodicDelay:(float)delay interval:(float)interval;

- (void)performClick:sender;

- (void)drawBezelWithFrame:(NSRect)rect inView:(NSView *)view;
- (void)drawImage:(NSImage *)image withFrame:(NSRect)rect inView:(NSView *)view;
- (NSRect)drawTitle:(NSAttributedString *)title withFrame:(NSRect)rect inView:(NSView *)view;

- (void)mouseEntered:(NSEvent *)event;
- (void)mouseExited:(NSEvent *)event;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isTransparent) BOOL transparent;
@end
