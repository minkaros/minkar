/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "CLKey.h"
#import "CLPalette.h"

static NSColor *rgb(unsigned hex)
{
    return [NSColor colorWithCalibratedRed:((hex >> 16) & 0xff) / 255.0 green:((hex >> 8) & 0xff) / 255.0
        blue:(hex & 0xff) / 255.0 alpha:1];
}

/* The colours of the app's icon (asked for on 20 Dec 2026): the digits
 * its near-black keys, the operators and functions its taupe ones, the
 * clear key its red CE and = its orange. */
static NSColor *fillFor(CLKeyKind kind, NSString *keyName)
{
    if ([keyName isEqualToString:@"="])
        return rgb(0xe8792e);
    if ([keyName isEqualToString:@"clear"] || [keyName isEqualToString:@"clearall"])
        return rgb(0xa83a32);
    switch (kind) {
    case CLKeyDigit:
        return rgb(CLCurrentPalette()->digit);
    case CLKeyFunction:
        return rgb(0x8c8079);
    case CLKeyOperator:
        return rgb(0x7a6d64);
    }
    return rgb(0x8c8079);
}

static BOOL runCharacter(unichar c)
{
    return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '-';
}

@implementation CLKey

- (instancetype)initWithFrame:(NSRect)frame
{
    if ((self = [super initWithFrame:frame])) {
        [self setBordered:NO];
        [self setButtonType:NSMomentaryPushInButton];
        [self setTitle:@""];
        _fontSize = 18;
    }
    return self;
}

- (BOOL)isFlipped
{
    return YES;
}

- (BOOL)acceptsFirstResponder
{
    /* The keyboard stays with the calculator's view. */
    return NO;
}

- (void)setMarkup:(NSString *)markup
{
    _markup = [markup copy];
    [self setNeedsDisplay:YES];
}

- (void)setSelected:(BOOL)selected
{
    if (selected != _selected) {
        _selected = selected;
        [self setNeedsDisplay:YES];
    }
}

- (void)setKind:(CLKeyKind)kind
{
    _kind = kind;
    [self setNeedsDisplay:YES];
}

/* The title split into runs: "log_10" is "log" and a lowered "10". */
- (NSArray *)runs
{
    NSMutableArray *runs = [NSMutableArray new];
    NSString *m = _markup ?: @"";
    NSUInteger i = 0, n = [m length];
    NSMutableString *plain = [NSMutableString new];

    while (i < n) {
        unichar c = [m characterAtIndex:i];
        if ((c == '^' || c == '_') && i + 1 < n) {
            if ([plain length]) {
                [runs addObject:@[ [plain copy], @0 ]];
                [plain setString:@""];
            }
            NSUInteger j = i + 1;
            while (j < n && runCharacter([m characterAtIndex:j]))
                j++;
            NSString *raised = [m substringWithRange:NSMakeRange(i + 1, j - i - 1)];
            /* -1 is drawn with a real minus. */
            raised = [raised stringByReplacingOccurrencesOfString:@"-" withString:@"−"];
            [runs addObject:@[ raised, c == '^' ? @1 : @(-1) ]];
            i = j;
            continue;
        }
        [plain appendFormat:@"%C", c];
        i++;
    }
    if ([plain length])
        [runs addObject:@[ plain, @0 ]];
    return runs;
}

- (void)drawRect:(NSRect)dirty
{
    NSRect bounds = [self bounds];
    BOOL pressed = [[self cell] isHighlighted];
    BOOL enabled = [self isEnabled];
    NSColor *fill = fillFor(_kind, _keyName);
    NSColor *text = [NSColor colorWithCalibratedWhite:0.97 alpha:1];

    if (_selected) {
        /* A waiting operator (or 2nd on): the colours swapped. */
        text = fill;
        fill = rgb(0xf4f2ee);
    }
    if (pressed)
        fill = [fill blendedColorWithFraction:0.25 ofColor:[NSColor blackColor]];
    if (!enabled)
        text = [text colorWithAlphaComponent:0.35];

    /* A rounded key on the case, as the icon's: a shadow under it, then
     * its face. */
    NSRect face = NSInsetRect(bounds, 3, 3);
    face.size.height -= 1;
    [[NSColor colorWithCalibratedWhite:0 alpha:0.28] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSOffsetRect(face, 0, 1.5) xRadius:5 yRadius:5] fill];
    [fill setFill];
    [[NSBezierPath bezierPathWithRoundedRect:face xRadius:5 yRadius:5] fill];
    bounds = NSMakeRect(NSMinX(face), NSMinY(face), NSWidth(face) + 1, NSHeight(face) + 1);

    NSFont *font = [NSFont systemFontOfSize:_fontSize];
    NSFont *small = [NSFont systemFontOfSize:round(_fontSize * 0.62)];
    NSDictionary *big = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: text };
    NSDictionary *little = @{ NSFontAttributeName: small, NSForegroundColorAttributeName: text };
    NSArray *runs = [self runs];
    CGFloat width = 0;

    for (NSArray *run in runs)
        width += [run[0] sizeWithAttributes:[run[1] intValue] ? little : big].width;
    CGFloat lineHeight = [@"0" sizeWithAttributes:big].height;
    CGFloat x = NSMinX(bounds) + round((NSWidth(bounds) - 1 - width) / 2);
    CGFloat y = NSMinY(bounds) + round((NSHeight(bounds) - 1 - lineHeight) / 2);
    for (NSArray *run in runs) {
        int shift = [run[1] intValue];
        NSDictionary *attrs = shift ? little : big;
        /* Flipped: up is a smaller y. */
        CGFloat dy = shift > 0 ? -round(_fontSize * 0.12) : shift < 0 ? round(_fontSize * 0.45) : 0;
        [run[0] drawAtPoint:NSMakePoint(x, y + dy) withAttributes:attrs];
        x += [run[0] sizeWithAttributes:attrs].width;
    }
}

@end
