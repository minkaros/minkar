/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The image at a scale, centred in the scroll view when smaller than it;
 * the arrow keys ask for the image before or after it.
 */

#import <Cocoa/Cocoa.h>

@class IVDocument;

@protocol IVImageViewNavigation <NSObject>
- (void)showImageAtOffset:(NSInteger)offset;
@end

@interface IVImageView : NSView
@property (nonatomic, weak) IVDocument *document;
@property (nonatomic) CGFloat scale;
@property (nonatomic, weak) id<IVImageViewNavigation> navigation;
/* Sizes itself to the image at its scale, and at least to its clip view. */
- (void)fitFrame;
@end
