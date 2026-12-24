/* Copyright (c) 2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#include <math.h>
#import <sys/param.h>
#import <AppKit/NSAnimation.h>
#import <Foundation/NSString.h>
#import <AppKit/NSRaise.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSValue.h>
#import <Foundation/NSTimer.h>
#import <Foundation/NSRunLoop.h>
#import <Foundation/NSThread.h>
#import <Foundation/NSAutoreleasePool.h>
#import <objc/runtime.h>

NSString * const NSAnimationProgressMarkNotification=@"NSAnimationProgressMarkNotification";

NSString *NSAnimationTriggerOrderIn=@"NSAnimationTriggerOrderIn";
NSString *NSAnimationTriggerOrderOut=@"NSAnimationTriggerOrderOut";

NSString *NSAnimationRunLoopMode=@"NSAnimationRunLoopMode";

/* An animation linked to start when another reaches a progress
   (-startWhenAnimation:reachesProgress:). The links are kept beside the
   animation that is watched, so that NSAnimation's instance variables do
   not change; the one linked is retained until it is started. */
@interface NSAnimationProgressLink : NSObject {
@public
   NSAnimation        *animation;
   NSAnimationProgress progress;
}
@end

@implementation NSAnimationProgressLink
-(void)dealloc {
   [animation release];
   [super dealloc];
}
@end

static char startLinksKey;

@implementation NSAnimation

-initWithDuration:(NSTimeInterval)duration animationCurve:(NSAnimationCurve)curve {
   _duration=duration;
   _curve=curve;
   _frameRate=0;	/* the default rate, as on the reference */
   _blockingMode=NSAnimationBlocking;
   _delegate=nil;
   _progressMarks=[NSMutableArray new];
   _currentValue=0;
   _runLoopModes=nil; // nil== default, modal and event tracking
   return self;
}

-(void)dealloc {
   [_progressMarks release];
   [_runLoopModes release];
   [super dealloc];
}

/* Minkar: the time between frames; a frame rate of 0 is the default,
   60 a second. */
-(NSTimeInterval)_frameInterval {
   return (_frameRate>0)?1.0/_frameRate:1.0/60.0;
}

-copyWithZone:(NSZone *)zone {
   NSAnimation *result=NSCopyObject(self,0,zone);

   result->_currentValue=0;
   result->_currentProgress=0;
   result->_progressMarks=[_progressMarks mutableCopy];
   result->_runLoopModes=[_runLoopModes copy];
   result->_isAnimating=NO;
   result->_timer=nil;

   return result;
}

-(NSTimeInterval)duration {
   return _duration;
}

-(NSAnimationCurve)animationCurve {
   return _curve;
}

-(float)frameRate {
   return _frameRate;
}

-(NSAnimationBlockingMode)animationBlockingMode {
   return _blockingMode;
}

-delegate {
   return _delegate;
}

-(NSArray *)progressMarks {
   return _progressMarks;
}

-(void)setDuration:(NSTimeInterval)interval {
   _duration=interval;
}

-(void)setAnimationCurve:(NSAnimationCurve)curve {
   _curve=curve;
}

-(void)setFrameRate:(float)fps {
   _frameRate=fps;
}

-(void)setAnimationBlockingMode:(NSAnimationBlockingMode)mode {
   _blockingMode=mode;
}

-(void)setDelegate:delegate {
   _delegate=delegate;
}

-(void)setProgressMarks:(NSArray *)marks {
   NSMutableArray *mcopy=[marks mutableCopy];
   [_progressMarks release];
   _progressMarks=mcopy;
}

-(void)addProgressMark:(NSAnimationProgress)mark {
   if(mark<0)
    mark=0;
   else if(mark>1)
    mark=1;

   [_progressMarks addObject:[NSNumber numberWithFloat:mark]];
   NSUnimplementedMethod();
}

-(void)removeProgressMark:(NSAnimationProgress)mark {
   NSUnimplementedMethod();
}

-(NSAnimationProgress)currentProgress {
   return _currentProgress;
}

/* Minkar: the progress through the curve (as measured on the reference:
   ease in and out 0.5-0.5cos(pi p), ease in 1-cos(pi p/2), ease out
   sin(pi p/2), linear p), or the delegate's value for it. It was never
   set, so it was always 0. */
-(float)currentValue {
   double p=_currentProgress;

   if([_delegate respondsToSelector:@selector(animation:valueForProgress:)])
    return [_delegate animation:self valueForProgress:_currentProgress];
   switch(_curve){
    case NSAnimationEaseInOut: return (float)(0.5-0.5*cos(M_PI*p));
    case NSAnimationEaseIn: return (float)(1.0-cos(M_PI*p/2.0));
    case NSAnimationEaseOut: return (float)sin(M_PI*p/2.0);
    default: return (float)p;
   }
}

-(BOOL)isAnimating {
   return _isAnimating;
}

-(NSArray *)runLoopModesForAnimating {
   return _runLoopModes;
}

-(void)setCurrentProgress:(NSAnimationProgress)progress {
   _currentProgress=MAX(0.0,MIN(1.0,progress));   /* as on the reference */
}

-(void)clearStartAnimation {
   NSUnimplementedMethod();
}

-(void)clearStopAnimation {
   NSUnimplementedMethod();
}

/* The threaded mode's frames: the progress set on the main thread (a
   view animation moves its views there), the end told on this thread, as
   on the reference. */
-(void)_setProgressOnMainThread:(NSNumber *)progress {
   if(_isAnimating){
    [self setCurrentProgress:[progress floatValue]];
    [self _startLinkedAnimations];
   }
}

/* The animations linked to this one's progress start when it reaches
   theirs, each once, in the order they were linked. */
-(void)_startLinkedAnimations {
   NSMutableArray *links=objc_getAssociatedObject(self,&startLinksKey);
   NSMutableArray *reached=nil;

   for(NSAnimationProgressLink *link in links)
    if(_currentProgress>=link->progress){
     if(reached==nil)
      reached=[NSMutableArray array];
     [reached addObject:link];
    }
   if(reached==nil)
    return;
   [links removeObjectsInArray:reached];
   for(NSAnimationProgressLink *link in reached)
    [link->animation startAnimation];
}

-(void)_runThreaded:(id)unused {
   NSAutoreleasePool *pool=[NSAutoreleasePool new];

   while(_isAnimating){
    [NSThread sleepForTimeInterval:[self _frameInterval]];
    if(!_isAnimating)
     break;

    float progress=([NSDate timeIntervalSinceReferenceDate]-_startTime)/_duration;

    if(!(progress<1.0))
     progress=1.0;
    [self performSelectorOnMainThread:@selector(_setProgressOnMainThread:) withObject:[NSNumber numberWithFloat:progress] waitUntilDone:YES];
    if(progress>=1.0){
     /* No longer animating when told the end, as on the reference (the
        thread holds the animation until it returns). */
     [self performSelectorOnMainThread:@selector(stopAnimation) withObject:nil waitUntilDone:YES];
     if([_delegate respondsToSelector:@selector(animationDidEnd:)])
      [_delegate performSelector:@selector(animationDidEnd:) withObject:self];
     break;
    }
    [pool release];
    pool=[NSAutoreleasePool new];
   }
   [pool release];
}

-(void)_setCurrentProgressAndEndIfNeeded:(NSAnimationProgress)progress {
   if(_isAnimating){
      progress=MAX(0.0,MIN(1.0,progress));
      [self setCurrentProgress:progress];
      [self _startLinkedAnimations];

      if(progress>=1.0){
         if([_delegate respondsToSelector:@selector(animationDidEnd:)])
            [_delegate performSelector:@selector(animationDidEnd:) withObject:self];

         [self stopAnimation];
      }
   }
}

-(void)timer:(NSTimer *)timer {
   NSTimeInterval currentTime=[NSDate timeIntervalSinceReferenceDate];
   NSTimeInterval elapsedTime=currentTime-_startTime;
   float          progress=elapsedTime/_duration;

   [self _setCurrentProgressAndEndIfNeeded:progress];
}

-(void)startAnimation {
   if(!_isAnimating){

    if([_delegate respondsToSelector:@selector(animationShouldStart:)])
     if(![_delegate animationShouldStart:self])
      return;

    [self retain];
    _isAnimating=YES;
    _startTime=[NSDate timeIntervalSinceReferenceDate];

    switch(_blockingMode){

     case NSAnimationBlocking:
      _timer=[NSTimer timerWithTimeInterval:[self _frameInterval] target:self selector:@selector(timer:) userInfo:nil repeats:YES];

      [[NSRunLoop currentRunLoop] addTimer:_timer forMode:NSAnimationRunLoopMode];

      while(_isAnimating)
       [[NSRunLoop currentRunLoop] runMode:NSAnimationRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:_duration]];

      [self _setCurrentProgressAndEndIfNeeded:1.0];
      break;

     case NSAnimationNonblocking:
      _timer=[NSTimer scheduledTimerWithTimeInterval:[self _frameInterval] target:self selector:@selector(timer:) userInfo:nil repeats:YES];
      break;

     case NSAnimationNonblockingThreaded:
      [NSThread detachNewThreadSelector:@selector(_runThreaded:) toTarget:self withObject:nil];
      break;
   }

}

}

-(void)stopAnimation {
   if(_isAnimating){
      _isAnimating=NO;
      [_timer invalidate];
      _timer=nil;
      [self autorelease];
   }
}

/* As the documentation says: this animation starts when animation reaches
   progress (as it runs, on the thread it reports its progress on). Linked
   again, the new progress replaces the old. */
-(void)startWhenAnimation:(NSAnimation *)animation reachesProgress:(NSAnimationProgress)progress {
   NSMutableArray          *links;
   NSAnimationProgressLink *link;

   if(animation==nil || animation==self)
    return;
   links=objc_getAssociatedObject(animation,&startLinksKey);
   if(links==nil){
    links=[NSMutableArray array];
    objc_setAssociatedObject(animation,&startLinksKey,links,OBJC_ASSOCIATION_RETAIN);
   }
   for(NSAnimationProgressLink *old in [[links copy] autorelease])
    if(old->animation==self)
     [links removeObject:old];
   link=[[NSAnimationProgressLink alloc] init];
   link->animation=[self retain];
   link->progress=MAX(0.0,MIN(1.0,progress));
   [links addObject:link];
   [link release];
}

-(void)stopWhenAnimation:(NSAnimation *)animation reachesProgress:(NSAnimationProgress)progress {
   NSUnimplementedMethod();
}

@end
