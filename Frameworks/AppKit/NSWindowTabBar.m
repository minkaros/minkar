/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A window's tab bar, drawn the same in every app (Atlas.md, 2; the
 * maintainer's choice, 31 Dec 2026). The selected tab opens on the bar
 * under it, in that bar's color, with a line of the accent color along its
 * top; the others have no box until the pointer is over them. A tab's
 * cross, on the selected one and on the one under the pointer, closes it;
 * the middle button does too. A tab dragged moves in the bar, joins
 * another window's tabs or becomes a window of its own.
 *
 * It has two places (MinkarWindowTabs.h): a strip under the title bar and
 * the toolbar, the tabs sharing its width; or the title bar, the tabs
 * after the window's buttons, with a page beside each title and a menu of
 * the tab commands beside the +.
 */

#import "NSWindowTabBar.h"
#import <AppKit/MinkarWindowTabs.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSBezierPath.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSGraphicsContext.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSTrackingArea.h>
#import <AppKit/NSWindowTab.h>
#import <Foundation/Foundation.h>

const CGFloat NSWindowTabBarHeight = 25, NSWindowTabTitleBarHeight = 39;

BOOL _NSSystemAppearanceIsDark(void);
extern NSString * const NSSystemColorsDidChangeNotification;

/* In the title bar the first tab is 10 points after the zoom button, whose
   circle ends at 77. */
static const CGFloat kTitleTabsLeft = 87, kTitleTabMin = 72, kTitleTabMax = 220,
    kPillWidth = 52, kPillHeight = 24, kStripPlusWidth = 28,
    kFoot = 5, kRadius = 6, kAccentLine = 2, kStripEdge = 3;

static NSColor *hoverColor(void) {
    return [[NSColor windowFrameColor] blendedColorWithFraction:0.09 ofColor:[NSColor labelColor]];
}

/* The accent color; lighter in the dark appearance, where it is a thin
   line on a grey as dark as itself. */
static NSColor *accentLineColor(void) {
    NSColor *accent = [NSColor controlAccentColor];

    return _NSSystemAppearanceIsDark() ? [accent blendedColorWithFraction:0.25 ofColor:[NSColor whiteColor]] : accent;
}

@implementation NSColor (MinkarWindowTabs)

/* Dark: lighter than the title bar (its color, toward the text's), so that
   the selected tab stands out from it. */
+(NSColor *)minkarSelectedTabColor {
    if(_NSSystemAppearanceIsDark())
        return [[NSColor windowFrameColor] blendedColorWithFraction:0.12 ofColor:[NSColor labelColor]];
    return [NSColor windowBackgroundColor];
}

@end

static NSBezierPath *strokes(CGFloat width) {
    NSBezierPath *path = [NSBezierPath bezierPath];

    [path setLineWidth:width];
    [path setLineCapStyle:NSRoundLineCapStyle];
    [path setLineJoinStyle:NSRoundLineJoinStyle];
    return path;
}

/* A small page with its corner turned down, 9 x 12 (flipped). */
static void drawPage(CGFloat x, CGFloat mid) {
    const CGFloat y = floor(mid) - 5.5, w = 9, h = 12, fold = 3.5;
    NSBezierPath *page = strokes(1.1);

    x += 0.5;
    [page moveToPoint:NSMakePoint(x, y)];
    [page lineToPoint:NSMakePoint(x + w - fold, y)];
    [page lineToPoint:NSMakePoint(x + w, y + fold)];
    [page lineToPoint:NSMakePoint(x + w, y + h)];
    [page lineToPoint:NSMakePoint(x, y + h)];
    [page closePath];
    [page moveToPoint:NSMakePoint(x + w - fold, y)];
    [page lineToPoint:NSMakePoint(x + w - fold, y + fold)];
    [page lineToPoint:NSMakePoint(x + w, y + fold)];
    [page stroke];
}

static void drawPlus(CGFloat x, CGFloat y, CGFloat arm) {
    NSBezierPath *plus = strokes(1.4);

    [plus moveToPoint:NSMakePoint(x - arm, y)];
    [plus lineToPoint:NSMakePoint(x + arm, y)];
    [plus moveToPoint:NSMakePoint(x, y - arm)];
    [plus lineToPoint:NSMakePoint(x, y + arm)];
    [plus stroke];
}

@interface NSWindowTabBarView ()
-(void)dragTab:(NSWindow *)window from:(NSEvent *)down;
-(void)showMenuFrom:(NSView *)view;
@end

/* One tab. */
@interface _NSWindowTabItemView : NSView
@property (nonatomic, weak) NSWindowTabBarView *bar;
@property (nonatomic, weak) NSWindow *tabWindow;
@property (nonatomic) BOOL selected;
/* With others in the bar, or in the title bar: it has a cross. */
@property (nonatomic) BOOL closes;
@end

@implementation _NSWindowTabItemView {
    BOOL            _hover, _overCross, _pressedCross;
    NSTrackingArea *_tracking;
}

-(BOOL)isFlipped { return YES; }
-(BOOL)mouseDownCanMoveWindow { return NO; }

/* The tab's own shape, from its top to the bar under it. */
-(NSRect)_tabRect {
    NSRect  b = [self bounds];
    BOOL    title = self.bar.inTitleBar;
    CGFloat top = title ? 7 : 2, bottom = title ? 0 : kStripEdge;

    return NSMakeRect(kFoot, top, MAX(0, NSWidth(b) - 2 * kFoot), NSHeight(b) - top - bottom);
}

-(NSRect)_crossRect {
    NSRect tab = [self _tabRect];

    return NSMakeRect(NSMaxX(tab) - 21, floor(NSMidY(tab) - 8), 16, 16);
}

-(BOOL)_showsCross {
    return _closes && (_selected || _hover);
}

-(void)updateTrackingAreas {
    if(_tracking != nil)
        [self removeTrackingArea:_tracking];
    _tracking = [[NSTrackingArea alloc] initWithRect:[self bounds]
        options:NSTrackingMouseEnteredAndExited|NSTrackingMouseMoved|NSTrackingActiveAlways|NSTrackingInVisibleRect
        owner:self userInfo:nil];
    [self addTrackingArea:_tracking];
    [super updateTrackingAreas];
}

-(void)mouseMoved:(NSEvent *)event {
    BOOL over = NSPointInRect([self convertPoint:[event locationInWindow] fromView:nil], [self _crossRect]);

    if(!_hover || over != _overCross) {
        _hover = YES;
        _overCross = over;
        [self setNeedsDisplay:YES];
    }
}

-(void)mouseEntered:(NSEvent *)event {
    [self mouseMoved:event];
}

-(void)mouseExited:(NSEvent *)event {
    _hover = _overCross = NO;
    [self setNeedsDisplay:YES];
}

-(void)mouseDown:(NSEvent *)event {
    NSWindow           *window = self.tabWindow;
    NSWindowTabBarView *bar = self.bar;

    /* On a tab not selected too: the pointer is over it, so its cross shows. */
    if(_closes && NSPointInRect([self convertPoint:[event locationInWindow] fromView:nil], [self _crossRect])) {
        _pressedCross = YES;
        [self setNeedsDisplay:YES];
        return;
    }
    [window makeKeyAndOrderFront:nil];
    [bar dragTab:window from:event];
}

-(void)mouseUp:(NSEvent *)event {
    if(!_pressedCross)
        return;
    _pressedCross = NO;
    [self setNeedsDisplay:YES];
    if(NSPointInRect([self convertPoint:[event locationInWindow] fromView:nil], [self _crossRect]))
        [self.tabWindow performClose:self];
}

/* The middle button. */
-(void)otherMouseUp:(NSEvent *)event {
    if(_closes && [event buttonNumber] == 2)
        [self.tabWindow performClose:self];
}

/* The selected tab: rounded at the top, its feet curving out into the bar
   under it. */
-(NSBezierPath *)_selectedShapeIn:(NSRect)r {
    NSBezierPath *path = [NSBezierPath bezierPath];
    CGFloat       x0 = NSMinX(r), x1 = NSMaxX(r), y0 = NSMinY(r), y1 = NSMaxY(r);

    [path moveToPoint:NSMakePoint(x0 - kFoot, y1)];
    [path curveToPoint:NSMakePoint(x0, y1 - kFoot) controlPoint1:NSMakePoint(x0 - kFoot * 0.45, y1)
        controlPoint2:NSMakePoint(x0, y1 - kFoot * 0.55)];
    [path lineToPoint:NSMakePoint(x0, y0 + kRadius)];
    [path curveToPoint:NSMakePoint(x0 + kRadius, y0) controlPoint1:NSMakePoint(x0, y0 + kRadius * 0.45)
        controlPoint2:NSMakePoint(x0 + kRadius * 0.45, y0)];
    [path lineToPoint:NSMakePoint(x1 - kRadius, y0)];
    [path curveToPoint:NSMakePoint(x1, y0 + kRadius) controlPoint1:NSMakePoint(x1 - kRadius * 0.45, y0)
        controlPoint2:NSMakePoint(x1, y0 + kRadius * 0.45)];
    [path lineToPoint:NSMakePoint(x1, y1 - kFoot)];
    [path curveToPoint:NSMakePoint(x1 + kFoot, y1) controlPoint1:NSMakePoint(x1, y1 - kFoot * 0.55)
        controlPoint2:NSMakePoint(x1 + kFoot * 0.45, y1)];
    [path closePath];
    return path;
}

-(void)drawRect:(NSRect)dirty {
    NSRect   tab = [self _tabRect];
    NSColor *ink = _selected ? [NSColor controlTextColor] : [NSColor secondaryLabelColor];

    if(_selected) {
        NSBezierPath *shape = [self _selectedShapeIn:tab];

        [[NSColor minkarSelectedTabColor] set];
        [shape fill];
        [NSGraphicsContext saveGraphicsState];
        [shape addClip];
        [accentLineColor() set];
        NSRectFill(NSMakeRect(NSMinX(tab), NSMinY(tab), NSWidth(tab), kAccentLine));
        [NSGraphicsContext restoreGraphicsState];
    } else if(_hover) {
        [hoverColor() set];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(NSMinX(tab) + 1, NSMinY(tab) + 1, NSWidth(tab) - 2,
            NSHeight(tab) - 3) xRadius:5 yRadius:5] fill];
    }

    /* The title, with its page in the title bar, centered in what the
       cross leaves at both sides. */
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    [style setLineBreakMode:NSLineBreakByTruncatingTail];
    NSDictionary *attributes = @{
        NSFontAttributeName: [NSFont systemFontOfSize:12 weight:_selected ? NSFontWeightMedium : NSFontWeightRegular],
        NSForegroundColorAttributeName: ink, NSParagraphStyleAttributeName: style };
    NSString *title = [[self.tabWindow tab] title] ?: @"";
    NSSize    size = [title sizeWithAttributes:attributes];
    CGFloat   page = self.bar.inTitleBar ? 15 : 0, side = _closes ? 24 : 8;
    CGFloat   room = MAX(0, NSWidth(tab) - 2 * side - page), width = MIN(ceil(size.width) + 1, room);
    CGFloat   x = floor(NSMidX(tab) - (width + page) / 2);

    if(page > 0) {
        [ink set];
        drawPage(x, NSMidY(tab));
    }
    [title drawInRect:NSMakeRect(x + page, floor(NSMidY(tab) - size.height / 2), width, size.height)
        withAttributes:attributes];

    if([self _showsCross]) {
        NSRect        cross = [self _crossRect], in = NSInsetRect(cross, 4.5, 4.5);
        NSBezierPath *path = strokes(1.2);

        if(_overCross || _pressedCross) {
            [[ink colorWithAlphaComponent:_pressedCross ? 0.25 : 0.14] set];
            [[NSBezierPath bezierPathWithRoundedRect:cross xRadius:4 yRadius:4] fill];
        }
        [path moveToPoint:NSMakePoint(NSMinX(in), NSMinY(in))];
        [path lineToPoint:NSMakePoint(NSMaxX(in), NSMaxY(in))];
        [path moveToPoint:NSMakePoint(NSMinX(in), NSMaxY(in))];
        [path lineToPoint:NSMakePoint(NSMaxX(in), NSMinY(in))];
        [ink set];
        [path stroke];
    }
}

@end

/* The + and, in the title bar, the arrow of the tab commands' menu. */
@interface _NSWindowTabPlusView : NSView
@property (nonatomic, weak) NSWindowTabBarView *bar;
@end

@implementation _NSWindowTabPlusView {
    NSInteger _pressed;	/* 0 none, 1 the +, 2 the arrow */
}

-(BOOL)isFlipped { return YES; }
-(BOOL)mouseDownCanMoveWindow { return NO; }

-(CGFloat)_split {
    NSRect b = [self bounds];

    return self.bar.inTitleBar ? floor(NSWidth(b) * 0.55) : NSWidth(b);
}

-(NSInteger)_halfAt:(NSEvent *)event {
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];

    if(!NSPointInRect(p, [self bounds]))
        return 0;
    return p.x < [self _split] ? 1 : 2;
}

-(void)mouseDown:(NSEvent *)event {
    _pressed = [self _halfAt:event];
    [self setNeedsDisplay:YES];
    if(_pressed == 2) {
        [self.bar showMenuFrom:self];
        _pressed = 0;
        [self setNeedsDisplay:YES];
    }
}

-(void)mouseUp:(NSEvent *)event {
    NSInteger was = _pressed;

    _pressed = 0;
    [self setNeedsDisplay:YES];
    if(was == 1 && [self _halfAt:event] == 1)
        [[self.bar window] _newTabFromBar];
}

-(void)drawRect:(NSRect)dirty {
    NSRect   b = [self bounds];
    CGFloat  split = [self _split], mid = floor(NSHeight(b) / 2) + 0.5;
    NSColor *ink = self.bar.inTitleBar ? [NSColor controlTextColor] : [NSColor secondaryLabelColor];

    if(_pressed != 0) {
        NSRect half = _pressed == 1 ? NSMakeRect(0, 0, split, NSHeight(b)) : NSMakeRect(split, 0, NSWidth(b) - split, NSHeight(b));

        [hoverColor() set];
        [[NSBezierPath bezierPathWithRoundedRect:half xRadius:5 yRadius:5] fill];
    }
    [ink set];
    drawPlus(floor(split / 2) + 0.5, mid, self.bar.inTitleBar ? 5 : 4);
    if(split >= NSWidth(b))
        return;

    CGFloat       x = split + floor((NSWidth(b) - split) / 2) + 0.5;
    NSBezierPath *arrow = strokes(1.4);

    [arrow moveToPoint:NSMakePoint(x - 4, mid - 2)];
    [arrow lineToPoint:NSMakePoint(x, mid + 2)];
    [arrow lineToPoint:NSMakePoint(x + 4, mid - 2)];
    [arrow stroke];
    [[NSColor separatorColor] set];
    NSRectFill(NSMakeRect(split, 6, 1, NSHeight(b) - 12));
}

@end

@implementation NSWindowTabBarView {
    NSMutableArray<_NSWindowTabItemView *> *_items;
    _NSWindowTabPlusView                   *_plus;
}

-(instancetype)initWithFrame:(NSRect)frame {
    if((self = [super initWithFrame:frame]) != nil) {
        _items = [NSMutableArray new];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_colorsChanged:)
            name:NSSystemColorsDidChangeNotification object:nil];
    }
    return self;
}

-(void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

-(BOOL)isFlipped { return YES; }

/* In the title bar, what the tabs leave free moves the window. */
-(BOOL)mouseDownCanMoveWindow {
    return _inTitleBar;
}

-(NSString *)_localized:(NSString *)key {
    return [[NSBundle bundleForClass:[NSWindow class]] localizedStringForKey:key value:key table:nil];
}

-(void)_colorsChanged:(NSNotification *)note {
    [self setNeedsDisplay:YES];
    for(NSView *view in [self subviews])
        [view setNeedsDisplay:YES];
}

-(NSArray<NSWindow *> *)_windows {
    NSWindow *window = [self window];

    if(window == nil)
        return @[];
    return [window tabbedWindows] ?: @[ window ];
}

/* The strip has its + when something answers it; an app that puts its tabs
   in the title bar does. */
-(BOOL)_hasPlus {
    return _inTitleBar || [NSApp targetForAction:@selector(newWindowForTab:) to:nil from:self] != nil;
}

/* Tab i's frame in a bar this wide. */
-(NSRect)_tabFrame:(NSUInteger)i count:(NSUInteger)count {
    NSRect b = [self bounds];

    if(_inTitleBar) {
        CGFloat room = NSWidth(b) - kTitleTabsLeft - kPillWidth - 16;
        CGFloat width = floor(MAX(kTitleTabMin, MIN(kTitleTabMax, room / count)));

        return NSMakeRect(kTitleTabsLeft + i * width, 0, width, NSHeight(b));
    }
    CGFloat width = NSWidth(b) - ([self _hasPlus] ? kStripPlusWidth : 0);
    CGFloat x0 = floor(width * i / count), x1 = floor(width * (i + 1) / count);

    return NSMakeRect(x0, 0, x1 - x0, NSHeight(b));
}

-(void)reloadTabs {
    NSArray<NSWindow *> *windows = [self _windows];
    NSUInteger           n = [windows count];

    while([_items count] > n) {
        [[_items lastObject] removeFromSuperview];
        [_items removeLastObject];
    }
    while([_items count] < n) {
        _NSWindowTabItemView *item = [[_NSWindowTabItemView alloc] initWithFrame:NSZeroRect];

        item.bar = self;
        [self addSubview:item];
        [_items addObject:item];
    }
    for(NSUInteger i = 0; i < n; i++) {
        _NSWindowTabItemView *item = _items[i];
        NSWindowTab          *tab = [windows[i] tab];

        item.tabWindow = windows[i];
        item.selected = windows[i] == [self window];
        item.closes = n > 1 || _inTitleBar;
        [item setFrame:[self _tabFrame:i count:n]];
        [item setToolTip:[tab toolTip] ?: [tab title]];
        [item setNeedsDisplay:YES];
    }

    if(n > 0 && [self _hasPlus]) {
        NSRect b = [self bounds];

        if(_plus == nil) {
            _plus = [[_NSWindowTabPlusView alloc] initWithFrame:NSZeroRect];
            _plus.bar = self;
            [_plus setToolTip:[self _localized:@"New Tab"]];
            [self addSubview:_plus];
        }
        if(_inTitleBar)
            [_plus setFrame:NSMakeRect(MIN(NSMaxX([self _tabFrame:n - 1 count:n]) + 8, NSWidth(b) - kPillWidth - 8), 10,
                kPillWidth, kPillHeight)];
        else
            [_plus setFrame:NSMakeRect(NSWidth(b) - kStripPlusWidth, 1, kStripPlusWidth, NSHeight(b) - kStripEdge - 1)];
        [_plus setNeedsDisplay:YES];
    } else {
        [_plus removeFromSuperview];
        _plus = nil;
    }
    [self setNeedsDisplay:YES];
}

-(void)setFrameSize:(NSSize)size {
    BOOL changed = !NSEqualSizes(size, [self frame].size);

    [super setFrameSize:size];
    if(changed)
        [self reloadTabs];
}

/* What answers + may appear after the bar does. */
-(void)viewWillDraw {
    if([self window] != nil && [self _hasPlus] != (_plus != nil))
        [self reloadTabs];
    [super viewWillDraw];
}

-(void)drawRect:(NSRect)dirty {
    NSRect b = [self bounds];

    [[NSColor windowFrameColor] set];
    NSRectFill(dirty);
    if(_inTitleBar)
        return;
    /* The strip's edge, which the selected tab opens on, and its line
       against the content. */
    [[NSColor minkarSelectedTabColor] set];
    NSRectFill(NSMakeRect(0, NSHeight(b) - kStripEdge, NSWidth(b), kStripEdge));
    [[NSColor separatorColor] set];
    NSRectFill(NSMakeRect(0, NSHeight(b) - 1, NSWidth(b), 1));
}

/* The arrow's menu: the tab commands, for this window. */
-(void)showMenuFrom:(NSView *)view {
    NSMenu     *menu = [[NSMenu alloc] initWithTitle:@""];
    NSWindow   *window = [self window];
    id          maker = [NSApp targetForAction:@selector(newDocument:) to:nil from:self];
    NSMenuItem *item;

    [menu setAutoenablesItems:NO];
    item = [menu addItemWithTitle:[self _localized:@"New Tab"] action:@selector(_newTabFromBar) keyEquivalent:@""];
    [item setTarget:window];
    if(maker != nil) {
        item = [menu addItemWithTitle:[self _localized:@"New Window"] action:@selector(newDocument:) keyEquivalent:@""];
        [item setTarget:maker];
    }
    [menu addItem:[NSMenuItem separatorItem]];
    item = [menu addItemWithTitle:[self _localized:@"Move Tab to New Window"] action:@selector(moveTabToNewWindow:) keyEquivalent:@""];
    [item setTarget:window];
    [item setEnabled:[[window tabbedWindows] count] > 1];
    item = [menu addItemWithTitle:[self _localized:@"Merge All Windows"] action:@selector(mergeAllWindows:) keyEquivalent:@""];
    [item setTarget:window];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSMaxY([view bounds]) + 4) inView:view];
}

/* The shown window of this app (not in the dragged tab's group) whose
   title bar or tab strip is at a point on the screen. */
-(NSWindow *)_windowToJoinAt:(NSPoint)point for:(NSWindow *)dragged {
    for(NSWindow *window in [NSApp orderedWindows]) {
        NSRect  frame = [window frame];
        CGFloat bar = [window _tabDropHeight];

        if(![window isVisible] || [window _existingTabGroup] == [dragged tabGroup] || ![window _canBeTab] ||
           ![[window tabbingIdentifier] isEqualToString:[dragged tabbingIdentifier]])
            continue;
        if(NSPointInRect(point, NSMakeRect(NSMinX(frame), NSMaxY(frame) - bar, NSWidth(frame), bar)))
            return window;
    }
    return nil;
}

/* A tab dragged (once the pointer has moved a few points): let go in the
   bar, it takes the place there; over another window's title bar or strip,
   it joins that window's tabs; elsewhere, it becomes a window of its own,
   its title bar where it was let go. In the screen's coordinates: choosing
   the tab has put its window in the place of this one. */
-(void)dragTab:(NSWindow *)window from:(NSEvent *)down {
    NSPoint start = [[down window] convertPointToScreen:[down locationInWindow]], last = start;
    NSRect  bar = [self convertRect:[self bounds] toView:nil];
    BOOL    dragged = NO;

    while(YES) {
        NSEvent  *event = [NSApp nextEventMatchingMask:NSEventMaskLeftMouseDragged|NSEventMaskLeftMouseUp
            untilDate:[NSDate distantFuture] inMode:NSEventTrackingRunLoopMode dequeue:YES];
        NSWindow *in = [event window];

        last = in != nil ? [in convertPointToScreen:[event locationInWindow]] : [NSEvent mouseLocation];
        if(fabs(last.x - start.x) > 4 || fabs(last.y - start.y) > 4)
            dragged = YES;
        if([event type] == NSEventTypeLeftMouseUp)
            break;
    }
    if(!dragged)
        return;

    NSWindowTabGroup *group = [window tabGroup];
    NSRect            frame = [window frame];
    NSWindow         *target;

    bar.origin.x += NSMinX(frame);
    bar.origin.y += NSMinY(frame);
    if(NSPointInRect(last, NSInsetRect(bar, 0, -8))) {
        NSArray<NSWindow *> *windows = [group windows];

        for(NSUInteger i = 0; i < [windows count]; i++) {
            NSRect tab = [self _tabFrame:i count:[windows count]];
            CGFloat x = last.x - NSMinX(bar);

            if(x < NSMinX(tab) || x >= NSMaxX(tab) || windows[i] == window)
                continue;
            [group _moveWindow:window toIndex:(NSInteger)i];
            [window makeKeyAndOrderFront:nil];
            break;
        }
        return;
    }
    if((target = [self _windowToJoinAt:last for:window]) != nil) {
        [group removeWindow:window];
        [target addTabbedWindow:window ordered:NSWindowAbove];
        [window makeKeyAndOrderFront:nil];
        return;
    }
    if([[group windows] count] < 2)
        return;
    [group removeWindow:window];
    frame = [window frame];
    frame.origin.x = last.x - NSWidth(frame) / 2;
    frame.origin.y = last.y - NSHeight(frame) + 11;
    [window setFrame:frame display:NO];
    [window makeKeyAndOrderFront:nil];
}

@end
