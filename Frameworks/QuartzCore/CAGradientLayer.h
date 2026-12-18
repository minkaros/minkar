/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <QuartzCore/CALayer.h>

typedef NSString *CAGradientLayerType NS_TYPED_ENUM;

CA_EXPORT CAGradientLayerType const kCAGradientLayerAxial NS_SWIFT_NAME(axial);
CA_EXPORT CAGradientLayerType const kCAGradientLayerRadial NS_SWIFT_NAME(radial);
CA_EXPORT CAGradientLayerType const kCAGradientLayerConic NS_SWIFT_NAME(conic);

/* A layer that draws a gradient over its bounds. Points are in the unit
   coordinate space of the bounds.
   - axial: from startPoint to endPoint, the end colors extended past them;
   - radial: an ellipse centered at startPoint, whose radii reach endPoint;
   - conic: around startPoint, starting in the direction of endPoint. */
@interface CAGradientLayer : CALayer {
    NSArray *_colors;
    NSArray *_locations;
    CGPoint _startPoint;
    CGPoint _endPoint;
    CAGradientLayerType _type;
}

@property(copy) NSArray *colors;
@property(copy) NSArray<NSNumber *> *locations;
@property CGPoint startPoint;
@property CGPoint endPoint;
@property(copy) CAGradientLayerType type;

@end
