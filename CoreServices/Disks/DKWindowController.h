/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Disks' window, as the reference's disk utility: the disks and volumes
 * in a sidebar (Internal, External, Disk Images); the chosen one's name,
 * size and file system, how full it is, and its details; First Aid,
 * Erase, Mount or Unmount, Eject; new blank images and images opened.
 */

#import <Cocoa/Cocoa.h>

@interface DKWindowController : NSWindowController

- (void)firstAid:(id)sender;
- (void)erase:(id)sender;
- (void)mountOrUnmount:(id)sender;
- (void)eject:(id)sender;
- (void)newBlankImage:(id)sender;
- (void)openDiskImage:(id)sender;
- (void)refresh:(id)sender;

@end
