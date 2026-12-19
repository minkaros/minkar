// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// See NSMenuToolbarItem.h. Manual reference counting, as NSToolbarItem,
// whose copy is NSCopyObject's. A click shows the menu below
// the item, unless the item was given an action of its own, which it
// sends instead; in the toolbar's overflow menu and in text-only mode the
// item is a menu item whose submenu is a copy of the menu.

#import <AppKit/NSMenuToolbarItem.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSView.h>

@interface NSToolbarItem (NSMenuToolbarItemPrivate)
- (NSView *)_enclosingView;
@end

@implementation NSMenuToolbarItem {
    NSMenu *_menu;
    BOOL _showsIndicator;
    BOOL _hasOwnAction;
}

- (instancetype)initWithItemIdentifier:(NSString *)identifier {
    if ((self = [super initWithItemIdentifier:identifier]) != nil) {
        _menu = [[NSMenu alloc] initWithTitle:@""];
        _showsIndicator = YES;
    }
    return self;
}

- (void)dealloc {
    [_menu release];
    [super dealloc];
}

/* NSCopyObject copied the ivars as they are: the copy holds the menu too. */
- (id)copyWithZone:(NSZone *)zone {
    NSMenuToolbarItem *copy = [super copyWithZone:zone];
    [copy->_menu retain];
    return copy;
}

- (NSMenu *)menu {
    return _menu;
}

- (void)setMenu:(NSMenu *)menu {
    menu = (menu != nil) ? [menu retain] : [[NSMenu alloc] initWithTitle:@""];
    [_menu release];
    _menu = menu;
}

- (BOOL)showsIndicator {
    return _showsIndicator;
}

- (void)setShowsIndicator:(BOOL)showsIndicator {
    _showsIndicator = showsIndicator;
    [[self _enclosingView] setNeedsDisplay:YES];
}

- (void)setAction:(SEL)action {
    _hasOwnAction = (action != NULL);
    [super setAction:action];
}

- (SEL)action {
    return _hasOwnAction ? [super action] : @selector(_minkarShowMenu:);
}

- (id)target {
    return _hasOwnAction ? [super target] : self;
}

- (void)_minkarShowMenu:(id)sender {
    NSView *view = [self _enclosingView];
    if (view == nil || _menu.numberOfItems == 0)
        return;
    NSRect bounds = view.bounds;
    NSPoint below = NSMakePoint(NSMinX(bounds), view.isFlipped ? NSMaxY(bounds) : NSMinY(bounds));
    [_menu popUpMenuPositioningItem:nil atLocation:below inView:view];
}

- (NSMenuItem *)menuFormRepresentation {
    NSMenuItem *item = [super menuFormRepresentation];
    if (item != nil)
        return item;
    item = [[[NSMenuItem alloc] initWithTitle:self.label ?: @"" action:NULL keyEquivalent:@""] autorelease];
    NSMenu *submenu = [_menu copy];
    item.submenu = submenu;
    [submenu release];
    return item;
}

@end
