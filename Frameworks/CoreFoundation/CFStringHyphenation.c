/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Hyphenation (CFString.h). Minkar has no hyphenation dictionaries: ICU,
 * which CF uses for the rest of its text work, brings none. So no locale
 * has hyphenation data, and the only places a hyphen can go are the ones
 * the text marks itself: soft hyphens (U+00AD), which need no language.
 * Written on 19 Dec 2026 (group cr/vscodium-libs) from the comments in
 * CFString.h.
 */

#include <CoreFoundation/CFString.h>
#include <CoreFoundation/CFLocale.h>

#define SOFT_HYPHEN	0x00AD
#define HYPHEN		0x002D

Boolean
CFStringIsHyphenationAvailableForLocale(CFLocaleRef locale)
{
    return false;
}

CFIndex
CFStringGetHyphenationLocationBeforeIndex(CFStringRef string, CFIndex location, CFRange limitRange,
    CFOptionFlags options, CFLocaleRef locale, UTF32Char *character)
{
    CFIndex i, end;

    if (string == NULL || limitRange.length <= 0)
        return kCFNotFound;
    end = limitRange.location + limitRange.length;
    if (location < end)
        end = location;
    /* The last soft hyphen before location: the hyphen goes where it is. */
    for (i = end - 1; i > limitRange.location; i--) {
        if (CFStringGetCharacterAtIndex(string, i) == SOFT_HYPHEN) {
            if (character != NULL)
                *character = HYPHEN;
            return i;
        }
    }
    return kCFNotFound;
}
