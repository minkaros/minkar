#import <QuartzCore/CALayer.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <dispatch/dispatch.h>
#import <IOSurface/IOSurfaceRef.h>
#import <QuartzCore/CAAnimation.h>
#import <QuartzCore/CALayerContext.h>
#import <QuartzCore/CATransaction.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSTimer.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSString.h>
#import <Foundation/NSNull.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <math.h>
#include <stdatomic.h>
#import "CAAnimationEvaluation.h"

NSString * const kCAFilterLinear=@"linear";
NSString * const kCAFilterNearest=@"nearest";
NSString * const kCAFilterTrilinear=@"trilinear";

CADynamicRange const CADynamicRangeAutomatic=@"automatic";
CADynamicRange const CADynamicRangeStandard=@"standard";
CADynamicRange const CADynamicRangeConstrainedHigh=@"constrainedHigh";
CADynamicRange const CADynamicRangeHigh=@"high";
NSString * const kCAGravityCenter=@"center";
NSString * const kCAGravityTop=@"top";
NSString * const kCAGravityBottom=@"bottom";
NSString * const kCAGravityLeft=@"left";
NSString * const kCAGravityRight=@"right";
NSString * const kCAGravityTopLeft=@"topLeft";
NSString * const kCAGravityTopRight=@"topRight";
NSString * const kCAGravityBottomLeft=@"bottomLeft";
NSString * const kCAGravityBottomRight=@"bottomRight";
NSString * const kCAGravityResize=@"resize";
NSString * const kCAGravityResizeAspect=@"resizeAspect";
NSString * const kCAGravityResizeAspectFill=@"resizeAspectFill";

@interface CALayer (CALayerAnimationRuns)
-(void)_animationRunDidEnd:(id)run;
@end

/* How many animation runs there are: with none, a change of timing or of
   the tree has no timers to look at. */
static atomic_long liveRuns;

/* An animation a layer runs: its delegate hears it start, and stop when
 * its active time is over (finished) or when it is removed before
 * (not finished); one removed on completion goes then. The layer is kept
 * while a timer waits for the end of one of its animations; an animation
 * whose time stands still (its layer's speed or an ancestor's is 0) has
 * no timer and does not keep it. */
@interface CALayerAnimationRun : NSObject {
@public
   CALayer     *_layer;       /* retained while _timer is set */
   NSString    *_key;
   CAAnimation *_animation;
   NSTimer     *_timer;
   BOOL         _started,_stopped;
}
@end

@implementation CALayerAnimationRun

-init {
   if((self=[super init])!=nil)
    atomic_fetch_add(&liveRuns,1);
   return self;
}

-(void)dealloc {
   atomic_fetch_sub(&liveRuns,1);
   if(_timer!=nil){
    [_timer invalidate];
    [_layer release];
   }
   [_key release];
   [_animation release];
   [super dealloc];
}

/* The timer that waits for the end (nil for none); the layer is held while
   there is one. */
-(void)setTimer:(NSTimer *)timer {
   NSTimer *old=_timer;

   _timer=timer;
   if(old!=nil)
    [old invalidate];
   if(timer!=nil && old==nil)
    [_layer retain];
   else if(timer==nil && old!=nil)
    [_layer autorelease];
}

-(void)start {
   id delegate=[_animation delegate];

   if(_started || _stopped)
    return;
   _started=YES;
   if([delegate respondsToSelector:@selector(animationDidStart:)])
    [delegate animationDidStart:_animation];
}

-(void)stopFinished:(BOOL)finished {
   id delegate=[_animation delegate];

   if(_stopped)
    return;
   [self start];
   _stopped=YES;
   [[self retain] autorelease];
   [self setTimer:nil];
   if([delegate respondsToSelector:@selector(animationDidStop:finished:)])
    [delegate animationDidStop:_animation finished:finished];
}

-(void)timerFired:(NSTimer *)timer {
   CALayer *layer=[[_layer retain] autorelease];

   [[self retain] autorelease];
   [self setTimer:nil];
   [layer _animationRunDidEnd:self];
}

@end

static char animationRunsKey;

static NSMutableDictionary *animationRuns(CALayer *self) {
   NSMutableDictionary *runs=objc_getAssociatedObject(self,&animationRunsKey);

   if(runs==nil){
    runs=[NSMutableDictionary dictionary];
    objc_setAssociatedObject(self,&animationRunsKey,runs,OBJC_ASSOCIATION_RETAIN);
   }
   return runs;
}

/* ---- timing of layers ----
   The values of CAMediaTiming a layer was given, kept outside the instance
   variables (their layout stays as it is); a layer without them has the
   documented defaults. */
@interface _CALayerTiming : NSObject {
@public
   CFTimeInterval beginTime,timeOffset,duration,repeatDuration;
   float          speed,repeatCount;
   BOOL           autoreverses;
   NSString      *fillMode;
}
@end

@implementation _CALayerTiming

-init {
   if((self=[super init])!=nil){
    speed=1;
    fillMode=[kCAFillModeRemoved copy];
   }
   return self;
}

-(void)dealloc {
   [fillMode release];
   [super dealloc];
}

@end

static char timingKey;

static _CALayerTiming *timingOf(CALayer *layer) {
   return objc_getAssociatedObject(layer,&timingKey);
}

static _CALayerTiming *writableTimingOf(CALayer *layer) {
   _CALayerTiming *timing=timingOf(layer);

   if(timing==nil){
    timing=[[[_CALayerTiming alloc] init] autorelease];
    objc_setAssociatedObject(layer,&timingKey,timing,OBJC_ASSOCIATION_RETAIN);
   }
   return timing;
}

/* A time of the layer's own, going up to absolute time through the layer
   and its ancestors; NO when a speed of 0 on the way leaves it unknown. */
static BOOL absoluteTimeOfLayerTime(CALayer *layer,CFTimeInterval t,CFTimeInterval *result) {
   for(;layer!=nil;layer=[layer superlayer]){
    CATimingValues values;

    CATimingValuesOf(layer,&values);
    if(!CATimingParentTime(&values,t,&t))
     return NO;
   }
   *result=t;
   return YES;
}

/* The time a layer's animations see at an absolute time: its ancestors'
   timing and its own, its own duration's passes when it has one; NO when
   the layer is outside its active time and does not fill it. */
static BOOL animationTimeOfLayer(CALayer *layer,CFTimeInterval absolute,CFTimeInterval *time) {
   CALayer       *parent=[layer superlayer];
   CATimingValues values;
   CFTimeInterval t=absolute;
   double         iteration;

   if(parent!=nil && !animationTimeOfLayer(parent,absolute,&t))
    return NO;
   CATimingValuesOf(layer,&values);
   return CATimingSimpleTime(&values,values.duration,t,time,&iteration);
}

/* When (absolute time) an animation's active time is over: INFINITY when
   it never is, or when time stands still on the way to it. */
static CFTimeInterval endOfAnimation(CALayer *layer,CAAnimation *animation) {
   CATimingValues values;
   CFTimeInterval active,end,absolute;

   CATimingValuesOf(animation,&values);
   active=CATimingActiveDuration(&values,CAAnimationBasicDuration(animation));
   if(values.speed==0 || isinf(active) || isnan(active))
    return INFINITY;
   /* Its local time reaches the end of its active duration (going
      backwards, its start). */
   end=values.beginTime+(((values.speed>0)?active:0)-values.timeOffset)/values.speed;
   if(!absoluteTimeOfLayerTime(layer,end,&absolute))
    return INFINITY;
   return absolute;
}

/* Whether an animation's active time is over now. */
static BOOL animationIsOver(CALayer *layer,CAAnimation *animation) {
   CATimingValues values;
   CFTimeInterval layerTime,local,active;

   if(!animationTimeOfLayer(layer,CACurrentMediaTime(),&layerTime))
    return NO;
   CATimingValuesOf(animation,&values);
   active=CATimingActiveDuration(&values,CAAnimationBasicDuration(animation));
   local=CATimingLocalTime(&values,layerTime);
   if(values.speed>0)
    return local>=active-1e-6;
   if(values.speed<0)
    return local<=1e-6;
   return NO;
}

/* Sets the timer that waits for the end of a run's animation, from now
   (none when it does not end or time stands still). On the main thread. */
static void scheduleRun(CALayerAnimationRun *run) {
   CFTimeInterval end,interval;
   NSTimer       *timer=nil;

   if(run->_stopped){
    [run setTimer:nil];
    return;
   }
   end=endOfAnimation(run->_layer,run->_animation);
   if(!isinf(end)){
    interval=MAX(0,end-CACurrentMediaTime());
    timer=[NSTimer timerWithTimeInterval:interval target:run selector:@selector(timerFired:) userInfo:nil repeats:NO];
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
   }
   [run setTimer:timer];
}

static void rescheduleTree(CALayer *layer);

static void onMainThread(void (^block)(void)) {
   if([NSThread isMainThread])
    block();
   else
    dispatch_async(dispatch_get_main_queue(),block);
}

/* Minkar: a layer tree a view hosts is drawn by that view; a change
   anywhere in the tree tells the view (on the main thread) to draw again.
   Apps change their trees from other threads (a browser's compositor):
   changes and drawing hold one lock. */
static NSRecursiveLock *treeLock(void) {
   static NSRecursiveLock *lock;
   static dispatch_once_t  once;
   dispatch_once(&once,^{ lock=[NSRecursiveLock new]; });
   return lock;
}

/* The runtime's weak references, as compiled code without ARC calls them. */
extern id   objc_initWeak(id *location,id object);
extern id   objc_loadWeak(id *location);
extern void objc_destroyWeak(id *location);

@interface NSObject (CALayerHost)
-(void)_minkarLayerTreeDidChange;
@end

/* The view is not retained, and may go before its tree, or while another
   thread changes the tree: a weak reference, never a freed view. Told on
   the main thread, where views live and go. */
@interface _CALayerHostReference : NSObject {
@public
   id _view;
}
-(void)treeDidChange;
@end

@implementation _CALayerHostReference

-(void)dealloc {
   objc_destroyWeak(&_view);
   [super dealloc];
}

-(void)treeDidChange {
   [objc_loadWeak(&_view) _minkarLayerTreeDidChange];
}

@end

static char hostViewKey;

static _CALayerHostReference *copyHostReference(CALayer *layer);
static void layerChanged(CALayer *layer);

/* Minkar: the shadow's shape, kept outside the instance variables (their
   layout stays as it is). */
@interface _CALayerShadowPath : NSObject {
@public
   CGPathRef _path;
}
@end

@implementation _CALayerShadowPath

-(void)dealloc {
   if(_path!=NULL)
    CGPathRelease(_path);
   [super dealloc];
}

@end

static char shadowPathKey;

@implementation CALayer

+layer {
   return [[[self alloc] init] autorelease];
}


-(CALayerContext *)_context {
   return _context;
}

-(void)_setContext:(CALayerContext *)context {
   if(_context!=context){
    [_context deleteTextureId:_textureId];
    [_textureId release];
    _textureId=nil;
   }
   
   _context=context;
   [_sublayers makeObjectsPerformSelector:@selector(_setContext:) withObject:context];
}

-(CALayer *)superlayer {
   return _superlayer;
}

-(NSArray *)sublayers {
   NSArray *result;

   /* Another thread may replace the array meanwhile: the caller's stays. */
   [treeLock() lock];
   result=[[_sublayers retain] autorelease];
   [treeLock() unlock];
   return result;
}

/* A layer's parent is not retained (the parent retains it): it is set
   here, and cleared when the layer leaves the parent or the parent goes,
   so it never points to a freed layer. A layer given to a new parent
   leaves its old one first, as on the reference platform. */
-(void)setSublayers:(NSArray *)sublayers {
   NSArray        *old;
   NSMutableArray *formerParents=nil,*moved=nil;

   [treeLock() lock];
   sublayers=[sublayers copy];
   for(CALayer *layer in sublayers){
    CALayer *parent=layer->_superlayer;

    if(parent!=self && atomic_load(&liveRuns)>0){
     if(moved==nil)
      moved=[NSMutableArray array];
     [moved addObject:layer];
    }
    if(parent!=nil && parent!=self){
     NSMutableArray *layers=[parent->_sublayers mutableCopy];

     [layers removeObjectIdenticalTo:layer];
     [parent->_sublayers release];
     parent->_sublayers=[layers copy];
     [layers release];
     if(formerParents==nil)
      formerParents=[NSMutableArray array];
     [formerParents addObject:parent];
    }
   }
   old=_sublayers;
   _sublayers=sublayers;
   for(CALayer *layer in old)
    if(layer->_superlayer==self && [sublayers indexOfObjectIdenticalTo:layer]==NSNotFound){
     layer->_superlayer=nil;
     [layer _setContext:nil];
    }
   [_sublayers makeObjectsPerformSelector:@selector(_setSuperLayer:) withObject:self];
   [_sublayers makeObjectsPerformSelector:@selector(_setContext:) withObject:_context];
   [old release];
   [treeLock() unlock];
   for(CALayer *parent in formerParents)
    layerChanged(parent);
   layerChanged(self);
   /* Under a new superlayer their time is another: the ends of their
      animations are waited for again. */
   if(moved!=nil){
    [moved retain];
    onMainThread(^{
     for(CALayer *layer in moved)
      rescheduleTree(layer);
     [moved release];
    });
   }
}

+(void)_minkarLockTree {
   [treeLock() lock];
}

+(void)_minkarUnlockTree {
   [treeLock() unlock];
}

/* The view that draws this tree (not retained), or nil. */
-(void)_minkarSetHostView:(id)view {
   _CALayerHostReference *reference=nil;

   if(view!=nil){
    reference=[_CALayerHostReference new];
    objc_initWeak(&reference->_view,view);
   }
   objc_setAssociatedObject(self,&hostViewKey,reference,OBJC_ASSOCIATION_RETAIN);
   [reference release];
}

/* The same contents changed in place (an IOSurface drawn again). */
-(void)setContentsChanged {
   layerChanged(self);
}

-(id)delegate {
   return _delegate;
}

-(void)setDelegate:value {
   _delegate=value;
}

-(CGPoint)anchorPoint {
   return _anchorPoint;
}

-(void)setAnchorPoint:(CGPoint)value {
   _anchorPoint=value;
}

-(CGPoint)position {
   return _position;
}

/* Implicit animations run where a render context draws the layer (as
   before explicit animations ran everywhere). */
-(void)setPosition:(CGPoint)value {
   CAAnimation *animation=[self animationForKey:@"position"];
      
   if(_context!=nil && animation==nil && ![CATransaction disableActions]){
    id action=[self actionForKey:@"position"];
    
    /* NSNull: no action (actionForKey:'s page). */
    if(action!=nil && action!=(id)[NSNull null])
     [action runActionForKey:@"position" object:self arguments:nil];
   }
   
   _position=value;
   layerChanged(self);
}

-(CGRect)bounds {
   return _bounds;
}

-(void)setBounds:(CGRect)value {
   CAAnimation *animation=[self animationForKey:@"bounds"];
   
   if(_context!=nil && animation==nil && ![CATransaction disableActions]){
    id action=[self actionForKey:@"bounds"];

    /* NSNull: no action (actionForKey:'s page). */
    if(action!=nil && action!=(id)[NSNull null])
     [action runActionForKey:@"bounds" object:self arguments:nil];
   }
   
   if(_needsDisplayOnBoundsChange && !CGSizeEqualToSize(_bounds.size,value.size))
    _needsDisplay=YES;
   CGSize oldSize=_bounds.size;
   BOOL resized=!CGSizeEqualToSize(_bounds.size,value.size);

   if(resized)
    _needsLayout=YES;
   _bounds=value;
   layerChanged(self);
   if(resized)
    [self resizeSublayersWithOldSize:oldSize];
}

-(CGRect)frame {
   CGRect result;
   
   result.size=_bounds.size;
   result.origin.x=_position.x-result.size.width*_anchorPoint.x;
   result.origin.y=_position.y-result.size.height*_anchorPoint.y;
   
   return result;
}

-(void)setFrame:(CGRect)value {

   CGPoint position;
   
   position.x=value.origin.x+value.size.width*_anchorPoint.x;
   position.y=value.origin.y+value.size.height*_anchorPoint.y;
   
   [self setPosition:position];
   
   CGRect bounds=_bounds;

   bounds.size=value.size;
      
   [self setBounds:bounds];
}

-(float)opacity {
   return _opacity;
}

-(void)setOpacity:(float)value {
   CAAnimation *animation=[self animationForKey:@"opacity"];
   
   if(_context!=nil && animation==nil && ![CATransaction disableActions]){
    id action=[self actionForKey:@"opacity"];

    /* NSNull: no action (actionForKey:'s page). */
    if(action!=nil && action!=(id)[NSNull null])
     [action runActionForKey:@"opacity" object:self arguments:nil];
   }

   _opacity=value;
   layerChanged(self);
}

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the strings of kCAContentsFormatRGBA8Uint and
   kCAContentsFormatRGBA16Float: the documentation gives the names, not the
   strings. Each holds its own name (decided 16 Dec 2026). Searched for in
   group cr/unsourced-9 (20 Dec 2026) without a source; not searched again
   (Docs/Licensing.md). */
CALayerContentsFormat const kCAContentsFormatRGBA8Uint=@"kCAContentsFormatRGBA8Uint";
CALayerContentsFormat const kCAContentsFormatRGBA16Float=@"kCAContentsFormatRGBA16Float";

static char contentsFormatKey;

-(CALayerContentsFormat)contentsFormat {
   return objc_getAssociatedObject(self,&contentsFormatKey) ?: kCAContentsFormatRGBA8Uint;
}

-(void)setContentsFormat:(CALayerContentsFormat)value {
   objc_setAssociatedObject(self,&contentsFormatKey,value,OBJC_ASSOCIATION_COPY_NONATOMIC);
}

static char wantsEDRKey;

-(BOOL)wantsExtendedDynamicRangeContent {
   return [objc_getAssociatedObject(self,&wantsEDRKey) boolValue];
}

-(void)setWantsExtendedDynamicRangeContent:(BOOL)value {
   objc_setAssociatedObject(self,&wantsEDRKey,value?@YES:nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

-(BOOL)opaque {
   return _opaque;
}

-(void)setOpaque:(BOOL)value {
   _opaque=value;
}

-(id)contents {
   return _contents;
}

-(void)setContents:(id)value {
   [treeLock() lock];
   value=[value retain];
   [_contents release];
   _contents=value;
   [treeLock() unlock];
   layerChanged(self);
}

-(CATransform3D)transform {
   return _transform;
}

-(void)setTransform:(CATransform3D)value {
   _transform=value;
   layerChanged(self);
}

-(CATransform3D)sublayerTransform {
   return _sublayerTransform;
}

-(void)setSublayerTransform:(CATransform3D)value {
   _sublayerTransform=value;
}

-(NSString *)minificationFilter {
   return _minificationFilter;
}

-(void)setMinificationFilter:(NSString *)value {
   value=[value copy];
   [_minificationFilter release];
   _minificationFilter=value;
}

-(NSString *)magnificationFilter {
   return _magnificationFilter;
}

-(void)setMagnificationFilter:(NSString *)value {
   value=[value copy];
   [_magnificationFilter release];
   _magnificationFilter=value;
}

-init {
   return [self _minkarInitDefaults];
}

/* The documented defaults of a new layer (init and initWithLayer:). */
-(instancetype)_minkarInitDefaults {
   _superlayer=nil;
   _sublayers=[NSArray new];
   _delegate=nil;
   _anchorPoint=CGPointMake(0.5,0.5);
   _position=CGPointZero;
   _bounds=CGRectZero;
   _opacity=1.0;
   /* Not opaque unless told so (as documented): a surface's alpha counts. */
   _opaque=NO;
   _contents=nil;
   _transform=CATransform3DIdentity;
   _sublayerTransform=CATransform3DIdentity;
   _allowsEdgeAntialiasing=NO;
   _edgeAntialiasingMask=kCALayerLeftEdge|kCALayerRightEdge|kCALayerBottomEdge|kCALayerTopEdge;
   _maskedCorners=kCALayerMinXMinYCorner|kCALayerMaxXMinYCorner|kCALayerMinXMaxYCorner|kCALayerMaxXMaxYCorner;
   _minificationFilter=kCAFilterLinear;
   _magnificationFilter=kCAFilterLinear;
   _animations=[[NSMutableDictionary alloc] init];
   _contentsScale=1;
   _contentsRect=CGRectMake(0,0,1,1);
   _contentsGravity=[kCAGravityResize copy];
   _shadowOffset=CGSizeMake(0,-3);
   _shadowRadius=3;
   _doubleSided=YES;
   return self;
}

static char presentationModelKey;
static char preferredDynamicRangeKey;

/* Minkar: the properties of another layer, as a presentation layer needs
   them (CALayer's initWithLayer: page): the instance variables and what is
   kept outside them; not its animations, nor its place in the tree (the
   superlayer and sublayers are the other layer's, pointed to, not made
   this layer's: a presentation is not part of the tree). */
-(instancetype)initWithLayer:(id)other {
   CALayer *layer=other;

   if((self=[super init])==nil)
    return nil;
   [self _minkarInitDefaults];
   if(![layer isKindOfClass:[CALayer class]])
    return self;
   [treeLock() lock];
   _contents=[layer->_contents retain];
   [treeLock() unlock];
   _delegate=layer->_delegate;
   _anchorPoint=layer->_anchorPoint;
   _position=layer->_position;
   _bounds=layer->_bounds;
   _opacity=layer->_opacity;
   _opaque=layer->_opaque;
   _transform=layer->_transform;
   _sublayerTransform=layer->_sublayerTransform;
   [_minificationFilter release];
   _minificationFilter=[layer->_minificationFilter copy];
   [_magnificationFilter release];
   _magnificationFilter=[layer->_magnificationFilter copy];
   _backgroundColor=CGColorRetain(layer->_backgroundColor);
   _borderColor=CGColorRetain(layer->_borderColor);
   _shadowColor=CGColorRetain(layer->_shadowColor);
   _borderWidth=layer->_borderWidth;
   _cornerRadius=layer->_cornerRadius;
   _contentsScale=layer->_contentsScale;
   _zPosition=layer->_zPosition;
   _shadowRadius=layer->_shadowRadius;
   _shadowOpacity=layer->_shadowOpacity;
   _shadowOffset=layer->_shadowOffset;
   _contentsRect=layer->_contentsRect;
   _masksToBounds=layer->_masksToBounds;
   _hidden=layer->_hidden;
   _needsDisplayOnBoundsChange=layer->_needsDisplayOnBoundsChange;
   _drawsAsynchronously=layer->_drawsAsynchronously;
   _doubleSided=layer->_doubleSided;
   _geometryFlipped=layer->_geometryFlipped;
   _allowsEdgeAntialiasing=layer->_allowsEdgeAntialiasing;
   _edgeAntialiasingMask=layer->_edgeAntialiasingMask;
   _maskedCorners=layer->_maskedCorners;
   _name=[layer->_name copy];
   [_contentsGravity release];
   _contentsGravity=[layer->_contentsGravity copy];
   _mask=[layer->_mask retain];
   _actions=[layer->_actions copy];
   _style=[layer->_style copy];
   /* What is kept outside the instance variables. */
   [self setContentsFormat:objc_getAssociatedObject(layer,&contentsFormatKey)];
   [self setWantsExtendedDynamicRangeContent:[layer wantsExtendedDynamicRangeContent]];
   [self setShadowPath:[layer shadowPath]];
   [self setLayoutManager:[layer layoutManager]];
   _needsLayout=NO;
   [self setAutoresizingMask:[layer autoresizingMask]];
   [self setPreferredDynamicRange:objc_getAssociatedObject(layer,&preferredDynamicRangeKey)];
   {
    _CALayerTiming *timing=timingOf(layer);

    if(timing!=nil){
     _CALayerTiming *mine=writableTimingOf(self);

     mine->beginTime=timing->beginTime;
     mine->timeOffset=timing->timeOffset;
     mine->duration=timing->duration;
     mine->repeatDuration=timing->repeatDuration;
     mine->speed=timing->speed;
     mine->repeatCount=timing->repeatCount;
     mine->autoreverses=timing->autoreverses;
     [mine->fillMode release];
     mine->fillMode=[timing->fillMode copy];
    }
   }
   /* Last: until here a change told nobody (the copy had no superlayer). */
   [treeLock() lock];
   _superlayer=layer->_superlayer;
   [_sublayers release];
   _sublayers=[layer->_sublayers retain];
   [treeLock() unlock];
   return self;
}

/* ---- CAMediaTiming ---- */

-(CFTimeInterval)beginTime { _CALayerTiming *t=timingOf(self); return t?t->beginTime:0; }
-(CFTimeInterval)timeOffset { _CALayerTiming *t=timingOf(self); return t?t->timeOffset:0; }
-(CFTimeInterval)duration { _CALayerTiming *t=timingOf(self); return t?t->duration:0; }
-(CFTimeInterval)repeatDuration { _CALayerTiming *t=timingOf(self); return t?t->repeatDuration:0; }
-(float)speed { _CALayerTiming *t=timingOf(self); return t?t->speed:1; }
-(float)repeatCount { _CALayerTiming *t=timingOf(self); return t?t->repeatCount:0; }
-(BOOL)autoreverses { _CALayerTiming *t=timingOf(self); return t?t->autoreverses:NO; }
-(NSString *)fillMode { _CALayerTiming *t=timingOf(self); return t?t->fillMode:kCAFillModeRemoved; }

#define TIMING_SETTER(setter,type,field) \
   -(void)setter:(type)value { writableTimingOf(self)->field=value; [self _minkarTimingChanged]; }

TIMING_SETTER(setBeginTime,CFTimeInterval,beginTime)
TIMING_SETTER(setTimeOffset,CFTimeInterval,timeOffset)
TIMING_SETTER(setDuration,CFTimeInterval,duration)
TIMING_SETTER(setRepeatDuration,CFTimeInterval,repeatDuration)
TIMING_SETTER(setSpeed,float,speed)
TIMING_SETTER(setRepeatCount,float,repeatCount)
TIMING_SETTER(setAutoreverses,BOOL,autoreverses)

-(void)setFillMode:(NSString *)value {
   _CALayerTiming *timing=writableTimingOf(self);

   value=[(value!=nil?value:kCAFillModeRemoved) copy];
   [timing->fillMode release];
   timing->fillMode=value;
   [self _minkarTimingChanged];
}

/* Whether time moves for the layer: no speed of 0 on its way up. */
static BOOL layerTimeMoves(CALayer *layer) {
   for(;layer!=nil;layer=[layer superlayer])
    if([layer speed]==0)
     return NO;
   return YES;
}

/* Whether an animation of the layer or of its sublayers is still going on
   with its time moving: what a renderer that draws the tree's animations
   needs to draw frames for. */
-(BOOL)_minkarHasProgressingAnimations {
   NSDictionary *runs=objc_getAssociatedObject(self,&animationRunsKey);

   if([runs count]>0 && layerTimeMoves(self))
    for(CALayerAnimationRun *run in [runs allValues])
     if(!run->_stopped && [run->_animation speed]!=0)
      return YES;
   for(CALayer *child in [self sublayers])
    if([child _minkarHasProgressingAnimations])
     return YES;
   return NO;
}

static void rescheduleTree(CALayer *layer) {
   NSDictionary *runs=objc_getAssociatedObject(layer,&animationRunsKey);

   for(CALayerAnimationRun *run in [runs allValues])
    scheduleRun(run);
   for(CALayer *child in [layer sublayers])
    rescheduleTree(child);
}

/* The layer's time changed, so its animations' and its sublayers' did:
   the ends are waited for again, and a renderer drawing frames of the
   tree starts again if they move. (A view hosting the tree draws its
   model, which this does not change.) */
-(void)_minkarTimingChanged {
   if(atomic_load(&liveRuns)==0)
    return;
   CALayer *layer=[self retain];
   onMainThread(^{
    rescheduleTree(layer);
    for(CALayer *up=layer;up!=nil;up=[up superlayer])
     if([up _context]!=nil && [up _minkarHasProgressingAnimations]){
      [[up _context] startTimerIfNeeded];
      break;
     }
    [layer release];
   });
}

-(void)dealloc {
   CGColorRelease(_backgroundColor);
   CGColorRelease(_borderColor);
   CGColorRelease(_shadowColor);
   [_name release];
   [_contentsGravity release];
   [_mask release];
   [_actions release];
   [_style release];
   [_contents release];
   /* Its sublayers that live on have no parent now. */
   [treeLock() lock];
   for(CALayer *layer in _sublayers)
    if(layer->_superlayer==self)
     layer->_superlayer=nil;
   [_sublayers release];
   _sublayers=nil;
   [treeLock() unlock];
   [_animations release];
   [_minificationFilter release];
   [_magnificationFilter release];
   [super dealloc];
}

-(void)_setSuperLayer:(CALayer *)parent {
   _superlayer=parent;
}

-(void)_removeSublayer:(CALayer *)child {
   NSMutableArray *layers=[_sublayers mutableCopy];
   [layers removeObjectIdenticalTo:child];
   [self setSublayers:layers];
   [layers release];
}

-(void)addSublayer:(CALayer *)layer {
   [self setSublayers:[_sublayers arrayByAddingObject:layer]];
}

-(void)replaceSublayer:(CALayer *)layer with:(CALayer *)other {
   NSMutableArray *layers=[_sublayers mutableCopy];
   NSUInteger      index=[_sublayers indexOfObjectIdenticalTo:layer];
   
   [layers replaceObjectAtIndex:index withObject:other];
   
   [self setSublayers:layers];
   [layers release];
   
   layer->_superlayer=nil;
}

/* The layer's content: the delegate's displayLayer:, else a bitmap of
   the bounds (times contentsScale) drawn by drawInContext:. */
-(void)display {
   if([_delegate respondsToSelector:@selector(displayLayer:)]){
    [_delegate displayLayer:self];
    _needsDisplay=NO;
    return;
   }
   size_t width=(size_t)ceil(_bounds.size.width*_contentsScale),height=(size_t)ceil(_bounds.size.height*_contentsScale);

   _needsDisplay=NO;
   /* Nothing draws the layer (no delegate drawing, drawInContext: not
      overridden): its new backing store would stay clear, so it has no
      contents, as clear, without an empty image the window would have to
      draw (an app marks such layers: Firefox's). */
   if(![_delegate respondsToSelector:@selector(drawLayer:inContext:)] &&
      [self methodForSelector:@selector(drawInContext:)]==[CALayer instanceMethodForSelector:@selector(drawInContext:)]){
    if(_contents!=nil)
     [self setContents:nil];
    return;
   }
   if(width==0 || height==0){
    [self setContents:nil];
    return;
   }
   CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
   CGContextRef    context=CGBitmapContextCreate(NULL,width,height,8,width*4,space,kCGImageAlphaPremultipliedLast);
   CGColorSpaceRelease(space);
   if(context==NULL)
    return;
   CGContextScaleCTM(context,_contentsScale,_contentsScale);
   CGContextTranslateCTM(context,-_bounds.origin.x,-_bounds.origin.y);
   [self drawInContext:context];
   CGImageRef image=CGBitmapContextCreateImage(context);
   CGContextRelease(context);
   [self setContents:(id)image];
   CGImageRelease(image);
}

-(void)displayIfNeeded {
   if(_needsDisplay)
    [self display];
}

/* Minkar: every layer of the tree that needs it displayed, as a commit
   would, before a view composes the tree it hosts. */
-(void)_minkarDisplayTreeIfNeeded {
   NSArray *children;

   [self displayIfNeeded];
   /* The app changes the tree from its own threads (Firefox's compositor):
      the list is copied under the tree's lock, else setSublayers: on
      another thread freed it as it was copied and the main thread used a
      freed layer (Firefox hung in its crash handler on PC 1, opening a
      tab). Displayed outside it: a delegate may change the tree. */
   [treeLock() lock];
   /* A new array (copy gives an immutable array back itself), its layers
      retained by it. */
   children=[[NSArray alloc] initWithArray:_sublayers];
   [treeLock() unlock];
   NSUInteger count=[children count];
   for(NSUInteger i=0;i<count;i++)
    [[children objectAtIndex:i] _minkarDisplayTreeIfNeeded];
   [children release];
}

-(void)drawInContext:(CGContextRef)context {
   if([_delegate respondsToSelector:@selector(drawLayer:inContext:)])
    [_delegate drawLayer:self inContext:context];
}

-(BOOL)needsDisplay {
   return _needsDisplay;
}

-(void)removeFromSuperlayer {
   [_superlayer _removeSublayer:self];
   _superlayer=nil;
   [self _setContext:nil];
}

/* Layers marked to display, displayed on the main thread as a commit would
   (the reference platform displays them when the transaction commits):
   those of a tree a view hosts; other trees have their own drawing. */
static NSMutableSet *layersToDisplay;
static BOOL          displayScheduled;
static void scheduleDisplay(CALayer *layer);

-(void)setNeedsDisplay {
   _needsDisplay=YES;
   scheduleDisplay(self);
}

-(void)setNeedsDisplayInRect:(CGRect)rect {
   _needsDisplay=YES;
   scheduleDisplay(self);
}

#define COLOR_PROPERTY(getter,setter,ivar) \
   -(CGColorRef)getter { return ivar; } \
   -(void)setter:(CGColorRef)value { value=CGColorRetain(value); CGColorRelease(ivar); ivar=value; layerChanged(self); }

COLOR_PROPERTY(backgroundColor,setBackgroundColor,_backgroundColor)
COLOR_PROPERTY(borderColor,setBorderColor,_borderColor)
COLOR_PROPERTY(shadowColor,setShadowColor,_shadowColor)

/* Minkar: the shadow's shape (see -setShadowPath:). */
-(CGPathRef)shadowPath {
   _CALayerShadowPath *box=objc_getAssociatedObject(self,&shadowPathKey);

   return (box!=nil)?box->_path:NULL;
}

-(void)setShadowPath:(CGPathRef)value {
   _CALayerShadowPath *box=nil;

   if(value!=NULL){
    box=[[[_CALayerShadowPath alloc] init] autorelease];
    box->_path=CGPathRetain(value);
   }
   objc_setAssociatedObject(self,&shadowPathKey,box,OBJC_ASSOCIATION_RETAIN);
   layerChanged(self);
}

#define VALUE_PROPERTY(type,getter,setter,ivar) \
   -(type)getter { return ivar; } \
   -(void)setter:(type)value { ivar=value; layerChanged(self); }

VALUE_PROPERTY(CGFloat,borderWidth,setBorderWidth,_borderWidth)
VALUE_PROPERTY(CGFloat,cornerRadius,setCornerRadius,_cornerRadius)
VALUE_PROPERTY(BOOL,masksToBounds,setMasksToBounds,_masksToBounds)
VALUE_PROPERTY(BOOL,allowsEdgeAntialiasing,setAllowsEdgeAntialiasing,_allowsEdgeAntialiasing)
VALUE_PROPERTY(CAEdgeAntialiasingMask,edgeAntialiasingMask,setEdgeAntialiasingMask,_edgeAntialiasingMask)

-(BOOL)isGeometryFlipped { return _geometryFlipped; }

-(BOOL)contentsAreFlipped {
   BOOL flipped=NO;
   for(CALayer *layer=self;layer!=nil;layer=[layer superlayer])
    if([layer isGeometryFlipped])
     flipped=!flipped;
   return flipped;
}
/* Where the sublayers go and how the contents are drawn change: drawn
   again, but not displayed again (the contents stay the app's). */
-(void)setGeometryFlipped:(BOOL)value {
   _geometryFlipped=value;
   layerChanged(self);
}

/* Whether the contents cover the layer (the same as opaque). */
-(BOOL)isOpaque { return _opaque; }
-(BOOL)contentsOpaque { return _opaque; }
-(void)setContentsOpaque:(BOOL)value { [self setOpaque:value]; }

-(CACornerMask)maskedCorners { return _maskedCorners; }
-(void)setMaskedCorners:(CACornerMask)value {
   _maskedCorners=value;
   layerChanged(self);
}
VALUE_PROPERTY(BOOL,isHidden,setHidden,_hidden)
VALUE_PROPERTY(BOOL,isDoubleSided,setDoubleSided,_doubleSided)
VALUE_PROPERTY(CGFloat,zPosition,setZPosition,_zPosition)
VALUE_PROPERTY(CGFloat,contentsScale,setContentsScale,_contentsScale)
VALUE_PROPERTY(CGRect,contentsRect,setContentsRect,_contentsRect)
VALUE_PROPERTY(BOOL,needsDisplayOnBoundsChange,setNeedsDisplayOnBoundsChange,_needsDisplayOnBoundsChange)
VALUE_PROPERTY(BOOL,drawsAsynchronously,setDrawsAsynchronously,_drawsAsynchronously)
VALUE_PROPERTY(float,shadowOpacity,setShadowOpacity,_shadowOpacity)
VALUE_PROPERTY(CGSize,shadowOffset,setShadowOffset,_shadowOffset)
VALUE_PROPERTY(CGFloat,shadowRadius,setShadowRadius,_shadowRadius)

#define COPY_PROPERTY(type,getter,setter,ivar) \
   -(type)getter { return ivar; } \
   -(void)setter:(type)value { value=[value copy]; [ivar release]; ivar=value; }

COPY_PROPERTY(NSString *,name,setName,_name)
COPY_PROPERTY(NSString *,contentsGravity,setContentsGravity,_contentsGravity)
COPY_PROPERTY(NSDictionary *,actions,setActions,_actions)
COPY_PROPERTY(NSDictionary *,style,setStyle,_style)

-(CALayer *)mask { return _mask; }
-(void)setMask:(CALayer *)value {
   value=[value retain];
   [_mask release];
   _mask=value;
}

-(void)insertSublayer:(CALayer *)layer atIndex:(unsigned)index {
   NSMutableArray *layers=[_sublayers mutableCopy];

   [layer removeFromSuperlayer];
   [layers insertObject:layer atIndex:MIN((NSUInteger)index,[layers count])];
   [self setSublayers:layers];
   [layers release];
}

-(void)insertSublayer:(CALayer *)layer below:(CALayer *)sibling {
   NSUInteger index=[_sublayers indexOfObjectIdenticalTo:sibling];
   [self insertSublayer:layer atIndex:(index==NSNotFound)?0:(unsigned)index];
}

-(void)insertSublayer:(CALayer *)layer above:(CALayer *)sibling {
   NSUInteger index=[_sublayers indexOfObjectIdenticalTo:sibling];
   [self insertSublayer:layer atIndex:(index==NSNotFound)?(unsigned)[_sublayers count]:(unsigned)index+1];
}

-(void)setNeedsLayout {
   _needsLayout=YES;
}

-(BOOL)needsLayout {
   return _needsLayout;
}

static char layoutManagerKey;

-(id)layoutManager {
   return objc_getAssociatedObject(self,&layoutManagerKey);
}

-(void)setLayoutManager:(id)manager {
   objc_setAssociatedObject(self,&layoutManagerKey,manager,OBJC_ASSOCIATION_RETAIN);
   [self setNeedsLayout];
}

static char autoresizingMaskKey;

-(unsigned int)autoresizingMask {
   return [objc_getAssociatedObject(self,&autoresizingMaskKey) unsignedIntValue];
}

-(void)setAutoresizingMask:(unsigned int)mask {
   objc_setAssociatedObject(self,&autoresizingMaskKey,mask==0 ? nil : [NSNumber numberWithUnsignedInt:mask],OBJC_ASSOCIATION_RETAIN);
}

-(void)resizeSublayersWithOldSize:(CGSize)size {
   for(CALayer *child in [[_sublayers copy] autorelease])
    [child resizeWithOldSuperlayerSize:size];
}

/* One axis: the change in the superlayer's size shared out among the
   flexible parts (the margin before, the size, the margin after) in
   proportion to what each was. */
static void autoresizeAxis(CGFloat *origin,CGFloat *length,CGFloat oldSuper,CGFloat newSuper,BOOL minFlex,BOOL sizeFlex,BOOL maxFlex){
   CGFloat delta=newSuper-oldSuper;
   CGFloat before=*origin,after=oldSuper-(*origin+*length);
   CGFloat total=(minFlex ? before : 0)+(sizeFlex ? *length : 0)+(maxFlex ? after : 0);
   int parts=(minFlex ? 1 : 0)+(sizeFlex ? 1 : 0)+(maxFlex ? 1 : 0);

   if(delta==0 || parts==0)
    return;
   if(total>0){
    if(minFlex)
     *origin+=delta*before/total;
    if(sizeFlex)
     *length+=delta*(*length)/total;
   }
   else {
    if(minFlex)
     *origin+=delta/parts;
    if(sizeFlex)
     *length+=delta/parts;
   }
   if(*length<0)
    *length=0;
}

-(void)resizeWithOldSuperlayerSize:(CGSize)size {
   unsigned int mask=[self autoresizingMask];
   CGSize superSize;
   CGRect frame;

   if(mask==kCALayerNotSizable || _superlayer==nil)
    return;
   superSize=[_superlayer bounds].size;
   frame=[self frame];
   autoresizeAxis(&frame.origin.x,&frame.size.width,size.width,superSize.width,
     (mask&kCALayerMinXMargin)!=0,(mask&kCALayerWidthSizable)!=0,(mask&kCALayerMaxXMargin)!=0);
   autoresizeAxis(&frame.origin.y,&frame.size.height,size.height,superSize.height,
     (mask&kCALayerMinYMargin)!=0,(mask&kCALayerHeightSizable)!=0,(mask&kCALayerMaxYMargin)!=0);
   if(!CGRectEqualToRect(frame,[self frame]))
    [self setFrame:frame];
}

-(void)layoutSublayers {
   id manager=[self layoutManager];

   if([manager respondsToSelector:@selector(layoutSublayersOfLayer:)])
    [manager layoutSublayersOfLayer:self];
   if([_delegate respondsToSelector:@selector(layoutSublayersOfLayer:)])
    [_delegate layoutSublayersOfLayer:self];
}

-(void)layoutIfNeeded {
   if(_needsLayout){
    _needsLayout=NO;
    [self layoutSublayers];
   }
   for(CALayer *child in _sublayers)
    [child layoutIfNeeded];
}

/* The transform from this layer's coordinates to its superlayer's: the
   frame's origin, and the transform about the anchor point (its affine
   part). */
-(CGAffineTransform)_toSuperlayer {
   CGAffineTransform t=CGAffineTransformMakeTranslation(_position.x,_position.y);
   CGAffineTransform own=CGAffineTransformMake(_transform.m11,_transform.m12,_transform.m21,_transform.m22,_transform.m41,_transform.m42);

   t=CGAffineTransformConcat(own,t);
   t=CGAffineTransformTranslate(t,-_bounds.size.width*_anchorPoint.x-_bounds.origin.x,-_bounds.size.height*_anchorPoint.y-_bounds.origin.y);
   return t;
}

-(CGAffineTransform)_toRoot {
   CGAffineTransform t=CGAffineTransformIdentity;
   for(CALayer *layer=self;layer->_superlayer!=nil;layer=layer->_superlayer)
    t=CGAffineTransformConcat(t,[layer _toSuperlayer]);
   return t;
}

-(CGPoint)convertPoint:(CGPoint)point toLayer:(CALayer *)layer {
   CGPoint root=CGPointApplyAffineTransform(point,[self _toRoot]);
   return (layer==nil)?root:CGPointApplyAffineTransform(root,CGAffineTransformInvert([layer _toRoot]));
}

-(CGPoint)convertPoint:(CGPoint)point fromLayer:(CALayer *)layer {
   return (layer==nil)?CGPointApplyAffineTransform(point,CGAffineTransformInvert([self _toRoot])):[layer convertPoint:point toLayer:self];
}

-(CGRect)convertRect:(CGRect)rect toLayer:(CALayer *)layer {
   CGAffineTransform t=[self _toRoot];
   if(layer!=nil)
    t=CGAffineTransformConcat(t,CGAffineTransformInvert([layer _toRoot]));
   return CGRectApplyAffineTransform(rect,t);
}

/* ---- time ----
   A layer's local time is its superlayer's (absolute time for the root)
   less its begin time, times its speed, plus its time offset, as the
   documentation of CAMediaTiming gives it. A speed of 0 stops time: the
   layer's time is its offset, and going back up the parent's time is
   unknown, so it is left as it is. */
static CFTimeInterval absoluteTimeOf(CALayer *layer,CFTimeInterval t){
   for(;layer!=nil;layer=[layer superlayer]){
    CATimingValues values;
    CFTimeInterval parent;

    CATimingValuesOf(layer,&values);
    if(CATimingParentTime(&values,t,&parent))
     t=parent;
   }
   return t;
}

static CFTimeInterval localTimeOf(CALayer *layer,CFTimeInterval t){
   CATimingValues values;

   if(layer==nil)
    return t;
   t=localTimeOf([layer superlayer],t);
   CATimingValuesOf(layer,&values);
   return CATimingLocalTime(&values,t);
}

-(CFTimeInterval)convertTime:(CFTimeInterval)t fromLayer:(CALayer *)layer {
   return localTimeOf(self,absoluteTimeOf(layer,t));
}

-(CFTimeInterval)convertTime:(CFTimeInterval)t toLayer:(CALayer *)layer {
   return localTimeOf(layer,absoluteTimeOf(self,t));
}

-(CGRect)convertRect:(CGRect)rect fromLayer:(CALayer *)layer {
   if(layer==nil)
    return CGRectApplyAffineTransform(rect,CGAffineTransformInvert([self _toRoot]));
   return [layer convertRect:rect toLayer:self];
}

-(BOOL)containsPoint:(CGPoint)point {
   return CGRectContainsPoint(_bounds,point);
}

/* The deepest visible layer under the point (in the superlayer's
   coordinates), front sublayers first. */
-(CALayer *)hitTest:(CGPoint)point {
   if(_hidden || _opacity<=0)
    return nil;
   CGPoint local=CGPointApplyAffineTransform(point,CGAffineTransformInvert([self _toSuperlayer]));

   if(_masksToBounds && ![self containsPoint:local])
    return nil;
   for(CALayer *child in [_sublayers reverseObjectEnumerator]){
    CALayer *hit=[child hitTest:local];
    if(hit!=nil)
     return hit;
   }
   return [self containsPoint:local]?self:nil;
}

/* The keys of the layer's animations in the order they were added (they
   are applied in that order), kept outside the instance variables. */
static char animationOrderKey;

static NSMutableArray *animationOrder(CALayer *layer,BOOL create) {
   NSMutableArray *order=objc_getAssociatedObject(layer,&animationOrderKey);

   if(order==nil && create){
    order=[NSMutableArray array];
    objc_setAssociatedObject(layer,&animationOrderKey,order,OBJC_ASSOCIATION_RETAIN);
   }
   return order;
}

-(id)presentationLayer {
   CALayer        *presentation;
   NSArray        *sublayers;
   CALayer        *superlayer;
   CFTimeInterval  layerTime;

   if(objc_getAssociatedObject(self,&presentationModelKey)!=nil)
    return self;
   presentation=[[[[self class] alloc] initWithLayer:self] autorelease];
   if(presentation==nil)
    return self;
   objc_setAssociatedObject(presentation,&presentationModelKey,self,OBJC_ASSOCIATION_RETAIN);
   if([_animations count]==0 || !animationTimeOfLayer(self,CACurrentMediaTime(),&layerTime))
    return presentation;
   /* Written while out of the tree: no view is told, no sublayer of the
      model resized. */
   superlayer=presentation->_superlayer;
   sublayers=presentation->_sublayers;
   presentation->_superlayer=nil;
   presentation->_sublayers=[NSArray new];
   for(NSString *key in [[animationOrder(self,NO) copy] autorelease]){
    CAAnimation *animation=[_animations objectForKey:key];

    if(animation!=nil)
     CAAnimationApplyToPresentation(animation,presentation,self,layerTime);
   }
   [presentation->_sublayers release];
   presentation->_sublayers=sublayers;
   presentation->_superlayer=superlayer;
   presentation->_needsDisplay=NO;
   presentation->_needsLayout=NO;
   return presentation;
}

-(id)modelLayer {
   CALayer *model=objc_getAssociatedObject(self,&presentationModelKey);

   return (model!=nil)?model:self;
}

/* Minkar: the angle an animation along a path with a rotation mode turns
   the layer to now (the renderer draws it). */
-(BOOL)_minkarHeadingForKey:(NSString *)key angle:(CGFloat *)angle {
   CFTimeInterval layerTime;
   CAAnimation   *animation=[_animations objectForKey:key];

   if(animation==nil || !animationTimeOfLayer(self,CACurrentMediaTime(),&layerTime))
    return NO;
   return CAAnimationHeadingAtTime(animation,layerTime,angle);
}

+(id)defaultValueForKey:(NSString *)key {
   return nil;
}

+(BOOL)needsDisplayForKey:(NSString *)key {
   return NO;
}

/* Minkar: only the corners in the mask are rounded (maskedCorners). */
static CGPathRef createRoundedPathWithCorners(CGRect rect,CGFloat radius,CACornerMask corners) {
   CGMutablePathRef path=CGPathCreateMutable();
   radius=MIN(radius,MIN(rect.size.width,rect.size.height)/2);
   if(radius<=0 || (corners&15)==0)
    CGPathAddRect(path,NULL,rect);
   else {
    CGFloat minX=CGRectGetMinX(rect),maxX=CGRectGetMaxX(rect),minY=CGRectGetMinY(rect),maxY=CGRectGetMaxY(rect);
    CGFloat r1=(corners&kCALayerMaxXMinYCorner)?radius:0,r2=(corners&kCALayerMaxXMaxYCorner)?radius:0;
    CGFloat r3=(corners&kCALayerMinXMaxYCorner)?radius:0,r0=(corners&kCALayerMinXMinYCorner)?radius:0;

    CGPathMoveToPoint(path,NULL,minX+r0,minY);
    if(r1>0) CGPathAddArcToPoint(path,NULL,maxX,minY,maxX,maxY,r1); else CGPathAddLineToPoint(path,NULL,maxX,minY);
    if(r2>0) CGPathAddArcToPoint(path,NULL,maxX,maxY,minX,maxY,r2); else CGPathAddLineToPoint(path,NULL,maxX,maxY);
    if(r3>0) CGPathAddArcToPoint(path,NULL,minX,maxY,minX,minY,r3); else CGPathAddLineToPoint(path,NULL,minX,maxY);
    if(r0>0) CGPathAddArcToPoint(path,NULL,minX,minY,maxX,minY,r0); else CGPathAddLineToPoint(path,NULL,minX,minY);
    CGPathCloseSubpath(path);
   }
   return path;
}

static CGPathRef createRoundedPath(CGRect rect,CGFloat radius) {
   return createRoundedPathWithCorners(rect,radius,15);
}

/* Where contents of the size go in the bounds, by contentsGravity (the
   layer's coordinates, y up). */
-(CGRect)_contentsFrameForSize:(CGSize)size {
   CGRect   b=_bounds;
   NSString *g=_contentsGravity;
   CGFloat  scale;

   if(g==nil || [g isEqualToString:kCAGravityResize] || size.width<=0 || size.height<=0)
    return b;
   if([g isEqualToString:kCAGravityResizeAspect] || [g isEqualToString:kCAGravityResizeAspectFill]){
    CGFloat sx=b.size.width/size.width,sy=b.size.height/size.height;
    scale=[g isEqualToString:kCAGravityResizeAspect]?MIN(sx,sy):MAX(sx,sy);
    size=CGSizeMake(size.width*scale,size.height*scale);
    return CGRectMake(CGRectGetMidX(b)-size.width/2,CGRectGetMidY(b)-size.height/2,size.width,size.height);
   }
   CGFloat x=CGRectGetMidX(b)-size.width/2,y=CGRectGetMidY(b)-size.height/2;
   if([g rangeOfString:@"eft"].location!=NSNotFound) x=CGRectGetMinX(b);
   if([g rangeOfString:@"ight"].location!=NSNotFound) x=CGRectGetMaxX(b)-size.width;
   if([g hasPrefix:@"top"]) y=CGRectGetMaxY(b)-size.height;
   if([g hasPrefix:@"bottom"]) y=CGRectGetMinY(b);
   return CGRectMake(x,y,size.width,size.height);
}

/* Minkar: an IOSurface's pixels as an image, read in place: the surface
   stays locked (read-only) and retained while the image lives, which is
   only while one drawing uses it. A copy of the whole surface on every
   drawing was most of Firefox's main thread. BGRA and RGBA surfaces,
   premultiplied. */
static void releaseSurfaceImage(void *info,const void *data,size_t size) {
   IOSurfaceRef surface=(IOSurfaceRef)info;

   (void)data;
   (void)size;
   IOSurfaceUnlock(surface,kIOSurfaceLockReadOnly,NULL);
   CFRelease(surface);
}

/* CAYUVImage.c: a video decoder's YCbCr surface, converted. */
extern int        _CAIsYCbCrSurfaceFormat(OSType format);
extern CGImageRef _CACreateImageFromYCbCrSurface(IOSurfaceRef surface);

static CGImageRef createImageFromSurface(IOSurfaceRef surface,BOOL opaque) {
   size_t   width=IOSurfaceGetWidth(surface),height=IOSurfaceGetHeight(surface);
   size_t   rowBytes=IOSurfaceGetBytesPerRow(surface);
   OSType   format=IOSurfaceGetPixelFormat(surface);
   uint32_t info;

   if(format=='BGRA' || format==0)
    info=(opaque?kCGImageAlphaNoneSkipFirst:kCGImageAlphaPremultipliedFirst)|kCGBitmapByteOrder32Little;
   else if(format=='RGBA')
    info=(opaque?kCGImageAlphaNoneSkipLast:kCGImageAlphaPremultipliedLast)|kCGBitmapByteOrder32Big;
   else if(_CAIsYCbCrSurfaceFormat(format))
    return _CACreateImageFromYCbCrSurface(surface);
   else
    return NULL;
   if(width==0 || height==0 || rowBytes<width*4)
    return NULL;
   IOSurfaceLock(surface,kIOSurfaceLockReadOnly,NULL);
   const void *base=IOSurfaceGetBaseAddress(surface);
   if(base==NULL){
    IOSurfaceUnlock(surface,kIOSurfaceLockReadOnly,NULL);
    return NULL;
   }
   CFRetain(surface);
   CGColorSpaceRef   space=CGColorSpaceCreateDeviceRGB();
   CGDataProviderRef provider=CGDataProviderCreateWithData((void *)surface,base,rowBytes*height,releaseSurfaceImage);
   CGImageRef        image=CGImageCreate(width,height,8,32,rowBytes,space,info,provider,NULL,false,kCGRenderingIntentDefault);
   CGDataProviderRelease(provider);
   CGColorSpaceRelease(space);
   return image;
}

/* The contents to draw: an image, or an IOSurface's pixels, cut to
   contentsRect (in the unit square, from the bottom left). */
-(CGImageRef)_copyContentsImage {
   CGImageRef image=NULL;

   if(_contents==nil)
    return NULL;
   CFTypeID type=CFGetTypeID((CFTypeRef)_contents);
   if(type==CGImageGetTypeID())
    image=CGImageRetain((CGImageRef)_contents);
   else if(type==IOSurfaceGetTypeID())
    image=createImageFromSurface((IOSurfaceRef)_contents,_opaque);
   if(image!=NULL && !CGRectEqualToRect(_contentsRect,CGRectMake(0,0,1,1)) && !CGRectIsEmpty(_contentsRect)){
    CGFloat    w=CGImageGetWidth(image),h=CGImageGetHeight(image);
    CGRect     crop=CGRectMake(_contentsRect.origin.x*w,(1-_contentsRect.origin.y-_contentsRect.size.height)*h,
                               _contentsRect.size.width*w,_contentsRect.size.height*h);
    CGImageRef part=CGImageCreateWithImageInRect(image,CGRectIntegral(crop));

    CGImageRelease(image);
    image=part;
   }
   return image;
}

-(void)renderInContext:(CGContextRef)context {
   [treeLock() lock];
   [self _renderInContextLocked:context flipped:NO];
   [treeLock() unlock];
}

/* flipped: an ancestor's geometryFlipped turned y down here, so contents
   are drawn turned back, to show upright. */
-(void)_renderInContextLocked:(CGContextRef)context flipped:(BOOL)flipped {
   CGPathRef shape;

   if(_hidden || context==NULL)
    return;
   [self layoutIfNeeded];
   CGContextSaveGState(context);
   CGContextSetAlpha(context,_opacity);
   shape=createRoundedPathWithCorners(_bounds,_cornerRadius,(CACornerMask)_maskedCorners);
   if(_masksToBounds){
    CGContextAddPath(context,shape);
    CGContextClip(context);
   }
   if(_backgroundColor!=NULL){
    CGContextSetFillColorWithColor(context,_backgroundColor);
    CGContextAddPath(context,shape);
    CGContextFillPath(context);
   }
   CGImageRef image=[self _copyContentsImage];
   if(image!=NULL){
    CGSize size=CGSizeMake(CGImageGetWidth(image)/_contentsScale,CGImageGetHeight(image)/_contentsScale);
    CGRect frame=[self _contentsFrameForSize:size];

    if(flipped){
     CGContextSaveGState(context);
     CGContextTranslateCTM(context,0,CGRectGetMinY(frame)+CGRectGetMaxY(frame));
     CGContextScaleCTM(context,1,-1);
     CGContextDrawImage(context,frame,image);
     CGContextRestoreGState(context);
    }
    else
     CGContextDrawImage(context,frame,image);
    CGImageRelease(image);
   }
   else
    [self drawInContext:context];
   NSArray *ordered=[_sublayers sortedArrayUsingComparator:^NSComparisonResult(CALayer *a,CALayer *b){
      return (a->_zPosition<b->_zPosition)?NSOrderedAscending:(a->_zPosition>b->_zPosition)?NSOrderedDescending:NSOrderedSame;
   }];
   /* A flipped layer's sublayers are placed from its top edge down. */
   if(_geometryFlipped){
    CGContextTranslateCTM(context,0,CGRectGetMinY(_bounds)+CGRectGetMaxY(_bounds));
    CGContextScaleCTM(context,1,-1);
   }
   for(CALayer *child in ordered){
    CGContextSaveGState(context);
    CGContextConcatCTM(context,[child _toSuperlayer]);
    [child _renderInContextLocked:context flipped:flipped!=_geometryFlipped];
    CGContextRestoreGState(context);
   }
   if(_borderWidth>0 && _borderColor!=NULL){
    if(_geometryFlipped){
     CGContextScaleCTM(context,1,-1);
     CGContextTranslateCTM(context,0,-(CGRectGetMinY(_bounds)+CGRectGetMaxY(_bounds)));
    }
    CGPathRef inner=createRoundedPathWithCorners(CGRectInset(_bounds,_borderWidth/2,_borderWidth/2),MAX(0,_cornerRadius-_borderWidth/2),(CACornerMask)_maskedCorners);
    CGContextSetStrokeColorWithColor(context,_borderColor);
    CGContextSetLineWidth(context,_borderWidth);
    CGContextAddPath(context,inner);
    CGContextStrokePath(context);
    CGPathRelease(inner);
   }
   CGPathRelease(shape);
   CGContextRestoreGState(context);
}

/* The layer keeps a copy; with no key it makes one. An animation whose
   begin time is 0 begins now, in the layer's time (CAAnimation's beginTime
   page): the copy's begin time is set to that. */
-(void)addAnimation:(CAAnimation *)animation forKey:(NSString *)key {
   CALayerAnimationRun *run;
   CFTimeInterval       now;

   if(animation==nil)
    return;
   animation=[[animation copy] autorelease];
   if(key==nil)
    key=[NSString stringWithFormat:@"_CAAnimation%p",animation];
   [self removeAnimationForKey:key];

   if([animation beginTime]==0 && animationTimeOfLayer(self,CACurrentMediaTime(),&now))
    [animation setBeginTime:now];
   [_animations setObject:animation forKey:key];
   [animationOrder(self,YES) addObject:key];
   /* The frames are drawn by the context of the tree's root (a view's
      layer), whichever layer of the tree the animation is on. */
   for(CALayer *up=self;up!=nil;up=[up superlayer])
    if([up _context]!=nil){
     [[up _context] startTimerIfNeeded];
     break;
    }

   run=[[[CALayerAnimationRun alloc] init] autorelease];
   run->_layer=self;
   run->_key=[key copy];
   run->_animation=[animation retain];
   [animationRuns(self) setObject:run forKey:key];
   [run performSelector:@selector(start) withObject:nil afterDelay:0
       inModes:[NSArray arrayWithObject:NSRunLoopCommonModes]];
   [self retain];
   onMainThread(^{
    if(!run->_stopped && [animationRuns(self) objectForKey:run->_key]==run)
     scheduleRun(run);
    [self release];
   });
}

/* An animation's end was waited for: it is over, or the layer's time went
   another way meanwhile and the end is waited for again. */
-(void)_animationRunDidEnd:(CALayerAnimationRun *)run {
   NSMutableDictionary *runs=animationRuns(self);
   CFTimeInterval       end;

   if([runs objectForKey:run->_key]!=run)
    return;
   if(!animationIsOver(self,run->_animation)){
    end=endOfAnimation(self,run->_animation);
    if(isinf(end))
     return;
    if(end-CACurrentMediaTime()>0.001){
     scheduleRun(run);
     return;
    }
    /* A timer that fired a moment early, or a layer whose own active time
       is over too: the end is here, and nothing else would tell it. */
   }
   [[run retain] autorelease];
   [runs removeObjectForKey:run->_key];
   if([run->_animation isRemovedOnCompletion] && [_animations objectForKey:run->_key]==run->_animation){
    [_animations removeObjectForKey:run->_key];
    [animationOrder(self,NO) removeObject:run->_key];
   }
   [run stopFinished:YES];
}

-(CAAnimation *)animationForKey:(NSString *)key {
   return [_animations objectForKey:key];
}

-(void)removeAllAnimations {
   for(NSString *key in [_animations allKeys])
    [self removeAnimationForKey:key];
}

/* Removed before its active time is over, it did not finish. */
-(void)removeAnimationForKey:(NSString *)key {
   NSMutableDictionary *runs;
   CALayerAnimationRun *run;

   if(key==nil)
    return;
   runs=objc_getAssociatedObject(self,&animationRunsKey);
   run=[[[runs objectForKey:key] retain] autorelease];
   [_animations removeObjectForKey:key];
   [animationOrder(self,NO) removeObject:key];
   if(run!=nil){
    [runs removeObjectForKey:key];
    [run stopFinished:NO];
   }
}

/* In the order they were added. */
-(NSArray *)animationKeys {
   NSMutableArray *keys=[NSMutableArray array];

   for(NSString *key in animationOrder(self,NO))
    if([_animations objectForKey:key]!=nil)
     [keys addObject:key];
   return keys;
}

-valueForKey:(NSString *)key {
// FIXME: KVC appears broken for structs

   if([key isEqualToString:@"bounds"])
    return [NSValue valueWithRect:_bounds];
   if([key isEqualToString:@"frame"])
    return [NSValue valueWithRect:[self frame]];
    
   return [super valueForKey:key];
}

-(id <CAAction>)actionForKey:(NSString *)key {
   CABasicAnimation *basic=[CABasicAnimation animationWithKeyPath:key];
   
   [basic setFromValue:[self valueForKey:key]];
   
   return basic;
}

-(NSNumber *)_textureId {
   return _textureId;
}

-(void)_setTextureId:(NSNumber *)value {
   value=[value copy];
   [_textureId release];
   _textureId=value;
}

@end

static void displayMarked(void) {
   NSArray *layers;

   @synchronized([CALayer class]){
    layers=[[layersToDisplay allObjects] retain];
    [layersToDisplay removeAllObjects];
    displayScheduled=NO;
   }
   for(CALayer *layer in layers){
    _CALayerHostReference *reference=copyHostReference(layer);
    if(reference!=nil && objc_loadWeak(&reference->_view)!=nil)
     [layer displayIfNeeded];
    [reference release];
   }
   [layers release];
}

static void scheduleDisplay(CALayer *layer) {
   @synchronized([CALayer class]){
    if(layersToDisplay==nil)
     layersToDisplay=[[NSMutableSet alloc] init];
    [layersToDisplay addObject:layer];
    if(displayScheduled)
     return;
    displayScheduled=YES;
   }
   dispatch_async(dispatch_get_main_queue(),^{ displayMarked(); });
}

/* The reference to the view that hosts the layer's tree, retained, or nil.
   Under the tree's lock: a layer's parent is not retained, and stays while
   it is held. */
static _CALayerHostReference *copyHostReference(CALayer *layer) {
   _CALayerHostReference *reference;
   CALayer               *root=layer;

   [treeLock() lock];
   while([root superlayer]!=nil)
    root=[root superlayer];
   reference=[objc_getAssociatedObject(root,&hostViewKey) retain];
   [treeLock() unlock];
   return reference;
}

static void layerChanged(CALayer *layer) {
   _CALayerHostReference *reference=copyHostReference(layer);

   [reference performSelectorOnMainThread:@selector(treeDidChange) withObject:nil waitUntilDone:NO];
   [reference release];
}

@implementation CALayer (DynamicRange)

-(CADynamicRange)preferredDynamicRange {
   NSString *range=objc_getAssociatedObject(self,&preferredDynamicRangeKey);
   return range!=nil?range:CADynamicRangeAutomatic;
}

-(void)setPreferredDynamicRange:(CADynamicRange)range {
   objc_setAssociatedObject(self,&preferredDynamicRangeKey,range,OBJC_ASSOCIATION_COPY);
}

@end
