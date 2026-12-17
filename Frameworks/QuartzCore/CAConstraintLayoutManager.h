/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The constraint layout manager.
 */

#import <QuartzCore/CALayer.h>

@interface CAConstraintLayoutManager : NSObject
+ (instancetype)layoutManager;
- (void)layoutSublayersOfLayer:(CALayer *)layer;
@end
