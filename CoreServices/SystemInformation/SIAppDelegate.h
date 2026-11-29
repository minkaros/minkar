/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Cocoa/Cocoa.h>
#import "SIWindowController.h"

@interface SIAppDelegate : NSObject <NSApplicationDelegate>
@property (readonly) SIWindowController *windowController;
- (void)buildMenus;
@end
