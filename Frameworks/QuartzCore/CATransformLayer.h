/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <QuartzCore/CALayer.h>

/* A layer that only arranges its sublayers in 3D: it draws nothing of its
   own (no contents, background or border). Minkar's compositor draws the
   sublayers flattened into their parent's plane, as for any layer. */
@interface CATransformLayer : CALayer
@end
