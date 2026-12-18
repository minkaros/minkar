/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <QuartzCore/CALayer.h>
#import <QuartzCore/CAEmitterCell.h>

CA_EXPORT NSString *const kCAEmitterLayerPoint;
CA_EXPORT NSString *const kCAEmitterLayerAdditive;

/* A layer that emits particles from its cells. Its properties are kept;
   Minkar does not draw the particles yet, and says so (once, in the
   system log) when cells are given. */
@interface CAEmitterLayer : CALayer {
    NSArray *_emitterCells;
    float _birthRate;
    float _lifetime;
    CGPoint _emitterPosition;
    CGFloat _emitterZPosition;
    CGSize _emitterSize;
    CGFloat _emitterDepth;
    NSString *_emitterShape;
    NSString *_emitterMode;
    NSString *_renderMode;
    BOOL _preservesDepth;
    float _velocity;
    float _scale;
    float _spin;
    unsigned int _seed;
}

@property(copy) NSArray *emitterCells;
@property float birthRate;
@property float lifetime;
@property CGPoint emitterPosition;
@property CGFloat emitterZPosition;
@property CGSize emitterSize;
@property CGFloat emitterDepth;
@property(copy) NSString *emitterShape;
@property(copy) NSString *emitterMode;
@property(copy) NSString *renderMode;
@property BOOL preservesDepth;
@property float velocity;
@property float scale;
@property float spin;
@property unsigned int seed;

@end
