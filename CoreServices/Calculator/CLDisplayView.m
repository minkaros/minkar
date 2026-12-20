/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "CLDisplayView.h"

@implementation CLDisplayView

- (instancetype)initWithFrame:(NSRect)frame
{
    if ((self = [super initWithFrame:frame])) {
        _value = @"0";
        _largestFontSize = 46;
    }
    return self;
}

- (BOOL)isFlipped
{
    return YES;
}

- (void)setValue:(NSString *)value
{
    if (![value isEqualToString:_value]) {
        _value = [value copy];
        [self setNeedsDisplay:YES];
    }
}

- (void)setNote:(NSString *)note
{
    _note = [note copy];
    [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirty
{
    /* The icon's display: a pale green panel sunk in the case, its
     * figures dark. */
    NSRect panel = NSInsetRect([self bounds], 10, 4);
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:panel xRadius:6 yRadius:6];
    [[NSColor colorWithCalibratedRed:0xc9 / 255.0 green:0xd3 / 255.0 blue:0xab / 255.0 alpha:1] setFill];
    [shape fill];
    [[NSColor colorWithCalibratedRed:0x6d / 255.0 green:0x73 / 255.0 blue:0x63 / 255.0 alpha:1] setStroke];
    [shape setLineWidth:1.5];
    [shape stroke];
    NSRect bounds = NSInsetRect(panel, 2, 0);
    NSColor *text = [NSColor colorWithCalibratedRed:0x24 / 255.0 green:0x29 / 255.0 blue:0x1f / 255.0 alpha:1];
    CGFloat margin = 10, size = _largestFontSize;
    NSDictionary *attrs;
    NSSize extent;

    /* The size that fits, down to a third of the largest. */
    do {
        attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize:size weight:NSFontWeightLight],
            NSForegroundColorAttributeName: text };
        extent = [_value sizeWithAttributes:attrs];
        if (extent.width <= NSWidth(bounds) - 2 * margin)
            break;
        size -= 1;
    } while (size > _largestFontSize / 3);
    [_value drawAtPoint:NSMakePoint(NSMaxX(bounds) - margin - extent.width, NSMidY(bounds) - extent.height / 2)
        withAttributes:attrs];
    if ([_note length]) {
        NSDictionary *small = @{ NSFontAttributeName: [NSFont systemFontOfSize:12],
            NSForegroundColorAttributeName: [text colorWithAlphaComponent:0.8] };
        NSSize n = [_note sizeWithAttributes:small];
        [_note drawAtPoint:NSMakePoint(NSMinX(bounds) + margin, NSMaxY(bounds) - n.height - 6) withAttributes:small];
    }
}

@end

/* Two lines of 32 bits, in groups of four; under each line the numbers of
 * its first, middle and last bits (63 47 32, 31 15 0). */
@implementation CLBinaryView

static const CGFloat kLine = 28;

- (BOOL)isFlipped
{
    return YES;
}

- (void)setValue:(uint64_t)value
{
    if (value != _value) {
        _value = value;
        [self setNeedsDisplay:YES];
    }
}

- (CGFloat)groupWidth
{
    return floor((NSWidth([self bounds]) - 24) / 8);
}

/* The rectangle of a bit: 63 is the first of the top line. */
- (NSRect)rectOfBit:(int)bit
{
    int line = bit >= 32 ? 0 : 1;
    int index = 31 - (bit % 32);            /* left to right in its line */
    int group = index / 4, inGroup = index % 4;
    CGFloat gw = [self groupWidth];
    CGFloat cell = floor((gw - 6) / 4);
    CGFloat left = 12 + (NSWidth([self bounds]) - 24 - gw * 8) / 2;

    return NSMakeRect(left + group * gw + inGroup * cell, 4 + line * kLine, cell, 14);
}

- (void)drawRect:(NSRect)dirty
{
    /* On the icon's light case: set bits dark, clear ones grey. */
    NSColor *on = [NSColor colorWithCalibratedWhite:0.13 alpha:1];
    NSColor *off = [NSColor colorWithCalibratedWhite:0.52 alpha:1];
    NSFont *font = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightRegular];
    NSFont *small = [NSFont systemFontOfSize:9];

    for (int bit = 63; bit >= 0; bit--) {
        BOOL set = (_value >> bit) & 1;
        NSRect r = [self rectOfBit:bit];
        NSDictionary *attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: set ? on : off };
        NSString *digit = set ? @"1" : @"0";
        NSSize s = [digit sizeWithAttributes:attrs];
        [digit drawAtPoint:NSMakePoint(NSMidX(r) - s.width / 2, NSMinY(r)) withAttributes:attrs];
    }
    NSDictionary *label = @{ NSFontAttributeName: small, NSForegroundColorAttributeName: off };
    int marks[] = { 63, 47, 32, 31, 15, 0 };
    for (int i = 0; i < 6; i++) {
        NSRect r = [self rectOfBit:marks[i]];
        NSString *n = [NSString stringWithFormat:@"%d", marks[i]];
        NSSize s = [n sizeWithAttributes:label];
        [n drawAtPoint:NSMakePoint(NSMidX(r) - s.width / 2, NSMaxY(r) - 1) withAttributes:label];
    }
}

- (void)mouseDown:(NSEvent *)event
{
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];

    for (int bit = 0; bit < 64; bit++)
        if (NSPointInRect(p, NSInsetRect([self rectOfBit:bit], -1, -3))) {
            [_delegate binaryView:self flippedBit:bit];
            return;
        }
}

@end
