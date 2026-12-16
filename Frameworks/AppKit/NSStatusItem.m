/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

#import <AppKit/NSStatusItem.h>
#import <AppKit/NSStatusBar.h>
#import <AppKit/NSStatusBarButton.h>
#import <AppKit/NSButtonCell.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSRunningApplication.h>
#import <AppKit/NSWorkspace.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSPanel.h>
#import <AppKit/NSBezierPath.h>
#import <AppKit/NSWindow-Private.h>
#import <AppKit/NSGraphicsStyle.h>
#import <AppKit/NSParagraphStyle.h>
#import <AppKit/NSAttributedString.h>
#import "NSMenu.subproj/NSMenuView.h"
#include <SkyLight/SkyLight.h>
#include <math.h>

extern int _CGUsesSkyLight(void);

/* Space around a variable-length item's title or image. */
static const CGFloat kItemPadding = 8;

@interface NSStatusBar (NSStatusItemPlaces)
- (NSArray *)_statusItems;
@end

@interface NSStatusItem ()
- (NSInteger)_actionMask;
- (void)_commandDrag:(NSEvent *)event;
- (void)_applySaved;
- (void)_updateLength;
- (void)_showMenu:(NSMenu *)menu;
@end

@interface NSCell (NSStatusBarButtonMask)
- (NSInteger)_sendActionMask;
@end

/* The window holding a status item: the window server places it. */
@interface NSStatusBarWindow : NSPanel
@end

void _NSDrawMenuSelection(NSRect rect, CGFloat insetX, CGFloat insetY);

@implementation NSStatusBarWindow

- (BOOL)canBecomeKeyWindow {
    return NO;
}

- (BOOL)canBecomeMainWindow {
    return NO;
}

/* Placed in the menu bar by the window server, not kept below it. */
- (NSRect)constrainFrameRect:(NSRect)rect toScreen:(NSScreen *)screen {
    return rect;
}

@end

extern NSColor *_NSTemplateTintColor;

@implementation NSStatusBarButton {
    NSStatusItem *_statusItem;	/* not retained: the item owns the button */
    BOOL _plainTitle;		/* set by setTitle:, in the bar's text color */
    BOOL _held;			/* highlighted while its panel is open */
}

@synthesize appearsDisabled = _appearsDisabled;

- (void)_setStatusItem:(NSStatusItem *)item {
    _statusItem = item;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}

/* With a menu, a press opens it below the item; otherwise the button
   tracks and sends its action. */
- (void)mouseDown:(NSEvent *)event {
    /* Command-drag moves the item along the menu bar (MB1). */
    if([event modifierFlags] & NSCommandKeyMask) {
        [_statusItem _commandDrag:event];
        return;
    }
    if([_statusItem menu] != nil)
        [_statusItem _showMenu:[_statusItem menu]];
    else if([_statusItem _actionMask] & NSLeftMouseDownMask)
        [self sendAction:[self action] to:[self target]];
    else
        [super mouseDown:event];
}

/* A secondary click opens the item's menu; without one, the button sends
   its action when sendActionOn: asked for the right button (on its press,
   or on its release, the event the action then sees as current). */
- (void)rightMouseDown:(NSEvent *)event {
    NSInteger mask = [[self cell] _sendActionMask];

    if([_statusItem menu] != nil)
        [_statusItem _showMenu:[_statusItem menu]];
    else if(mask & NSRightMouseDownMask)
        [self sendAction:[self action] to:[self target]];
    else if(mask & NSRightMouseUpMask) {
        NSEvent *up = [NSApp nextEventMatchingMask:NSRightMouseUpMask untilDate:[NSDate distantFuture]
            inMode:NSEventTrackingRunLoopMode dequeue:YES];
        if(NSPointInRect([self convertPoint:[up locationInWindow] fromView:nil], [self bounds]))
            [self sendAction:[self action] to:[self target]];
    } else
        [super rightMouseDown:event];
}

/* Highlighted (pressed, or its menu open): the selection behind it. */
- (void)drawRect:(NSRect)rect {
    BOOL highlighted = [[self cell] isHighlighted] || _held;
    NSColor *ink = highlighted ? [NSColor selectedMenuItemTextColor] : _NSMenuBarTextColor();

    if(highlighted) {
        _NSDrawMenuSelection([self bounds], 0, 2);
    }
    /* A plain title in the bar's text color as it is now (the appearance
       may have changed since it was set), white while highlighted. */
    if(_plainTitle && [[self attributedTitle] length] > 0) {
        NSColor *now = [[self attributedTitle] attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
        NSColor *was = [now colorUsingColorSpaceName:NSCalibratedWhiteColorSpace];
        NSColor *want = [ink colorUsingColorSpaceName:NSCalibratedWhiteColorSpace];
        if(was == nil || want == nil || fabs([was whiteComponent] - [want whiteComponent]) > 0.01) {
            NSMutableAttributedString *again = [[[self attributedTitle] mutableCopy] autorelease];
            [again addAttribute:NSForegroundColorAttributeName value:ink range:NSMakeRange(0, [again length])];
            [super setAttributedTitle:again];
            [super setAttributedAlternateTitle:again];
        }
    }
    _NSTemplateTintColor = ink;
    [super drawRect:rect];
    _NSTemplateTintColor = nil;
}

/* A plain title in the menu bar's text color (the bar is dark). */
- (void)setTitle:(NSString *)title {
    NSMutableParagraphStyle *style = [[[NSParagraphStyle defaultParagraphStyle] mutableCopy] autorelease];
    NSMutableDictionary *attributes = [NSMutableDictionary dictionary];

    [style setAlignment:NSCenterTextAlignment];
    if([self font] != nil)
        [attributes setObject:[self font] forKey:NSFontAttributeName];
    [attributes setObject:style forKey:NSParagraphStyleAttributeName];
    [attributes setObject:_NSMenuBarTextColor() forKey:NSForegroundColorAttributeName];
    [super setAttributedTitle:[[[NSAttributedString alloc] initWithString:title ? title : @""
        attributes:attributes] autorelease]];
    /* Highlighted, the button shows its alternate contents: the same. */
    [super setAttributedAlternateTitle:[self attributedTitle]];
    _plainTitle = YES;
    [self _placeImage];
    [_statusItem _updateLength];
}

- (void)setAttributedTitle:(NSAttributedString *)title {
    [super setAttributedTitle:title];
    [super setAttributedAlternateTitle:title];
    _plainTitle = NO;
    [self _placeImage];
    [_statusItem _updateLength];
}

- (void)setImage:(NSImage *)image {
    [super setImage:image];
    [super setAlternateImage:image];
    [self _placeImage];
    [_statusItem _updateLength];
}

/* An image alone is centered in the item (and in its highlight), as on
   the reference; beside a title, at its left. */
- (void)_placeImage {
    [self setImagePosition:[[self title] length] > 0 ? NSImageLeft : NSImageOnly];
}

/* Highlighted while something it opened is open (a panel of its own, as
   the volume's): drawn at once, as a menu's title is. */
- (void)highlight:(BOOL)flag {
    _held = flag;
    [self setNeedsDisplay:YES];
    [self display];
}

@end

@implementation NSStatusItem {
    NSStatusBar *_statusBar;
    CGFloat _length;
    NSMenu *_menu;
    NSStatusBarButton *_button;
    NSStatusBarWindow *_window;
    NSView *_view;
    NSString *_autosaveName;
    NSStatusItemBehavior _behavior;
    BOOL _visible;
    BOOL _highlightMode;
    SEL _doubleAction;
    NSInteger _actionMask;
}

@synthesize statusBar = _statusBar, behavior = _behavior;

- (NSStatusItemAutosaveName)autosaveName {
    return _autosaveName;
}
@synthesize highlightMode = _highlightMode, doubleAction = _doubleAction;

- (instancetype)_initWithStatusBar:(NSStatusBar *)bar length:(CGFloat)length {
    if((self = [super init]) == nil)
        return nil;
    _statusBar = bar;
    _length = length;
    _visible = YES;
    _actionMask = NSLeftMouseUpMask;

    CGFloat thickness = [bar thickness];
    _window = [[NSStatusBarWindow alloc] initWithContentRect:NSMakeRect(0, 0, thickness, thickness)
        styleMask:NSBorderlessWindowMask backing:NSBackingStoreBuffered defer:NO];
    [_window setLevel:NSStatusWindowLevel];
    [_window setOpaque:NO];
    [_window setBackgroundColor:[NSColor clearColor]];
    [_window setHasShadow:NO];
    [_window setHidesOnDeactivate:NO];
    [_window setExcludedFromWindowsMenu:YES];
    [_window setReleasedWhenClosed:NO];

    _button = [[NSStatusBarButton alloc] initWithFrame:NSMakeRect(0, 0, thickness, thickness)];
    [_button _setStatusItem:self];
    [_button setBordered:NO];
    [_button setButtonType:NSMomentaryChangeButton];
    [_button setFont:[NSFont menuBarFontOfSize:0]];
    [_button setImagePosition:NSImageLeft];
    // A status item's button starts with no title, as on the reference
    // platform (a button cell's default, "Button", showed beside the icon
    // of an app that sets only an image).
    [_button setTitle:@""];
    [_button setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [_window setContentView:_button];
    [self _updateLength];
    [_window orderFront:nil];
    /* The window server lays it out in the menu bar from now on. */
    if(_CGUsesSkyLight())
        SLSSetWindowStatusItem([_window _skyLightWindowID], 1);
    /* Named Item-0, Item-1... in the app until it names it, as on the
       reference platform: its place and visibility are kept under it. */
    static NSInteger made;
    _autosaveName = [[NSString alloc] initWithFormat:@"Item-%ld", (long)made++];
    [self _applySaved];
    return self;
}

/* The app's defaults keep an item's place and visibility by autosave name,
   under the reference platform's keys. */
static NSString *positionKey(NSString *name) {
    return [@"NSStatusItem Preferred Position " stringByAppendingString:name];
}

static NSString *visibleKey(NSString *name) {
    return [@"NSStatusItem Visible " stringByAppendingString:name];
}

- (void)_applySaved {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id position = [defaults objectForKey:positionKey(_autosaveName)];
    id visible = [defaults objectForKey:visibleKey(_autosaveName)];

    if(position != nil && _CGUsesSkyLight())
        SLSSetStatusItemPosition([_window _skyLightWindowID], [position doubleValue]);
    if(visible != nil && [visible boolValue] != _visible) {
        _visible = [visible boolValue];
        if(_visible)
            [_window orderFront:nil];
        else
            [_window orderOut:nil];
    }
}

- (void)setAutosaveName:(NSStatusItemAutosaveName)name {
    if(name == nil || [name isEqualToString:_autosaveName])
        return;
    [_autosaveName release];
    _autosaveName = [name copy];
    [self _applySaved];
}

/* Command-drag: the item follows the pointer along the menu bar, the
   others making room; its new place is kept. Dragged off the bar, an item
   whose behavior allows it is removed (hidden, or its app quits). */
- (void)_commandDrag:(NSEvent *)event {
    SLSWindowID window = [_window _skyLightWindowID];
    CGFloat height = CGDisplayBounds(CGMainDisplayID()).size.height;
    NSPoint start = [NSEvent mouseLocation];
    CGFloat grab = start.x - NSMinX([_window frame]);
    double position = 0;
    BOOL moved = NO;

    for(;;) {
        NSEvent *next = [NSApp nextEventMatchingMask:NSEventMaskLeftMouseDragged | NSEventMaskLeftMouseUp
            untilDate:[NSDate distantFuture] inMode:NSEventTrackingRunLoopMode dequeue:YES];
        NSPoint p = [NSEvent mouseLocation];

        if([next type] == NSEventTypeLeftMouseUp) {
            BOOL off = (height - p.y) > [_statusBar thickness] + 30;
            if(off && (_behavior & NSStatusItemBehaviorRemovalAllowed)) {
                [self setVisible:NO];
                if(_behavior & NSStatusItemBehaviorTerminationOnRemoval)
                    [NSApp terminate:nil];
            } else if(moved && position > 0) {
                /* Every item of the app keeps its place, so that they all
                   come back in this order. */
                NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
                for(NSStatusItem *item in [_statusBar _statusItems]) {
                    double p = 0;
                    if(item->_autosaveName != nil &&
                       SLSGetStatusItemPosition([item->_window _skyLightWindowID], &p) == kSLSErrorSuccess && p > 0)
                        [defaults setDouble:p forKey:positionKey(item->_autosaveName)];
                }
                [defaults synchronize];
            }
            return;
        }
        if(fabs(p.x - start.x) < 3 && !moved)
            continue;
        moved = YES;
        if(_CGUsesSkyLight())
            SLSMoveStatusItem(window, p.x - grab, &position);
    }
}

- (void)_remove {
    if(_CGUsesSkyLight())
        SLSSetWindowStatusItem([_window _skyLightWindowID], 0);
    [_window orderOut:nil];
}

- (void)dealloc {
    [_window close];
    /* Its server window goes with it (a window kept when closed keeps
       its own until freed, and the app's list may hold it a while). */
    [_window _releaseServerWindow];
    [_window release];
    [_button _setStatusItem:nil];
    [_button release];
    [_view release];
    [_menu release];
    [_autosaveName release];
    [super dealloc];
}

/* The window's width: the length, the bar's thickness for a square item,
   or what the button needs for a variable one. */
- (void)_updateLength {
    CGFloat thickness = [_statusBar thickness], width = _length;

    if(_length == NSSquareStatusItemLength)
        width = thickness;
    else if(_length == NSVariableStatusItemLength) {
        if(_view != nil)
            width = [_view frame].size.width;
        else
            width = ceil([[_button cell] cellSize].width) + kItemPadding;
        width = MAX(width, thickness);
    }
    NSRect frame = [_window frame];
    if(frame.size.width != width || frame.size.height != thickness) {
        frame.size = NSMakeSize(width, thickness);
        [_window setFrame:frame display:YES];
    }
}

- (CGFloat)length {
    return _length;
}

- (void)setLength:(CGFloat)length {
    _length = length;
    [self _updateLength];
}

- (NSStatusBarButton *)button {
    return _view != nil ? nil : _button;
}

- (NSMenu *)menu {
    return _menu;
}

- (void)setMenu:(NSMenu *)menu {
    [menu retain];
    [_menu release];
    _menu = menu;
}

- (BOOL)isVisible {
    return _visible;
}

/* Hidden while the front app's presentation options hide the menu bar
   (NSStatusBar hears of them); visible as it was after. */
- (void)_setHiddenByPresentation:(BOOL)hidden {
    if(hidden || !_visible)
        [_window orderOut:nil];
    else
        [_window orderFront:nil];
}

- (void)setVisible:(BOOL)visible {
    _visible = visible;
    if(_autosaveName != nil)
    {
        [[NSUserDefaults standardUserDefaults] setBool:visible forKey:visibleKey(_autosaveName)];
        [[NSUserDefaults standardUserDefaults] synchronize];
    }
    if(visible)
        [_window orderFront:nil];
    else
        [_window orderOut:nil];
}

/* The menu below the item, the button highlighted while it is open. */
- (void)_showMenu:(NSMenu *)menu {
    NSRect frame = [_window frame];
    NSRunningApplication *previous = nil;

    /* A status item of an app not in front (SystemUIServer's extras): the
       app is activated while its menu is open, so a click anywhere else
       (another app activated) closes it; then the app that was in front
       is again. */
    if(![NSApp isActive]) {
        previous = [[NSWorkspace sharedWorkspace] frontmostApplication];
        [NSApp activateIgnoringOtherApps:YES];
    }
    [[_button cell] setHighlighted:YES];
    [_button display];
    [menu _popUpAtScreenPoint:NSMakePoint(NSMinX(frame), NSMinY(frame)) positioning:nil
        event:[NSApp currentEvent] startedOpen:NO minimumWidth:0 flips:NO perform:YES];
    [[_button cell] setHighlighted:NO];
    [_button display];
    if(previous != nil && [NSApp isActive] && ![previous isEqual:[NSRunningApplication currentApplication]])
        [previous activateWithOptions:0];
}

- (void)popUpStatusItemMenu:(NSMenu *)menu {
    [self _showMenu:menu];
}

/* Only a press or a release (the default) as the button's moment. */
- (NSInteger)sendActionOn:(NSInteger)mask {
    NSInteger previous = _actionMask;

    _actionMask = mask;
    return previous;
}

- (NSInteger)_actionMask {
    return _actionMask;
}

- (void)drawStatusBarBackgroundInRect:(NSRect)rect withHighlight:(BOOL)highlight {
    if(highlight)
        _NSDrawMenuSelection(rect, 0, 2);
}

/* The earlier API: the button's properties. */
- (SEL)action { return [_button action]; }
- (void)setAction:(SEL)action { [_button setAction:action]; }
- (id)target { return [_button target]; }
- (void)setTarget:(id)target { [_button setTarget:target]; }
- (NSString *)title { return [_button title]; }
- (void)setTitle:(NSString *)title { [_button setTitle:title]; }
- (NSAttributedString *)attributedTitle { return [_button attributedTitle]; }
- (void)setAttributedTitle:(NSAttributedString *)title { [_button setAttributedTitle:title]; }
- (NSImage *)image { return [_button image]; }
- (void)setImage:(NSImage *)image { [_button setImage:image]; }
- (NSImage *)alternateImage { return [_button alternateImage]; }
- (void)setAlternateImage:(NSImage *)image { [_button setAlternateImage:image]; }
- (BOOL)isEnabled { return [_button isEnabled]; }
- (void)setEnabled:(BOOL)enabled { [_button setEnabled:enabled]; }
- (NSString *)toolTip { return [_button toolTip]; }
- (void)setToolTip:(NSString *)toolTip { [_button setToolTip:toolTip]; }

- (NSView *)view {
    return _view;
}

/* A view of its own instead of the button. */
- (void)setView:(NSView *)view {
    [view retain];
    [_view release];
    _view = view;
    [_window setContentView:view != nil ? view : _button];
    [self _updateLength];
}

@end
