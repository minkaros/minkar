/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The calculator's display (the number, made smaller until it fits, and
 * "Rad" in radians), and the programmer's 64 bits, each one clicked to
 * flip it.
 */

#import <AppKit/AppKit.h>

@interface CLDisplayView : NSView
@property (nonatomic, copy) NSString *value;
@property (nonatomic, copy) NSString *note;     /* "Rad", bottom left */
@property (nonatomic) CGFloat largestFontSize;
@end

@class CLBinaryView;

@protocol CLBinaryViewDelegate <NSObject>
- (void)binaryView:(CLBinaryView *)view flippedBit:(int)bit;
@end

@interface CLBinaryView : NSView
@property (nonatomic) uint64_t value;
@property (nonatomic, weak) id<CLBinaryViewDelegate> delegate;
@end
