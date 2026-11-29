/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A key of the keypad: flat, filled by its kind, its title drawn with
 * superscripts and subscripts ("x^y", "log_10", "^3√x", "sin^-1").
 */

#import <AppKit/AppKit.h>

typedef NS_ENUM(NSInteger, CLKeyKind) {
    CLKeyDigit = 0,
    CLKeyFunction,
    CLKeyOperator,
};

@interface CLKey : NSButton

@property (nonatomic) CLKeyKind kind;
/* The title, '^' raising and '_' lowering the run of letters, digits and
 * '-' after it. */
@property (nonatomic, copy) NSString *markup;
/* The keyboard's name of the key ("7", "+", "=", "clear"...). */
@property (nonatomic, copy) NSString *keyName;
@property (nonatomic) CGFloat fontSize;
/* An operator waiting for its operand, or 2nd on: drawn inverted. */
@property (nonatomic) BOOL selected;

@end
