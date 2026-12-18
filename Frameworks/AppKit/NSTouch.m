/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSTouch: Minkar makes no touches (NSTouch.h); a touch holds what it was
 * made with. A direct touch's location in a view (a Touch Bar's) has no
 * device to come from here, so it is the origin.
 */

#import <AppKit/NSTouch.h>
#import <Foundation/NSZone.h>

@implementation NSTouch

-copyWithZone:(NSZone *)zone {
   return [self retain];
}

-(void)dealloc {
   [_identity release];
   [_device release];
   [super dealloc];
}

-(id<NSObject,NSCopying>)identity {
   return _identity;
}

-(NSTouchPhase)phase {
   return _phase;
}

-(NSPoint)normalizedPosition {
   return _normalizedPosition;
}

-(BOOL)isResting {
   return _resting;
}

-(id)device {
   return _device;
}

-(NSSize)deviceSize {
   return _deviceSize;
}

-(NSTouchType)type {
   return _type;
}

-(NSPoint)locationInView:(NSView *)view {
   return NSZeroPoint;
}

-(NSPoint)previousLocationInView:(NSView *)view {
   return NSZeroPoint;
}

@end
