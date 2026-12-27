/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/Foundation.h>
#import <ApplicationServices/ApplicationServices.h>
#import <AppKit/NSCell.h>

@class NSFontDescriptor;

// Provides an extendable translation scheme for apps that use non-standard fonts in UI elements
@interface NSNibFontNameTranslator : NSObject {
}

- (NSString *)translateToNibFontName:(NSString *)fontName;
- (NSString *)translateFromNibFontName:(NSString *)fontName;

@end

typedef NSUInteger NSGlyph;

enum {
    NSNullGlyph = 0,
    NSControlGlyph = 0xFFFFFF,
};

typedef enum {
    NSNativeShortGlyphPacking,
} NSMultibyteGlyphPacking;

typedef enum {
    NSFontDefaultRenderingMode,
    NSFontAntialiasedRenderingMode,
    NSFontIntegerAdvancementsRenderingMode,
    NSFontAntialiasedIntegerAdvancementsRenderingMode,
} NSFontRenderingMode;

/* A weight from -1 (lightest) to 1 (heaviest), 0 regular. */
typedef CGFloat NSFontWeight NS_TYPED_EXTENSIBLE_ENUM NS_SWIFT_NAME(NSFont.Weight);
APPKIT_EXPORT const NSFontWeight NSFontWeightUltraLight;
APPKIT_EXPORT const NSFontWeight NSFontWeightThin;
APPKIT_EXPORT const NSFontWeight NSFontWeightLight;
APPKIT_EXPORT const NSFontWeight NSFontWeightRegular;
APPKIT_EXPORT const NSFontWeight NSFontWeightMedium;
APPKIT_EXPORT const NSFontWeight NSFontWeightSemibold;
APPKIT_EXPORT const NSFontWeight NSFontWeightBold;
APPKIT_EXPORT const NSFontWeight NSFontWeightHeavy;
APPKIT_EXPORT const NSFontWeight NSFontWeightBlack;

/* Posted when the set of fonts installed changes. */
APPKIT_EXPORT NSString *const NSFontSetChangedNotification;

@interface NSFont : NSObject <NSCopying, NSSecureCoding> {
    NSString *_name;
    CGFloat _pointSize;
    CGFloat _matrix[6];
    NSStringEncoding _encoding;

    CGFontRef _cgFont;
    CTFontRef _ctFont;
}

@property (class, readonly) CGFloat systemFontSize;
@property (class, readonly) CGFloat smallSystemFontSize;
@property (class, readonly) CGFloat labelFontSize;
+ (CGFloat)systemFontSizeForControlSize:(NSControlSize)size;

+ (NSFont *)boldSystemFontOfSize:(CGFloat)size;
+ (NSFont *)controlContentFontOfSize:(CGFloat)size;

+ (NSFont *)labelFontOfSize:(CGFloat)size;
+ (NSFont *)menuFontOfSize:(CGFloat)size;
+ (NSFont *)menuBarFontOfSize:(CGFloat)size;

+ (NSFont *)messageFontOfSize:(CGFloat)size;
+ (NSFont *)paletteFontOfSize:(CGFloat)size;
+ (NSFont *)systemFontOfSize:(CGFloat)size;
/* The system font's face nearest the weight. Digits of the
   monospaced-digit font have one width; the monospaced font is the
   system's fixed-pitch one. */
+ (NSFont *)systemFontOfSize:(CGFloat)fontSize weight:(NSFontWeight)weight;
+ (NSFont *)monospacedDigitSystemFontOfSize:(CGFloat)fontSize weight:(NSFontWeight)weight;
+ (NSFont *)monospacedSystemFontOfSize:(CGFloat)fontSize weight:(NSFontWeight)weight;
+ (NSFont *)titleBarFontOfSize:(CGFloat)size;
+ (NSFont *)toolTipsFontOfSize:(CGFloat)size;
+ (NSFont *)userFontOfSize:(CGFloat)size;
+ (NSFont *)userFixedPitchFontOfSize:(CGFloat)size;

+ (void)setUserFont:(NSFont *)value;
+ (void)setUserFixedPitchFont:(NSFont *)value;

+ (NSFont *)fontWithName:(NSString *)name size:(CGFloat)size;
+ (NSFont *)fontWithName:(NSString *)name matrix:(const CGFloat *)matrix;
+ (NSFont *)fontWithDescriptor:(NSFontDescriptor *)descriptor size:(CGFloat)size;
+ (NSFont *)fontWithDescriptor:(NSFontDescriptor *)descriptor size:(CGFloat)size textTransform:(NSAffineTransform *)transform;
+ (NSFont *)fontWithDescriptor:(NSFontDescriptor *)descriptor textTransform:(NSAffineTransform *)transform;

+ (NSArray *)preferredFontNames;
+ (void)setPreferredFontNames:(NSArray *)fontNames;

@property (readonly) CGFloat pointSize;
@property (readonly, strong) NSString *fontName;
@property (readonly) const CGFloat *matrix;
@property (readonly, strong) NSAffineTransform *textTransform;
@property (readonly) NSFontRenderingMode renderingMode;
@property (readonly, strong) NSCharacterSet *coveredCharacterSet;
@property (readonly) NSStringEncoding mostCompatibleStringEncoding;
@property (readonly, strong) NSString *familyName;
@property (readonly, strong) NSString *displayName;
@property (readonly, strong) NSFontDescriptor *fontDescriptor;
/* The same font at another size (API 23). */
- (NSFont *)fontWithSize:(CGFloat)fontSize API_AVAILABLE(macos(14.0));

@property (readonly, strong) NSFont *printerFont;
@property (readonly, strong) NSFont *screenFont;
- (NSFont *)screenFontWithRenderingMode:(NSFontRenderingMode)mode;

@property (readonly) NSRect boundingRectForFont;
- (NSRect)boundingRectForGlyph:(NSGlyph)glyph;

@property (readonly) NSMultibyteGlyphPacking glyphPacking;
@property (readonly) NSUInteger numberOfGlyphs;
- (NSGlyph)glyphWithName:(NSString *)name;
- (BOOL)glyphIsEncoded:(NSGlyph)glyph;
- (NSSize)advancementForGlyph:(NSGlyph)glyph;

@property (readonly) NSSize maximumAdvancement;
@property (readonly) CGFloat underlinePosition;
@property (readonly) CGFloat underlineThickness;
@property (readonly) CGFloat ascender;
@property (readonly) CGFloat descender;
@property (readonly) CGFloat leading;
@property (readonly) CGFloat defaultLineHeightForFont;
@property (readonly, getter=isFixedPitch) BOOL fixedPitch;
@property (readonly) CGFloat italicAngle;
@property (readonly) CGFloat xHeight;
@property (readonly) CGFloat capHeight;

- (void)setInContext:(NSGraphicsContext *)context;
- (void)set;

- (NSPoint)positionOfGlyph:(NSGlyph)current precededByGlyph:(NSGlyph)previous isNominal:(BOOL *)isNominalp;

- (void)getAdvancements:(NSSize *)advancements forGlyphs:(const NSGlyph *)glyphs count:(NSUInteger)count;
- (void)getAdvancements:(NSSize *)advancements forPackedGlyphs:(const void *)packed length:(NSUInteger)length;
- (void)getBoundingRects:(NSRect *)rects forGlyphs:(const NSGlyph *)glyphs count:(NSUInteger)count;

// private

- (NSUInteger)getGlyphs:(NSGlyph *)glyphs forCharacters:(unichar *)characters length:(NSUInteger)length;

@end

@interface NSFont (PortatibilityAdditions)

+ (void)setNibFontTranslator:(NSNibFontNameTranslator *)fontTranslator;
+ (NSNibFontNameTranslator *)nibFontTranslator;

@end

APPKIT_EXPORT int NSConvertGlyphsToPackedGlyphs(NSGlyph *glyphs, int length, NSMultibyteGlyphPacking packing, char *output);
