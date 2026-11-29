/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The slideshow: a folder's images on the whole screen over black, one
 * every four seconds; the arrows go back and on, Space pauses, Escape
 * ends it.
 */

#import <Cocoa/Cocoa.h>

@interface IVSlideshow : NSObject
+ (instancetype)sharedSlideshow;
- (void)showImages:(NSArray<NSURL *> *)images startingAt:(NSURL *)first;
- (void)stop;
@property (nonatomic, readonly) BOOL running;
@end
