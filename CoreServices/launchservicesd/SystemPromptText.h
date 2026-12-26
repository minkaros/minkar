/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Text that comes from an application (its bundle's name, its file's name,
 * a prompt it passes) in the system's own windows: the Default Application
 * Agent, the Authorization Agent and the Keychain Agent. Minkar's own; not
 * installed.
 *
 * Such text is shown on one line and never looks like the system's own
 * sentence around it:
 *   - controls (C0, DEL, C1), tabs, line and paragraph separators and the
 *     other spaces become one space, and runs of spaces one;
 *   - the format characters that change the order or the direction of the
 *     text, or hide it (Unicode's bidirectional controls of UAX #9: LRM,
 *     RLM, ALM, LRE...RLO, LRI...PDI; the soft hyphen, the zero width
 *     space, the word joiner and the invisible operators, the byte order
 *     mark, interlinear annotations, tags), unpaired surrogates and
 *     noncharacters are removed; ZWNJ and ZWJ stay, as scripts and emoji
 *     need them;
 *   - double quotation marks become an apostrophe, so a name cannot close
 *     the quotes the system puts around it;
 *   - a character that carries more than a few combining marks keeps only
 *     its base, so it cannot grow over the lines around it;
 *   - at most SPT_MAX_CHARACTERS characters (composed sequences), and no
 *     wider than the window gives it, cut with an ellipsis.
 * The window then lays its labels out by the height their text needs
 * (SPTGrowLabels), so the buttons stay inside it.
 */

#ifndef SYSTEM_PROMPT_TEXT_H
#define SYSTEM_PROMPT_TEXT_H

#import <AppKit/AppKit.h>

/* Minkar's own limits. */
#define SPT_MAX_CHARACTERS	40	/* an application's name */
#define SPT_MAX_PROMPT		240	/* a prompt an application passes */
#define SPT_MAX_INPUT		4096	/* UTF-16 units looked at, at most */
#define SPT_MAX_SEQUENCE	12	/* UTF-16 units of one composed character */

static inline BOOL SPTIsRemoved(UTF32Char c)
{
    return c == 0x00AD || c == 0x061C || c == 0x180E || c == 0x200B || c == 0x200E || c == 0x200F ||
           (c >= 0x202A && c <= 0x202E) || (c >= 0x2060 && c <= 0x2064) || (c >= 0x2066 && c <= 0x206F) ||
           c == 0xFEFF || (c >= 0xFFF9 && c <= 0xFFFB) || (c >= 0xD800 && c <= 0xDFFF) ||
           (c >= 0xFDD0 && c <= 0xFDEF) || (c & 0xFFFE) == 0xFFFE || c == 0xE0001 ||
           (c >= 0xE0020 && c <= 0xE007F) || c > 0x10FFFF;
}

static inline BOOL SPTIsSpace(UTF32Char c)
{
    return c <= 0x20 || c == 0x7F || (c >= 0x80 && c <= 0x9F) || c == 0x2028 || c == 0x2029 || c == 0x00A0 ||
           c == 0x1680 || (c >= 0x2000 && c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000;
}

static inline BOOL SPTIsDoubleQuote(UTF32Char c)
{
    return c == '"' || (c >= 0x201C && c <= 0x201F) || c == 0x00AB || c == 0x00BB || c == 0x2039 ||
           c == 0x203A || c == 0xFF02 || c == 0x301D || c == 0x301E || c == 0x301F;
}

@interface NSWindow (UserInputOnly)
- (BOOL)_takeUserInputOnly;     /* AppKit's NSWindow-Private.h */
@end

/* The question is the user's to answer: no click or key an application
   posts, and no accessibility client, reaches the window. NO when that
   could not be had: the question is then not asked, as if declined. */
static inline BOOL SPTUserInputOnly(NSWindow *window)
{
    if ([window respondsToSelector:@selector(_takeUserInputOnly)] && [window _takeUserInputOnly])
        return YES;
    NSLog(@"the window cannot be kept for the user's own input: not shown");
    return NO;
}

/* The text as one clean line of at most `limit` characters, or nil when
   nothing is left (or it is not a string: an Info.plist may say anything). */
static inline NSString *SPTCleanText(id raw, NSUInteger limit)
{
    if (![raw isKindOfClass:[NSString class]])
        return nil;
    NSString *string = raw;
    NSUInteger length = MIN([string length], (NSUInteger)SPT_MAX_INPUT);
    unichar *units = malloc(sizeof(unichar) * (length ? length : 1));
    NSMutableString *clean = [NSMutableString string];
    BOOL pendingSpace = NO;

    if (units == NULL)
        return nil;
    [string getCharacters:units range:NSMakeRange(0, length)];
    for (NSUInteger i = 0; i < length; i++) {
        UTF32Char c = units[i];
        if (c >= 0xD800 && c <= 0xDBFF && i + 1 < length && units[i + 1] >= 0xDC00 && units[i + 1] <= 0xDFFF) {
            c = 0x10000 + ((c - 0xD800) << 10) + (units[i + 1] - 0xDC00);
            i++;
        }
        if (SPTIsSpace(c)) {
            pendingSpace = [clean length] > 0;
            continue;
        }
        if (SPTIsRemoved(c))
            continue;
        if (SPTIsDoubleQuote(c))
            c = '\'';
        if (pendingSpace)
            [clean appendString:@" "];
        pendingSpace = NO;
        if (c >= 0x10000) {
            unichar pair[2] = { (unichar)(0xD800 + ((c - 0x10000) >> 10)), (unichar)(0xDC00 + ((c - 0x10000) & 0x3FF)) };
            [clean appendString:[NSString stringWithCharacters:pair length:2]];
        } else {
            unichar one = (unichar)c;
            [clean appendString:[NSString stringWithCharacters:&one length:1]];
        }
    }
    free(units);

    /* By composed characters: each one short, and no more than the limit. */
    NSMutableString *result = [NSMutableString string];
    NSUInteger count = 0;
    for (NSUInteger i = 0; i < [clean length];) {
        NSRange r = [clean rangeOfComposedCharacterSequenceAtIndex:i];
        if (r.length == 0)
            r.length = 1;
        if (count == limit) {
            [result appendString:@"…"];
            break;
        }
        NSRange keep = r;
        if (r.length > SPT_MAX_SEQUENCE) {
            unichar first = [clean characterAtIndex:r.location];
            keep.length = (first >= 0xD800 && first <= 0xDBFF && r.length > 1) ? 2 : 1;
        }
        [result appendString:[clean substringWithRange:keep]];
        count++;
        i = NSMaxRange(r);
    }
    return [result length] > 0 ? result : nil;
}

/* The text cut, by whole composed characters, with an ellipsis, to be no
   wider than `width` in `font`. */
static inline NSString *SPTFitWidth(NSString *text, NSFont *font, CGFloat width)
{
    if (text == nil || font == nil)
        return text;
    NSDictionary *attributes = @{ NSFontAttributeName: font };
    if ([text sizeWithAttributes:attributes].width <= width)
        return text;
    NSString *cut = text;
    while ([cut length] > 0) {
        NSRange last = [cut rangeOfComposedCharacterSequenceAtIndex:[cut length] - 1];
        cut = [cut substringToIndex:last.location];
        NSString *candidate = [[cut stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]
                                  stringByAppendingString:@"…"];
        if ([candidate sizeWithAttributes:attributes].width <= width)
            return candidate;
    }
    return @"…";
}

/* An application's name for a window: clean, and fitted to the width. */
static inline NSString *SPTAppName(id raw, NSFont *font, CGFloat width)
{
    return SPTFitWidth(SPTCleanText(raw, SPT_MAX_CHARACTERS), font, width);
}

/* The name of the program at `path` as the user knows it: the name of the
   application bundle it is in (CFBundleDisplayName, CFBundleName, else the
   bundle's file name), else its own file name; clean, or nil. The bundle
   is found from the executable's path, which the kernel gives, so only the
   name, not where it comes from, is the application's to choose. */
static inline NSString *SPTNameForPath(NSString *path, NSString **bundlePath)
{
    if (bundlePath != NULL)
        *bundlePath = nil;
    if ([path length] == 0)
        return nil;
    for (NSString *b = path; [b length] > 1; b = [b stringByDeletingLastPathComponent])
        if ([[b pathExtension] isEqualToString:@"app"]) {
            NSBundle *bundle = [NSBundle bundleWithPath:b];
            if (bundlePath != NULL)
                *bundlePath = b;
            return SPTCleanText([bundle objectForInfoDictionaryKey:@"CFBundleDisplayName"], SPT_MAX_CHARACTERS) ?:
                   SPTCleanText([bundle objectForInfoDictionaryKey:@"CFBundleName"], SPT_MAX_CHARACTERS) ?:
                   SPTCleanText([[b lastPathComponent] stringByDeletingPathExtension], SPT_MAX_CHARACTERS);
        }
    return SPTCleanText([path lastPathComponent], SPT_MAX_CHARACTERS);
}

/* Applications' names for a menu, in the order of their identifiers: each
   one the application's own text, so on one clean line, and followed by the
   identifier when two are the same, so one cannot pass for the other. */
static inline NSArray<NSString *> *SPTMenuNames(NSArray<NSString *> *identifiers)
{
    NSMutableArray *names = [NSMutableArray array];
    NSCountedSet *seen = [NSCountedSet set];
    for (NSString *identifier in identifiers) {
        NSURL *url = [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:identifier];
        NSString *name = url != nil ? [[NSFileManager defaultManager] displayNameAtPath:[url path]] : identifier;
        if ([[name pathExtension] isEqual:@"app"])
            name = [name stringByDeletingPathExtension];
        name = SPTCleanText(name, SPT_MAX_CHARACTERS) ?: SPTCleanText(identifier, SPT_MAX_PROMPT) ?: @"?";
        [names addObject:name];
        [seen addObject:[name lowercaseString]];
    }
    for (NSUInteger i = 0; i < [names count]; i++)
        if ([seen countForObject:[names[i] lowercaseString]] > 1)
            names[i] = [NSString stringWithFormat:@"%@ (%@)", names[i], SPTCleanText(identifiers[i], SPT_MAX_PROMPT) ?: @"?"];
    return names;
}

/* Each label as tall as its text needs at its width: the window grows by
   what is added, and what is above the label moves up with it, so nothing
   overlaps and the buttons below stay where they are. The labels' cells
   wrap. */
static inline void SPTGrowLabels(NSWindow *window, NSArray *labels)
{
    NSView *content = [window contentView];
    BOOL grew = NO;
    for (NSTextField *label in labels) {
        NSRect frame = [label frame];
        NSSize need = [[label cell] cellSizeForBounds:NSMakeRect(0, 0, NSWidth(frame), 100000)];
        CGFloat extra = ceil(need.height) - NSHeight(frame);
        if (extra <= 0)
            continue;
        grew = YES;
        NSSize size = [content frame].size;
        size.height += extra;
        [window setContentSize:size];
        for (NSView *view in [content subviews]) {
            NSRect f = [view frame];
            if (view == label)
                f.size.height += extra;
            else if (NSMinY(f) >= NSMinY(frame))
                f.origin.y += extra;
            else
                continue;
            [view setFrame:f];
        }
    }
    if (grew || ![window isVisible])
        [window center];
}

#endif
