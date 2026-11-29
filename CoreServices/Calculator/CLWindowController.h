/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The calculator's window: the display and the keypad of its mode
 * (Basic, Scientific, Programmer), typed into from the keyboard too.
 */

#import <AppKit/AppKit.h>
#import "CLEngine.h"

@class CLTapeController;

@interface CLWindowController : NSWindowController

@property (nonatomic, readonly) CLEngine *engine;
@property (nonatomic, strong) CLTapeController *tape;

- (void)chooseMode:(id)sender;              /* the tag: a CLMode */
- (void)toggleThousandsSeparators:(id)sender;
- (void)copy:(id)sender;
- (void)paste:(id)sender;

@end
