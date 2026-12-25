/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <QuartzCore/CAKeyframeAnimation.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSRaise.h>
#include <math.h>
#include <stdlib.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the string of kCAAnimationLinear; no source
   in the tree gives it, so it holds its own name. Searched for in group
   cr/unsourced-9 (20 Dec 2026) without a source; not searched again
   (Docs/Licensing.md). */
NSString *const kCAAnimationLinear=@"kCAAnimationLinear";

/* MINKAR-INTERFACE-UNSOURCED: the strings of kCAAnimationDiscrete,
   kCAAnimationPaced, kCAAnimationCubic, kCAAnimationCubicPaced,
   kCAAnimationRotateAuto and kCAAnimationRotateAutoReverse: the documentation
   gives the names, not the strings, and no source in the tree gives them.
   Each holds its own name, as kCAAnimationLinear does (group
   cr/appkit-unimplemented-1, 25 Dec 2026; Docs/Licensing.md). */
NSString *const kCAAnimationDiscrete=@"kCAAnimationDiscrete";
NSString *const kCAAnimationPaced=@"kCAAnimationPaced";
NSString *const kCAAnimationCubic=@"kCAAnimationCubic";
NSString *const kCAAnimationCubicPaced=@"kCAAnimationCubicPaced";
NSString *const kCAAnimationRotateAuto=@"kCAAnimationRotateAuto";
NSString *const kCAAnimationRotateAutoReverse=@"kCAAnimationRotateAutoReverse";

@implementation CAKeyframeAnimation

-initWithKeyPath:(NSString *)keyPath {
   self=[super initWithKeyPath:keyPath];
   if(self!=nil)
    _calculationMode=[kCAAnimationLinear copy];
   return self;
}

-init {
   return [self initWithKeyPath:nil];
}

-(void)dealloc {
   [_values release];
   CGPathRelease(_path);
   [_keyTimes release];
   [_timingFunctions release];
   [_calculationMode release];
   [_tensionValues release];
   [_continuityValues release];
   [_biasValues release];
   [_rotationMode release];
   [super dealloc];
}

-copyWithZone:(NSZone *)zone {
   CAKeyframeAnimation *copy=[super copyWithZone:zone];

   copy->_values=[_values copy];
   copy->_path=CGPathRetain(_path);
   copy->_keyTimes=[_keyTimes copy];
   copy->_timingFunctions=[_timingFunctions copy];
   copy->_calculationMode=[_calculationMode copy];
   copy->_tensionValues=[_tensionValues copy];
   copy->_continuityValues=[_continuityValues copy];
   copy->_biasValues=[_biasValues copy];
   copy->_rotationMode=[_rotationMode copy];
   return copy;
}

#define COPY_PROPERTY(type,ivar,getter,setter) \
-(type)getter { return ivar; } \
-(void)setter:(type)value { value=[value copy]; [ivar release]; ivar=value; }

COPY_PROPERTY(NSArray *,_values,values,setValues)
COPY_PROPERTY(NSArray *,_keyTimes,keyTimes,setKeyTimes)
COPY_PROPERTY(NSArray *,_timingFunctions,timingFunctions,setTimingFunctions)
COPY_PROPERTY(NSString *,_calculationMode,calculationMode,setCalculationMode)
COPY_PROPERTY(NSArray *,_tensionValues,tensionValues,setTensionValues)
COPY_PROPERTY(NSArray *,_continuityValues,continuityValues,setContinuityValues)
COPY_PROPERTY(NSArray *,_biasValues,biasValues,setBiasValues)
COPY_PROPERTY(NSString *,_rotationMode,rotationMode,setRotationMode)

-(CGPathRef)path {
   return _path;
}

/* Followed by the renderer (_pathPoint:angle:atProgress:). */
-(void)setPath:(CGPathRef)value {
   CGPathRetain(value);
   CGPathRelease(_path);
   _path=value;
}

/* The path as key frames, each the end of one of its elements (the first a
   move's point), with the polyline that leads to it from the one before:
   lines as they are, curves in kCurveSteps straight pieces. */
enum { kCurveSteps=16 };

typedef struct {
   CGPoint   *points;	/* the polyline's points, in order */
   NSInteger *frameEnds;	/* for each key frame, the index of its point */
   NSInteger  pointCount,frameCount,capacity,frameCapacity;
   CGPoint    subpathStart,current;
} PathFrames;

static void addPoint(PathFrames *frames,CGPoint point) {
   if(frames->pointCount==frames->capacity){
    frames->capacity=frames->capacity*2+16;
    frames->points=realloc(frames->points,frames->capacity*sizeof(CGPoint));
   }
   frames->points[frames->pointCount++]=point;
   frames->current=point;
}

static void endFrame(PathFrames *frames) {
   if(frames->frameCount==frames->frameCapacity){
    frames->frameCapacity=frames->frameCapacity*2+16;
    frames->frameEnds=realloc(frames->frameEnds,frames->frameCapacity*sizeof(NSInteger));
   }
   frames->frameEnds[frames->frameCount++]=frames->pointCount-1;
}

static void collectElement(void *info,const CGPathElement *element) {
   PathFrames *frames=info;
   CGPoint     from=frames->current;
   NSInteger   i;

   switch(element->type){
    case kCGPathElementMoveToPoint:
     frames->subpathStart=element->points[0];
     addPoint(frames,element->points[0]);
     break;
    case kCGPathElementAddLineToPoint:
     addPoint(frames,element->points[0]);
     break;
    case kCGPathElementAddQuadCurveToPoint:
     for(i=1;i<=kCurveSteps;i++){
      CGFloat t=(CGFloat)i/kCurveSteps,u=1-t;
      CGPoint c=element->points[0],e=element->points[1];

      addPoint(frames,CGPointMake(u*u*from.x+2*u*t*c.x+t*t*e.x,u*u*from.y+2*u*t*c.y+t*t*e.y));
     }
     break;
    case kCGPathElementAddCurveToPoint:
     for(i=1;i<=kCurveSteps;i++){
      CGFloat t=(CGFloat)i/kCurveSteps,u=1-t;
      CGPoint c1=element->points[0],c2=element->points[1],e=element->points[2];

      addPoint(frames,CGPointMake(u*u*u*from.x+3*u*u*t*c1.x+3*u*t*t*c2.x+t*t*t*e.x,
                                  u*u*u*from.y+3*u*u*t*c1.y+3*u*t*t*c2.y+t*t*t*e.y));
     }
     break;
    case kCGPathElementCloseSubpath:
     addPoint(frames,frames->subpathStart);
     break;
   }
   endFrame(frames);
}

static CGFloat distance(CGPoint a,CGPoint b) {
   return hypot(b.x-a.x,b.y-a.y);
}

/* The point at distance along the polyline from point index first to
   index last, and the direction there. */
static CGPoint pointAlong(PathFrames *frames,NSInteger first,NSInteger last,CGFloat along,CGFloat *angle) {
   NSInteger i;

   for(i=first;i<last;i++){
    CGPoint a=frames->points[i],b=frames->points[i+1];
    CGFloat piece=distance(a,b);

    if(piece>0)
     *angle=atan2(b.y-a.y,b.x-a.x);
    if(along<=piece || i==last-1){
     CGFloat t=(piece>0)?MIN(1,MAX(0,along/piece)):1;

     return CGPointMake(a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t);
    }
    along-=piece;
   }
   return frames->points[last];
}

static CGFloat lengthBetween(PathFrames *frames,NSInteger first,NSInteger last) {
   CGFloat   length=0;
   NSInteger i;

   for(i=first;i<last;i++)
    length+=distance(frames->points[i],frames->points[i+1]);
   return length;
}

/* Minkar: where the path puts the layer at a progress from 0 to 1 (after
   the animation's timing), and the direction it heads there (radians, for
   rotationMode; turned half round for kCAAnimationRotateAutoReverse). NO
   without a path. The documentation's rules for a path: discrete jumps from
   key frame to key frame; paced and cubic paced go at one speed along the
   whole path, key times ignored; linear and cubic give each key frame its
   key time (spread evenly without them) and go along each piece at one
   speed. Cubic modes follow the path's own curves, which are its shape. */
-(BOOL)_pathPoint:(CGPoint *)point angle:(CGFloat *)angle atProgress:(double)progress {
   PathFrames frames={ NULL,NULL,0,0,0,0,{0,0},{0,0} };
   NSString  *mode=_calculationMode;
   CGFloat    heading=0;
   NSInteger  count;

   if(_path==NULL)
    return NO;
   CGPathApply(_path,&frames,collectElement);
   count=frames.frameCount;
   if(count==0){
    free(frames.points);
    free(frames.frameEnds);
    return NO;
   }
   progress=MIN(1,MAX(0,progress));

   if(count==1)
    *point=frames.points[0];
   else if([mode isEqualToString:kCAAnimationDiscrete]){
    NSInteger frame=MIN(count-1,(NSInteger)floor(progress*count));
    NSInteger end=frames.frameEnds[frame];

    *point=frames.points[end];
    if(end>0)
     pointAlong(&frames,end-1,end,0,&heading);
   }
   else if([mode isEqualToString:kCAAnimationPaced] || [mode isEqualToString:kCAAnimationCubicPaced])
    *point=pointAlong(&frames,0,frames.pointCount-1,progress*lengthBetween(&frames,0,frames.pointCount-1),&heading);
   else {
    NSArray  *keyTimes=([_keyTimes count]==(NSUInteger)count)?_keyTimes:nil;
    NSInteger i;

    for(i=0;i<count-1;i++){
     double start=keyTimes?[[keyTimes objectAtIndex:i] doubleValue]:(double)i/(count-1);
     double end=keyTimes?[[keyTimes objectAtIndex:i+1] doubleValue]:(double)(i+1)/(count-1);

     if(progress<=end || i==count-2){
      double    local=(end>start)?MIN(1,MAX(0,(progress-start)/(end-start))):1;
      NSInteger first=frames.frameEnds[i],last=frames.frameEnds[i+1];

      *point=pointAlong(&frames,first,last,local*lengthBetween(&frames,first,last),&heading);
      break;
     }
    }
   }
   if(angle!=NULL)
    *angle=[_rotationMode isEqualToString:kCAAnimationRotateAutoReverse]?heading+M_PI:heading;
   free(frames.points);
   free(frames.frameEnds);
   return YES;
}

@end
