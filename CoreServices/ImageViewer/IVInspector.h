/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The inspector: the front image's name, type, size in pixels, resolution,
 * colour model, file size and frames.
 */

#import <Cocoa/Cocoa.h>

@interface IVInspector : NSWindowController
+ (instancetype)sharedInspector;
- (void)toggleInspector:(id)sender;
/* What the front image window shows. */
- (void)update;
@end
