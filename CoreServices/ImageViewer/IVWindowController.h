/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * An image's window: the image at a scale that fits the screen when it is
 * larger, the window sized to it; zoom, turns and flips; the images of its
 * folder one after another; copy, export and print.
 */

#import <Cocoa/Cocoa.h>

@interface IVWindowController : NSWindowController

- (void)zoomIn:(id)sender;
- (void)zoomOut:(id)sender;
- (void)actualSize:(id)sender;
- (void)zoomToFit:(id)sender;
- (void)rotateLeft:(id)sender;
- (void)rotateRight:(id)sender;
- (void)flipHorizontal:(id)sender;
- (void)flipVertical:(id)sender;
- (void)nextImage:(id)sender;
- (void)previousImage:(id)sender;
- (void)copy:(id)sender;
- (void)exportImage:(id)sender;
- (void)printDocument:(id)sender;
- (void)startSlideshow:(id)sender;

@end
