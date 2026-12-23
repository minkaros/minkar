/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <QuartzCore/CAKeyframeAnimation.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSRaise.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the string of kCAAnimationLinear; no source
   in the tree gives it, so it holds its own name. Searched for in group
   cr/unsourced-9 (20 Dec 2026) without a source; not searched again
   (Docs/Licensing.md). */
NSString *const kCAAnimationLinear=@"kCAAnimationLinear";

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

-(void)setPath:(CGPathRef)value {
   if(value!=NULL)
    NSUnimplementedMethod(); /* kept, but the renderer does not follow it */
   CGPathRetain(value);
   CGPathRelease(_path);
   _path=value;
}

@end
