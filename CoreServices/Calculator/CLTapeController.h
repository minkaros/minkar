/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The paper tape: each calculation's expression and "= result", a blank
 * line between them, as the reference's; cleared, saved as text, printed.
 */

#import <AppKit/AppKit.h>

@interface CLTapeController : NSWindowController

@property (nonatomic, readonly) NSString *text;

- (void)appendExpression:(NSString *)expression result:(NSString *)result;
- (void)placeBeside:(NSWindow *)calculator;
- (void)showWindowIfVisibleBefore;
- (void)toggleTape:(id)sender;
- (void)clearTape:(id)sender;
- (void)saveTapeAs:(id)sender;
- (void)printTape:(id)sender;

@end
