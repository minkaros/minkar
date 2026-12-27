/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <Foundation/NSObject.h>
#import <AppKit/NSFont.h>

@class NSAffineTransform;

/* As on the reference platform: NSUInteger enumerations, with the names
 * API 19 gave them and the older names alongside. */
typedef NS_ENUM(NSUInteger, NSBezierPathElement) {
    NSBezierPathElementMoveTo,
    NSBezierPathElementLineTo,
    NSBezierPathElementCurveTo,
    NSBezierPathElementClosePath,
    NSMoveToBezierPathElement NS_SWIFT_UNAVAILABLE("Use NSBezierPathElementMoveTo") = NSBezierPathElementMoveTo,
    NSLineToBezierPathElement NS_SWIFT_UNAVAILABLE("Use NSBezierPathElementLineTo") = NSBezierPathElementLineTo,
    NSCurveToBezierPathElement NS_SWIFT_UNAVAILABLE("Use NSBezierPathElementCurveTo") = NSBezierPathElementCurveTo,
    NSClosePathBezierPathElement NS_SWIFT_UNAVAILABLE("Use NSBezierPathElementClosePath") = NSBezierPathElementClosePath,
};

typedef NS_ENUM(NSUInteger, NSLineJoinStyle) {
    NSLineJoinStyleMiter,
    NSLineJoinStyleRound,
    NSLineJoinStyleBevel,
    NSMiterLineJoinStyle NS_SWIFT_UNAVAILABLE("Use NSLineJoinStyleMiter") = NSLineJoinStyleMiter,
    NSRoundLineJoinStyle NS_SWIFT_UNAVAILABLE("Use NSLineJoinStyleRound") = NSLineJoinStyleRound,
    NSBevelLineJoinStyle NS_SWIFT_UNAVAILABLE("Use NSLineJoinStyleBevel") = NSLineJoinStyleBevel,
};

typedef NS_ENUM(NSUInteger, NSLineCapStyle) {
    NSLineCapStyleButt,
    NSLineCapStyleRound,
    NSLineCapStyleSquare,
    NSButtLineCapStyle NS_SWIFT_UNAVAILABLE("Use NSLineCapStyleButt") = NSLineCapStyleButt,
    NSRoundLineCapStyle NS_SWIFT_UNAVAILABLE("Use NSLineCapStyleRound") = NSLineCapStyleRound,
    NSSquareLineCapStyle NS_SWIFT_UNAVAILABLE("Use NSLineCapStyleSquare") = NSLineCapStyleSquare,
};

typedef NS_ENUM(NSUInteger, NSWindingRule) {
    NSWindingRuleNonZero,
    NSWindingRuleEvenOdd,
    NSNonZeroWindingRule NS_SWIFT_UNAVAILABLE("Use NSWindingRuleNonZero") = NSWindingRuleNonZero,
    NSEvenOddWindingRule NS_SWIFT_UNAVAILABLE("Use NSWindingRuleEvenOdd") = NSWindingRuleEvenOdd,
};

@interface NSBezierPath : NSObject <NSCopying, NSSecureCoding> {
    NSUInteger _capacityOfElements;
    NSUInteger _numberOfElements;
    NSUInteger _capacityOfPoints;
    NSUInteger _numberOfPoints;
    uint8_t *_elements;
    CGPoint *_points;

    CGFloat _lineWidth;
    CGFloat _miterLimit;
    CGFloat _flatness;
    NSWindingRule _windingRule;
    NSLineCapStyle _lineCapStyle;
    NSLineJoinStyle _lineJoinStyle;
    int _dashCount;
    CGFloat *_dashes;
    CGFloat _dashPhase;
    unsigned _cachesPath : 1;
    unsigned _lineWidthIsDefault : 1;
    unsigned _miterLimitIsDefault : 1;
    unsigned _flatnessIsDefault : 1;
    unsigned _windingRuleIsDefault : 1;
    unsigned _lineCapStyleIsDefault : 1;
    unsigned _lineJoinStyleIsDefault : 1;
}

+ (NSBezierPath *)bezierPath;
+ (NSBezierPath *)bezierPathWithOvalInRect:(NSRect)rect;
+ (NSBezierPath *)bezierPathWithRect:(NSRect)rect;
+ (NSBezierPath *)bezierPathWithRoundedRect:(NSRect)rect xRadius:(CGFloat)xRadius yRadius:(CGFloat)yRadius;

+ (CGFloat)defaultLineWidth;
+ (CGFloat)defaultMiterLimit;
+ (CGFloat)defaultFlatness;
+ (NSWindingRule)defaultWindingRule;
+ (NSLineCapStyle)defaultLineCapStyle;
+ (NSLineJoinStyle)defaultLineJoinStyle;

+ (void)setDefaultLineWidth:(CGFloat)width;
+ (void)setDefaultMiterLimit:(CGFloat)limit;
+ (void)setDefaultFlatness:(CGFloat)flatness;
+ (void)setDefaultWindingRule:(NSWindingRule)rule;
+ (void)setDefaultLineCapStyle:(NSLineCapStyle)style;
+ (void)setDefaultLineJoinStyle:(NSLineJoinStyle)style;

+ (void)fillRect:(NSRect)rect;
+ (void)strokeRect:(NSRect)rect;
+ (void)strokeLineFromPoint:(NSPoint)point toPoint:(NSPoint)point;
+ (void)drawPackedGlyphs:(const char *)packed atPoint:(NSPoint)point;
+ (void)clipRect:(NSRect)rect;

@property CGFloat lineWidth;
@property CGFloat miterLimit;
@property CGFloat flatness;
@property NSWindingRule windingRule;
@property NSLineCapStyle lineCapStyle;
@property NSLineJoinStyle lineJoinStyle;

- (void)getLineDash:(CGFloat *)dashes count:(NSInteger *)count phase:(CGFloat *)phase;

@property BOOL cachesBezierPath;

@property (readonly) NSInteger elementCount;
- (NSBezierPathElement)elementAtIndex:(NSInteger)index;
- (NSBezierPathElement)elementAtIndex:(NSInteger)index associatedPoints:(NSPoint *)points;

- (void)setLineWidth:(CGFloat)width;
- (void)setMiterLimit:(CGFloat)limit;
- (void)setFlatness:(CGFloat)flatness;
- (void)setWindingRule:(NSWindingRule)rule;
- (void)setLineCapStyle:(NSLineCapStyle)style;
- (void)setLineJoinStyle:(NSLineJoinStyle)style;
- (void)setLineDash:(const CGFloat *)dashes count:(NSInteger)count phase:(CGFloat)phase;
- (void)setCachesBezierPath:(BOOL)flag;

@property (readonly, getter=isEmpty) BOOL empty;
@property (readonly) NSRect bounds;
@property (readonly) NSRect controlPointBounds;
- (BOOL)containsPoint:(NSPoint)point;
@property (readonly) NSPoint currentPoint;

- (void)moveToPoint:(NSPoint)point;
- (void)lineToPoint:(NSPoint)point;
- (void)curveToPoint:(NSPoint)point controlPoint1:(NSPoint)cp1 controlPoint2:(NSPoint)cp2;
/* A quadratic curve (API 14), kept as the cubic curve it equals. */
- (void)curveToPoint:(NSPoint)point controlPoint:(NSPoint)controlPoint;
- (void)closePath;
- (void)relativeMoveToPoint:(NSPoint)point;
- (void)relativeLineToPoint:(NSPoint)point;
- (void)relativeCurveToPoint:(NSPoint)point controlPoint1:(NSPoint)cp1 controlPoint2:(NSPoint)cp2;

- (void)appendBezierPathWithPoints:(NSPoint *)points count:(NSUInteger)count;
- (void)appendBezierPathWithRect:(NSRect)rect;
- (void)appendBezierPathWithOvalInRect:(NSRect)rect;
- (void)appendBezierPathWithArcFromPoint:(NSPoint)point toPoint:(NSPoint)toPoint radius:(CGFloat)radius;
- (void)appendBezierPathWithRoundedRect:(NSRect)rect xRadius:(CGFloat)radius yRadius:(CGFloat)yRadius;
- (void)appendBezierPathWithArcWithCenter:(NSPoint)center radius:(CGFloat)radius startAngle:(CGFloat)startAngle endAngle:(CGFloat)endAngle;
- (void)appendBezierPathWithArcWithCenter:(NSPoint)center radius:(CGFloat)radius startAngle:(CGFloat)startAngle endAngle:(CGFloat)endAngle clockwise:(BOOL)clockwise;
- (void)appendBezierPathWithGlyph:(NSGlyph)glyph inFont:(NSFont *)font;
- (void)appendBezierPathWithGlyphs:(NSGlyph *)glyphs count:(NSUInteger)count inFont:(NSFont *)font;
/* API 10.13: the outlines of count glyphs of font, the first at the
   current point, each next one its advance further on; the current point
   ends past the last. */
- (void)appendBezierPathWithCGGlyphs:(const CGGlyph *)glyphs count:(NSInteger)count inFont:(NSFont *)font API_AVAILABLE(macos(10.13));
- (void)appendBezierPathWithPackedGlyphs:(const char *)packed;
- (void)appendBezierPath:(NSBezierPath *)other;

- (void)transformUsingAffineTransform:(NSAffineTransform *)matrix;
- (void)removeAllPoints;
- (void)setAssociatedPoints:(NSPoint *)points atIndex:(NSInteger)index;

@property (readonly, strong) NSBezierPath *bezierPathByFlatteningPath;
@property (readonly, strong) NSBezierPath *bezierPathByReversingPath;

- (void)stroke;
- (void)fill;

- (void)addClip;
- (void)setClip;

@end
