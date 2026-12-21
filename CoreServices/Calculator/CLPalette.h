/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The calculator's colours: the icon's light case, or in the dark
 * appearance a graphite one (the maintainer's choice, 20 Dec 2026).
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
        /* Graphite: a dark grey case, the icon's display. */
        { 0x2f2f31, 0x262628, 0xc9d3ab, 0x15160f, 0x24291f, 0xeeeeee, 0x8a8a8a, 0x4a4a4c, 0x9a9a9a, 0xeeeeee, YES },
    };
    static int chosen = -1;
    if (chosen < 0) {
        NSString *style = [[NSUserDefaults standardUserDefaults] stringForKey:@"AppleInterfaceStyle"];
        chosen = style != nil && [style caseInsensitiveCompare:@"Dark"] == NSOrderedSame ? 1 : 0;
    }
    return &palettes[chosen];
}
