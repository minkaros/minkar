/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/Foundation.h>
#import <AppKit/AppKitExport.h>
#import <ApplicationServices/ApplicationServices.h>

@class NSImage, NSColorSpace, NSAppearance;
@class NSPasteboard;

typedef NSString *NSColorName NS_SWIFT_NAME(NSColor.Name);

typedef NS_ENUM(NSInteger, NSColorType) {
    NSColorTypeComponentBased = 0,
    NSColorTypePattern = 1,
    NSColorTypeCatalog = 2,
};

/* Posted when the system's colors (the appearance's) or the control tint change. */
APPKIT_EXPORT NSString *const NSSystemColorsDidChangeNotification;
APPKIT_EXPORT NSNotificationName const NSControlTintDidChangeNotification NS_SWIFT_NAME(NSControl.tintDidChangeNotification);

@interface NSColor : NSObject <NSCopying, NSSecureCoding>

@property (class, readonly, strong) NSColor *highlightColor;
@property (class, readonly, strong) NSColor *shadowColor;
@property (class, readonly, strong) NSColor *gridColor;

@property (class, readonly, strong) NSColor *alternateSelectedControlColor;
@property (class, readonly, strong) NSColor *alternateSelectedControlTextColor;
@property (class, readonly, strong) NSColor *controlColor;
@property (class, readonly, strong) NSColor *secondarySelectedControlColor;
@property (class, readonly, strong) NSColor *selectedControlColor;
@property (class, readonly, strong) NSColor *controlTextColor;
@property (class, readonly, strong) NSColor *selectedControlTextColor;
@property (class, readonly, strong) NSColor *disabledControlTextColor;
@property (class, readonly, strong) NSColor *controlBackgroundColor;
@property (class, readonly, strong) NSColor *controlDarkShadowColor;
@property (class, readonly, strong) NSColor *controlHighlightColor;
@property (class, readonly, strong) NSColor *controlLightHighlightColor;
@property (class, readonly, strong) NSColor *controlShadowColor;
+ (NSArray *)controlAlternatingRowBackgroundColors;

@property (class, readonly, strong) NSColor *keyboardFocusIndicatorColor;
@property (class, readonly, strong) NSColor *controlAccentColor;
@property (class, readonly) NSUInteger currentControlTint; /* an NSControlTint (NSCell.h) */

/* Colors of the system palette (System.clr), API 19 and before. */
@property (class, readonly, strong) NSColor *labelColor;
@property (class, readonly, strong) NSColor *secondaryLabelColor;
@property (class, readonly, strong) NSColor *tertiaryLabelColor;
@property (class, readonly, strong) NSColor *quaternaryLabelColor;
@property (class, readonly, strong) NSColor *placeholderTextColor;
@property (class, readonly, strong) NSColor *linkColor;
@property (class, readonly, strong) NSColor *findHighlightColor;
@property (class, readonly, strong) NSColor *underPageBackgroundColor;
@property (class, readonly, strong) NSColor *windowFrameTextColor;
@property (class, readonly, strong) NSColor *separatorColor;
@property (class, readonly, strong) NSColor *selectedContentBackgroundColor;
@property (class, readonly, strong) NSColor *unemphasizedSelectedContentBackgroundColor;
@property (class, readonly, strong) NSColor *unemphasizedSelectedTextColor;
@property (class, readonly, strong) NSColor *unemphasizedSelectedTextBackgroundColor;
@property (class, readonly, strong) NSColor *systemRedColor;
@property (class, readonly, strong) NSColor *systemOrangeColor;
@property (class, readonly, strong) NSColor *systemYellowColor;
@property (class, readonly, strong) NSColor *systemGreenColor;
@property (class, readonly, strong) NSColor *systemTealColor;
@property (class, readonly, strong) NSColor *systemMintColor;
@property (class, readonly, strong) NSColor *systemCyanColor;
@property (class, readonly, strong) NSColor *textInsertionPointColor;
@property (class, readonly, copy) NSArray *alternatingContentBackgroundColors;
@property (class, readonly, strong) NSColor *systemBlueColor;
@property (class, readonly, strong) NSColor *systemIndigoColor;
@property (class, readonly, strong) NSColor *systemPurpleColor;
/* Minkar (API 23): fills for shapes and controls over the content, from
   the most to the least visible. Atlas's own values: its label color, in
   light and in dark, with an alpha of 0.20, 0.16, 0.12, 0.08 and 0.05. */
@property (class, readonly, strong) NSColor *systemFillColor API_AVAILABLE(macos(14.0));
@property (class, readonly, strong) NSColor *secondarySystemFillColor API_AVAILABLE(macos(14.0));
@property (class, readonly, strong) NSColor *tertiarySystemFillColor API_AVAILABLE(macos(14.0));
@property (class, readonly, strong) NSColor *quaternarySystemFillColor API_AVAILABLE(macos(14.0));
@property (class, readonly, strong) NSColor *quinarySystemFillColor API_AVAILABLE(macos(14.0));
@property (class, readonly, strong) NSColor *systemPinkColor;
@property (class, readonly, strong) NSColor *systemBrownColor;
@property (class, readonly, strong) NSColor *systemGrayColor;

@property (class, readonly, strong) NSColor *textColor;
@property (class, readonly, strong) NSColor *textBackgroundColor;
@property (class, readonly, strong) NSColor *selectedTextColor;
@property (class, readonly, strong) NSColor *selectedTextBackgroundColor;

@property (class, readonly, strong) NSColor *headerColor;
@property (class, readonly, strong) NSColor *headerTextColor;

@property (class, readonly, strong) NSColor *scrollBarColor;
@property (class, readonly, strong) NSColor *knobColor;
@property (class, readonly, strong) NSColor *selectedKnobColor;

@property (class, readonly, strong) NSColor *windowBackgroundColor;
@property (class, readonly, strong) NSColor *windowFrameColor;

@property (class, readonly, strong) NSColor *selectedMenuItemColor;
@property (class, readonly, strong) NSColor *selectedMenuItemTextColor;

// private
@property (class, readonly, strong) NSColor *mainMenuBarColor;
@property (class, readonly, strong) NSColor *menuBackgroundColor;
@property (class, readonly, strong) NSColor *menuItemTextColor;

@property (class, readonly, strong) NSColor *clearColor;

@property (class, readonly, strong) NSColor *blackColor;
@property (class, readonly, strong) NSColor *blueColor;
@property (class, readonly, strong) NSColor *brownColor;
@property (class, readonly, strong) NSColor *cyanColor;
@property (class, readonly, strong) NSColor *darkGrayColor;
@property (class, readonly, strong) NSColor *grayColor;
@property (class, readonly, strong) NSColor *greenColor;
@property (class, readonly, strong) NSColor *lightGrayColor;
@property (class, readonly, strong) NSColor *magentaColor;
@property (class, readonly, strong) NSColor *orangeColor;
@property (class, readonly, strong) NSColor *purpleColor;
@property (class, readonly, strong) NSColor *redColor;
@property (class, readonly, strong) NSColor *whiteColor;
@property (class, readonly, strong) NSColor *yellowColor;

+ (NSColor *)colorWithDeviceWhite:(CGFloat)white alpha:(CGFloat)alpha;
+ (NSColor *)colorWithDeviceRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
+ (NSColor *)colorWithDeviceHue:(CGFloat)hue saturation:(CGFloat)saturation brightness:(CGFloat)brightness alpha:(CGFloat)alpha;
+ (NSColor *)colorWithDeviceCyan:(CGFloat)cyan magenta:(CGFloat)magenta yellow:(CGFloat)yellow black:(CGFloat)black alpha:(CGFloat)alpha;

+ (NSColor *)colorWithCalibratedWhite:(CGFloat)white alpha:(CGFloat)alpha;
+ (NSColor *)colorWithCalibratedRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
+ (NSColor *)colorWithCalibratedHue:(CGFloat)hue saturation:(CGFloat)saturation brightness:(CGFloat)brightness alpha:(CGFloat)alpha;

/* In sRGB (RGB and HSB), generic gray with a gamma of 2.2 (white), or the
   space given. */
+ (NSColor *)colorWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
+ (NSColor *)colorWithSRGBRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
+ (NSColor *)colorWithDisplayP3Red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
+ (NSColor *)colorWithHue:(CGFloat)hue saturation:(CGFloat)saturation brightness:(CGFloat)brightness alpha:(CGFloat)alpha;
+ (NSColor *)colorWithColorSpace:(NSColorSpace *)space hue:(CGFloat)hue saturation:(CGFloat)saturation brightness:(CGFloat)brightness alpha:(CGFloat)alpha;
+ (NSColor *)colorWithWhite:(CGFloat)white alpha:(CGFloat)alpha;
+ (NSColor *)colorWithGenericGamma22White:(CGFloat)white alpha:(CGFloat)alpha;
+ (NSColor *)colorWithColorSpace:(NSColorSpace *)space components:(const CGFloat *)components count:(NSInteger)numberOfComponents;
+ (NSColor *)colorWithCGColor:(CGColorRef)cgColor;

+ (NSColor *)colorWithCatalogName:(NSString *)catalogName colorName:(NSString *)colorName;
/* A color set of the bundle's asset catalog (the main bundle's when nil),
   with its dark appearance's color when it has one; nil when it has none. */
+ (NSColor *)colorNamed:(NSColorName)name bundle:(NSBundle *)bundle API_AVAILABLE(macos(10.13));
+ (NSColor *)colorNamed:(NSColorName)name API_AVAILABLE(macos(10.13));
/* A color the block gives for each appearance (API 19); name may be nil. */
+ (NSColor *)colorWithName:(NSColorName)name dynamicProvider:(NSColor *(^)(NSAppearance *appearance))dynamicProvider;

+ (NSColor *)colorFromPasteboard:(NSPasteboard *)pasteboard;

+ (NSColor *)colorWithPatternImage:(NSImage *)image;

@property (readonly, copy) NSString *colorSpaceName;

@property (readonly) NSInteger numberOfComponents;
- (void)getComponents:(CGFloat *)components;

- (void)getWhite:(CGFloat *)white alpha:(CGFloat *)alpha;
- (void)getRed:(CGFloat *)red green:(CGFloat *)green blue:(CGFloat *)blue alpha:(CGFloat *)alpha;
- (void)getHue:(CGFloat *)hue saturation:(CGFloat *)saturation brightness:(CGFloat *)brightness alpha:(CGFloat *)alpha;
- (void)getCyan:(CGFloat *)cyan magenta:(CGFloat *)magenta yellow:(CGFloat *)yellow black:(CGFloat *)black alpha:(CGFloat *)alpha;

@property (readonly) CGFloat whiteComponent;

@property (readonly) CGFloat redComponent;
@property (readonly) CGFloat greenComponent;
@property (readonly) CGFloat blueComponent;

@property (readonly) CGFloat hueComponent;
@property (readonly) CGFloat saturationComponent;
@property (readonly) CGFloat brightnessComponent;

@property (readonly) CGFloat cyanComponent;
@property (readonly) CGFloat magentaComponent;
@property (readonly) CGFloat yellowComponent;
@property (readonly) CGFloat blackComponent;

@property (readonly) CGFloat alphaComponent;

- (NSColor *)colorWithAlphaComponent:(CGFloat)alpha;

@property (readonly) NSColorType type;
/* A catalog color's catalog and color names, and a pattern color's
   image. Each is only for a color of its type (NSColorTypeCatalog,
   NSColorTypePattern); asked of any other color, it raises
   NSInternalInconsistencyException. */
@property (readonly, copy) NSString *catalogNameComponent;
@property (readonly, copy) NSString *colorNameComponent;
@property (readonly, strong) NSImage *patternImage;
/* API 19: the color with a system effect (pressed, disabled...) applied.
   The effects' values have no public source yet (UNSOURCED): the color
   comes back unchanged, and the first call says so. */
- (NSColor *)colorWithSystemEffect:(NSInteger)systemEffect API_AVAILABLE(macos(10.14));
- (NSColor *)colorUsingType:(NSColorType)type;
/* Nil for colors that have no components (patterns, catalog colors whose
   color has none). */
@property (readonly, strong) NSColorSpace *colorSpace;
- (NSColor *)colorUsingColorSpace:(NSColorSpace *)space;
/* Valid as long as the color, or the current autorelease pool for colors
   that are converted to get one. */
@property (readonly) CGColorRef CGColor;

- (NSColor *)colorUsingColorSpaceName:(NSString *)colorSpace;
- (NSColor *)colorUsingColorSpaceName:(NSString *)colorSpace device:(NSDictionary *)device;

- (NSColor *)blendedColorWithFraction:(CGFloat)fraction ofColor:(NSColor *)color;
- (NSColor *)shadowWithLevel:(CGFloat)level;
- (NSColor *)highlightWithLevel:(CGFloat)level;

- (void)set;
- (void)setStroke;
- (void)setFill;

- (void)drawSwatchInRect:(NSRect)rect;

- (void)writeToPasteboard:(NSPasteboard *)pasteboard;

@end

/* Minkar: read from and written to a pasteboard by its types. */
#import <AppKit/NSPasteboard.h>
@interface NSColor (NSPasteboardSupport) <NSPasteboardWriting, NSPasteboardReading>
@end

@class CIColor;

/* Core Image's colors (API 19, 10.4): the color with the CIColor's color
   space and components. */
@interface NSColor (NSQuartzCoreAdditions)
+ (NSColor *)colorWithCIColor:(CIColor *)color;
@end

/* A Core Image color with the NSColor's color space and components (a
   color of a named catalog, or a pattern, by its RGB). */
#import <CoreImage/CIColor.h>
@interface CIColor (NSAppKitAdditions)
- (instancetype)initWithColor:(NSColor *)color;
@end
