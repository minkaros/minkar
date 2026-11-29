/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Cocoa/Cocoa.h>
#import "CLWindowController.h"
#import "CLTapeController.h"

@interface CLAppDelegate : NSObject <NSApplicationDelegate>
@property (readonly) CLWindowController *windowController;
@property (readonly) CLTapeController *tapeController;
- (void)buildMenus;
@end
