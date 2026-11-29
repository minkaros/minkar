/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Cocoa/Cocoa.h>

@interface AMAppDelegate : NSObject <NSApplicationDelegate>
- (void)buildMenus;
- (void)expandArchive:(id)sender;
- (void)createArchive:(id)sender;
@end
