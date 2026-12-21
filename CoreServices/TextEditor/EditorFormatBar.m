/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "EditorFormatBar.h"
#import "FilesColors.h"

/* AppKit's (Minkar): a disabled control that keeps its accent, dimmed. */
@interface NSCell (MinkarAccentWhenDisabled)
- (void)_setKeepsAccentWhenDisabled:(BOOL)flag;
@end

/* Plain text disables the controls; they keep the accent all the same. */
static void keepAccent(NSControl *control)
{
    if ([[control cell] respondsToSelector:@selector(_setKeepsAccentWhenDisabled:)])
        [[control cell] _setKeepsAccentWhenDisabled:YES];
}

static const CGFloat kBarHeight = EditorFormatBarHeight, kControlHeight = 23;
/* A bar of its own, under the title bar's tabs: the controls from its
 * left edge. */
static const CGFloat kFirstControl = 10;
static const CGFloat kListIndent = 22;

enum { TraitBold, TraitItalic, TraitUnderline, TraitStrike };
enum { ListNone, ListBullet, ListDash, ListNumbered };

/* -- The controls' small pictures, drawn (template images) -- */

/* The pictures' ink: white in the dark appearance (made again when it
 * changes); black in the light one, as template images the buttons tint
 * (white on a chosen segment). */
static BOOL inkDimmed;   /* plain text: the controls dimmed, their pictures too */
static NSColor *drawingInk;  /* the picture being drawn's, as it was made */

static NSColor *ink(void)
{
    NSColor *c = FilesDark() ? [NSColor colorWithGenericGamma22White:0.93 alpha:1] : [NSColor blackColor];
    return inkDimmed ? [c colorWithAlphaComponent:0.35] : c;
}

static NSImage *picture(NSSize size, void (^draw)(NSRect))
{
    NSColor *color = ink();
    NSImage *image = [NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect rect) {
        drawingInk = color;
        [color set];
        draw(rect);
        drawingInk = nil;
        return YES;
    }];
    [image setTemplate:!FilesDark()];
    return image;
}

static void drawLetter(NSString *letter, NSFont *font, NSRect r, NSDictionary *extra)
{
    NSMutableDictionary *attrs = [@{ NSFontAttributeName: font, NSForegroundColorAttributeName: drawingInk ?: ink() } mutableCopy];
    [attrs addEntriesFromDictionary:extra ?: @{}];
    NSSize s = [letter sizeWithAttributes:attrs];
    [letter drawAtPoint:NSMakePoint(floor(NSMidX(r) - s.width / 2), floor(NSMidY(r) - s.height / 2)) withAttributes:attrs];
}

static void drawChevron(CGFloat x, CGFloat y)
{
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p moveToPoint:NSMakePoint(x - 3, y + 1.5)];
    [p lineToPoint:NSMakePoint(x, y - 1.5)];
    [p lineToPoint:NSMakePoint(x + 3, y + 1.5)];
    [p setLineWidth:1.2];
    [p setLineCapStyle:NSRoundLineCapStyle];
    [p setLineJoinStyle:NSRoundLineJoinStyle];
    [p stroke];
}

static NSImage *traitPicture(NSInteger trait)
{
    return picture(NSMakeSize(14, 14), ^(NSRect r) {
        switch (trait) {
        case TraitBold:
            drawLetter(@"B", [NSFont boldSystemFontOfSize:12], r, nil);
            break;
        case TraitItalic:
            drawLetter(@"I", [[NSFontManager sharedFontManager] convertFont:[NSFont systemFontOfSize:12] toHaveTrait:NSItalicFontMask], r, nil);
            break;
        case TraitUnderline:
            drawLetter(@"U", [NSFont systemFontOfSize:12], r, nil);
            NSRectFill(NSMakeRect(3.5, 1, 7, 1));
            break;
        default:
            drawLetter(@"S", [NSFont systemFontOfSize:12], r, nil);
            NSRectFill(NSMakeRect(2.5, 6.5, 9, 1));
            break;
        }
    });
}

static NSImage *alignPicture(NSTextAlignment alignment)
{
    return picture(NSMakeSize(14, 14), ^(NSRect r) {
        CGFloat widths[4] = { 12, 8, 12, 8 };
        for (int i = 0; i < 4; i++) {
            CGFloat w = alignment == NSJustifiedTextAlignment ? 12 : widths[i], x = 1;
            if (alignment == NSCenterTextAlignment)
                x = 1 + (12 - w) / 2;
            else if (alignment == NSRightTextAlignment)
                x = 13 - w;
            NSRectFill(NSMakeRect(x, 11 - i * 3, w, 1.2));
        }
    });
}

static NSImage *paragraphPicture(void)
{
    return picture(NSMakeSize(24, 14), ^(NSRect r) {
        drawLetter(@"\u00B6", [NSFont systemFontOfSize:12], NSMakeRect(0, 0, 14, 14), nil);
        drawChevron(19, 7);
    });
}

static NSImage *listPicture(void)
{
    return picture(NSMakeSize(24, 14), ^(NSRect r) {
        for (int i = 0; i < 3; i++) {
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(1, 10.5 - i * 4, 2, 2)] fill];
            NSRectFill(NSMakeRect(5, 11 - i * 4, 8, 1.2));
        }
        drawChevron(19, 7);
    });
}

/* A colour's swatch, as the colour button and its menu show it; none: a
 * crossed out letter. */
static NSImage *swatch(NSColor *color, BOOL letter)
{
    NSImage *image = [NSImage imageWithSize:NSMakeSize(14, 14) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        if (letter) {
            drawLetter(@"A", [NSFont systemFontOfSize:11], NSMakeRect(0, 3, 14, 11), @{ NSForegroundColorAttributeName: [NSColor controlTextColor] });
            if (color != nil) {
                [color set];
                NSRectFill(NSMakeRect(1, 0.5, 12, 3));
            } else {
                [[NSColor controlTextColor] set];
                NSBezierPath *slash = [NSBezierPath bezierPath];
                [slash moveToPoint:NSMakePoint(2, 1)];
                [slash lineToPoint:NSMakePoint(12, 13)];
                [slash setLineWidth:1.2];
                [slash stroke];
            }
            return YES;
        }
        NSBezierPath *box = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(rect, 1, 1) xRadius:2.5 yRadius:2.5];
        [(color ?: [NSColor textColor]) set];
        [box fill];
        [[NSColor colorWithGenericGamma22White:0.5 alpha:0.6] set];
        [box setLineWidth:1];
        [box stroke];
        return YES;
    }];
    return image;
}

static NSArray<NSArray *> *textColors(void)
{
    return @[ @[ @"Black", [NSColor blackColor] ], @[ @"Gray", [NSColor colorWithCalibratedWhite:0.5 alpha:1] ],
              @[ @"Red", [NSColor colorWithCalibratedRed:0.86 green:0.16 blue:0.16 alpha:1] ],
              @[ @"Orange", [NSColor colorWithCalibratedRed:0.95 green:0.55 blue:0.10 alpha:1] ],
              @[ @"Yellow", [NSColor colorWithCalibratedRed:0.90 green:0.75 blue:0.05 alpha:1] ],
              @[ @"Green", [NSColor colorWithCalibratedRed:0.20 green:0.62 blue:0.25 alpha:1] ],
              @[ @"Blue", [NSColor colorWithCalibratedRed:0.15 green:0.40 blue:0.85 alpha:1] ],
              @[ @"Purple", [NSColor colorWithCalibratedRed:0.55 green:0.27 blue:0.75 alpha:1] ],
              @[ @"White", [NSColor whiteColor] ] ];
}

static NSArray<NSArray *> *highlightColors(void)
{
    return @[ @[ @"Yellow", [NSColor colorWithCalibratedRed:1 green:0.93 blue:0.35 alpha:1] ],
              @[ @"Green", [NSColor colorWithCalibratedRed:0.65 green:0.92 blue:0.55 alpha:1] ],
              @[ @"Blue", [NSColor colorWithCalibratedRed:0.62 green:0.82 blue:1 alpha:1] ],
              @[ @"Pink", [NSColor colorWithCalibratedRed:1 green:0.70 blue:0.82 alpha:1] ],
              @[ @"Orange", [NSColor colorWithCalibratedRed:1 green:0.78 blue:0.50 alpha:1] ],
              @[ @"Gray", [NSColor colorWithCalibratedWhite:0.82 alpha:1] ] ];
}

/* Line spacing: multiples of the font's height. */
static const CGFloat spacings[] = { 1.0, 1.15, 1.5, 2.0 };

/* A list item's marker at a paragraph's start: "•\t", "–\t" or "12.\t". */
static NSRange markerRange(NSString *paragraph, NSInteger *kind, NSInteger *number)
{
    NSUInteger n = [paragraph length];
    *kind = ListNone;
    *number = 0;
    if (n >= 2 && [paragraph characterAtIndex:1] == '\t') {
        unichar c = [paragraph characterAtIndex:0];
        if (c == 0x2022) { *kind = ListBullet; return NSMakeRange(0, 2); }
        if (c == 0x2013) { *kind = ListDash; return NSMakeRange(0, 2); }
    }
    NSUInteger i = 0;
    while (i < n && i < 6 && [paragraph characterAtIndex:i] >= '0' && [paragraph characterAtIndex:i] <= '9')
        i++;
    if (i > 0 && i + 1 < n && [paragraph characterAtIndex:i] == '.' && [paragraph characterAtIndex:i + 1] == '\t') {
        *kind = ListNumbered;
        *number = [[paragraph substringToIndex:i] integerValue];
        return NSMakeRange(0, i + 2);
    }
    return NSMakeRange(NSNotFound, 0);
}

static NSString *markerFor(NSInteger kind, NSInteger number)
{
    switch (kind) {
    case ListBullet: return @"\u2022\t";
    case ListDash: return @"\u2013\t";
    case ListNumbered: return [NSString stringWithFormat:@"%ld.\t", (long)number];
    default: return @"";
    }
}

/* The bar's colour, which the tab shown in the title bar has too (it
 * opens on the bar), and its line. */
NSColor *EditorFormatBarColor(void)
{
    /* Dark: lighter than the title bar (a theme's frame colour, toward
       its text), so that the tab shown stands out from the bar. */
    if (_NSAppearanceThemeActive())
        return FilesDark() ? [[NSColor windowFrameColor] blendedColorWithFraction:0.12 ofColor:[NSColor labelColor]]
                           : [NSColor windowBackgroundColor];
    return FilesDark() ? [NSColor colorWithGenericGamma22White:0.33 alpha:1] : FilesGray(0.95, 1);
}

static NSColor *barLineColor(void)
{
    if (_NSAppearanceThemeActive())
        return [NSColor separatorColor];
    return FilesDark() ? [NSColor colorWithGenericGamma22White:0.12 alpha:1] : FilesGray(0.80, 1);
}

/* The size: a field to type it in, on a pull-down of the usual sizes, so
 * that it has the shape of the other pop-ups; its arrows open the list. */
@interface EditorSizeField : NSView
@property (nonatomic, readonly) NSTextField *field;
@property (nonatomic, readonly) NSPopUpButton *sizes;
- (void)setEnabled:(BOOL)enabled;
@end

@implementation EditorSizeField

- (instancetype)initWithFrame:(NSRect)frame
{
    if ((self = [super initWithFrame:frame]) == nil)
        return nil;
    _sizes = [[NSPopUpButton alloc] initWithFrame:[self bounds] pullsDown:YES];
    [_sizes setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [_sizes addItemWithTitle:@""];
    keepAccent(_sizes);
    for (NSString *size in @[ @"9", @"10", @"11", @"12", @"13", @"14", @"18", @"24", @"36", @"48", @"64", @"72" ])
        [_sizes addItemWithTitle:size];
    [self addSubview:_sizes];
    /* Over the pull-down's title, clear of its arrows. */
    /* Centred in the room left of the arrows, its text on the other
       pop-ups' line (a field draws its text from its top). */
    _field = [[NSTextField alloc] initWithFrame:NSMakeRect(4, floor((NSHeight(frame) - 17) / 2) - 2, NSWidth(frame) - 4 - 20, 17)];
    [_field setBezeled:NO];
    [_field setBordered:NO];
    [_field setDrawsBackground:NO];
    [_field setFont:[NSFont systemFontOfSize:12]];
    [_field setAlignment:NSCenterTextAlignment];
    [self addSubview:_field];
    return self;
}

- (BOOL)mouseDownCanMoveWindow { return NO; }

- (void)setEnabled:(BOOL)enabled
{
    [_sizes setEnabled:enabled];
    [_field setEnabled:enabled];
    [_field setTextColor:enabled ? [NSColor controlTextColor] : [NSColor disabledControlTextColor]];
}

- (void)setToolTip:(NSString *)tip
{
    [_sizes setToolTip:tip];
    [_field setToolTip:tip];
}

@end

@interface EditorFormatBar ()
@end

@implementation EditorFormatBar {
    NSButton *_style, *_color, *_highlight, *_list;
    NSSegmentedControl *_traits, *_align;
    NSPopUpButton *_family, *_face, *_spacing;
    EditorSizeField *_sizeControl;
    NSTextField *_size;
    NSArray<NSView *> *_controls;
    NSArray<NSNumber *> *_gaps;
}

- (BOOL)isFlipped { return NO; }

- (NSButton *)menuButton:(NSImage *)image width:(CGFloat)width tip:(NSString *)tip action:(SEL)action
{
    NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, width, kControlHeight)];
    [b setBezelStyle:NSRoundedBezelStyle];
    [b setImage:image];
    [b setImagePosition:NSImageOnly];
    [b setTitle:@""];
    [b setTarget:self];
    [b setAction:action];
    [b setToolTip:tip];
    /* A pull-down's: the menu opens on the press. */
    [b sendActionOn:NSEventMaskLeftMouseDown];
    return b;
}

- (instancetype)initWithFrame:(NSRect)frame
{
    if ((self = [super initWithFrame:frame]) == nil)
        return nil;
    [self setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];

    _style = [self menuButton:nil width:40 tip:NSLocalizedString(@"Paragraph styles", nil) action:@selector(showStyles:)];

    _traits = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(0, 0, 100, kControlHeight)];
    [_traits setSegmentCount:4];
    [[_traits cell] setTrackingMode:NSSegmentSwitchTrackingSelectAny];
    NSArray *traitTips = @[ NSLocalizedString(@"Bold", nil), NSLocalizedString(@"Italic", nil),
                            NSLocalizedString(@"Underline", nil), NSLocalizedString(@"Strikethrough", nil) ];
    for (NSInteger i = 0; i < 4; i++) {
        [_traits setWidth:24 forSegment:i];
        [[_traits cell] setToolTip:traitTips[i] forSegment:i];
    }
    [_traits setTarget:self];
    [_traits setAction:@selector(changeTrait:)];

    _color = [self menuButton:swatch([NSColor blackColor], NO) width:30 tip:NSLocalizedString(@"Text color", nil) action:@selector(showColors:)];
    _highlight = [self menuButton:swatch(nil, YES) width:30 tip:NSLocalizedString(@"Highlight color", nil) action:@selector(showHighlights:)];

    _family = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 124, kControlHeight) pullsDown:NO];
    NSArray *families = [[[NSFontManager sharedFontManager] availableFontFamilies]
        sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
    [_family addItemsWithTitles:families];
    [_family setTarget:self];
    [_family setAction:@selector(changeFamily:)];
    [_family setToolTip:NSLocalizedString(@"Font", nil)];

    _face = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 100, kControlHeight) pullsDown:NO];
    [_face setTarget:self];
    [_face setAction:@selector(changeFace:)];
    [_face setToolTip:NSLocalizedString(@"Typeface", nil)];

    _sizeControl = [[EditorSizeField alloc] initWithFrame:NSMakeRect(0, 0, 56, kControlHeight)];
    _size = _sizeControl.field;
    [_size setTarget:self];
    [_size setAction:@selector(changeSize:)];
    [_sizeControl.sizes setTarget:self];
    [_sizeControl.sizes setAction:@selector(chooseSize:)];
    [_sizeControl setToolTip:NSLocalizedString(@"Size", nil)];

    _align = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(0, 0, 100, kControlHeight)];
    [_align setSegmentCount:4];
    [[_align cell] setTrackingMode:NSSegmentSwitchTrackingSelectOne];
    NSArray *alignTips = @[ NSLocalizedString(@"Align Left", nil), NSLocalizedString(@"Center", nil),
                            NSLocalizedString(@"Align Right", nil), NSLocalizedString(@"Justify", nil) ];
    for (NSInteger i = 0; i < 4; i++) {
        [_align setWidth:24 forSegment:i];
        [[_align cell] setToolTip:alignTips[i] forSegment:i];
    }
    [_align setTarget:self];
    [_align setAction:@selector(changeAlignment:)];

    _list = [self menuButton:nil width:40 tip:NSLocalizedString(@"Lists", nil) action:@selector(showLists:)];

    _spacing = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 70, kControlHeight) pullsDown:NO];
    for (size_t i = 0; i < sizeof(spacings) / sizeof(spacings[0]); i++)
        [_spacing addItemWithTitle:[NSString localizedStringWithFormat:@"%.*f", spacings[i] == 1.15 ? 2 : 1, spacings[i]]];
    [_spacing setTarget:self];
    [_spacing setAction:@selector(changeSpacing:)];
    [_spacing setToolTip:NSLocalizedString(@"Line spacing", nil)];

    _controls = @[ _style, _traits, _color, _highlight, _family, _face, _sizeControl, _align, _list, _spacing ];
    /* The room before each: groups 8 apart, the two colours 4. */
    _gaps = @[ @0, @8, @8, @4, @8, @6, @6, @8, @8, @6 ];
    for (NSView *v in _controls)
        [self addSubview:v];
    _formattingEnabled = YES;
    [self applyPictures];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(systemColorsChanged:)
        name:NSSystemColorsDidChangeNotification object:nil];
    [self layoutControls];
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

/* The pictures, in the appearance's ink. */
- (void)applyPictures
{
    inkDimmed = !_formattingEnabled;
    NSTextAlignment alignments[4] = { NSLeftTextAlignment, NSCenterTextAlignment, NSRightTextAlignment, NSJustifiedTextAlignment };
    [_style setImage:paragraphPicture()];
    [_list setImage:listPicture()];
    for (NSInteger i = 0; i < 4; i++) {
        [_traits setImage:traitPicture(i) forSegment:i];
        [_align setImage:alignPicture(alignments[i]) forSegment:i];
    }
}

- (void)systemColorsChanged:(NSNotification *)note
{
    [self applyPictures];
    [self updateFromSelection];
    [self setNeedsDisplay:YES];
}

- (void)layoutControls
{
    CGFloat x = kFirstControl, y = floor((kBarHeight - kControlHeight) / 2);
    for (NSUInteger i = 0; i < [_controls count]; i++) {
        NSView *v = _controls[i];
        x += [_gaps[i] doubleValue];
        NSRect f = [v frame];
        if ([v isKindOfClass:[NSSegmentedControl class]]) {
            NSSegmentedControl *s = (NSSegmentedControl *)v;
            f.size.width = 0;
            for (NSInteger k = 0; k < [s segmentCount]; k++)
                f.size.width += [s widthForSegment:k];
            f.size.width += 4;
        }
        f.origin = NSMakePoint(x, y);
        f.size.height = kControlHeight;
        [v setFrame:f];
        /* What does not fit the window is hidden, from the end. */
        [v setHidden:NSMaxX(f) > NSWidth([self bounds]) - 10];
        x = NSMaxX(f);
    }
}

- (void)resizeWithOldSuperviewSize:(NSSize)size
{
    [super resizeWithOldSuperviewSize:size];
    [self layoutControls];
}

- (void)drawRect:(NSRect)dirty
{
    [EditorFormatBarColor() set];
    NSRectFill(dirty);
    [barLineColor() set];
    NSRectFill(NSMakeRect(0, 0, NSWidth([self bounds]), 1));
}

- (void)setFormattingEnabled:(BOOL)enabled
{
    _formattingEnabled = enabled;
    for (id c in _controls) {
        if ([c isKindOfClass:[NSControl class]])
            keepAccent(c);
        [c setEnabled:enabled];
    }
    [self applyPictures];
    [self updateFromSelection];
}

/* -- Reading the selection -- */

- (NSDictionary *)currentAttributes
{
    NSTextView *tv = self.textView;
    NSRange sel = [tv selectedRange];
    NSTextStorage *ts = [tv textStorage];

    if (sel.length > 0 && sel.location < [ts length])
        return [ts attributesAtIndex:sel.location effectiveRange:NULL];
    return [tv typingAttributes];
}

- (NSFont *)baseFont
{
    return [NSFont userFontOfSize:13] ?: [NSFont systemFontOfSize:13];
}

- (void)updateFromSelection
{
    NSTextView *tv = self.textView;
    if (tv == nil)
        return;
    NSDictionary *attrs = [self currentAttributes];
    NSFont *font = attrs[NSFontAttributeName] ?: [tv font] ?: [self baseFont];
    NSFontManager *fm = [NSFontManager sharedFontManager];
    NSFontTraitMask traits = [fm traitsOfFont:font];

    [_traits setSelected:(traits & NSBoldFontMask) != 0 forSegment:TraitBold];
    [_traits setSelected:(traits & NSItalicFontMask) != 0 forSegment:TraitItalic];
    [_traits setSelected:[attrs[NSUnderlineStyleAttributeName] integerValue] != 0 forSegment:TraitUnderline];
    [_traits setSelected:[attrs[NSStrikethroughStyleAttributeName] integerValue] != 0 forSegment:TraitStrike];

    NSString *family = [font familyName] ?: @"";
    if ([_family indexOfItemWithTitle:family] < 0 && [family length])
        [_family addItemWithTitle:family];
    [_family selectItemWithTitle:family];
    [self fillFacesFor:family selecting:[font fontName]];
    [_size setStringValue:[NSString stringWithFormat:@"%g", [font pointSize]]];

    NSParagraphStyle *p = attrs[NSParagraphStyleAttributeName] ?: [NSParagraphStyle defaultParagraphStyle];
    NSInteger segment = 0;
    switch ([p alignment]) {
    case NSCenterTextAlignment: segment = 1; break;
    case NSRightTextAlignment: segment = 2; break;
    case NSJustifiedTextAlignment: segment = 3; break;
    default: break;
    }
    [_align setSelectedSegment:segment];
    CGFloat multiple = [p lineHeightMultiple] > 0 ? [p lineHeightMultiple] : 1;
    NSInteger best = 0;
    for (NSInteger i = 0; i < (NSInteger)(sizeof(spacings) / sizeof(spacings[0])); i++)
        if (fabs(spacings[i] - multiple) < fabs(spacings[best] - multiple))
            best = i;
    [_spacing selectItemAtIndex:best];
    [_color setImage:swatch(attrs[NSForegroundColorAttributeName] ?: [NSColor textColor], NO)];
    [_highlight setImage:swatch(attrs[NSBackgroundColorAttributeName], YES)];
}

- (void)fillFacesFor:(NSString *)family selecting:(NSString *)fontName
{
    NSArray *members = [[NSFontManager sharedFontManager] availableMembersOfFontFamily:family];
    [_face removeAllItems];
    NSInteger selected = 0;
    for (NSArray *member in members) {
        if ([member count] < 2)
            continue;
        [_face addItemWithTitle:NSLocalizedString(member[1], nil)];
        [[_face lastItem] setRepresentedObject:member[0]];
        if ([member[0] isEqualToString:fontName])
            selected = [_face numberOfItems] - 1;
    }
    if ([_face numberOfItems] > 0)
        [_face selectItemAtIndex:selected];
}

/* -- Changing the text -- */

/* An attribute changed through the selection (or the typing, with none):
 * each run's value through change; nil removes it. Paragraph attributes
 * take whole paragraphs. One undo step. */
- (void)changeAttribute:(NSString *)name paragraphs:(BOOL)paragraphs with:(id _Nullable (^)(id _Nullable value))change
{
    NSTextView *tv = self.textView;
    NSTextStorage *ts = [tv textStorage];
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];

    if (tv == nil || !_formattingEnabled)
        return;
    for (NSValue *v in [tv selectedRanges]) {
        NSRange r = [v rangeValue];
        if (paragraphs)
            r = [[ts string] paragraphRangeForRange:r];
        if (r.length > 0)
            [ranges addObject:[NSValue valueWithRange:r]];
    }
    if ([ranges count] > 0 && [tv shouldChangeTextInRanges:ranges replacementStrings:nil]) {
        [ts beginEditing];
        for (NSValue *v in ranges)
            [ts enumerateAttribute:name inRange:[v rangeValue] options:0
                        usingBlock:^(id value, NSRange run, BOOL *stop) {
                id changed = change(value);
                if (changed != nil)
                    [ts addAttribute:name value:changed range:run];
                else
                    [ts removeAttribute:name range:run];
            }];
        [ts endEditing];
        [tv didChangeText];
    }
    /* The typing takes it too: what is typed next has it. */
    if ([ranges count] == 0 || paragraphs || [tv selectedRange].length == 0) {
        NSMutableDictionary *typing = [[tv typingAttributes] mutableCopy];
        id changed = change(typing[name]);
        if (changed != nil)
            typing[name] = changed;
        else
            [typing removeObjectForKey:name];
        [tv setTypingAttributes:typing];
    }
    [[tv window] makeFirstResponder:tv];
    [self updateFromSelection];
}

- (void)changeFonts:(NSFont * (^)(NSFont *font))convert
{
    NSFont *fallback = [self.textView font] ?: [self baseFont];
    [self changeAttribute:NSFontAttributeName paragraphs:NO with:^id(id value) {
        return convert(value ?: fallback) ?: value;
    }];
}

- (void)changeParagraph:(void (^)(NSMutableParagraphStyle *p))edit
{
    [self changeAttribute:NSParagraphStyleAttributeName paragraphs:YES with:^id(id value) {
        NSMutableParagraphStyle *p = [(value ?: [NSParagraphStyle defaultParagraphStyle]) mutableCopy];
        edit(p);
        return p;
    }];
}

- (void)changeTrait:(id)sender
{
    NSInteger segment = [_traits selectedSegment];
    BOOL on = [_traits isSelectedForSegment:segment];
    NSFontManager *fm = [NSFontManager sharedFontManager];

    switch (segment) {
    case TraitBold:
    case TraitItalic: {
        NSFontTraitMask trait = segment == TraitBold ? NSBoldFontMask : NSItalicFontMask;
        [self changeFonts:^NSFont *(NSFont *font) {
            return on ? [fm convertFont:font toHaveTrait:trait] : [fm convertFont:font toNotHaveTrait:trait];
        }];
        break;
    }
    case TraitUnderline:
    case TraitStrike:
        [self changeAttribute:segment == TraitUnderline ? NSUnderlineStyleAttributeName : NSStrikethroughStyleAttributeName
                   paragraphs:NO with:^id(id value) { return on ? @(NSUnderlineStyleSingle) : nil; }];
        break;
    }
}

- (void)changeFamily:(id)sender
{
    NSString *family = [_family titleOfSelectedItem];
    NSFontManager *fm = [NSFontManager sharedFontManager];
    [self changeFonts:^NSFont *(NSFont *font) { return [fm convertFont:font toFamily:family]; }];
}

- (void)changeFace:(id)sender
{
    NSString *name = [[_face selectedItem] representedObject];
    [self changeFonts:^NSFont *(NSFont *font) { return [NSFont fontWithName:name size:[font pointSize]]; }];
}

- (void)changeSize:(id)sender
{
    CGFloat size = [[_size stringValue] doubleValue];
    if (size < 1 || size > 999) {
        [self updateFromSelection];
        return;
    }
    NSFontManager *fm = [NSFontManager sharedFontManager];
    [self changeFonts:^NSFont *(NSFont *font) { return [fm convertFont:font toSize:size]; }];
}

- (void)chooseSize:(id)sender
{
    NSString *size = [[_sizeControl.sizes selectedItem] title];
    if ([size length] > 0) {
        [_size setStringValue:size];
        [self changeSize:_size];
    }
}

- (void)changeAlignment:(id)sender
{
    NSTextAlignment alignments[4] = { NSLeftTextAlignment, NSCenterTextAlignment, NSRightTextAlignment, NSJustifiedTextAlignment };
    NSTextAlignment a = alignments[MAX(0, MIN(3, [_align selectedSegment]))];
    [self changeParagraph:^(NSMutableParagraphStyle *p) { [p setAlignment:a]; }];
}

- (void)changeSpacing:(id)sender
{
    CGFloat multiple = spacings[MAX(0, [_spacing indexOfSelectedItem])];
    [self changeParagraph:^(NSMutableParagraphStyle *p) { [p setLineHeightMultiple:multiple == 1 ? 0 : multiple]; }];
}

/* -- The pull-down menus -- */

- (void)popUp:(NSMenu *)menu under:(NSButton *)button
{
    NSRect b = [button bounds];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, [button isFlipped] ? NSHeight(b) + 3 : -3) inView:button];
}

- (void)showStyles:(id)sender
{
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    NSArray *styles = @[ @[ @"Title", @24 ], @[ @"Heading", @18 ], @[ @"Subheading", @14 ], @[ @"Body", @0 ] ];
    for (NSUInteger i = 0; i < [styles count]; i++) {
        NSString *title = NSLocalizedString(styles[i][0], nil);
        NSMenuItem *item = [menu addItemWithTitle:title action:@selector(applyStyle:) keyEquivalent:@""];
        CGFloat size = [styles[i][1] doubleValue];
        NSFont *font = size > 0 ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:13];
        [item setAttributedTitle:[[NSAttributedString alloc] initWithString:title attributes:@{ NSFontAttributeName: font }]];
        [item setTag:(NSInteger)size];
        [item setTarget:self];
    }
    [self popUp:menu under:sender];
}

/* A paragraph style: the paragraphs' fonts, bold at the style's size;
 * Body, the document's base font. */
- (void)applyStyle:(NSMenuItem *)item
{
    CGFloat size = [item tag];
    NSFontManager *fm = [NSFontManager sharedFontManager];
    NSFont *base = [self baseFont];
    NSTextView *tv = self.textView;
    NSRange keep = [tv selectedRange];

    [tv setSelectedRange:[[[tv textStorage] string] paragraphRangeForRange:keep]];
    [self changeFonts:^NSFont *(NSFont *font) {
        if (size == 0)
            return [fm convertFont:[fm convertFont:font toNotHaveTrait:NSBoldFontMask] toSize:[base pointSize]];
        return [fm convertFont:[fm convertFont:font toHaveTrait:NSBoldFontMask] toSize:size];
    }];
    [tv setSelectedRange:keep];
    [self updateFromSelection];
}

- (NSMenu *)colorMenu:(NSArray<NSArray *> *)colors none:(BOOL)none action:(SEL)action
{
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    if (none) {
        NSMenuItem *item = [menu addItemWithTitle:NSLocalizedString(@"None", nil) action:action keyEquivalent:@""];
        [item setImage:swatch(nil, YES)];
        [item setTarget:self];
        [menu addItem:[NSMenuItem separatorItem]];
    }
    for (NSArray *c in colors) {
        NSMenuItem *item = [menu addItemWithTitle:NSLocalizedString(c[0], nil) action:action keyEquivalent:@""];
        [item setImage:swatch(c[1], NO)];
        [item setRepresentedObject:c[1]];
        [item setTarget:self];
    }
    [menu addItem:[NSMenuItem separatorItem]];
    [[menu addItemWithTitle:NSLocalizedString(@"Show Colors", nil) action:@selector(orderFrontColorPanel:) keyEquivalent:@""] setTarget:NSApp];
    return menu;
}

- (void)showColors:(id)sender
{
    [self popUp:[self colorMenu:textColors() none:NO action:@selector(applyColor:)] under:sender];
}

- (void)showHighlights:(id)sender
{
    [self popUp:[self colorMenu:highlightColors() none:YES action:@selector(applyHighlight:)] under:sender];
}

- (void)applyColor:(NSMenuItem *)item
{
    NSColor *color = [item representedObject];
    [self changeAttribute:NSForegroundColorAttributeName paragraphs:NO with:^id(id value) { return color; }];
}

- (void)applyHighlight:(NSMenuItem *)item
{
    NSColor *color = [item representedObject];
    [self changeAttribute:NSBackgroundColorAttributeName paragraphs:NO with:^id(id value) { return color; }];
}

/* -- Lists: a marker and a tab at each paragraph's start, the
 * paragraph indented to the tab -- */

- (void)showLists:(id)sender
{
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    NSArray *kinds = @[ @"None", @"\u2022 Bullets", @"\u2013 Dashes", @"1. Numbers" ];
    for (NSUInteger i = 0; i < [kinds count]; i++) {
        NSMenuItem *item = [menu addItemWithTitle:NSLocalizedString(kinds[i], nil) action:@selector(applyList:) keyEquivalent:@""];
        [item setTag:(NSInteger)i];
        [item setTarget:self];
        if (i == 0)
            [menu addItem:[NSMenuItem separatorItem]];
    }
    [self popUp:menu under:sender];
}

- (void)setListIndent:(BOOL)list onParagraphAt:(NSUInteger)location length:(NSUInteger)length
{
    NSTextStorage *ts = [self.textView textStorage];
    NSRange r = NSMakeRange(location, length);
    NSParagraphStyle *old = r.length ? [ts attribute:NSParagraphStyleAttributeName atIndex:r.location effectiveRange:NULL] : nil;
    NSMutableParagraphStyle *p = [(old ?: [NSParagraphStyle defaultParagraphStyle]) mutableCopy];

    [p setHeadIndent:list ? kListIndent : 0];
    [p setFirstLineHeadIndent:0];
    [p setTabStops:list ? @[ [[NSTextTab alloc] initWithType:NSLeftTabStopType location:kListIndent] ] : @[]];
    if (r.length && [self.textView shouldChangeTextInRanges:@[ [NSValue valueWithRange:r] ] replacementStrings:nil])
        [ts addAttribute:NSParagraphStyleAttributeName value:p range:r];
    NSMutableDictionary *typing = [[self.textView typingAttributes] mutableCopy];
    typing[NSParagraphStyleAttributeName] = p;
    [self.textView setTypingAttributes:typing];
}

- (void)applyList:(NSMenuItem *)item
{
    NSTextView *tv = self.textView;
    NSTextStorage *ts = [tv textStorage];
    NSString *text = [ts string];
    NSInteger kind = [item tag];
    NSRange whole = [text paragraphRangeForRange:[tv selectedRange]];
    NSMutableArray<NSValue *> *paragraphs = [NSMutableArray array];

    if (!_formattingEnabled)
        return;
    [text enumerateSubstringsInRange:whole options:NSStringEnumerationByParagraphs
                          usingBlock:^(NSString *s, NSRange range, NSRange enclosing, BOOL *stop) {
        [paragraphs addObject:[NSValue valueWithRange:range]];
    }];
    if ([paragraphs count] == 0)
        [paragraphs addObject:[NSValue valueWithRange:NSMakeRange(whole.location, 0)]];
    [[tv undoManager] beginUndoGrouping];
    /* From the last, so the earlier ranges stay right. */
    for (NSInteger i = (NSInteger)[paragraphs count] - 1; i >= 0; i--) {
        NSRange r = [paragraphs[i] rangeValue];
        NSInteger oldKind, number;
        NSRange marker = markerRange([text substringWithRange:r], &oldKind, &number);
        NSRange replace = marker.location == NSNotFound ? NSMakeRange(r.location, 0)
                                                        : NSMakeRange(r.location, marker.length);
        NSString *with = markerFor(kind, i + 1);
        /* The text view's own replacement: asked of its delegate, and
           undone with it. */
        [tv replaceCharactersInRange:replace withString:with];
        [self setListIndent:kind != ListNone onParagraphAt:r.location
                     length:r.length - replace.length + [with length]];
        [tv didChangeText];
        text = [ts string];
    }
    [[tv undoManager] endUndoGrouping];
    [[tv window] makeFirstResponder:tv];
}

- (BOOL)insertNewlineInList
{
    NSTextView *tv = self.textView;
    NSTextStorage *ts = [tv textStorage];
    NSString *text = [ts string];
    NSRange sel = [tv selectedRange];
    NSRange paragraph = [text paragraphRangeForRange:NSMakeRange(sel.location, 0)];
    NSString *line = [text substringWithRange:paragraph];
    NSInteger kind, number;
    NSRange marker = markerRange(line, &kind, &number);

    if (!_formattingEnabled || kind == ListNone || sel.location < paragraph.location + marker.length)
        return NO;
    NSString *rest = [[line substringFromIndex:marker.length]
        stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    if ([rest length] == 0) {
        /* An empty item ends the list. */
        [tv replaceCharactersInRange:NSMakeRange(paragraph.location, marker.length) withString:@""];
        [self setListIndent:NO onParagraphAt:paragraph.location length:paragraph.length - marker.length];
        [tv didChangeText];
        return YES;
    }
    NSString *next = [@"\n" stringByAppendingString:markerFor(kind, number + 1)];
    [tv insertText:next replacementRange:sel];
    return YES;
}

@end
