/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "TMWindowController.h"
#import "TMPreferences.h"
#import "FilesColors.h"
#include <pwd.h>
#include <sys/wait.h>
#include <unistd.h>

@interface NSWindow (MinkarTitlebar)
- (void)_setTitlebarHeight:(CGFloat)height;
@end

/* The window's bar holds its tabs: 36 points, the window's buttons on its
 * left, then the tabs, then a pair of buttons (a new tab, and a menu). */
/* The first tab 10 points after the zoom button, whose circle ends at 77
 * (11 from the edge, three of 18 with 6 between). */
static const CGFloat kBarHeight = 36, kTabHeight = 28, kTabsLeft = 77 + 10, kTabMin = 72, kTabMax = 220,
    kPillWidth = 52, kPillHeight = 24;

@interface TMWindowController (TMTabBar)
- (NSArray<NSTabViewItem *> *)tabItems;
- (NSTabViewItem *)selectedTabItem;
- (void)selectTabItem:(NSTabViewItem *)item;
- (void)closeTabItem:(NSTabViewItem *)item;
- (NSString *)tabTitleOf:(TMTerminalView *)terminal;
- (void)showBarMenu:(id)sender;
@end

static NSColor *barColor(void)
{
    if (_NSAppearanceThemeActive())
        return [NSColor windowFrameColor];
    return FilesDark() ? [NSColor colorWithGenericGamma22White:0.17 alpha:1] : FilesGray(0.82, 1);
}

static NSColor *barLineColor(void)
{
    if (_NSAppearanceThemeActive())
        return [NSColor separatorColor];
    return FilesDark() ? [NSColor colorWithGenericGamma22White:0.09 alpha:1] : FilesGray(0.74, 1);
}

/* The terminal's own colours: the tab shown is the terminal's background,
 * and runs on into it. */
static NSColor *terminalBackground(void)
{
    return [TMPreferences sharedPreferences].backgroundColor ?: [NSColor textBackgroundColor];
}

static NSColor *terminalText(void)
{
    return [TMPreferences sharedPreferences].textColor ?: [NSColor textColor];
}

/* A small prompt, ">_", drawn in the colour given. */
static void drawPrompt(NSRect r, NSColor *color)
{
    NSBezierPath *chevron = [NSBezierPath bezierPath];
    [chevron moveToPoint:NSMakePoint(NSMinX(r) + 1.5, NSMinY(r) + 3)];
    [chevron lineToPoint:NSMakePoint(NSMinX(r) + 5.5, NSMidY(r))];
    [chevron lineToPoint:NSMakePoint(NSMinX(r) + 1.5, NSMaxY(r) - 3)];
    [chevron setLineWidth:1.4];
    [chevron setLineCapStyle:NSRoundLineCapStyle];
    [chevron setLineJoinStyle:NSRoundLineJoinStyle];
    [color set];
    [chevron stroke];
    NSRectFill(NSMakeRect(NSMinX(r) + 7, NSMaxY(r) - 3.7, 5, 1.4));
}

static void drawCross(NSRect r, NSColor *color)
{
    NSBezierPath *x = [NSBezierPath bezierPath];
    NSRect in = NSInsetRect(r, 4.5, 4.5);
    [x moveToPoint:NSMakePoint(NSMinX(in), NSMinY(in))];
    [x lineToPoint:NSMakePoint(NSMaxX(in), NSMaxY(in))];
    [x moveToPoint:NSMakePoint(NSMinX(in), NSMaxY(in))];
    [x lineToPoint:NSMakePoint(NSMaxX(in), NSMinY(in))];
    [x setLineWidth:1.2];
    [x setLineCapStyle:NSRoundLineCapStyle];
    [color set];
    [x stroke];
}

/* One tab: a prompt, its title, and a cross to close it (on the tab shown,
 * or under the pointer). It takes its own clicks: the window does not move
 * from it. */
@interface TMTabView : NSView
@property (nonatomic, weak) TMWindowController *controller;
@property (nonatomic, weak) NSTabViewItem *item;
@property (nonatomic) BOOL selected;
@end

@implementation TMTabView {
    BOOL _hover, _overCross, _pressedCross;
    NSTrackingArea *_tracking;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }

- (NSRect)crossRect
{
    NSRect b = [self bounds];
    return NSMakeRect(NSMaxX(b) - 24, floor((NSHeight(b) - 16) / 2), 16, 16);
}

- (void)updateTrackingAreas
{
    if (_tracking != nil)
        [self removeTrackingArea:_tracking];
    _tracking = [[NSTrackingArea alloc] initWithRect:[self bounds]
        options:NSTrackingMouseEnteredAndExited | NSTrackingMouseMoved | NSTrackingActiveInKeyWindow owner:self userInfo:nil];
    [self addTrackingArea:_tracking];
    [super updateTrackingAreas];
}

- (void)mouseEntered:(NSEvent *)event { _hover = YES; [self setNeedsDisplay:YES]; }
- (void)mouseExited:(NSEvent *)event { _hover = _overCross = NO; [self setNeedsDisplay:YES]; }

- (void)mouseMoved:(NSEvent *)event
{
    BOOL over = NSPointInRect([self convertPoint:[event locationInWindow] fromView:nil], [self crossRect]);
    if (over != _overCross) {
        _overCross = over;
        [self setNeedsDisplay:YES];
    }
}

- (void)mouseDown:(NSEvent *)event
{
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    if ((_selected || _hover) && NSPointInRect(p, [self crossRect])) {
        _pressedCross = YES;
        [self setNeedsDisplay:YES];
        return;
    }
    [self.controller selectTabItem:self.item];
}

- (void)mouseUp:(NSEvent *)event
{
    if (!_pressedCross)
        return;
    _pressedCross = NO;
    [self setNeedsDisplay:YES];
    if (NSPointInRect([self convertPoint:[event locationInWindow] fromView:nil], [self crossRect]))
        [self.controller closeTabItem:self.item];
}

/* The middle button closes a tab, as in most tabbed programs. */
- (void)otherMouseUp:(NSEvent *)event
{
    if ([event buttonNumber] == 2)
        [self.controller closeTabItem:self.item];
}

- (void)drawRect:(NSRect)dirty
{
    NSRect b = [self bounds];
    BOOL dark = FilesDark();
    NSColor *text;

    if (_selected) {
        /* Rounded at the top, square at the bottom: it opens on the
           terminal below it. */
        NSRect r = NSMakeRect(0, NSHeight(b) - kTabHeight, NSWidth(b), kTabHeight + 8);
        [terminalBackground() set];
        [[NSBezierPath bezierPathWithRoundedRect:r xRadius:7 yRadius:7] fill];
        text = terminalText();
    } else {
        /* A tab of its own, set off from the bar: darker on the light
           bar, lighter on the dark one, more so under the pointer; a
           gap of 2 points between tabs. */
        NSRect r = NSMakeRect(1, NSHeight(b) - kTabHeight + 2, NSWidth(b) - 2, kTabHeight - 4);
        CGFloat white = dark ? (_hover ? 0.31 : 0.25) : (_hover ? 0.69 : 0.74);
        [[NSColor colorWithGenericGamma22White:white alpha:1] set];
        [[NSBezierPath bezierPathWithRoundedRect:r xRadius:6 yRadius:6] fill];
        text = dark ? [NSColor colorWithGenericGamma22White:0.86 alpha:1] : [NSColor colorWithGenericGamma22White:0.18 alpha:1];
    }
    CGFloat mid = NSHeight(b) - kTabHeight / 2 - (_selected ? 0 : 2);
    drawPrompt(NSMakeRect(11, floor(mid - 6), 13, 12), text);

    BOOL cross = _selected || _hover;
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    [style setLineBreakMode:NSLineBreakByTruncatingTail];
    NSDictionary *attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize:12],
                             NSForegroundColorAttributeName: text, NSParagraphStyleAttributeName: style };
    NSString *title = [self.controller tabTitleOf:[self.item identifier]];
    CGFloat textHeight = [title sizeWithAttributes:attrs].height;
    [title drawInRect:NSMakeRect(30, floor(mid - textHeight / 2), NSWidth(b) - 30 - (cross ? 28 : 10), textHeight)
       withAttributes:attrs];
    if (cross) {
        NSRect c = [self crossRect];
        c.origin.y = floor(mid - 8);
        if (_overCross || _pressedCross) {
            [[text colorWithAlphaComponent:_pressedCross ? 0.25 : 0.14] set];
            [[NSBezierPath bezierPathWithRoundedRect:c xRadius:4 yRadius:4] fill];
        }
        drawCross(c, text);
    }
}

@end

/* The new tab button and the menu's, together in one rounded pill. */
@interface TMBarPill : NSView
@property (nonatomic, weak) TMWindowController *controller;
@end

@implementation TMBarPill {
    NSInteger _pressed;   /* 0 none, 1 the new tab half, 2 the menu's */
}

- (BOOL)isFlipped { return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }

- (NSInteger)halfAt:(NSEvent *)event
{
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    if (!NSPointInRect(p, [self bounds]))
        return 0;
    return p.x < NSWidth([self bounds]) * 0.55 ? 1 : 2;
}

- (void)mouseDown:(NSEvent *)event
{
    _pressed = [self halfAt:event];
    [self setNeedsDisplay:YES];
    /* The menu opens on the press, as a pull-down's. */
    if (_pressed == 2) {
        [self.controller showBarMenu:self];
        _pressed = 0;
        [self setNeedsDisplay:YES];
    }
}

- (void)mouseUp:(NSEvent *)event
{
    NSInteger was = _pressed;
    _pressed = 0;
    [self setNeedsDisplay:YES];
    if (was == 1 && [self halfAt:event] == 1)
        [self.controller newTab:self];
}

- (void)drawRect:(NSRect)dirty
{
    NSRect b = [self bounds];
    BOOL dark = FilesDark();
    CGFloat split = floor(NSWidth(b) * 0.55);
    NSColor *ink = dark ? [NSColor colorWithGenericGamma22White:0.85 alpha:1] : [NSColor colorWithGenericGamma22White:0.22 alpha:1];

    [[NSColor colorWithGenericGamma22White:dark ? 1 : 0 alpha:dark ? 0.09 : 0.07] set];
    [[NSBezierPath bezierPathWithRoundedRect:b xRadius:6 yRadius:6] fill];
    if (_pressed != 0) {
        NSRect half = _pressed == 1 ? NSMakeRect(0, 0, split, NSHeight(b)) : NSMakeRect(split, 0, NSWidth(b) - split, NSHeight(b));
        [[NSColor colorWithGenericGamma22White:dark ? 1 : 0 alpha:0.12] set];
        [[NSBezierPath bezierPathWithRoundedRect:half xRadius:6 yRadius:6] fill];
    }
    [[NSColor colorWithGenericGamma22White:dark ? 1 : 0 alpha:0.16] set];
    NSRectFill(NSMakeRect(split, 6, 1, NSHeight(b) - 12));

    [ink set];
    CGFloat cx = floor(split / 2) + 0.5, cy = floor(NSHeight(b) / 2) + 0.5;
    NSBezierPath *plus = [NSBezierPath bezierPath];
    [plus moveToPoint:NSMakePoint(cx - 5, cy)];
    [plus lineToPoint:NSMakePoint(cx + 5, cy)];
    [plus moveToPoint:NSMakePoint(cx, cy - 5)];
    [plus lineToPoint:NSMakePoint(cx, cy + 5)];
    [plus setLineWidth:1.4];
    [plus setLineCapStyle:NSRoundLineCapStyle];
    [plus stroke];

    CGFloat vx = split + floor((NSWidth(b) - split) / 2) + 0.5;
    NSBezierPath *chevron = [NSBezierPath bezierPath];
    [chevron moveToPoint:NSMakePoint(vx - 4, cy - 2)];
    [chevron lineToPoint:NSMakePoint(vx, cy + 2)];
    [chevron lineToPoint:NSMakePoint(vx + 4, cy - 2)];
    [chevron setLineWidth:1.4];
    [chevron setLineCapStyle:NSRoundLineCapStyle];
    [chevron setLineJoinStyle:NSRoundLineJoinStyle];
    [chevron stroke];
}

@end

/* The bar itself: its colour, a line under it but for the tab shown, and
 * the tabs and the pill laid out on it. The window moves from what of it
 * is bare. */
@interface TMTabBar : NSView
@property (nonatomic, weak) TMWindowController *controller;
- (void)reload;
@end

@implementation TMTabBar {
    NSMutableArray<TMTabView *> *_views;
    TMBarPill *_pill;
}

- (BOOL)isFlipped { return YES; }

- (void)reload
{
    NSArray<NSTabViewItem *> *items = [self.controller tabItems];
    NSTabViewItem *selected = [self.controller selectedTabItem];

    if (_views == nil)
        _views = [NSMutableArray new];
    while ([_views count] > [items count]) {
        [[_views lastObject] removeFromSuperview];
        [_views removeLastObject];
    }
    while ([_views count] < [items count]) {
        TMTabView *view = [[TMTabView alloc] initWithFrame:NSZeroRect];
        view.controller = self.controller;
        [self addSubview:view];
        [_views addObject:view];
    }
    if (_pill == nil) {
        _pill = [[TMBarPill alloc] initWithFrame:NSZeroRect];
        _pill.controller = self.controller;
        [_pill setToolTip:NSLocalizedString(@"New Tab", nil)];
        [self addSubview:_pill];
    }
    NSUInteger n = [items count];
    CGFloat room = NSWidth([self bounds]) - kTabsLeft - kPillWidth - 16;
    CGFloat width = n ? floor(MAX(kTabMin, MIN(kTabMax, room / n))) : 0;
    for (NSUInteger i = 0; i < n; i++) {
        TMTabView *view = _views[i];
        NSTabViewItem *item = items[i];
        view.item = item;
        view.selected = item == selected;
        [view setFrame:NSMakeRect(kTabsLeft + i * width, 0, width, kBarHeight)];
        [view setToolTip:[item label]];
        [view setNeedsDisplay:YES];
    }
    [_pill setFrame:NSMakeRect(MIN(kTabsLeft + n * width + 8, NSWidth([self bounds]) - kPillWidth - 8),
        NSHeight([self bounds]) - kTabHeight + floor((kTabHeight - kPillHeight) / 2) - 2, kPillWidth, kPillHeight)];
    [self setNeedsDisplay:YES];
}

- (void)resizeWithOldSuperviewSize:(NSSize)size
{
    [super resizeWithOldSuperviewSize:size];
    [self reload];
}

- (void)drawRect:(NSRect)dirty
{
    NSRect b = [self bounds];
    [barColor() set];
    NSRectFill(dirty);
    [barLineColor() set];
    NSRectFill(NSMakeRect(0, NSHeight(b) - 1, NSWidth(b), 1));
}

@end

@implementation TMWindowController {
    BOOL _placed;   /* placed: its frame is saved as it changes from then on */
    NSTabView *_tabs;
    TMTabBar *_bar;
}

- (instancetype)initWithArguments:(NSArray<NSString *> *)arguments
{
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 680, 440 + kBarHeight)
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
                  | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];

    if ((self = [super initWithWindow:window]) == nil)
        return nil;
    [window setDelegate:self];
    [window setMinSize:NSMakeSize(360, 160 + kBarHeight)];
    [window setReleasedWhenClosed:NO];
    [window setTitleVisibility:NSWindowTitleHidden];
    [window setTitlebarAppearsTransparent:YES];
    if ([window respondsToSelector:@selector(_setTitlebarHeight:)])
        [window _setTitlebarHeight:kBarHeight];
    NSRect bounds = [[window contentView] bounds];
    _tabs = [[NSTabView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(bounds), NSHeight(bounds) - kBarHeight)];
    [_tabs setTabViewType:NSNoTabsNoBorder];
    [_tabs setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [_tabs setDelegate:self];
    [[window contentView] addSubview:_tabs];
    _bar = [[TMTabBar alloc] initWithFrame:NSMakeRect(0, NSHeight(bounds) - kBarHeight, NSWidth(bounds), kBarHeight)];
    _bar.controller = self;
    [_bar setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    [[window contentView] addSubview:_bar];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(preferencesDidChange:)
        name:TMPreferencesDidChangeNotification object:nil];
    TMTerminalView *first = [self addTabWithArguments:arguments];
    NSSize asked = NSZeroSize;
    if (first != nil) {
        /* The size the preferences ask for, in rows and columns, under
           the bar. */
        TMPreferences *prefs = [TMPreferences sharedPreferences];
        NSSize content = [first contentSizeForRows:prefs.rows columns:prefs.columns];
        NSSize size = [NSScrollView frameSizeForContentSize:content hasHorizontalScroller:NO
            hasVerticalScroller:YES borderType:NSNoBorder];
        size.height += kBarHeight;
        [window setContentSize:size];
        asked = [window frame].size;
        [self updateTabBar];
        [self updateTitles];
    }
    /* Centered the first time; then where the last window was left
       (moved, resized or closed), as on the reference; steps down and
       right while another window is there. */
    if (![window setFrameUsingName:@"Terminal Window"])
        [window center];
    else if (first != nil && [self gridPreferenceChanged]) {
        /* Other rows and columns were asked for since that frame was
           saved: its place, with the size they give. */
        NSRect frame = [window frame];
        CGFloat top = NSMaxY(frame);
        frame.size = asked;
        frame.origin.y = top - NSHeight(frame);
        [window setFrame:[window constrainFrameRect:frame toScreen:[window screen]] display:NO];
    }
    for (BOOL moved = YES; moved; ) {
        moved = NO;
        for (NSWindow *other in [NSApp windows])
            if (other != window && [other isVisible] && NSEqualPoints([other frame].origin, [window frame].origin)) {
                [window setFrameTopLeftPoint:[window cascadeTopLeftFromPoint:NSMakePoint(NSMinX([window frame]), NSMaxY([window frame]))]];
                moved = YES;
                break;
            }
    }
    /* Saved from here on: sized to its rows and columns first, it was
       saved at the origin before it was placed, and opened there. */
    _placed = YES;
    return self;
}

- (TMTerminalView *)addTabWithArguments:(NSArray<NSString *> *)arguments
{
    NSRect frame = [_tabs contentRect];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:frame];
    TMTerminalView *terminal = [[TMTerminalView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(frame), NSHeight(frame))
        arguments:arguments];
    NSTabViewItem *item = [[NSTabViewItem alloc] initWithIdentifier:terminal];
    __weak TMWindowController *weakSelf = self;

    if (terminal.session == nil)
        return nil;
    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSNoBorder];
    [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [scroll setDocumentView:terminal];
    [item setView:scroll];
    terminal.titleChanged = ^(TMTerminalView *view) {
        [weakSelf updateTitles];
    };
    terminal.exited = ^(TMTerminalView *view, int status) {
        [weakSelf terminal:view exitedWithStatus:status];
    };
    terminal.wantsGrid = ^(TMTerminalView *view, int rows, int columns) {
        [weakSelf terminal:view wantsRows:rows columns:columns];
    };
    [_tabs addTabViewItem:item];
    [_tabs selectTabViewItem:item];
    [self updateTabBar];
    [terminal fitToScrollView];
    [[self window] makeFirstResponder:terminal];
    [self updateTitles];
    return terminal;
}

/* A new font: the tab shown keeps its rows and columns and the window
   takes their size, its top left where it was (within the screen); the
   other tabs fit the window. */
- (void)terminal:(TMTerminalView *)terminal wantsRows:(int)rows columns:(int)columns
{
    if (terminal != [self currentTerminal]) {
        [terminal fitToScrollView];
        return;
    }
    NSWindow *window = [self window];
    NSScrollView *scroll = [terminal enclosingScrollView];
    NSSize want = [NSScrollView frameSizeForContentSize:[terminal contentSizeForRows:rows columns:columns]
        hasHorizontalScroller:NO hasVerticalScroller:YES borderType:NSNoBorder];
    NSSize have = [scroll frame].size;
    NSRect frame = [window frame];
    NSRect screen = [[window screen] ?: [NSScreen mainScreen] visibleFrame];

    frame.size.width += want.width - have.width;
    frame.size.height += want.height - have.height;
    frame.origin.y = NSMaxY([window frame]) - frame.size.height;
    if (!NSIsEmptyRect(screen)) {
        frame.size.width = MIN(frame.size.width, NSWidth(screen));
        frame.size.height = MIN(frame.size.height, NSHeight(screen));
        if (NSMaxX(frame) > NSMaxX(screen))
            frame.origin.x = MAX(NSMinX(screen), NSMaxX(screen) - NSWidth(frame));
        if (NSMinY(frame) < NSMinY(screen))
            frame.origin.y = NSMinY(screen);
    }
    if (NSEqualRects(frame, [window frame]))
        [terminal fitToScrollView];
    else
        [window setFrame:frame display:YES];
    [self updateTitles];
}

- (NSArray<TMTerminalView *> *)terminals
{
    return [[_tabs tabViewItems] valueForKey:@"identifier"];
}

- (TMTerminalView *)currentTerminal
{
    return [[_tabs selectedTabViewItem] identifier];
}

/* The tabs are on the window's bar, from the first one on. */
- (void)updateTabBar
{
    for (NSTabViewItem *item in [_tabs tabViewItems]) {
        TMTerminalView *terminal = [item identifier];
        [[terminal enclosingScrollView] setFrame:[_tabs contentRect]];
        [terminal fitToScrollView];
    }
    [_bar reload];
}

- (void)preferencesDidChange:(NSNotification *)note
{
    [_bar reload];
}

- (NSArray<NSTabViewItem *> *)tabItems
{
    return [_tabs tabViewItems];
}

- (NSTabViewItem *)selectedTabItem
{
    return [_tabs selectedTabViewItem];
}

- (void)selectTabItem:(NSTabViewItem *)item
{
    [_tabs selectTabViewItem:item];
}

- (void)closeTabItem:(NSTabViewItem *)item
{
    if ([[_tabs tabViewItems] containsObject:item])
        [self closeTerminal:[item identifier]];
}

/* On its tab: the title the program set, or the program's name. */
- (NSString *)tabTitleOf:(TMTerminalView *)terminal
{
    TMSession *s = terminal.session;
    return [s.title length] ? s.title : (s.programName ?: @"sh");
}

- (void)showBarMenu:(id)sender
{
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    [[menu addItemWithTitle:NSLocalizedString(@"New Tab", nil) action:@selector(newTab:) keyEquivalent:@""] setTarget:self];
    [menu addItemWithTitle:NSLocalizedString(@"New Window", nil) action:@selector(newWindow:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:NSLocalizedString(@"Preferences…", nil) action:@selector(showPreferences:) keyEquivalent:@""];
    NSRect b = [sender bounds];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSWidth(b) - [menu size].width,
        [sender isFlipped] ? NSHeight(b) + 4 : -4) inView:sender];
}

/* "user — zsh — 80×24", or the title the program set. */
- (NSString *)titleOf:(TMTerminalView *)terminal
{
    TMSession *s = terminal.session;
    struct passwd *pw = getpwuid(getuid());

    if ([s.title length])
        return s.title;
    return [NSString stringWithFormat:@"%s — %@ — %d×%d", pw ? pw->pw_name : "?",
        s.programName ?: @"sh", s.columns, s.rows];
}

- (void)updateTitles
{
    for (NSTabViewItem *item in [_tabs tabViewItems])
        [item setLabel:[self titleOf:[item identifier]]];
    if ([self currentTerminal] != nil)
        [[self window] setTitle:[self titleOf:[self currentTerminal]]];
    [_bar reload];
}

/* As the preferences say: close the tab, close it if the program ended
 * well, or keep it with a line saying how it ended. */
- (void)terminal:(TMTerminalView *)terminal exitedWithStatus:(int)status
{
    BOOL clean = WIFEXITED(status) && WEXITSTATUS(status) == 0;

    switch ([TMPreferences sharedPreferences].shellExitAction) {
    case TMShellExitClose:
        [self closeTerminal:terminal];
        return;
    case TMShellExitCloseIfClean:
        if (clean) {
            [self closeTerminal:terminal];
            return;
        }
        break;
    case TMShellExitKeepOpen:
        break;
    }
    [terminal.session showMessage:clean ? NSLocalizedString(@"[Process completed]", nil) :
        [NSString stringWithFormat:NSLocalizedString(@"[Process exited with status %d]", nil),
            WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status)]];
    [self updateTitles];
}

- (void)closeTerminal:(TMTerminalView *)terminal
{
    for (NSTabViewItem *item in [_tabs tabViewItems])
        if ([item identifier] == terminal) {
            [terminal.session terminate];
            [_tabs removeTabViewItem:item];
            break;
        }
    if ([_tabs numberOfTabViewItems] == 0) {
        [[self window] close];
        return;
    }
    [self updateTabBar];
    [[self window] makeFirstResponder:[self currentTerminal]];
    [self updateTitles];
}

/* The rows and columns the preferences had when the frame was saved (none:
   a frame saved before this was kept, taken as the factory's). */
static NSString *const kSavedGridKey = @"Terminal Window Grid";

static NSString *gridPreference(void)
{
    TMPreferences *prefs = [TMPreferences sharedPreferences];
    return [NSString stringWithFormat:@"%dx%d", prefs.columns, prefs.rows];
}

- (BOOL)gridPreferenceChanged
{
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:kSavedGridKey] ?: @"80x24";
    return ![saved isEqualToString:gridPreference()];
}

- (void)saveFrame
{
    if (!_placed)
        return;
    [[self window] saveFrameUsingName:@"Terminal Window"];
    [[NSUserDefaults standardUserDefaults] setObject:gridPreference() forKey:kSavedGridKey];
}

- (void)windowDidMove:(NSNotification *)note
{
    [self saveFrame];
}

- (void)windowDidResize:(NSNotification *)note
{
    [self saveFrame];
    for (TMTerminalView *terminal in [self terminals])
        [terminal fitToScrollView];
    [self updateTitles];
}

- (void)windowWillClose:(NSNotification *)note
{
    [self saveFrame];
    for (TMTerminalView *terminal in [self terminals])
        [terminal.session terminate];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TMPreferencesDidChangeNotification object:nil];
    if (self.closed)
        self.closed(self);
}

- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)item
{
    [[item identifier] fitToScrollView];
    [[self window] makeFirstResponder:[item identifier]];
    [self updateTitles];
}

- (IBAction)newTab:(id)sender
{
    [self addTabWithArguments:nil];
}

- (IBAction)closeTab:(id)sender
{
    if ([self currentTerminal] != nil)
        [self closeTerminal:[self currentTerminal]];
}

- (IBAction)selectNextTab:(id)sender
{
    NSInteger i = [_tabs indexOfTabViewItem:[_tabs selectedTabViewItem]];
    [_tabs selectTabViewItemAtIndex:(i + 1) % [_tabs numberOfTabViewItems]];
}

- (IBAction)selectPreviousTab:(id)sender
{
    NSInteger n = [_tabs numberOfTabViewItems], i = [_tabs indexOfTabViewItem:[_tabs selectedTabViewItem]];
    [_tabs selectTabViewItemAtIndex:(i - 1 + n) % n];
}

/* The preference: every window takes it. */
- (void)setTextSize:(CGFloat)size
{
    [TMPreferences sharedPreferences].fontSize = size;
}

- (IBAction)biggerText:(id)sender
{
    [self setTextSize:[self currentTerminal].fontSize + 1];
}

- (IBAction)smallerText:(id)sender
{
    [self setTextSize:[self currentTerminal].fontSize - 1];
}

- (IBAction)defaultTextSize:(id)sender
{
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:TMFontSizeKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:TMPreferencesDidChangeNotification object:nil];
}

@end
