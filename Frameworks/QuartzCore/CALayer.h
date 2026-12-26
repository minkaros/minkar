
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/CATransform3D.h>
#import <QuartzCore/CAAction.h>
#import <QuartzCore/CAMediaTiming.h>
#include <os/availability.h>
#import <OpenGL/OpenGL.h>

@class CAAnimation, CALayerContext;

enum {
    kCALayerNotSizable = 0x00,
    kCALayerMinXMargin = 0x01,
    kCALayerWidthSizable = 0x02,
    kCALayerMaxXMargin = 0x04,
    kCALayerMinYMargin = 0x08,
    kCALayerHeightSizable = 0x10,
    kCALayerMaxYMargin = 0x20,
};

/* The edges drawn antialiased (edgeAntialiasingMask). */
typedef NS_OPTIONS(unsigned int, CAEdgeAntialiasingMask) {
    kCALayerLeftEdge = 1U << 0,
    kCALayerRightEdge = 1U << 1,
    kCALayerBottomEdge = 1U << 2,
    kCALayerTopEdge = 1U << 3,
};

/* The corners cornerRadius rounds (maskedCorners). */
typedef NS_OPTIONS(NSUInteger, CACornerMask) {
    kCALayerMinXMinYCorner = 1U << 0,
    kCALayerMaxXMinYCorner = 1U << 1,
    kCALayerMinXMaxYCorner = 1U << 2,
    kCALayerMaxXMaxYCorner = 1U << 3,
};

/* The formats a layer's contents may be kept in (contentsFormat). */
typedef NSString *CALayerContentsFormat;
CA_EXPORT CALayerContentsFormat const kCAContentsFormatRGBA8Uint;
CA_EXPORT CALayerContentsFormat const kCAContentsFormatRGBA16Float;

/* The action a layer looks up when its contents change as a whole
   (actionForKey:). */
CA_EXPORT NSString *const kCATransition;

CA_EXPORT NSString *const kCAFilterLinear;
CA_EXPORT NSString *const kCAFilterNearest;
CA_EXPORT NSString *const kCAFilterTrilinear;

CA_EXPORT NSString *const kCAGravityCenter;
CA_EXPORT NSString *const kCAGravityTop;
CA_EXPORT NSString *const kCAGravityBottom;
CA_EXPORT NSString *const kCAGravityLeft;
CA_EXPORT NSString *const kCAGravityRight;
CA_EXPORT NSString *const kCAGravityTopLeft;
CA_EXPORT NSString *const kCAGravityTopRight;
CA_EXPORT NSString *const kCAGravityBottomLeft;
CA_EXPORT NSString *const kCAGravityBottomRight;
CA_EXPORT NSString *const kCAGravityResize;
CA_EXPORT NSString *const kCAGravityResizeAspect;
CA_EXPORT NSString *const kCAGravityResizeAspectFill;

/* The range of brightness a layer's contents should be shown with. */
typedef NSString *CADynamicRange;
CA_EXPORT CADynamicRange const CADynamicRangeAutomatic;
CA_EXPORT CADynamicRange const CADynamicRangeStandard;
CA_EXPORT CADynamicRange const CADynamicRangeConstrainedHigh;
CA_EXPORT CADynamicRange const CADynamicRangeHigh;

/* CAMediaTiming (CALayer's and CAMediaTiming's reference documentation):
   a layer's local time is its superlayer's (absolute time, as
   CACurrentMediaTime gives it, for a root) less its beginTime, times its
   speed, plus its timeOffset. Its animations, and its sublayers', run in
   it: a speed of 0 stops them where they are, 2 runs them twice as fast.
   With a duration, the layer's time also goes round in passes as an
   animation's does (repeatCount, repeatDuration, autoreverses), and with
   the fill mode removed nothing of it is animated outside them. The
   defaults are the documented ones: speed 1, everything else 0, NO or
   kCAFillModeRemoved. Kept outside the instance variables. */
@interface CALayer : NSObject <CAMediaTiming> {
    CALayerContext *_context;
    CALayer *_superlayer;
    NSArray *_sublayers;
    id _delegate;
    CGPoint _anchorPoint;
    CGPoint _position;
    CGRect _bounds;
    float _opacity;
    BOOL _opaque;
    id _contents;
    CATransform3D _transform;
    CATransform3D _sublayerTransform;
    NSString *_minificationFilter;
    NSString *_magnificationFilter;
    BOOL _needsDisplay;
    NSMutableDictionary *_animations;
    NSNumber *_textureId;
    CGColorRef _backgroundColor;
    CGColorRef _borderColor;
    CGColorRef _shadowColor;
    CGFloat _borderWidth;
    CGFloat _cornerRadius;
    CGFloat _contentsScale;
    CGFloat _zPosition;
    CGFloat _shadowRadius;
    float _shadowOpacity;
    CGSize _shadowOffset;
    CGRect _contentsRect;
    BOOL _masksToBounds;
    BOOL _hidden;
    BOOL _needsDisplayOnBoundsChange;
    BOOL _drawsAsynchronously;
    BOOL _needsLayout;
    BOOL _doubleSided;
    BOOL _geometryFlipped;
    BOOL _allowsEdgeAntialiasing;
    unsigned _edgeAntialiasingMask;
    NSUInteger _maskedCorners;
    NSString *_name;
    NSString *_contentsGravity;
    CALayer *_mask;
    NSDictionary *_actions;
    NSDictionary *_style;
}

+ layer;

@property(readonly) CALayer *superlayer;
@property(copy) NSArray *sublayers;
@property(assign) id delegate;
@property CGPoint anchorPoint;
@property CGPoint position;
@property CGRect bounds;
@property CGRect frame;
@property float opacity;
@property(getter=isOpaque) BOOL opaque;
/* API 23: whether the layer asks for content brighter than the screen's
   white. Kept; Minkar's compositor draws standard range only. */
@property BOOL wantsExtendedDynamicRangeContent;
@property(retain) id contents;
@property CATransform3D transform;
@property CATransform3D sublayerTransform;

@property(copy) NSString *minificationFilter;
@property(copy) NSString *magnificationFilter;

@property CGColorRef backgroundColor;
@property CGColorRef borderColor;
@property CGFloat borderWidth;
@property CGFloat cornerRadius;
@property BOOL masksToBounds;
/* Sublayers are laid out with y down; the layer's own contents are not. */
@property(getter=isGeometryFlipped) BOOL geometryFlipped;
/* Whether its contents are drawn flipped: the layer's and its ancestors'
   geometryFlipped taken together. */
- (BOOL)contentsAreFlipped;
@property BOOL contentsOpaque;
@property BOOL allowsEdgeAntialiasing;
@property CAEdgeAntialiasingMask edgeAntialiasingMask;
@property CACornerMask maskedCorners;
@property(getter=isHidden) BOOL hidden;
@property(getter=isDoubleSided) BOOL doubleSided;
@property(copy) NSString *name;
@property CGFloat zPosition;
@property CGFloat contentsScale;
@property(copy) NSString *contentsGravity;
@property CGRect contentsRect;
@property BOOL needsDisplayOnBoundsChange;
/* A hint that drawInContext: may run off the main thread (API 10.8);
   Minkar draws synchronously, which the hint allows. */
@property BOOL drawsAsynchronously;
/* The format the contents are kept in: kCAContentsFormatRGBA8Uint by
   default. Minkar keeps eight bits a channel whatever is asked; the
   value is kept and read back. Kept outside the instance variables. */
@property(copy) CALayerContentsFormat contentsFormat;
@property(retain) CALayer *mask;
@property(copy) NSDictionary *actions;
@property(copy) NSDictionary *style;
@property CGColorRef shadowColor;
@property float shadowOpacity;
@property CGSize shadowOffset;
@property CGFloat shadowRadius;
/* The shadow's shape (CALayer reference documentation, its shadowPath
   page, written from the session's knowledge of that page, without
   network access to fetch it; to be checked by the audit). NULL by
   default; the layer keeps (retains) the path it is given. Kept outside
   the instance variables. Minkar's renderers draw no shadow yet, so it is
   kept and given back only. */
@property CGPathRef shadowPath API_AVAILABLE(macos(10.7));

- (instancetype)init NS_DESIGNATED_INITIALIZER;
/* A copy of another layer's properties (not its animations, sublayers or
   superlayer), as Core Animation makes for presentationLayer; a subclass
   copies its own and calls this. */
- (instancetype)initWithLayer:(id)layer;

- (void)addSublayer:(CALayer *)layer;
- (void)insertSublayer:(CALayer *)layer atIndex:(unsigned)index;
- (void)insertSublayer:(CALayer *)layer below:(CALayer *)sibling;
- (void)insertSublayer:(CALayer *)layer above:(CALayer *)sibling;
- (void)setNeedsLayout;
- (BOOL)needsLayout;
- (void)layoutIfNeeded;
- (void)layoutSublayers;
/* Lays out the sublayers before the delegate does (an object answering
   layoutSublayersOfLayer:, a CAConstraintLayoutManager say). Kept outside
   the instance variables, whose layout stays as it is. */
@property(retain) id layoutManager;
/* How the layer follows its superlayer's size (kCALayer*Margin and
   *Sizable); kept outside the instance variables. */
@property unsigned int autoresizingMask;
- (void)resizeSublayersWithOldSize:(CGSize)size;
- (void)resizeWithOldSuperlayerSize:(CGSize)size;
- (CGPoint)convertPoint:(CGPoint)point fromLayer:(CALayer *)layer;
- (CGPoint)convertPoint:(CGPoint)point toLayer:(CALayer *)layer;
- (CGRect)convertRect:(CGRect)rect fromLayer:(CALayer *)layer;
- (CGRect)convertRect:(CGRect)rect toLayer:(CALayer *)layer;
/* A time from one layer's local time to another's (nil: absolute time,
   as CACurrentMediaTime gives it), through the beginTime, speed and
   timeOffset of the layers on the way. Going up through a layer whose
   speed is 0 the time is left as it is: every time above gives the same
   time there. */
- (CFTimeInterval)convertTime:(CFTimeInterval)t fromLayer:(CALayer *)layer;
- (CFTimeInterval)convertTime:(CFTimeInterval)t toLayer:(CALayer *)layer;
- (BOOL)containsPoint:(CGPoint)point;
- (CALayer *)hitTest:(CGPoint)point;
/* Draws the layer and its sublayers into the context, in the layer's
   coordinates (the presentation is the model: no animation in flight is
   drawn). */
- (void)renderInContext:(CGContextRef)context;
/* A copy of the layer as it shows now: its properties with what its
   animations give them at its local time. Its superlayer and sublayers are
   the model's (not copies). The model layer of a presentation is the layer
   it was made from; a model is its own. */
- (id)presentationLayer;
- (id)modelLayer;
+ (id)defaultValueForKey:(NSString *)key;
+ (BOOL)needsDisplayForKey:(NSString *)key;
- (void)replaceSublayer:(CALayer *)layer with:(CALayer *)other;
- (void)display;
- (void)displayIfNeeded;
- (void)drawInContext:(CGContextRef)context;
- (BOOL)needsDisplay;
- (void)removeFromSuperlayer;
- (void)setNeedsDisplay;
- (void)setNeedsDisplayInRect:(CGRect)rect;

- (void)addAnimation:(CAAnimation *)animation forKey:(NSString *)key;
- (CAAnimation *)animationForKey:(NSString *)key;
- (void)removeAllAnimations;
- (void)removeAnimationForKey:(NSString *)key;
- (NSArray *)animationKeys;

- (id<CAAction>)actionForKey:(NSString *)key;

@end

@interface NSObject (CALayerDelegate)

- (void)displayLayer:(CALayer *)layer;
- (void)drawLayer:(CALayer *)layer inContext:(CGContextRef)context;
- (void)layoutSublayersOfLayer:(CALayer *)layer;

@end

/* Minkar: drawing a hosted layer tree (AppKit's views do it). */
@interface CALayer (MinkarHosting)
- (void)setContentsChanged;
- (void)_minkarSetHostView:(id)view;
+ (void)_minkarLockTree;
+ (void)_minkarUnlockTree;
/* Displays the tree's layers that need it (on the main thread). */
- (void)_minkarDisplayTreeIfNeeded;
@end

@interface CALayer (DynamicRange)
/* Kept and given back; the screens are shown in standard range, so the
   contents are drawn as they are whatever is asked. */
@property(copy) CADynamicRange preferredDynamicRange;
@end
