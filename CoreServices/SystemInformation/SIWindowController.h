/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * System Information's window, as the reference's: the data types in a
 * sidebar grouped under Hardware, Network and Software; the chosen one's
 * report on the right (its items listed above their details when it has
 * several); the path below; the computer's name as the title.
 */

#import <AppKit/AppKit.h>

@interface SIWindowController : NSWindowController

- (void)refreshInformation:(id)sender;
- (void)saveReport:(id)sender;
- (void)printReport:(id)sender;
- (void)copy:(id)sender;

@end
