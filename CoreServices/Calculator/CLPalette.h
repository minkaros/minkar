/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The calculator's colours: the icon's light case, or in the dark
 * appearance one of the dark cases offered for review (20 Dec 2026;
 * the "DarkStyle" default picks one while they are compared).
 */

#import <AppKit/AppKit.h>

typedef struct {
    unsigned caseColor, side, lcd, lcdEdge, lcdText, bitOn, bitOff, digit;
    unsigned sideText, sideTitle;
    BOOL dark;
} CLPalette;

static inline NSColor *CLRGB(unsigned hex)
{
    return [NSColor colorWithCalibratedRed:((hex >> 16) & 0xff) / 255.0 green:((hex >> 8) & 0xff) / 255.0
        blue:(hex & 0xff) / 255.0 alpha:1];
}

static inline const CLPalette *CLCurrentPalette(void)
{
    static const CLPalette palettes[] = {
        /* The icon's: a light warm case, a pale green display. */
        { 0xe2dfda, 0xd3cfc9, 0xc9d3ab, 0x6d7363, 0x24291f, 0x212121, 0x858585, 0x3a3a3a, 0x616161, 0x212121, NO },
        /* 1, graphite: a dark grey case, the icon's display. */
        { 0x2f2f31, 0x262628, 0xc9d3ab, 0x15160f, 0x24291f, 0xeeeeee, 0x8a8a8a, 0x4a4a4c, 0x9a9a9a, 0xeeeeee, YES },
        /* 2, graphite with a lit display: dark green, its figures glowing. */
        { 0x2f2f31, 0x262628, 0x1c2418, 0x46523c, 0xc6d79a, 0xeeeeee, 0x8a8a8a, 0x4a4a4c, 0x9a9a9a, 0xeeeeee, YES },
        /* 3, warm charcoal: the icon's shadow brown, its display dimmed. */
        { 0x3a3531, 0x302c29, 0xadb88f, 0x1d1b18, 0x22261c, 0xf0ebe6, 0x958c84, 0x4d4743, 0xa39a92, 0xf0ebe6, YES },
    };
    static int chosen = -1;
    if (chosen < 0) {
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        BOOL dark = [[defaults stringForKey:@"AppleInterfaceStyle"] caseInsensitiveCompare:@"Dark"] == NSOrderedSame;
        NSInteger style = [defaults integerForKey:@"DarkStyle"];
        chosen = dark ? (int)MAX(1, MIN(3, style ?: 1)) : 0;
    }
    return &palettes[chosen];
}
