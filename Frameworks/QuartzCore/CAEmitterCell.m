/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The properties are kept in a dictionary, by name, so key-value coding
 * and the accessors agree. The defaults are the documented ones: enabled,
 * a scale and a contentsScale of 1, the whole contents (the unit
 * rectangle), and zero for every other number.
 */

#import <QuartzCore/CAEmitterCell.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSString.h>
#import <Foundation/NSValue.h>

@implementation CAEmitterCell

+(instancetype)emitterCell {
   return [[[self alloc] init] autorelease];
}

+(id)defaultValueForKey:(NSString *)key {
   if([key isEqualToString:@"enabled"])
    return [NSNumber numberWithBool:YES];
   if([key isEqualToString:@"scale"] || [key isEqualToString:@"contentsScale"] || [key isEqualToString:@"speed"])
    return [NSNumber numberWithDouble:1];
   if([key isEqualToString:@"contentsRect"]){
    CGRect unit=CGRectMake(0,0,1,1);
    return [NSValue valueWithBytes:&unit objCType:@encode(CGRect)];
   }
   return nil;
}

-(BOOL)shouldArchiveValueForKey:(NSString *)key {
   return YES;
}

-init {
   self=[super init];
   if(self!=nil)
    _values=[[NSMutableDictionary alloc] init];
   return self;
}

-(void)dealloc {
   [_values release];
   [super dealloc];
}

-(id)valueForKey:(NSString *)key {
   id value=[_values objectForKey:key];
   return value!=nil?value:[[self class] defaultValueForKey:key];
}

-(void)setValue:(id)value forKey:(NSString *)key {
   if(value==nil)
    [_values removeObjectForKey:key];
   else
    [_values setObject:value forKey:key];
}

static double number(CAEmitterCell *self,NSString *key){
   return [[self valueForKey:key] doubleValue];
}

static void setNumber(CAEmitterCell *self,NSString *key,double value){
   [self setValue:[NSNumber numberWithDouble:value] forKey:key];
}

#define NUMBER_PROPERTY(type,getter,setter) \
-(type)getter { return (type)number(self,@#getter); } \
-(void)setter:(type)value { setNumber(self,@#getter,value); }

#define OBJECT_PROPERTY(type,getter,setter,copying) \
-(type)getter { return [self valueForKey:@#getter]; } \
-(void)setter:(type)value { id v=copying?[[value copy] autorelease]:value; [self setValue:v forKey:@#getter]; }

-(BOOL)isEnabled { return [[self valueForKey:@"enabled"] boolValue]; }
-(void)setEnabled:(BOOL)value { [self setValue:[NSNumber numberWithBool:value] forKey:@"enabled"]; }
-(BOOL)autoreverses { return [[self valueForKey:@"autoreverses"] boolValue]; }
-(void)setAutoreverses:(BOOL)value { [self setValue:[NSNumber numberWithBool:value] forKey:@"autoreverses"]; }

NUMBER_PROPERTY(float,birthRate,setBirthRate)
NUMBER_PROPERTY(float,lifetime,setLifetime)
NUMBER_PROPERTY(float,lifetimeRange,setLifetimeRange)
NUMBER_PROPERTY(CGFloat,emissionLatitude,setEmissionLatitude)
NUMBER_PROPERTY(CGFloat,emissionLongitude,setEmissionLongitude)
NUMBER_PROPERTY(CGFloat,emissionRange,setEmissionRange)
NUMBER_PROPERTY(CGFloat,velocity,setVelocity)
NUMBER_PROPERTY(CGFloat,velocityRange,setVelocityRange)
NUMBER_PROPERTY(CGFloat,xAcceleration,setXAcceleration)
NUMBER_PROPERTY(CGFloat,yAcceleration,setYAcceleration)
NUMBER_PROPERTY(CGFloat,zAcceleration,setZAcceleration)
NUMBER_PROPERTY(CGFloat,scale,setScale)
NUMBER_PROPERTY(CGFloat,scaleRange,setScaleRange)
NUMBER_PROPERTY(CGFloat,scaleSpeed,setScaleSpeed)
NUMBER_PROPERTY(CGFloat,spin,setSpin)
NUMBER_PROPERTY(CGFloat,spinRange,setSpinRange)
NUMBER_PROPERTY(float,redRange,setRedRange)
NUMBER_PROPERTY(float,greenRange,setGreenRange)
NUMBER_PROPERTY(float,blueRange,setBlueRange)
NUMBER_PROPERTY(float,alphaRange,setAlphaRange)
NUMBER_PROPERTY(float,redSpeed,setRedSpeed)
NUMBER_PROPERTY(float,greenSpeed,setGreenSpeed)
NUMBER_PROPERTY(float,blueSpeed,setBlueSpeed)
NUMBER_PROPERTY(float,alphaSpeed,setAlphaSpeed)
NUMBER_PROPERTY(CGFloat,contentsScale,setContentsScale)
NUMBER_PROPERTY(float,minificationFilterBias,setMinificationFilterBias)
NUMBER_PROPERTY(CFTimeInterval,beginTime,setBeginTime)
NUMBER_PROPERTY(CFTimeInterval,duration,setDuration)
NUMBER_PROPERTY(float,repeatCount,setRepeatCount)
NUMBER_PROPERTY(CFTimeInterval,repeatDuration,setRepeatDuration)
NUMBER_PROPERTY(float,speed,setSpeed)
NUMBER_PROPERTY(CFTimeInterval,timeOffset,setTimeOffset)

OBJECT_PROPERTY(NSString *,name,setName,YES)
OBJECT_PROPERTY(id,contents,setContents,NO)
OBJECT_PROPERTY(NSString *,minificationFilter,setMinificationFilter,YES)
OBJECT_PROPERTY(NSString *,magnificationFilter,setMagnificationFilter,YES)
OBJECT_PROPERTY(NSArray *,emitterCells,setEmitterCells,YES)
OBJECT_PROPERTY(NSDictionary *,style,setStyle,YES)
OBJECT_PROPERTY(NSString *,fillMode,setFillMode,YES)

-(CGColorRef)color { return (CGColorRef)[self valueForKey:@"color"]; }
-(void)setColor:(CGColorRef)value { [self setValue:(id)value forKey:@"color"]; }

-(CGRect)contentsRect {
   CGRect rect=CGRectZero;
   [[self valueForKey:@"contentsRect"] getValue:&rect];
   return rect;
}

-(void)setContentsRect:(CGRect)value {
   [self setValue:[NSValue valueWithBytes:&value objCType:@encode(CGRect)] forKey:@"contentsRect"];
}

@end
