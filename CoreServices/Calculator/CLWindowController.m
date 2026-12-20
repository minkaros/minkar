/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "CLWindowController.h"
#import "CLDisplayView.h"
#import "CLKey.h"
#import "CLTapeController.h"
#import "CLPalette.h"

static NSString *const CLModeKey = @"ViewMode";
static NSString *const CLBaseKey = @"ProgrammerBase";
static NSString *const CLRadiansKey = @"Radians";
static NSString *const CLSeparatorsKey = @"ThousandsSeparators";
static NSString *const CLShowBinaryKey = @"ShowBinary";

/* A key's action: its category and its value (a digit, a CLOperator...). */
enum {
    CLTagDigit = 1, CLTagPoint, CLTagOperator, CLTagFunction, CLTagConstant, CLTagMemory,
    CLTagOpen, CLTagClose, CLTagEquals, CLTagClear, CLTagSecond, CLTagRadians, CLTagExponent,
    CLTagTwoDigits,
};
#define TAG(category, value) (((category) << 8) | (value))
#define DIG(d) TAG(CLTagDigit, d)
#define OP(o) TAG(CLTagOperator, o)
#define FN(f) TAG(CLTagFunction, f)

/* Clear keys: the basic one (C, then AC), the programmer's AC and C. */
enum { CLClearAuto = 0, CLClearAll, CLClearEntry };

typedef struct {
    int row, column, span;
    CLKeyKind kind;
    const char *markup;
    int tag;
    const char *name;       /* the keyboard's name, or NULL */
    const char *markup2;    /* with 2nd, or NULL */
    int tag2;
} CLKeySpec;

#define F CLKeyFunction
#define D CLKeyDigit
#define O CLKeyOperator

/* Basic, and the right of Scientific (its columns from 6). */
static const CLKeySpec basicKeys[] = {
    { 0, 0, 1, F, "AC", TAG(CLTagClear, CLClearAuto), "clear" },
    { 0, 1, 1, F, "±", FN(CLFnNegate), "negate" },
    { 0, 2, 1, F, "%", FN(CLFnPercent), "%" },
    { 0, 3, 1, O, "÷", OP(CLOpDivide), "/" },
    { 1, 0, 1, D, "7", DIG(7), "7" }, { 1, 1, 1, D, "8", DIG(8), "8" }, { 1, 2, 1, D, "9", DIG(9), "9" },
    { 1, 3, 1, O, "×", OP(CLOpMultiply), "*" },
    { 2, 0, 1, D, "4", DIG(4), "4" }, { 2, 1, 1, D, "5", DIG(5), "5" }, { 2, 2, 1, D, "6", DIG(6), "6" },
    { 2, 3, 1, O, "−", OP(CLOpSubtract), "-" },
    { 3, 0, 1, D, "1", DIG(1), "1" }, { 3, 1, 1, D, "2", DIG(2), "2" }, { 3, 2, 1, D, "3", DIG(3), "3" },
    { 3, 3, 1, O, "+", OP(CLOpAdd), "+" },
    { 4, 0, 2, D, "0", DIG(0), "0" },
    { 4, 2, 1, D, ".", TAG(CLTagPoint, 0), "." },
    { 4, 3, 1, O, "=", TAG(CLTagEquals, 0), "=" },
};

/* The left of Scientific. */
static const CLKeySpec scientificKeys[] = {
    { 0, 0, 1, F, "(", TAG(CLTagOpen, 0), "(" },
    { 0, 1, 1, F, ")", TAG(CLTagClose, 0), ")" },
    { 0, 2, 1, F, "mc", TAG(CLTagMemory, CLMemoryClear), NULL },
    { 0, 3, 1, F, "m+", TAG(CLTagMemory, CLMemoryAdd), NULL },
    { 0, 4, 1, F, "m−", TAG(CLTagMemory, CLMemorySubtract), NULL },
    { 0, 5, 1, F, "mr", TAG(CLTagMemory, CLMemoryRecall), NULL },
    { 1, 0, 1, F, "2^nd", TAG(CLTagSecond, 0), NULL },
    { 1, 1, 1, F, "x^2", FN(CLFnSquare), NULL },
    { 1, 2, 1, F, "x^3", FN(CLFnCube), NULL },
    { 1, 3, 1, F, "x^y", OP(CLOpPower), "^" },
    { 1, 4, 1, F, "e^x", FN(CLFnExp), NULL, "y^x", OP(CLOpPowerOf) },
    { 1, 5, 1, F, "10^x", FN(CLFnExp10), NULL, "2^x", FN(CLFnExp2) },
    { 2, 0, 1, F, "1/x", FN(CLFnReciprocal), NULL },
    { 2, 1, 1, F, "^2√x", FN(CLFnSqrt), NULL },
    { 2, 2, 1, F, "^3√x", FN(CLFnCbrt), NULL },
    { 2, 3, 1, F, "^y√x", OP(CLOpRoot), NULL },
    { 2, 4, 1, F, "ln", FN(CLFnLn), NULL, "log_y", OP(CLOpLogBase) },
    { 2, 5, 1, F, "log_10", FN(CLFnLog10), NULL, "log_2", FN(CLFnLog2) },
    { 3, 0, 1, F, "x!", FN(CLFnFactorial), "!" },
    { 3, 1, 1, F, "sin", FN(CLFnSin), NULL, "sin^-1", FN(CLFnAsin) },
    { 3, 2, 1, F, "cos", FN(CLFnCos), NULL, "cos^-1", FN(CLFnAcos) },
    { 3, 3, 1, F, "tan", FN(CLFnTan), NULL, "tan^-1", FN(CLFnAtan) },
    { 3, 4, 1, F, "e", TAG(CLTagConstant, CLConstE), NULL },
    { 3, 5, 1, F, "EE", TAG(CLTagExponent, 0), NULL },
    { 4, 0, 1, F, "Rad", TAG(CLTagRadians, 0), NULL },
    { 4, 1, 1, F, "sinh", FN(CLFnSinh), NULL, "sinh^-1", FN(CLFnAsinh) },
    { 4, 2, 1, F, "cosh", FN(CLFnCosh), NULL, "cosh^-1", FN(CLFnAcosh) },
    { 4, 3, 1, F, "tanh", FN(CLFnTanh), NULL, "tanh^-1", FN(CLFnAtanh) },
    { 4, 4, 1, F, "π", TAG(CLTagConstant, CLConstPi), NULL },
    { 4, 5, 1, F, "Rand", TAG(CLTagConstant, CLConstRandom), NULL },
};

static const CLKeySpec programmerKeys[] = {
    { 0, 0, 1, F, "AND", OP(CLOpAnd), "&" },
    { 0, 1, 1, F, "OR", OP(CLOpOr), "|" },
    { 0, 2, 1, D, "D", DIG(13), "D" }, { 0, 3, 1, D, "E", DIG(14), "E" }, { 0, 4, 1, D, "F", DIG(15), "F" },
    { 0, 5, 1, F, "AC", TAG(CLTagClear, CLClearAll), "clearall" },
    { 0, 6, 1, F, "C", TAG(CLTagClear, CLClearEntry), "clear" },
    { 1, 0, 1, F, "NOR", OP(CLOpNor), NULL },
    { 1, 1, 1, F, "XOR", OP(CLOpXor), NULL },
    { 1, 2, 1, D, "A", DIG(10), "A" }, { 1, 3, 1, D, "B", DIG(11), "B" }, { 1, 4, 1, D, "C", DIG(12), "C" },
    { 1, 5, 1, F, "RoL", FN(CLFnRotateLeft), NULL },
    { 1, 6, 1, F, "RoR", FN(CLFnRotateRight), NULL },
    { 2, 0, 1, F, "<<", FN(CLFnShiftLeft), NULL },
    { 2, 1, 1, F, ">>", FN(CLFnShiftRight), NULL },
    { 2, 2, 1, D, "7", DIG(7), "7" }, { 2, 3, 1, D, "8", DIG(8), "8" }, { 2, 4, 1, D, "9", DIG(9), "9" },
    { 2, 5, 1, F, "2’s", FN(CLFnTwosComplement), NULL },
    { 2, 6, 1, F, "1’s", FN(CLFnOnesComplement), "~" },
    { 3, 0, 1, F, "X<<Y", OP(CLOpShiftLeftBy), "<" },
    { 3, 1, 1, F, "X>>Y", OP(CLOpShiftRightBy), ">" },
    { 3, 2, 1, D, "4", DIG(4), "4" }, { 3, 3, 1, D, "5", DIG(5), "5" }, { 3, 4, 1, D, "6", DIG(6), "6" },
    { 3, 5, 1, O, "÷", OP(CLOpDivide), "/" },
    { 3, 6, 1, O, "−", OP(CLOpSubtract), "-" },
    { 4, 0, 2, F, "byte flip", FN(CLFnByteFlip), NULL },
    { 4, 2, 1, D, "1", DIG(1), "1" }, { 4, 3, 1, D, "2", DIG(2), "2" }, { 4, 4, 1, D, "3", DIG(3), "3" },
    { 4, 5, 1, O, "×", OP(CLOpMultiply), "*" },
    { 4, 6, 1, O, "+", OP(CLOpAdd), "+" },
    { 5, 0, 2, F, "word flip", FN(CLFnWordFlip), NULL },
    { 5, 2, 1, D, "FF", TAG(CLTagTwoDigits, 15), NULL },
    { 5, 3, 1, D, "0", DIG(0), "0" },
    { 5, 4, 1, D, "00", TAG(CLTagTwoDigits, 0), NULL },
    { 5, 5, 2, O, "=", TAG(CLTagEquals, 0), "=" },
};

#undef F
#undef D
#undef O

/* The window's sizes: the bar (the title bar, the window's buttons and
 * the mode and history buttons in it: 36 points high, its buttons 20, as
 * asked for on 20 Dec 2026), the display, then rows of keys; with the
 * history, its list at the left. */
static const CGFloat kTitleBar = 36;
static const CGFloat kBarButton = 20;
static const CGFloat kDisplayHeight = 72 + kTitleBar;
static const CGFloat kHistoryWidth = 200;
static const NSUInteger kHistoryLimit = 100;
static NSString *const CLHistoryKey = @"History";
static NSString *const CLShowHistoryKey = @"ShowHistory";
static const CGFloat kRowHeight = 48;
static const CGFloat kProgrammerRowHeight = 47;
static const CGFloat kProgrammerBar = 30;
static const CGFloat kBinaryHeight = 62;

@interface NSWindow (MinkarTitlebar)
- (void)_setTitlebarHeight:(CGFloat)height;
@end

/* The case of the app's icon: a light warm grey. */
static NSColor *topColor(void)
{
    return CLRGB(CLCurrentPalette()->caseColor);
}

/* The history's side: the case a step darker, a line at its right. */
static NSColor *historyColor(void)
{
    return CLRGB(CLCurrentPalette()->side);
}

/* The bar's two symbols, as template images: the history (a panel with
 * its side), and the calculator (for its modes). */
static NSImage *barSymbol(BOOL history)
{
    NSImage *image = [NSImage imageWithSize:NSMakeSize(14, 14) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [[NSColor blackColor] set];
        if (history) {
            NSBezierPath *frame = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(1.5, 2.5, 11, 9) xRadius:2 yRadius:2];
            [frame setLineWidth:1.2];
            [frame stroke];
            NSRectFill(NSMakeRect(5, 3, 1.2, 8));
            NSRectFill(NSMakeRect(2.6, 8.4, 1.6, 1));
            NSRectFill(NSMakeRect(2.6, 6.4, 1.6, 1));
        } else {
            NSBezierPath *body = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(2.5, 1.5, 9, 11) xRadius:1.5 yRadius:1.5];
            [body setLineWidth:1.2];
            [body stroke];
            NSRectFill(NSMakeRect(4.3, 8.6, 5.4, 2));
            for (int r = 0; r < 2; r++)
                for (int c = 0; c < 3; c++)
                    NSRectFill(NSMakeRect(4.3 + c * 2.2, 3.4 + r * 2.4, 1.2, 1.2));
        }
        return YES;
    }];
    [image setTemplate:YES];
    return image;
}

/* The history's list: each calculation, newest first, its expression
 * small and grey over its result. */
@interface CLHistoryView : NSView
@property (nonatomic, copy) NSArray<NSDictionary *> *entries;
@end

@implementation CLHistoryView
- (BOOL)isFlipped
{
    return YES;
}

- (void)drawRect:(NSRect)dirty
{
    [historyColor() setFill];
    NSRectFill(dirty);
    /* Opaque lines: drawn again for each part redrawn, they stay alike. */
    [[historyColor() blendedColorWithFraction:0.18 ofColor:CLCurrentPalette()->dark ? [NSColor whiteColor] : [NSColor blackColor]] setFill];
    NSRectFill(NSMakeRect(NSMaxX([self bounds]) - 1, 0, 1, NSHeight([self bounds])));
    NSColor *grey = CLRGB(CLCurrentPalette()->sideText);
    NSDictionary *heading = @{ NSFontAttributeName: [NSFont boldSystemFontOfSize:11], NSForegroundColorAttributeName: grey };
    NSDictionary *expression = @{ NSFontAttributeName: [NSFont systemFontOfSize:11], NSForegroundColorAttributeName: grey };
    NSDictionary *result = @{ NSFontAttributeName: [NSFont systemFontOfSize:15 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: CLRGB(CLCurrentPalette()->sideTitle) };
    CGFloat y = 8, width = NSWidth([self bounds]);
    [NSLocalizedString(@"History", nil) drawAtPoint:NSMakePoint(14, y) withAttributes:heading];
    y += 22;
    if ([_entries count] == 0) {
        [NSLocalizedString(@"No calculations yet", nil) drawAtPoint:NSMakePoint(14, y + 4) withAttributes:expression];
        return;
    }
    for (NSDictionary *entry in _entries) {
        if (y > NSMaxY(dirty))
            break;
        [[historyColor() blendedColorWithFraction:0.12 ofColor:CLCurrentPalette()->dark ? [NSColor whiteColor] : [NSColor blackColor]] setFill];
        NSRectFill(NSMakeRect(14, y, width - 28, 1));
        NSRect line = NSMakeRect(14, y + 6, width - 28, 15);
        [entry[@"expression"] drawWithRect:line options:NSStringDrawingTruncatesLastVisibleLine | NSStringDrawingUsesLineFragmentOrigin
                             attributes:expression];
        line = NSMakeRect(14, y + 21, width - 28, 20);
        [entry[@"result"] drawWithRect:line options:NSStringDrawingTruncatesLastVisibleLine | NSStringDrawingUsesLineFragmentOrigin
                         attributes:result];
        y += 48;
    }
}
@end

/* The keypad's holder: rows from the top. */
@interface CLFlippedView : NSView
@end

@implementation CLFlippedView
- (BOOL)isFlipped
{
    return YES;
}
@end

/* The content: draws the top's colour and takes the keyboard. */
@interface CLContentView : NSView
@property (nonatomic, weak) CLWindowController *controller;
@end

@interface CLWindowController () <CLEngineDelegate, CLBinaryViewDelegate>
- (BOOL)handleKeyEvent:(NSEvent *)event;
@end

@implementation CLContentView

- (BOOL)isFlipped
{
    return YES;
}

- (BOOL)acceptsFirstResponder
{
    return YES;
}

- (void)drawRect:(NSRect)dirty
{
    [topColor() setFill];
    NSRectFill(dirty);
}

- (void)keyDown:(NSEvent *)event
{
    if (![_controller handleKeyEvent:event])
        [super keyDown:event];
}

- (void)copy:(id)sender
{
    [_controller copy:sender];
}

- (void)paste:(id)sender
{
    [_controller paste:sender];
}

@end

@implementation CLWindowController {
    CLContentView *_content;
    CLDisplayView *_display;
    CLBinaryView *_binary;
    NSSegmentedControl *_bases;
    NSButton *_binaryButton;
    NSView *_keypad;
    NSButton *_historyButton, *_modeButton;
    CLHistoryView *_history;
    NSMutableArray<NSDictionary *> *_entries;
    BOOL _showHistory;
    NSMutableDictionary *_keysByName;
    NSMutableArray *_keys;
    BOOL _second;
    BOOL _showBinary;
}

- (instancetype)init
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 232, 300)
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask
            | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];

    if ((self = [super initWithWindow:window])) {
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

        [window setTitle:NSLocalizedString(@"Calculator", nil)];
        [window setTitleVisibility:NSWindowTitleHidden];
        [window setTitlebarAppearsTransparent:YES];
        if ([window respondsToSelector:@selector(_setTitlebarHeight:)])
            [window _setTitlebarHeight:kTitleBar];
        /* The icon's light case in either appearance. */
        [window setAppearance:[NSAppearance appearanceNamed:CLCurrentPalette()->dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua]];
        [window setReleasedWhenClosed:NO];
        _engine = [CLEngine new];
        [_engine setDelegate:self];
        [_engine setBase:[defaults integerForKey:CLBaseKey] ?: 10];
        [_engine setRadians:[defaults boolForKey:CLRadiansKey]];
        [_engine setThousandsSeparators:[defaults boolForKey:CLSeparatorsKey]];
        _showBinary = [defaults objectForKey:CLShowBinaryKey] ? [defaults boolForKey:CLShowBinaryKey] : YES;

        _content = [[CLContentView alloc] initWithFrame:NSMakeRect(0, 0, 232, 300)];
        [_content setController:self];
        [window setContentView:_content];
        _display = [[CLDisplayView alloc] initWithFrame:NSMakeRect(0, 0, 232, kDisplayHeight)];
        [_content addSubview:_display];

        _bases = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(0, 0, 96, 20)];
        [_bases setSegmentCount:3];
        int bases[] = { 8, 10, 16 };
        for (int i = 0; i < 3; i++) {
            [_bases setLabel:[NSString stringWithFormat:@"%d", bases[i]] forSegment:i];
            [_bases setWidth:30 forSegment:i];
        }
        [_bases setTarget:self];
        [_bases setAction:@selector(chooseBase:)];
        [[_bases cell] setControlSize:NSSmallControlSize];
        [_bases setFont:[NSFont systemFontOfSize:11]];
        _binaryButton = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 90, 20)];
        [_binaryButton setBezelStyle:NSRoundedBezelStyle];
        [[_binaryButton cell] setControlSize:NSSmallControlSize];
        [_binaryButton setFont:[NSFont systemFontOfSize:11]];
        [_binaryButton setTarget:self];
        [_binaryButton setAction:@selector(toggleBinary:)];
        _binary = [[CLBinaryView alloc] initWithFrame:NSMakeRect(0, 0, 398, kBinaryHeight)];
        [_binary setDelegate:self];

        /* The bar: the history after the window's buttons, the modes at
         * the right. */
        _historyButton = [self barButton:barSymbol(YES) action:@selector(toggleHistory:)
                                     tip:NSLocalizedString(@"Show or hide the history", nil)];
        _modeButton = [self barButton:barSymbol(NO) action:@selector(showModes:)
                                  tip:NSLocalizedString(@"Basic, Scientific or Programmer", nil)];
        /* The modes open as a pull-down's: on the press, the choice on
           the release. */
        [_modeButton sendActionOn:NSEventMaskLeftMouseDown];
        [_content addSubview:_historyButton];
        [_content addSubview:_modeButton];
        _entries = [NSMutableArray new];
        for (id entry in [defaults arrayForKey:CLHistoryKey])
            if ([entry isKindOfClass:[NSDictionary class]] && [entry[@"expression"] isKindOfClass:[NSString class]]
                && [entry[@"result"] isKindOfClass:[NSString class]])
                [_entries addObject:entry];
        _showHistory = [defaults boolForKey:CLShowHistoryKey];
        _history = [[CLHistoryView alloc] initWithFrame:NSMakeRect(0, kTitleBar, kHistoryWidth, 100)];
        [_history setEntries:_entries];

        [self setMode:(CLMode)[defaults integerForKey:CLModeKey] initially:YES];
        /* Centered the first time, then where it was left (Minkar's apps). */
        [window center];
        [window setFrameAutosaveName:@"Calculator"];
        [window makeFirstResponder:_content];
    }
    return self;
}

#pragma mark Layout

- (NSButton *)barButton:(NSImage *)image action:(SEL)action tip:(NSString *)tip
{
    NSButton *button = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 30, kBarButton)];

    [button setBezelStyle:NSRoundedBezelStyle];
    [button setImage:image];
    [button setImagePosition:NSImageOnly];
    [button setToolTip:tip];
    [button setTarget:self];
    [button setAction:action];
    return button;
}

- (const CLKeySpec *)specs:(CLMode)mode count:(size_t *)count
{
    switch (mode) {
    case CLModeProgrammer:
        *count = sizeof programmerKeys / sizeof programmerKeys[0];
        return programmerKeys;
    default:
        *count = sizeof basicKeys / sizeof basicKeys[0];
        return basicKeys;
    }
}

- (CLKey *)addKey:(const CLKeySpec *)spec columnOffset:(int)offset columns:(int)columns
    width:(CGFloat)width rowHeight:(CGFloat)rowHeight fontSize:(CGFloat)fontSize
{
    int column = spec->column + offset;
    CGFloat x0 = round(column * width / columns), x1 = round((column + spec->span) * width / columns);
    CLKey *key = [[CLKey alloc] initWithFrame:NSMakeRect(x0, spec->row * rowHeight, x1 - x0, rowHeight)];

    [key setKind:spec->kind];
    [key setMarkup:[NSString stringWithUTF8String:spec->markup]];
    [key setTag:spec->tag];
    [key setFontSize:fontSize];
    [key setTarget:self];
    [key setAction:@selector(keyPressed:)];
    if (spec->name != NULL) {
        [key setKeyName:[NSString stringWithUTF8String:spec->name]];
        _keysByName[[key keyName]] = key;
    }
    [_keypad addSubview:key];
    [_keys addObject:key];
    return key;
}

- (void)setMode:(CLMode)mode initially:(BOOL)initially
{
    NSWindow *window = [self window];
    BOOL programmer = mode == CLModeProgrammer;
    int columns = mode == CLModeBasic ? 4 : mode == CLModeScientific ? 10 : 7;
    int rows = programmer ? 6 : 5;
    CGFloat width = mode == CLModeBasic ? 232 : mode == CLModeScientific ? 574 : 398;
    CGFloat rowHeight = programmer ? kProgrammerRowHeight : kRowHeight;
    CGFloat top = kDisplayHeight + (programmer ? kProgrammerBar + (_showBinary ? kBinaryHeight : 0) : 0);
    CGFloat side = _showHistory ? kHistoryWidth : 0;
    NSSize size = NSMakeSize(side + width, top + rows * rowHeight + 4);

    [_engine setMode:mode];
    _second = NO;
    [_keypad removeFromSuperview];
    _keypad = [[CLFlippedView alloc] initWithFrame:NSMakeRect(side + 4, top, width - 8, rows * rowHeight)];
    _keysByName = [NSMutableDictionary new];
    _keys = [NSMutableArray new];
    if (mode == CLModeScientific) {
        size_t n = sizeof scientificKeys / sizeof scientificKeys[0];
        for (size_t i = 0; i < n; i++)
            [self addKey:&scientificKeys[i] columnOffset:0 columns:columns width:width - 8 rowHeight:rowHeight fontSize:15];
    }
    size_t count;
    const CLKeySpec *specs = [self specs:mode count:&count];
    for (size_t i = 0; i < count; i++) {
        const CLKeySpec *s = &specs[i];
        BOOL wide = strlen(s->markup) > 3 && s->kind == CLKeyFunction;
        CGFloat font = programmer ? (s->kind == CLKeyFunction ? (wide ? 15 : 16) : 20) : 20;
        [self addKey:s columnOffset:mode == CLModeScientific ? 6 : 0 columns:columns width:width - 8
            rowHeight:rowHeight fontSize:mode == CLModeScientific && s->kind == CLKeyFunction ? 17 : font];
    }
    [_content addSubview:_keypad];

    [_display setFrame:NSMakeRect(side, kTitleBar, width, kDisplayHeight - kTitleBar)];
    /* The bar's buttons, in its middle: the history after the window's
       buttons (over the history's side when it shows), the modes at the
       right. */
    CGFloat by = floor((kTitleBar - kBarButton) / 2);
    [_historyButton setFrameOrigin:NSMakePoint(80, by)];
    [_modeButton setFrameOrigin:NSMakePoint(side + width - 10 - NSWidth([_modeButton frame]), by)];
    [_historyButton setState:_showHistory ? NSOnState : NSOffState];
    if (_showHistory) {
        [_history setFrame:NSMakeRect(0, kTitleBar, kHistoryWidth, size.height - kTitleBar)];
        [_content addSubview:_history];
    } else
        [_history removeFromSuperview];
    [_display setLargestFontSize:mode == CLModeBasic ? 46 : 48];
    if (programmer) {
        [_bases setFrameOrigin:NSMakePoint(side + width - 12 - NSWidth([_bases frame]), kDisplayHeight + 5)];
        [_binaryButton setFrameOrigin:NSMakePoint(side + round((width - NSWidth([_binaryButton frame])) / 2), kDisplayHeight + 5)];
        [_binary setFrame:NSMakeRect(side, kDisplayHeight + kProgrammerBar, width, kBinaryHeight)];
        [_content addSubview:_bases];
        [_content addSubview:_binaryButton];
        if (_showBinary)
            [_content addSubview:_binary];
        else
            [_binary removeFromSuperview];
    } else {
        [_bases removeFromSuperview];
        [_binaryButton removeFromSuperview];
        [_binary removeFromSuperview];
    }

    /* The window keeps its top left corner. */
    NSRect frame = [window frame];
    NSRect content = [window frameRectForContentRect:NSMakeRect(0, 0, size.width, size.height)];
    if (initially)
        [window setContentSize:size];
    else
        [window setFrame:NSMakeRect(NSMinX(frame), NSMaxY(frame) - NSHeight(content), NSWidth(content), NSHeight(content))
            display:YES];
    [_content setFrame:NSMakeRect(0, 0, size.width, size.height)];
    [_content setNeedsDisplay:YES];
    [self refresh];
}

- (void)chooseMode:(id)sender
{
    CLMode mode = (CLMode)[sender tag];

    if (mode == [_engine mode])
        return;
    [[NSUserDefaults standardUserDefaults] setInteger:mode forKey:CLModeKey];
    [self setMode:mode initially:NO];
}

/* The bar's modes button: the modes, the one in use checked, as the
   View menu's. */
- (void)showModes:(id)sender
{
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    NSArray *modes = @[ NSLocalizedString(@"Basic", nil), NSLocalizedString(@"Scientific", nil),
        NSLocalizedString(@"Programmer", nil) ];
    for (NSInteger i = 0; i < 3; i++) {
        NSMenuItem *item = [menu addItemWithTitle:modes[i] action:@selector(chooseMode:) keyEquivalent:@""];
        [item setTag:i];
        [item setTarget:self];
        [item setState:i == [_engine mode] ? NSOnState : NSOffState];
    }
    [menu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *separators = [menu addItemWithTitle:NSLocalizedString(@"Show Thousands Separators", nil)
                                             action:@selector(toggleThousandsSeparators:) keyEquivalent:@""];
    [separators setTarget:self];
    [separators setState:[_engine thousandsSeparators] ? NSOnState : NSOffState];
    /* Under the button, its right edge the button's. */
    NSRect b = [sender bounds];
    NSPoint at = NSMakePoint(NSWidth(b) - [menu size].width, [sender isFlipped] ? NSHeight(b) + 4 : -4);
    [menu popUpMenuPositioningItem:nil atLocation:at inView:sender];
    [[self window] makeFirstResponder:_content];
}

/* The bar's history button: the list of calculations at the left, the
   window wider by it (its right edge kept). */
- (void)toggleHistory:(id)sender
{
    _showHistory = !_showHistory;
    [[NSUserDefaults standardUserDefaults] setBool:_showHistory forKey:CLShowHistoryKey];
    NSRect frame = [[self window] frame];
    [self setMode:[_engine mode] initially:NO];
    NSRect now = [[self window] frame];
    now.origin.x = NSMaxX(frame) - NSWidth(now);
    [[self window] setFrame:now display:YES];
    [[self window] makeFirstResponder:_content];
}

- (void)toggleBinary:(id)sender
{
    _showBinary = !_showBinary;
    [[NSUserDefaults standardUserDefaults] setBool:_showBinary forKey:CLShowBinaryKey];
    [self setMode:[_engine mode] initially:NO];
}

- (void)chooseBase:(id)sender
{
    int bases[] = { 8, 10, 16 };
    int base = bases[[_bases selectedSegment] % 3];

    [_engine setBase:base];
    [[NSUserDefaults standardUserDefaults] setInteger:base forKey:CLBaseKey];
    [self refresh];
}

- (void)toggleThousandsSeparators:(id)sender
{
    [_engine setThousandsSeparators:![_engine thousandsSeparators]];
    [[NSUserDefaults standardUserDefaults] setBool:[_engine thousandsSeparators] forKey:CLSeparatorsKey];
    [self refresh];
}

/* What the keys and the display show after a key. */
- (void)refresh
{
    BOOL programmer = [_engine mode] == CLModeProgrammer;

    [_display setValue:[_engine displayString]];
    [_display setNote:[_engine mode] == CLModeScientific && [_engine radians] ? @"Rad" : nil];
    for (CLKey *key in _keys) {
        int category = (int)[key tag] >> 8, value = (int)[key tag] & 0xff;
        switch (category) {
        case CLTagClear:
            if (value == CLClearAuto)
                [key setMarkup:[_engine clearTitle]];
            break;
        case CLTagOperator:
            [key setSelected:[key kind] == CLKeyOperator && [_engine pendingOperator] == (CLOperator)value];
            break;
        case CLTagSecond:
            [key setSelected:_second];
            break;
        case CLTagRadians:
            [key setMarkup:[_engine radians] ? @"Deg" : @"Rad"];
            break;
        case CLTagDigit:
            [key setEnabled:!programmer || value < [_engine base]];
            break;
        case CLTagTwoDigits:
            [key setEnabled:!programmer || value < [_engine base]];
            break;
        }
    }
    if (programmer) {
        int base = [_engine base];
        [_bases setSelectedSegment:base == 8 ? 0 : base == 10 ? 1 : 2];
        [_binary setValue:[_engine integerValue]];
        [_binaryButton setTitle:_showBinary ? NSLocalizedString(@"Hide Binary", nil) : NSLocalizedString(@"Show Binary", nil)];
    }
}

#pragma mark Keys

- (void)keyPressed:(CLKey *)key
{
    int category = (int)[key tag] >> 8, value = (int)[key tag] & 0xff;

    switch (category) {
    case CLTagDigit:
        [_engine inputDigit:value];
        break;
    case CLTagTwoDigits:
        [_engine inputDigit:value];
        [_engine inputDigit:value];
        break;
    case CLTagPoint:
        [_engine inputPoint];
        break;
    case CLTagOperator:
        [_engine inputOperator:(CLOperator)value];
        break;
    case CLTagFunction:
        [_engine inputFunction:(CLFunction)value];
        break;
    case CLTagConstant:
        [_engine inputConstant:(CLConstant)value];
        break;
    case CLTagMemory:
        [_engine inputMemory:(CLMemory)value];
        break;
    case CLTagOpen:
        [_engine openParenthesis];
        break;
    case CLTagClose:
        [_engine closeParenthesis];
        break;
    case CLTagEquals:
        [_engine equals];
        break;
    case CLTagClear:
        if (value == CLClearAll)
            [_engine clearAll];
        else
            [_engine clear];
        break;
    case CLTagExponent:
        [_engine inputExponent];
        break;
    case CLTagRadians:
        [_engine setRadians:![_engine radians]];
        [[NSUserDefaults standardUserDefaults] setBool:[_engine radians] forKey:CLRadiansKey];
        break;
    case CLTagSecond:
        [self toggleSecond];
        break;
    }
    [self refresh];
}

/* 2nd: the keys with a second function show it. */
- (void)toggleSecond
{
    _second = !_second;
    size_t n = sizeof scientificKeys / sizeof scientificKeys[0];
    for (CLKey *key in _keys)
        for (size_t i = 0; i < n; i++) {
            const CLKeySpec *s = &scientificKeys[i];
            if (s->markup2 == NULL)
                continue;
            if ([key tag] == s->tag || [key tag] == s->tag2) {
                [key setMarkup:[NSString stringWithUTF8String:_second ? s->markup2 : s->markup]];
                [key setTag:_second ? s->tag2 : s->tag];
                break;
            }
        }
}

/* The keyboard: a key with a name on the keypad is clicked (it flashes);
 * Delete takes the last digit back. */
- (BOOL)handleKeyEvent:(NSEvent *)event
{
    NSString *chars = [event characters];
    NSUInteger modifiers = [event modifierFlags] & (NSCommandKeyMask | NSControlKeyMask | NSAlternateKeyMask);

    if (modifiers != 0 || [chars length] != 1)
        return NO;
    unichar c = [chars characterAtIndex:0];
    NSString *name = nil;
    BOOL programmer = [_engine mode] == CLModeProgrammer;

    if (c >= '0' && c <= '9')
        name = [NSString stringWithFormat:@"%C", c];
    else if (programmer && ((c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')))
        name = [[NSString stringWithFormat:@"%C", c] uppercaseString];
    else {
        switch (c) {
        case '.': case ',': name = @"."; break;
        case '+': name = @"+"; break;
        case '-': name = @"-"; break;
        case '*': case 'x': case 'X': name = @"*"; break;
        case '/': name = @"/"; break;
        case '=': case '\r': case 3: name = @"="; break;
        case '%': name = @"%"; break;
        case '(': name = @"("; break;
        case ')': name = @")"; break;
        case '^': name = @"^"; break;
        case '!': name = @"!"; break;
        case '&': name = @"&"; break;
        case '|': name = @"|"; break;
        case '~': name = @"~"; break;
        case '<': name = @"<"; break;
        case '>': name = @">"; break;
        case 27: name = @"clear"; break;
        case 127: case NSDeleteFunctionKey:
            [_engine deleteBackward];
            [self refresh];
            return YES;
        default:
            return NO;
        }
    }
    CLKey *key = _keysByName[name];
    if (key == nil || ![key isEnabled])
        return NO;
    [key performClick:nil];
    return YES;
}

#pragma mark Pasteboard

- (void)copy:(id)sender
{
    NSString *shown = [_engine displayString];
    NSPasteboard *pb = [NSPasteboard generalPasteboard];

    if ([_engine thousandsSeparators] && [_engine mode] != CLModeProgrammer) {
        NSString *group = [[NSLocale currentLocale] objectForKey:NSLocaleGroupingSeparator] ?: @",";
        shown = [shown stringByReplacingOccurrencesOfString:group withString:@""];
    }
    [pb declareTypes:@[ NSStringPboardType ] owner:nil];
    [pb setString:shown forType:NSStringPboardType];
}

- (void)paste:(id)sender
{
    NSString *s = [[NSPasteboard generalPasteboard] stringForType:NSStringPboardType];

    if (s == nil || ![_engine inputString:s])
        NSBeep();
    [self refresh];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item
{
    if ([item action] == @selector(chooseMode:))
        [item setState:[item tag] == [_engine mode] ? NSOnState : NSOffState];
    else if ([item action] == @selector(toggleThousandsSeparators:))
        [item setState:[_engine thousandsSeparators] ? NSOnState : NSOffState];
    else if ([item action] == @selector(paste:))
        return [[NSPasteboard generalPasteboard] stringForType:NSStringPboardType] != nil;
    return YES;
}

#pragma mark Delegates

- (void)engine:(CLEngine *)engine finishedExpression:(NSString *)expression result:(NSString *)result
{
    [_tape appendExpression:expression result:result];
    /* The history: newest first, the last hundred, kept between launches. */
    [_entries insertObject:@{ @"expression": expression, @"result": result } atIndex:0];
    while ([_entries count] > kHistoryLimit)
        [_entries removeLastObject];
    [[NSUserDefaults standardUserDefaults] setObject:_entries forKey:CLHistoryKey];
    [_history setEntries:_entries];
    [_history setNeedsDisplay:YES];
}

- (void)binaryView:(CLBinaryView *)view flippedBit:(int)bit
{
    [_engine setIntegerValue:[_engine integerValue] ^ ((uint64_t)1 << bit)];
    [self refresh];
}

@end
