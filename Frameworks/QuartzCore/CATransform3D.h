
#import <QuartzCore/CABase.h>
#import <CoreGraphics/CGGeometry.h>

typedef struct {
    CGFloat m11, m12, m13, m14;
    CGFloat m21, m22, m23, m24;
    CGFloat m31, m32, m33, m34;
    CGFloat m41, m42, m43, m44;
} CATransform3D;

CA_EXPORT const CATransform3D CATransform3DIdentity;

/* A translation, a scale and a rotation (radians, about the axis x, y,
   z; the identity when the axis is zero). */
CA_EXPORT CATransform3D CATransform3DMakeTranslation(CGFloat tx, CGFloat ty, CGFloat tz);
CA_EXPORT CATransform3D CATransform3DMakeScale(CGFloat sx, CGFloat sy, CGFloat sz);
CA_EXPORT CATransform3D CATransform3DMakeRotation(CGFloat angle, CGFloat x, CGFloat y, CGFloat z);
/* a, then b (a * b, row vectors). */
CA_EXPORT CATransform3D CATransform3DConcat(CATransform3D a, CATransform3D b);

#ifdef __OBJC__
#import <Foundation/NSValue.h>
#include <os/availability.h>

/* Minkar: a transform in a value object and back (CATransform3D
   reference documentation, NSValue's valueWithCATransform3D: and
   CATransform3DValue, written from the session's knowledge of those
   pages, without network access to fetch them; to be checked by the
   audit). */
@interface NSValue (CATransform3DAdditions)
+ (NSValue *)valueWithCATransform3D:(CATransform3D)t API_AVAILABLE(macos(10.5));
@property(readonly) CATransform3D CATransform3DValue API_AVAILABLE(macos(10.5));
@end
#endif
