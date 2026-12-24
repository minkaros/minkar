#import <Foundation/NSObject.h>
#import <CoreGraphics/CoreGraphics.h>

@interface CIVector : NSObject <NSCopying> {
    size_t _count;
    CGFloat *_values;
}

+ (CIVector *)vectorWithValues:(const CGFloat *)values count:(size_t)count;

+ (CIVector *)vectorWithX:(CGFloat)x;
+ (CIVector *)vectorWithX:(CGFloat)x Y:(CGFloat)y;
+ (CIVector *)vectorWithX:(CGFloat)x Y:(CGFloat)y Z:(CGFloat)z;
+ (CIVector *)vectorWithX:(CGFloat)x Y:(CGFloat)y Z:(CGFloat)z W:(CGFloat)w;

- initWithValues:(const CGFloat *)values count:(size_t)count;
- initWithX:(CGFloat)x;
- initWithX:(CGFloat)x Y:(CGFloat)y;
- initWithX:(CGFloat)x Y:(CGFloat)y Z:(CGFloat)z;
- initWithX:(CGFloat)x Y:(CGFloat)y Z:(CGFloat)z W:(CGFloat)w;

- (size_t)count;
- (CGFloat)valueAtIndex:(size_t)index;

- (CGFloat)X;
- (CGFloat)Y;
- (CGFloat)Z;
- (CGFloat)W;

/* Minkar: vectors of Core Graphics values (as documented). A rectangle is
   X, Y the origin and Z, W the size; a point is X, Y; an affine transform
   is a, b, c, d, tx, ty. Reading a value back from a shorter vector gives
   0 for what it lacks. */
+ (CIVector *)vectorWithCGPoint:(CGPoint)point;
+ (CIVector *)vectorWithCGRect:(CGRect)rect;
+ (CIVector *)vectorWithCGAffineTransform:(CGAffineTransform)transform;
- initWithCGPoint:(CGPoint)point;
- initWithCGRect:(CGRect)rect;
- initWithCGAffineTransform:(CGAffineTransform)transform;

@property (readonly) CGPoint CGPointValue;
@property (readonly) CGRect CGRectValue;
@property (readonly) CGAffineTransform CGAffineTransformValue;

@end
