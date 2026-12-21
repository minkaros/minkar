/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The tabs are Terminal's (CoreServices/Terminal/TMWindowController.m),
 * on the windows of an AppKit tab group instead of a tab view's items.
 */

#import "EditorTabBar.h"
#import "EditorFormatBar.h"
#import "FilesColors.h"

/* AppKit's, for a window that draws its own tabs. */
extern NSString * const _NSWindowTabsDidChangeNotification;

@interface NSWindow (EditorOwnTabs)
- (void)_setDrawsOwnTabs:(BOOL)flag;
- (BOOL)_drawsOwnTabs;
- (void)_newTabFromBar;
@end

@interface NSWindowTabGroup (EditorOwnTabs)
- (void)_moveWindow:(NSWindow *)window toIndex:(NSInteger)index;
@end

/* The first tab 10 points after the zoom button, whose circle ends at 77. */
static const CGFloat kTabHeight = 30, kTabsLeft = 77 + 10, kTabMin = 72, kTabMax = 220,
    kPillWidth = 52, kPillHeight = 24;

static NSColor *barColor(void)
{
    if (_NSAppearanceThemeActive())
        return [NSColor windowFrameColor];
    return FilesDark() ? [NSColor colorWithGenericGamma22White:0.17 alpha:1] : FilesGray(0.82, 1);
}

/* Dark: a light line, which also outlines the tabs not shown. */
static NSColor *barLineColor(void)
{
    if (FilesDark())
        return _NSAppearanceThemeActive() ? [[NSColor windowFrameColor] blendedColorWithFraction:0.3 ofColor:[NSColor labelColor]]
                                          : [NSColor colorWithGenericGamma22White:0.42 alpha:1];
    return _NSAppearanceThemeActive() ? [NSColor separatorColor] : FilesGray(0.74, 1);
}

static NSArray<NSWindow *> *tabsOf(NSWindow *window)
{
    if (window == nil)
        return @[];
    return [window tabbedWindows] ?: @[ window ];
}

/* A small page with its corner turned down, in the colour given. */
static void drawPage(NSRect r, NSColor *color)
{
    CGFloat x = NSMinX(r) + 2.5, y = NSMinY(r) + 0.5, w = 9, h = NSHeight(r) - 1, fold = 3.5;
    NSBezierPath *page = [NSBezierPath bezierPath];
    [page moveToPoint:NSMakePoint(x, y)];
    [page lineToPoint:NSMakePoint(x + w - fold, y)];
    [page lineToPoint:NSMakePoint(x + w, y + fold)];
    [page lineToPoint:NSMakePoint(x + w, y + h)];
    [page lineToPoint:NSMakePoint(x, y + h)];
    [page closePath];
    [page moveToPoint:NSMakePoint(x + w - fold, y)];
    [page lineToPoint:NSMakePoint(x + w - fold, y + fold)];
    [page lineToPoint:NSMakePoint(x + w, y + fold)];
    [page setLineWidth:1.1];
    [page setLineJoinStyle:NSRoundLineJoinStyle];
    [color set];
    [page stroke];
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

@interface EditorTabBar ()
@property (nonatomic, weak) NSWindow *owner;
- (void)dragTab:(NSWindow *)window from:(NSEvent *)down;
- (void)showMenu:(id)sender;
@end

/* One tab: a page, its document's title, and a cross to close it (on the
 * tab shown, or under the pointer). */
@interface EditorTabView : NSView
@property (nonatomic, weak) EditorTabBar *bar;
@property (nonatomic, weak) NSWindow *tabWindow;
@property (nonatomic) BOOL selected;
@end

@implementation EditorTabView {
    BOOL _hover, _overCross, _pressedCross;
    NSTrackingArea *_tracking;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }

- (NSRect)crossRect
{
    NSRect b = [self bounds];
    CGFloat mid = NSHeight(b) - kTabHeight / 2 - (_selected ? 0 : 2);
    return NSMakeRect(NSMaxX(b) - 24, floor(mid - 8), 16, 16);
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
    NSWindow *window = self.tabWindow;
    EditorTabBar *bar = self.bar;
    [window makeKeyAndOrderFront:nil];
    [bar dragTab:window from:event];
}

- (void)mouseUp:(NSEvent *)event
{
    if (!_pressedCross)
        return;
    _pressedCross = NO;
    [self setNeedsDisplay:YES];
    if (NSPointInRect([self convertPoint:[event locationInWindow] fromView:nil], [self crossRect]))
        [self.tabWindow performClose:self];
}

/* The middle button closes a tab, as in most tabbed programs. */
- (void)otherMouseUp:(NSEvent *)event
{
    if ([event buttonNumber] == 2)
        [self.tabWindow performClose:self];
}

- (void)drawRect:(NSRect)dirty
{
    NSRect b = [self bounds];
    BOOL dark = FilesDark();
    NSColor *text;

    if (_selected) {
        /* Rounded at the top, square at the bottom: it opens on the
           formatting bar below it. */
        NSRect r = NSMakeRect(0, NSHeight(b) - kTabHeight, NSWidth(b), kTabHeight + 8);
        [EditorFormatBarColor() set];
        [[NSBezierPath bezierPathWithRoundedRect:r xRadius:7 yRadius:7] fill];
        text = [NSColor controlTextColor];
    } else {
        NSRect r = NSMakeRect(1, NSHeight(b) - kTabHeight + 2, NSWidth(b) - 2, kTabHeight - 4);
        CGFloat white = dark ? (_hover ? 0.27 : 0.23) : (_hover ? 0.69 : 0.74);
        [[NSColor colorWithGenericGamma22White:white alpha:1] set];
        NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:r xRadius:6 yRadius:6];
        [shape fill];
        if (dark) {
            /* Outlined in the bar's line, as it marks the tab off. */
            NSBezierPath *edge = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r, 0.5, 0.5) xRadius:5.5 yRadius:5.5];
            [edge setLineWidth:1];
            [barLineColor() set];
            [edge stroke];
        }
        text = dark ? [NSColor colorWithGenericGamma22White:0.86 alpha:1] : [NSColor colorWithGenericGamma22White:0.18 alpha:1];
    }
    CGFloat mid = NSHeight(b) - kTabHeight / 2 - (_selected ? 0 : 2);
    drawPage(NSMakeRect(10, floor(mid - 6.5), 14, 13), text);

    BOOL cross = _selected || _hover;
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    [style setLineBreakMode:NSLineBreakByTruncatingTail];
    NSDictionary *attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize:12],
                             NSForegroundColorAttributeName: text, NSParagraphStyleAttributeName: style };
    NSString *title = [self.tabWindow title] ?: @"";
    CGFloat textHeight = [title sizeWithAttributes:attrs].height;
    [title drawInRect:NSMakeRect(30, floor(mid - textHeight / 2), NSWidth(b) - 30 - (cross ? 28 : 10), textHeight)
       withAttributes:attrs];
    if (cross) {
        NSRect c = [self crossRect];
        if (_overCross || _pressedCross) {
            [[text colorWithAlphaComponent:_pressedCross ? 0.25 : 0.14] set];
            [[NSBezierPath bezierPathWithRoundedRect:c xRadius:4 yRadius:4] fill];
        }
        drawCross(c, text);
    }
}

@end

/* The new tab button and the menu's, together in one rounded pill. */
@interface EditorBarPill : NSView
@property (nonatomic, weak) EditorTabBar *bar;
@end

@implementation EditorBarPill {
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
    if (_pressed == 2) {
        [self.bar showMenu:self];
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
        [self.bar.owner _newTabFromBar];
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

@implementation EditorTabBar {
    NSMutableArray<EditorTabView *> *_views;
    EditorBarPill *_pill;
}

- (instancetype)initWithWindow:(NSWindow *)window
{
    NSRect content = [[window contentView] bounds];
    if ((self = [super initWithFrame:NSMakeRect(0, NSHeight(content) - EditorTabBarHeight, NSWidth(content), EditorTabBarHeight)]) == nil)
        return nil;
    _owner = window;
    [self setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    if ([window respondsToSelector:@selector(_setDrawsOwnTabs:)])
        [window _setDrawsOwnTabs:YES];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(tabsChanged:)
        name:_NSWindowTabsDidChangeNotification object:window];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(tabsChanged:)
        name:NSSystemColorsDidChangeNotification object:nil];
    [self reload];
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)isFlipped { return YES; }

- (void)tabsChanged:(NSNotification *)note
{
    [self reload];
}

- (void)reload
{
    NSArray<NSWindow *> *windows = tabsOf(self.owner);

    if (_views == nil)
        _views = [NSMutableArray new];
    while ([_views count] > [windows count]) {
        [[_views lastObject] removeFromSuperview];
        [_views removeLastObject];
    }
    while ([_views count] < [windows count]) {
        EditorTabView *view = [[EditorTabView alloc] initWithFrame:NSZeroRect];
        view.bar = self;
        [self addSubview:view];
        [_views addObject:view];
    }
    if (_pill == nil) {
        _pill = [[EditorBarPill alloc] initWithFrame:NSZeroRect];
        _pill.bar = self;
        [_pill setToolTip:NSLocalizedString(@"New Tab", nil)];
        [self addSubview:_pill];
    }
    NSUInteger n = [windows count];
    CGFloat room = NSWidth([self bounds]) - kTabsLeft - kPillWidth - 16;
    CGFloat width = n ? floor(MAX(kTabMin, MIN(kTabMax, room / n))) : 0;
    for (NSUInteger i = 0; i < n; i++) {
        EditorTabView *view = _views[i];
        view.tabWindow = windows[i];
        view.selected = windows[i] == self.owner;
        [view setFrame:NSMakeRect(kTabsLeft + i * width, 0, width, EditorTabBarHeight)];
        [view setToolTip:[windows[i] title]];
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

/* The arrow's menu: the tab commands, sent to this window. */
- (void)showMenu:(id)sender
{
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    NSWindow *window = self.owner;
    NSMenuItem *item;

    item = [menu addItemWithTitle:NSLocalizedString(@"New Tab", nil) action:@selector(_newTabFromBar) keyEquivalent:@""];
    [item setTarget:window];
    item = [menu addItemWithTitle:NSLocalizedString(@"New Window", nil) action:@selector(newDocument:) keyEquivalent:@""];
    [item setTarget:[NSApp delegate]];
    [menu addItem:[NSMenuItem separatorItem]];
    item = [menu addItemWithTitle:NSLocalizedString(@"Move Tab to New Window", nil) action:@selector(moveTabToNewWindow:) keyEquivalent:@""];
    [item setTarget:window];
    [item setEnabled:[[window tabbedWindows] count] > 1];
    item = [menu addItemWithTitle:NSLocalizedString(@"Merge All Windows", nil) action:@selector(mergeAllWindows:) keyEquivalent:@""];
    [item setTarget:window];
    [menu setAutoenablesItems:NO];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSMaxY([sender bounds]) + 4) inView:sender];
}

/* Another shown window of the app with tabs of its own (not the dragged
 * tab's group) whose title bar is at a point on the screen. */
- (NSWindow *)windowToJoinAt:(NSPoint)screenPoint excluding:(NSWindowTabGroup *)group
{
    for (NSWindow *window in [NSApp orderedWindows]) {
        NSRect frame = [window frame];
        if (![window isVisible] || [window tabGroup] == group || ![window respondsToSelector:@selector(_drawsOwnTabs)] ||
            ![window _drawsOwnTabs] || ![[window tabbingIdentifier] isEqualToString:[self.owner tabbingIdentifier]])
            continue;
        if (NSPointInRect(screenPoint, NSMakeRect(NSMinX(frame), NSMaxY(frame) - EditorTabBarHeight, NSWidth(frame), EditorTabBarHeight)))
            return window;
    }
    return nil;
}

/* A tab dragged (once the pointer has moved a few points): let go in the
 * bar, it takes the place there; on another window's title bar, it joins
 * that window's tabs; elsewhere, it becomes a window of its own, its title
 * bar where it was let go. */
- (void)dragTab:(NSWindow *)window from:(NSEvent *)down
{
    NSPoint start = [[down window] convertPointToScreen:[down locationInWindow]], last = start;
    BOOL dragged = NO;

    while (YES) {
        NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskLeftMouseDragged | NSEventMaskLeftMouseUp
            untilDate:[NSDate distantFuture] inMode:NSEventTrackingRunLoopMode dequeue:YES];
        NSWindow *in = [event window];
        last = in != nil ? [in convertPointToScreen:[event locationInWindow]] : [NSEvent mouseLocation];
        if (fabs(last.x - start.x) > 4 || fabs(last.y - start.y) > 4)
            dragged = YES;
        if ([event type] == NSEventTypeLeftMouseUp)
            break;
    }
    if (!dragged)
        return;

    NSWindowTabGroup *group = [window tabGroup];
    NSRect frame = [window frame];
    NSRect bar = NSMakeRect(NSMinX(frame), NSMaxY(frame) - EditorTabBarHeight - 8, NSWidth(frame), EditorTabBarHeight + 16);
    NSWindow *target;

    if (NSPointInRect(last, bar)) {
        NSArray<NSWindow *> *windows = tabsOf(window);
        CGFloat room = NSWidth(frame) - kTabsLeft - kPillWidth - 16;
        CGFloat width = floor(MAX(kTabMin, MIN(kTabMax, room / MAX(1, [windows count]))));
        NSInteger to = (NSInteger)floor((last.x - NSMinX(frame) - kTabsLeft) / width);
        if ([windows count] > 1 && to >= 0 && to < (NSInteger)[windows count] && windows[to] != window) {
            [group _moveWindow:window toIndex:to];
            [window makeKeyAndOrderFront:nil];
        }
        return;
    }
    if ((target = [self windowToJoinAt:last excluding:group]) != nil) {
        [group removeWindow:window];
        [target addTabbedWindow:window ordered:NSWindowAbove];
        [window makeKeyAndOrderFront:nil];
        return;
    }
    if ([[group windows] count] < 2)
        return;
    [group removeWindow:window];
    frame.origin.x = last.x - NSWidth(frame) / 2;
    frame.origin.y = last.y - NSHeight(frame) + 11;
    [window setFrame:frame display:NO];
    [window makeKeyAndOrderFront:nil];
}

@end
