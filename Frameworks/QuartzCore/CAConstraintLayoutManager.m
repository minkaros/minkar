/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The constraint layout manager. Layers carry no constraints yet
 * (CAConstraint is not in the tree; no designated app asks for it), so
 * every sublayer keeps the frame it has: what the manager does for
 * sublayers without constraints.
 */

#import <QuartzCore/CAConstraintLayoutManager.h>

@implementation CAConstraintLayoutManager

+ (instancetype)layoutManager {
    return [[[self alloc] init] autorelease];
}

- (void)layoutSublayersOfLayer:(CALayer *)layer {
    (void)layer;
}

@end
