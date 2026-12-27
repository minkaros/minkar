/* SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */
/* The animator proxies of NSAnimatablePropertyContainer and what drives
   them. Written from the public documentation of
   NSAnimatablePropertyContainer, NSAnimationContext and NSView: a change
   made through an object's animator moves the property from its value to
   the new one over the current context's duration (at once when it is 0),
   and a group's completion handler runs once its animations have ended.

   The values are stepped by one timer of the main run loop, in its common
   modes (so that they move during event tracking and modal panels too),
   for layer-backed views as for the others: each step calls the object's
   own setter, which draws the view again. */
#import "NSAnimator.h"
#import "NSAnimationContext.h"
#import <Foundation/NSArray.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSProxy.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSString.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSTimer.h>
#import <QuartzCore/CABasicAnimation.h>
#import <QuartzCore/CAMediaTimingFunction.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>
#include <string.h>

/* The most CGFloats a value may have (an NSRect has four). */
#define MAX_COMPONENTS 8

/* ---- Groups ------------------------------------------------------------ */

/* What a group of NSAnimationContext keeps beside it (its instance
   variables are public and stay as they are): how many of the animations
   started in it are still running, and whether it has ended. */
@interface NSAnimatorGroup : NSObject {
@public
   NSInteger _running;
   BOOL      _startedAny;
   BOOL      _ended;
   void    (^_completion)(void);
}
@end

static char groupKey;

@implementation NSAnimatorGroup

-(void)dealloc {
   [_completion release];
   [super dealloc];
}

/* The completion handler goes to the main queue, so that it runs after
   the step that ended the last animation has returned, and once. */
-(void)completeIfDone {
   void (^completion)(void);

   if(!_ended || _running>0 || _completion==nil)
    return;
   completion=_completion;
   _completion=nil;
   dispatch_async(dispatch_get_main_queue(),^{
      completion();
      [completion release];
   });
}

-(void)animationStarted {
   _running++;
   _startedAny=YES;
}

-(void)animationEnded {
   if(_running>0)
    _running--;
   [self completeIfDone];
}

@end

static NSAnimatorGroup *trackerOfGroup(NSAnimationContext *group,BOOL create) {
   NSAnimatorGroup *tracker=objc_getAssociatedObject(group,&groupKey);

   if(tracker==nil && create){
    tracker=[[[NSAnimatorGroup alloc] init] autorelease];
    objc_setAssociatedObject(group,&groupKey,tracker,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
   }
   return tracker;
}

void NSAnimatorGroupDidEnd(NSAnimationContext *group,void (^completion)(void)) {
   NSAnimatorGroup *tracker=trackerOfGroup(group,NO);

   if(tracker==nil || !tracker->_startedAny){
    /* No animation: the handler runs once the group's duration has
       passed, as it did before. */
    if(completion!=nil){
     void (^copy)(void)=[completion copy];
     NSTimeInterval duration=[group duration];

     dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(MAX(duration,0)*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        copy();
        [copy release];
     });
    }
    if(tracker!=nil)
     tracker->_ended=YES;
    return;
   }
   tracker->_ended=YES;
   tracker->_completion=[completion copy];
   [tracker completeIfDone];
}

/* ---- Values ------------------------------------------------------------ */

/* How many CGFloats a value of this type is: 1 for a CGFloat, the number
   of members for a structure made only of CGFloats (nested ones too, as
   NSRect's NSPoint and NSSize), and 0 for any other type. */
static NSUInteger componentsOfType(const char *type) {
   NSUInteger count=0;
   int        depth=0;

   if(type==NULL)
    return 0;
   while(*type!='\0' && strchr("rnNoORV",*type)!=NULL)
    type++;
   if(type[0]=='d')
    return (type[1]=='\0' || (type[1]>='0' && type[1]<='9'))?1:0;
   if(type[0]!='{')
    return 0;
   for(;*type!='\0';type++){
    if(*type=='{'){
     depth++;
     while(*type!='\0' && *type!='=' && *type!='}')
      type++;
     if(*type=='}'){
      /* A structure without members. */
      return 0;
     }
     if(*type=='\0')
      return 0;
    }
    else if(*type=='}'){
     if(--depth==0)
      return (type[1]=='\0' || (type[1]>='0' && type[1]<='9'))?count:0;
    }
    else if(*type=='d'){
     if(++count>MAX_COMPONENTS)
      return 0;
    }
    else if(*type>='0' && *type<='9')
     ;
    else
     return 0;
   }
   return 0;
}

/* The key of a setter of one argument ("setFrameOrigin:" is
   "frameOrigin"), nil for any other selector. */
static NSString *keyOfSetter(SEL selector) {
   const char *name=sel_getName(selector);
   size_t      length=strlen(name);

   if(length<5 || strncmp(name,"set",3)!=0 || name[length-1]!=':')
    return nil;
   if(memchr(name,':',length-1)!=NULL)
    return nil;
   if(name[3]<'A' || name[3]>'Z')
    return nil;

   NSString *key=[[[NSString alloc] initWithBytes:name+3 length:length-4 encoding:NSASCIIStringEncoding] autorelease];
   if(key==nil)
    return nil;
   return [[[key substringToIndex:1] lowercaseString] stringByAppendingString:[key substringFromIndex:1]];
}

/* A cubic Bézier timing function from (0,0) to (1,1) at time t: the curve's
   x is solved for t by bisection (it rises from 0 to 1 when the control
   points' x are within [0,1], as a timing function's are), and its y
   given. */
static double bezierComponent(double s,double p1,double p2) {
   double r=1-s;

   return 3*r*r*s*p1+3*r*s*s*p2+s*s*s;
}

static double paceAtTime(CAMediaTimingFunction *function,double t) {
   float  c1[2],c2[2];
   double low=0,high=1,s=t;
   int    i;

   if(t<=0)
    return 0;
   if(t>=1)
    return 1;
   [function getControlPointAtIndex:1 values:c1];
   [function getControlPointAtIndex:2 values:c2];
   for(i=0;i<40;i++){
    s=(low+high)/2;
    if(bezierComponent(s,c1[0],c2[0])<t)
     low=s;
    else
     high=s;
   }
   return bezierComponent(s,c1[1],c2[1]);
}

/* ---- Running animations ----------------------------------------------- */

@interface NSAnimatorRun : NSObject {
@public
   id                     _object;
   NSString              *_key;
   NSInvocation          *_setter;
   NSUInteger             _count;
   double                 _from[MAX_COMPONENTS];
   double                 _to[MAX_COMPONENTS];
   NSTimeInterval         _start;
   NSTimeInterval         _duration;
   CAMediaTimingFunction *_function;
   NSArray               *_groups;
}
@end

@implementation NSAnimatorRun

-(void)dealloc {
   [_object release];
   [_key release];
   [_setter release];
   [_function release];
   [_groups release];
   [super dealloc];
}

-(void)applyFraction:(double)fraction {
   double     value[MAX_COMPONENTS];
   NSUInteger i;

   for(i=0;i<_count;i++)
    value[i]=(fraction>=1)?_to[i]:_from[i]+(_to[i]-_from[i])*fraction;
   [_setter setArgument:value atIndex:2];
   [_setter invokeWithTarget:_object];
}

-(void)endGroups {
   NSArray *groups=[_groups autorelease];

   _groups=nil;
   for(NSAnimatorGroup *group in groups)
    [group animationEnded];
}

@end

static NSMutableArray *runs;
static NSTimer        *stepTimer;

@interface NSAnimatorDriver : NSObject
@end

@implementation NSAnimatorDriver

+(void)step:(NSTimer *)timer {
   NSTimeInterval  now=[NSDate timeIntervalSinceReferenceDate];
   NSArray        *current=[[runs copy] autorelease];
   NSMutableArray *ended=[NSMutableArray array];

   for(NSAnimatorRun *run in current){
    double elapsed=now-run->_start;

    if(![runs containsObject:run])
     continue;
    if(elapsed>=run->_duration){
     [run retain];
     [runs removeObject:run];
     [run applyFraction:1];
     [ended addObject:run];
     [run release];
    }
    else
     [run applyFraction:paceAtTime(run->_function,elapsed/run->_duration)];
   }
   /* The groups learn of their animations' ends once every value of
      this step is set. */
   for(NSAnimatorRun *run in ended)
    [run endGroups];
   if([runs count]==0){
    [stepTimer invalidate];
    [stepTimer release];
    stepTimer=nil;
   }
}

@end

/* An animation of the same key of the same object stops where it is: the
   new value starts from there. Its groups count it as ended. */
static void stopRunOfKey(id object,NSString *key) {
   for(NSAnimatorRun *run in [[runs copy] autorelease]){
    if(run->_object==object && [run->_key isEqualToString:key]){
     [run retain];
     [runs removeObject:run];
     [run endGroups];
     [run release];
    }
   }
}

static void startRun(NSAnimatorRun *run) {
   NSMutableArray *groups=[NSMutableArray array];

   for(NSAnimationContext *context in NSAnimationContextOpenGroups()){
    NSAnimatorGroup *tracker=trackerOfGroup(context,YES);

    [tracker animationStarted];
    [groups addObject:tracker];
   }
   run->_groups=[groups copy];
   if(runs==nil)
    runs=[[NSMutableArray alloc] init];
   [runs addObject:run];
   if(stepTimer==nil){
    stepTimer=[[NSTimer timerWithTimeInterval:1.0/60.0 target:[NSAnimatorDriver class] selector:@selector(step:) userInfo:nil repeats:YES] retain];
    [[NSRunLoop mainRunLoop] addTimer:stepTimer forMode:NSRunLoopCommonModes];
   }
}

/* The pacing of a group whose context and animation give no timing
   function: the default timing function of the tree's Core Animation (a
   CAAnimation without one is paced linearly, as its timingFunction page
   says; that page does not decide this case).
   MINKAR-INTERFACE-UNSOURCED: the documentation read for this does not say
   which pacing an animator change takes when no timing function is set. */
static CAMediaTimingFunction *defaultPacing(void) {
   return [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionDefault];
}

/* Whether the change the invocation makes is animated: if so it is
   started and YES returned, and the invocation is not made. */
static BOOL animateInvocation(id object,NSInvocation *invocation) {
   NSString *key=keyOfSetter([invocation selector]);

   if(key==nil || ![NSThread isMainThread])
    return NO;

   NSMethodSignature *setterSignature=[invocation methodSignature];
   NSUInteger         count=componentsOfType([setterSignature getArgumentTypeAtIndex:2]);
   id                 animation=nil;

   if(count==0 || ![object respondsToSelector:@selector(animationForKey:)])
    return NO;
   animation=[object animationForKey:key];
   if(animation==nil)
    return NO;

   /* A new value for the key: the running animation stops. */
   stopRunOfKey(object,key);

   NSAnimationContext *context=[NSAnimationContext currentContext];
   NSTimeInterval      duration=[context duration];
   CAMediaTimingFunction *function=[context timingFunction];

   if([animation isKindOfClass:[CAAnimation class]]){
    if([(CAAnimation *)animation duration]>0)
     duration=[(CAAnimation *)animation duration];
    if([(CAAnimation *)animation timingFunction]!=nil)
     function=[(CAAnimation *)animation timingFunction];
   }
   if(!(duration>0))
    return NO;

   SEL                getter=NSSelectorFromString(key);
   NSMethodSignature *getterSignature;

   if(![object respondsToSelector:getter])
    return NO;
   getterSignature=[object methodSignatureForSelector:getter];
   if([getterSignature numberOfArguments]!=2 || componentsOfType([getterSignature methodReturnType])!=count)
    return NO;

   NSAnimatorRun *run=[[[NSAnimatorRun alloc] init] autorelease];
   NSInvocation  *read=[NSInvocation invocationWithMethodSignature:getterSignature];

   [read setSelector:getter];
   [read invokeWithTarget:object];
   [read getReturnValue:run->_from];
   [invocation getArgument:run->_to atIndex:2];

   run->_object=[object retain];
   run->_key=[key copy];
   run->_count=count;
   run->_setter=[[NSInvocation invocationWithMethodSignature:setterSignature] retain];
   [run->_setter setSelector:[invocation selector]];
   run->_start=[NSDate timeIntervalSinceReferenceDate];
   run->_duration=duration;
   run->_function=[(function!=nil?function:defaultPacing()) retain];
   startRun(run);
   return YES;
}

/* ---- The proxy --------------------------------------------------------- */

@interface NSAnimatorProxy : NSProxy {
   id _object; /* not retained: the object keeps its proxy */
}
@end

@implementation NSAnimatorProxy

-(id)_initWithObject:(id)object {
   _object=object;
   return self;
}

-(NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
   return [_object methodSignatureForSelector:selector];
}

-(void)forwardInvocation:(NSInvocation *)invocation {
   if(animateInvocation(_object,invocation))
    return;
   /* Any other message, and a change made at once: a running animation
      of the key stops, so that it does not overwrite the new value. */
   NSString *key=keyOfSetter([invocation selector]);

   if(key!=nil && [NSThread isMainThread])
    stopRunOfKey(_object,key);
   [invocation invokeWithTarget:_object];
}

-(instancetype)animator {
   return self;
}

-(BOOL)respondsToSelector:(SEL)selector {
   return [_object respondsToSelector:selector];
}

-(BOOL)isKindOfClass:(Class)aClass {
   return [_object isKindOfClass:aClass];
}

-(BOOL)isMemberOfClass:(Class)aClass {
   return [_object isMemberOfClass:aClass];
}

-(BOOL)conformsToProtocol:(Protocol *)protocol {
   return [_object conformsToProtocol:protocol];
}

-(Class)class {
   return [_object class];
}

-(NSUInteger)hash {
   return [_object hash];
}

-(BOOL)isEqual:(id)other {
   return [_object isEqual:other];
}

-(NSString *)description {
   return [_object description];
}

@end

static char proxyKey;
static char animationsKey;

id NSAnimatorProxyForObject(id object) {
   NSAnimatorProxy *proxy;

   if(object==nil)
    return nil;
   @synchronized([NSAnimatorProxy class]){
    proxy=objc_getAssociatedObject(object,&proxyKey);
    if(proxy==nil){
     proxy=[[NSAnimatorProxy alloc] _initWithObject:object];
     objc_setAssociatedObject(object,&proxyKey,proxy,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
     [proxy release];
    }
   }
   return proxy;
}

NSDictionary *NSAnimatorAnimationsOfObject(id object) {
   NSDictionary *animations=objc_getAssociatedObject(object,&animationsKey);

   return (animations!=nil)?animations:[NSDictionary dictionary];
}

void NSAnimatorSetAnimationsOfObject(id object,NSDictionary *animations) {
   objc_setAssociatedObject(object,&animationsKey,animations,OBJC_ASSOCIATION_COPY_NONATOMIC);
}

id NSAnimatorDefaultAnimationForKey(NSString *key) {
   CABasicAnimation *animation=[CABasicAnimation animationWithKeyPath:key];

   /* No duration of its own: the context's. */
   [animation setDuration:0];
   return animation;
}
