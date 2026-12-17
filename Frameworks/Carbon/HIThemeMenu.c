/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * HITheme's menus and text boxes, in Atlas's look (clean room, 17 Dec
 * 2026, group carbon-events-abtypes; the interface is in HITheme.h).
 *
 * The colours are the ones AppKit draws its own menus with: when AppKit
 * is in the process (an application), NSColor's menuBackgroundColor,
 * windowFrameColor, selectedMenuItemColor, menuItemTextColor,
 * selectedMenuItemTextColor and disabledControlTextColor, asked for at
 * each drawing through the Objective-C runtime, so the appearance (light,
 * dark, a theme) and the accent chosen in System Preferences follow; and
 * without AppKit, the same colours' light values from the System colour
 * list (SystemLibrary/Colors/system-colors.py). The shapes are AppKit's
 * (NSGraphicsStyle.m): a menu is its background with a one-point frame; a
 * selected item, a rounded rectangle inset five points from the sides,
 * with a darker edge; a submenu's arrow, a chevron.
 *
 * The orientation: kHIThemeOrientationNormal is a context whose y grows
 * downwards (a view's), kHIThemeOrientationInverted one whose y grows
 * upwards (Quartz's). Rectangles are the same in both; arrows and text
 * are drawn the right way up in each.
 */

#include <Carbon/HITheme.h>
#include <CoreServices/CoreServices.h>
#include <CoreText/CoreText.h>
#include <objc/runtime.h>
#include <objc/message.h>
#include <math.h>
#include <stdlib.h>

void *objc_autoreleasePoolPush(void);
void objc_autoreleasePoolPop(void *pool);

/* ---- Colours ---- */

typedef struct {
    const char *name;   /* NSColor's class method */
    CGFloat r, g, b;    /* its light value in the System colour list */
} SystemColour;

static const SystemColour kMenuBackground = { "menuBackgroundColor", 0.97, 0.97, 0.97 };
static const SystemColour kMenuFrame = { "windowFrameColor", 0.85, 0.85, 0.85 };
static const SystemColour kMenuSelection = { "selectedMenuItemColor", 0.13, 0.47, 0.95 };
static const SystemColour kMenuText = { "menuItemTextColor", 0.0, 0.0, 0.0 };
static const SystemColour kMenuSelectedText = { "selectedMenuItemTextColor", 1.0, 1.0, 1.0 };
static const SystemColour kMenuDisabledText = { "disabledControlTextColor", 0.60, 0.60, 0.60 };

/* The colour, retained; blended towards black by darken (0: as it is),
   as AppKit's blendedColorWithFraction:ofColor: does. */
static CGColorRef copyColour(const SystemColour *c, CGFloat darken) {
    CGColorRef result = NULL;
    Class colorClass = objc_lookUpClass("NSColor");

    if (colorClass != Nil) {
        void *pool = objc_autoreleasePoolPush();
        SEL named = sel_registerName(c->name), cgColor = sel_registerName("CGColor");
        SEL blended = sel_registerName("blendedColorWithFraction:ofColor:"), black = sel_registerName("blackColor");
        id color = nil;
        if (class_respondsToSelector(object_getClass((id)colorClass), named))
            color = ((id (*)(id, SEL))objc_msgSend)((id)colorClass, named);
        if (color != nil && darken > 0 && class_respondsToSelector(object_getClass(color), blended)) {
            id blackColor = ((id (*)(id, SEL))objc_msgSend)((id)colorClass, black);
            color = ((id (*)(id, SEL, CGFloat, id))objc_msgSend)(color, blended, darken, blackColor);
            darken = 0;
        }
        if (color != nil && class_respondsToSelector(object_getClass(color), cgColor))
            result = CGColorRetain(((CGColorRef (*)(id, SEL))objc_msgSend)(color, cgColor));
        objc_autoreleasePoolPop(pool);
    }
    if (result == NULL) {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGFloat keep = 1 - darken;
        CGFloat comps[4] = { c->r * keep, c->g * keep, c->b * keep, 1 };
        result = CGColorCreate(space, comps);
        CGColorSpaceRelease(space);
    }
    return result;
}

static void fillWith(CGContextRef context, const SystemColour *c, CGFloat darken) {
    CGColorRef colour = copyColour(c, darken);
    if (colour != NULL) {
        CGContextSetFillColorWithColor(context, colour);
        CGColorRelease(colour);
    }
}

static void strokeWith(CGContextRef context, const SystemColour *c, CGFloat darken) {
    CGColorRef colour = copyColour(c, darken);
    if (colour != NULL) {
        CGContextSetStrokeColorWithColor(context, colour);
        CGColorRelease(colour);
    }
}

static void addRoundedRect(CGContextRef c, CGRect r, CGFloat radius) {
    CGPathRef path = CGPathCreateWithRoundedRect(r, radius, radius, NULL);
    CGContextAddPath(c, path);
    CGPathRelease(path);
}

/* ---- Menus ---- */

OSStatus HIThemeDrawMenuBackground(const HIRect *inMenuRect, const HIThemeMenuDrawInfo *inMenuDrawInfo,
                                   CGContextRef inContext, HIThemeOrientation inOrientation) {
    (void)inOrientation;
    if (inMenuRect == NULL || inMenuDrawInfo == NULL || inContext == NULL)
        return paramErr;
    CGRect r = CGRectStandardize(*inMenuRect);
    if (CGRectIsEmpty(r))
        return noErr;
    CGContextSaveGState(inContext);
    fillWith(inContext, &kMenuBackground, 0);
    CGContextFillRect(inContext, r);
    strokeWith(inContext, &kMenuFrame, 0);
    CGContextSetLineWidth(inContext, 1);
    CGContextStrokeRect(inContext, CGRectInset(r, 0.5, 0.5));
    CGContextRestoreGState(inContext);
    return noErr;
}

/* The selection's colour on a selected item, else the item's text's. */
static const SystemColour *markColour(ThemeMenuState state) {
    if (state == kThemeMenuSelected)
        return &kMenuSelectedText;
    return state == kThemeMenuDisabled ? &kMenuDisabledText : &kMenuText;
}

/* A submenu's chevron at the item's trailing edge, pointing away from it. */
static void drawChevron(CGContextRef c, CGRect item, const SystemColour *colour) {
    CGFloat x = CGRectGetMaxX(item) - 14, y = CGRectGetMidY(item);
    CGContextBeginPath(c);
    CGContextMoveToPoint(c, x - 2, y - 4);
    CGContextAddLineToPoint(c, x + 2, y);
    CGContextAddLineToPoint(c, x - 2, y + 4);
    strokeWith(c, colour, 0);
    CGContextSetLineWidth(c, 1.5);
    CGContextSetLineCap(c, kCGLineCapRound);
    CGContextSetLineJoin(c, kCGLineJoinRound);
    CGContextStrokePath(c);
}

/* A scroll item's arrow, in the middle: up is towards the top of the
   menu, whichever way y grows. */
static void drawScrollArrow(CGContextRef c, CGRect item, Boolean up, HIThemeOrientation orientation,
                            const SystemColour *colour) {
    CGFloat x = CGRectGetMidX(item), y = CGRectGetMidY(item);
    CGFloat towardsTop = (orientation == kHIThemeOrientationInverted) ? 1 : -1;
    CGFloat tip = (up ? 1 : -1) * towardsTop * 3;
    CGContextBeginPath(c);
    CGContextMoveToPoint(c, x - 4, y - tip);
    CGContextAddLineToPoint(c, x + 4, y - tip);
    CGContextAddLineToPoint(c, x, y + tip);
    CGContextClosePath(c);
    fillWith(c, colour, 0);
    CGContextFillPath(c);
}

OSStatus HIThemeDrawMenuItem(const HIRect *inMenuRect, const HIRect *inItemRect,
                             const HIThemeMenuItemDrawInfo *inItemDrawInfo, CGContextRef inContext,
                             HIThemeOrientation inOrientation, HIRect *outContentRect) {
    if (inMenuRect == NULL || inItemRect == NULL || inItemDrawInfo == NULL || inContext == NULL)
        return paramErr;
    CGRect item = CGRectStandardize(*inItemRect);
    ThemeMenuItemType type = inItemDrawInfo->itemType;
    ThemeMenuItemType kind = type & 0x00FF;
    ThemeMenuState state = inItemDrawInfo->state;
    SInt32 leading = 0, trailing = 0;

    /* The content: past the mark column, short of the trailing margin
       (HITheme's own metrics), and of the chevron on a submenu's item. */
    GetThemeMetric(kThemeMetricMenuMarkColumnWidth, &leading);
    GetThemeMetric(kThemeMetricMenuTextTrailingEdgeMargin, &trailing);
    if (kind == kThemeMenuItemHierarchical)
        trailing += 12;
    if (outContentRect != NULL) {
        CGRect content = item;
        content.origin.x += leading;
        content.size.width -= leading + trailing;
        if (content.size.width < 0)
            content.size.width = 0;
        *outContentRect = content;
    }
    if (CGRectIsEmpty(item))
        return noErr;

    CGContextSaveGState(inContext);
    if (!(type & kThemeMenuItemNoBackground)) {
        fillWith(inContext, &kMenuBackground, 0);
        CGContextFillRect(inContext, item);
    }
    /* Atlas's selection, as AppKit's drawMenuSelectionInRect:enabled:
       draws it; none on a disabled item. */
    if (state == kThemeMenuSelected) {
        CGRect box = CGRectInset(item, 5, 0);
        if (box.size.width > 0 && box.size.height > 0) {
            fillWith(inContext, &kMenuSelection, 0);
            addRoundedRect(inContext, box, fmin(5, box.size.height / 2));
            CGContextFillPath(inContext);
            CGRect edge = CGRectInset(item, 5.5, 0.5);
            if (edge.size.width > 0 && edge.size.height > 0) {
                strokeWith(inContext, &kMenuSelection, 0.35);
                CGContextSetLineWidth(inContext, 1);
                addRoundedRect(inContext, edge, fmin(4.5, edge.size.height / 2));
                CGContextStrokePath(inContext);
            }
        }
    }
    if (kind == kThemeMenuItemHierarchical)
        drawChevron(inContext, item, markColour(state));
    else if (kind == kThemeMenuItemScrollUpArrow || kind == kThemeMenuItemScrollDownArrow)
        drawScrollArrow(inContext, item, kind == kThemeMenuItemScrollUpArrow, inOrientation, markColour(state));
    CGContextRestoreGState(inContext);
    return noErr;
}

/* ---- Text boxes ---- */

/* HIThemeTextInfo's alignment has no source (HITheme.h): only the
   members at the same offset packed or not (version, state, fontID) and
   the enumerations after them, whose wrong values fall back to the
   defaults, are read. font, a pointer that may lie past a packed
   caller's structure, is not read, and truncationHappened, which may lie
   past a packed version 0 structure, is not written: the theme font is
   used, and the caller's truncationHappened is left as it was. */
static CTFontRef copyTextFont(const HIThemeTextInfo *info) {
    CTFontUIFontType type = HIThemeGetUIFontType(info->fontID);
    if (type == kCTFontUIFontNone)
        type = kCTFontUIFontSystem;
    /* CoreText finds fonts through AppKit (KTFont_FT.m, O2Font): without
       AppKit, CTFontCreateUIFontForLanguage raises and CTFontCreateWithName
       gives NULL. Then there is no font, and nothing is drawn. */
    if (objc_lookUpClass("NSFont") == Nil)
        return NULL;
    return CTFontCreateUIFontForLanguage(type, 0, NULL);
}

/* CoreText reads the attributed string as an NSAttributedString, and the
   tree's CFAttributedString is not bridged to it (CFBridging.c bridges
   strings, dictionaries and booleans, not attributed strings): it is
   made as an NSAttributedString (Foundation is always loaded with
   CoreText), and as a CFAttributedString only without Foundation. */
static CFAttributedStringRef copyAttributed(CFStringRef string, CFDictionaryRef attributes) {
    Class attributed = objc_lookUpClass("NSAttributedString");
    if (attributed != Nil) {
        id text = ((id (*)(id, SEL))objc_msgSend)((id)attributed, sel_registerName("alloc"));
        text = ((id (*)(id, SEL, id, id))objc_msgSend)(text, sel_registerName("initWithString:attributes:"),
                                                       (id)string, (id)attributes);
        return (CFAttributedStringRef)text;
    }
    return CFAttributedStringCreate(NULL, string, attributes);
}

static CTLineRef createLine(CFStringRef string, CFDictionaryRef attributes) {
    CFAttributedStringRef text = copyAttributed(string, attributes);
    CTLineRef line = text != NULL ? CTLineCreateWithAttributedString(text) : NULL;
    if (text != NULL)
        CFRelease(text);
    return line;
}

static double widthOf(CFStringRef string, CFDictionaryRef attributes) {
    CTLineRef line = createLine(string, attributes);
    double width = line != NULL ? CTLineGetTypographicBounds(line, NULL, NULL, NULL) : 0;
    if (line != NULL)
        CFRelease(line);
    return width;
}

/* The string without the white space and line ends that close it. */
static CFStringRef copyTrimmed(CFStringRef string, CFRange range) {
    CFCharacterSetRef spaces = CFCharacterSetGetPredefined(kCFCharacterSetWhitespaceAndNewline);
    while (range.length > 0 &&
           CFCharacterSetIsCharacterMember(spaces, CFStringGetCharacterAtIndex(string, range.location + range.length - 1)))
        range.length--;
    return CFStringCreateWithSubstring(NULL, string, range);
}

/* Whole composed characters only: a count of UTF-16 units moved back to
   the start of the character it falls in. */
static CFIndex composedStart(CFStringRef s, CFIndex index) {
    if (index <= 0 || index >= CFStringGetLength(s))
        return index;
    return CFStringGetRangeOfComposedCharactersAtIndex(s, index).location;
}

static CFIndex composedEnd(CFStringRef s, CFIndex index) {
    if (index <= 0 || index >= CFStringGetLength(s))
        return index;
    CFRange r = CFStringGetRangeOfComposedCharactersAtIndex(s, index);
    return r.location == index ? index : r.location + r.length;
}

/* "head…tail" keeping keep units of s: the first half at the start, the
   rest at the end (middle), or all at the start (end). */
static CFStringRef copyTruncated(CFStringRef s, CFIndex keep, Boolean middle) {
    CFIndex length = CFStringGetLength(s);
    CFIndex head = middle ? (keep + 1) / 2 : keep, tail = middle ? keep - head : 0;
    head = composedStart(s, head);
    CFIndex tailStart = composedEnd(s, length - tail);
    CFMutableStringRef result = CFStringCreateMutable(NULL, 0);
    CFStringRef part = CFStringCreateWithSubstring(NULL, s, CFRangeMake(0, head));
    CFStringAppend(result, part);
    CFRelease(part);
    static const UniChar ellipsis = 0x2026;
    CFStringAppendCharacters(result, &ellipsis, 1);
    if (tailStart < length) {
        part = CFStringCreateWithSubstring(NULL, s, CFRangeMake(tailStart, length - tailStart));
        CFStringAppend(result, part);
        CFRelease(part);
    }
    return result;
}

/* s cut with an ellipsis to fit width: the most characters that fit. */
static CFStringRef copyFitting(CFStringRef s, double width, Boolean middle, CFDictionaryRef attributes) {
    CFIndex low = 0, high = CFStringGetLength(s);
    while (low < high) {
        CFIndex mid = (low + high + 1) / 2;
        CFStringRef candidate = copyTruncated(s, mid, middle);
        Boolean fits = widthOf(candidate, attributes) <= width;
        CFRelease(candidate);
        if (fits)
            low = mid;
        else
            high = mid - 1;
    }
    return copyTruncated(s, low, middle);
}

OSStatus HIThemeDrawTextBox(CFTypeRef inString, const HIRect *inBounds, HIThemeTextInfo *inTextInfo,
                            CGContextRef inContext, HIThemeOrientation inOrientation) {
    if (inString == NULL || CFGetTypeID(inString) != CFStringGetTypeID() || inBounds == NULL ||
        inTextInfo == NULL || inContext == NULL)
        return paramErr;
    CFStringRef string = (CFStringRef)inString;
    CGRect box = CGRectStandardize(*inBounds);
    HIThemeTextTruncation truncation = inTextInfo->truncationPosition;
    Boolean truncate = truncation != kHIThemeTextTruncationNone;
    Boolean middle = truncation == kHIThemeTextTruncationMiddle;
    CFIndex maxLines = truncate ? (inTextInfo->truncationMaxLines > 0 ? (CFIndex)inTextInfo->truncationMaxLines : 1)
                                : CFStringGetLength(string) + 1;
    Boolean truncated = false;

    CTFontRef font = copyTextFont(inTextInfo);
    if (font == NULL)
        return memFullErr;
    const void *keys[] = { kCTFontAttributeName, kCTForegroundColorFromContextAttributeName };
    const void *values[] = { font, kCFBooleanTrue };
    CFDictionaryRef attributes = CFDictionaryCreate(NULL, keys, values, 2, &kCFTypeDictionaryKeyCallBacks,
                                                    &kCFTypeDictionaryValueCallBacks);
    CFAttributedStringRef whole = copyAttributed(string, attributes);
    CTTypesetterRef typesetter = whole != NULL ? CTTypesetterCreateWithAttributedString(whole) : NULL;
    CFMutableArrayRef lines = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    CFIndex length = CFStringGetLength(string), start = 0;

    /* Lines as the typesetter breaks them in the box's width; the last
       one allowed takes the rest of the text, cut to fit. */
    while (typesetter != NULL && start < length && CFArrayGetCount(lines) < maxLines) {
        CFIndex count = CTTypesetterSuggestLineBreak(typesetter, start, box.size.width);
        if (count <= 0)
            count = length - start;
        Boolean last = CFArrayGetCount(lines) == maxLines - 1;
        CFStringRef text;
        if (last && truncate && start + count < length) {
            /* The rest, its line ends as spaces. */
            CFMutableStringRef rest = CFStringCreateMutable(NULL, 0);
            CFStringRef tail = copyTrimmed(string, CFRangeMake(start, length - start));
            CFStringAppend(rest, tail);
            CFRelease(tail);
            CFStringFindAndReplace(rest, CFSTR("\n"), CFSTR(" "), CFRangeMake(0, CFStringGetLength(rest)), 0);
            CFStringFindAndReplace(rest, CFSTR("\r"), CFSTR(" "), CFRangeMake(0, CFStringGetLength(rest)), 0);
            text = copyFitting(rest, box.size.width, middle, attributes);
            CFRelease(rest);
            truncated = true;
        } else {
            text = copyTrimmed(string, CFRangeMake(start, count));
            if (truncate && widthOf(text, attributes) > box.size.width) {
                CFStringRef cut = copyFitting(text, box.size.width, middle, attributes);
                CFRelease(text);
                text = cut;
                truncated = true;
            }
        }
        CTLineRef line = createLine(text, attributes);
        CFRelease(text);
        if (line != NULL) {
            CFArrayAppendValue(lines, line);
            CFRelease(line);
        }
        start += count;
    }

    /* Where the lines go: their block flush with the box's top, middle or
       bottom, each line flush left, centred or right. */
    CGFloat ascent = CTFontGetAscent(font), descent = CTFontGetDescent(font), leading = CTFontGetLeading(font);
    CGFloat lineHeight = ceil(ascent + descent + leading);
    CFIndex n = CFArrayGetCount(lines);
    CGFloat blockHeight = lineHeight * n, top;
    switch (inTextInfo->verticalFlush) {
    case kHIThemeTextVerticalFlushCenter: top = (box.size.height - blockHeight) / 2; break;
    case kHIThemeTextVerticalFlushBottom: top = box.size.height - blockHeight; break;
    default: top = 0; break;
    }
    CGFloat flush;
    switch (inTextInfo->horizontalFlush) {
    case kHIThemeTextHorizontalFlushCenter: flush = 0.5; break;
    case kHIThemeTextHorizontalFlushRight: flush = 1; break;
    default: flush = 0; break;   /* left, and the default for left-to-right text */
    }

    CGContextSaveGState(inContext);
    CGContextClipToRect(inContext, box);
    CGContextSetTextMatrix(inContext, CGAffineTransformIdentity);
    for (CFIndex i = 0; i < n; i++) {
        CTLineRef line = CFArrayGetValueAtIndex(lines, i);
        CGFloat x = box.origin.x + CTLineGetPenOffsetForFlush(line, flush, box.size.width);
        CGFloat fromTop = top + i * lineHeight + ascent;
        CGContextSaveGState(inContext);
        if (inOrientation == kHIThemeOrientationInverted) {
            CGContextSetTextPosition(inContext, x, CGRectGetMaxY(box) - fromTop);
        } else {
            /* y grows downwards: the line drawn the right way up. */
            CGContextTranslateCTM(inContext, 0, box.origin.y + fromTop);
            CGContextScaleCTM(inContext, 1, -1);
            CGContextSetTextPosition(inContext, x, 0);
        }
        CTLineDraw(line, inContext);
        CGContextRestoreGState(inContext);
    }
    CGContextRestoreGState(inContext);

    (void)truncated;   /* not written: see copyTextFont */
    CFRelease(lines);
    if (typesetter != NULL)
        CFRelease(typesetter);
    if (whole != NULL)
        CFRelease(whole);
    CFRelease(attributes);
    CFRelease(font);
    return noErr;
}
