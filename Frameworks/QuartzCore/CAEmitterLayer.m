/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <QuartzCore/CAEmitterLayer.h>
#import <Foundation/NSArray.h>
#import <Foundation/NSRaise.h>

/* MINKAR-INTERFACE-UNSOURCED-WAITING: the strings of kCAEmitterLayerPoint and
   kCAEmitterLayerAdditive; no source in the tree gives them, so they hold
   their own names. The point shape is the default; the render mode's
   default (unordered) is held as nil, as its string has no source. Searched
   for in group cr/unsourced-9 (20 Dec 2026) without a source; not searched
   again (Docs/Licensing.md). */
NSString *const kCAEmitterLayerPoint=@"kCAEmitterLayerPoint";
NSString *const kCAEmitterLayerAdditive=@"kCAEmitterLayerAdditive";

@implementation CAEmitterLayer

-init {
   self=[super init];
   if(self!=nil){
    _birthRate=1;
    _lifetime=1;
    _velocity=1;
    _scale=1;
    _spin=1;
    _emitterShape=[kCAEmitterLayerPoint copy];
   }
   return self;
}

/* Minkar: a copy of another emitter layer (for its presentation layer). */
-initWithLayer:(id)other {
   CAEmitterLayer *layer=other;

   self=[super initWithLayer:other];
   if(self==nil || ![layer isKindOfClass:[CAEmitterLayer class]])
    return self;
   _emitterCells=[layer->_emitterCells copy];
   _birthRate=layer->_birthRate;
   _lifetime=layer->_lifetime;
   _emitterPosition=layer->_emitterPosition;
   _emitterZPosition=layer->_emitterZPosition;
   _emitterSize=layer->_emitterSize;
   _emitterDepth=layer->_emitterDepth;
   _emitterShape=[layer->_emitterShape copy];
   _emitterMode=[layer->_emitterMode copy];
   _renderMode=[layer->_renderMode copy];
   _preservesDepth=layer->_preservesDepth;
   _velocity=layer->_velocity;
   _scale=layer->_scale;
   _spin=layer->_spin;
   _seed=layer->_seed;
   return self;
}

-(void)dealloc {
   [_emitterCells release];
   [_emitterShape release];
   [_emitterMode release];
   [_renderMode release];
   [super dealloc];
}

-(NSArray *)emitterCells { return _emitterCells; }
-(void)setEmitterCells:(NSArray *)value {
   if([value count]>0)
    NSUnimplementedMethod(); /* the cells are kept, no particle is drawn */
   value=[value copy];
   [_emitterCells release];
   _emitterCells=value;
}

#define COPY_PROPERTY(getter,setter,ivar) \
-(NSString *)getter { return ivar; } \
-(void)setter:(NSString *)value { value=[value copy]; [ivar release]; ivar=value; }

#define VALUE_PROPERTY(type,getter,setter,ivar) \
-(type)getter { return ivar; } \
-(void)setter:(type)value { ivar=value; }

COPY_PROPERTY(emitterShape,setEmitterShape,_emitterShape)
COPY_PROPERTY(emitterMode,setEmitterMode,_emitterMode)
COPY_PROPERTY(renderMode,setRenderMode,_renderMode)
VALUE_PROPERTY(float,birthRate,setBirthRate,_birthRate)
VALUE_PROPERTY(float,lifetime,setLifetime,_lifetime)
VALUE_PROPERTY(CGPoint,emitterPosition,setEmitterPosition,_emitterPosition)
VALUE_PROPERTY(CGFloat,emitterZPosition,setEmitterZPosition,_emitterZPosition)
VALUE_PROPERTY(CGSize,emitterSize,setEmitterSize,_emitterSize)
VALUE_PROPERTY(CGFloat,emitterDepth,setEmitterDepth,_emitterDepth)
VALUE_PROPERTY(BOOL,preservesDepth,setPreservesDepth,_preservesDepth)
VALUE_PROPERTY(float,velocity,setVelocity,_velocity)
VALUE_PROPERTY(float,scale,setScale,_scale)
VALUE_PROPERTY(float,spin,setSpin,_spin)
VALUE_PROPERTY(unsigned int,seed,setSeed,_seed)

@end
