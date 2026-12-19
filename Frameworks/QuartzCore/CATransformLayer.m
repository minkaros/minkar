/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CATransformLayer (VSCodium imports it, 19 Dec 2026): see the header.
 */

#import <QuartzCore/CATransformLayer.h>

@implementation CATransformLayer

/* Its own contents are never drawn. */
- (void)display {
}

- (void)drawInContext:(CGContextRef)context {
}

/* The documentation: a transform layer is not hit itself; its sublayers
   are. */
- (CALayer *)hitTest:(CGPoint)point {
    CALayer *hit = [super hitTest:point];
    return hit == self ? nil : hit;
}

@end
