/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "BarToolbar.h"

static NSString *const BarHeightItem = @"BarHeight";

/* The item's view: a point wide, as tall as the bar; what is under it is
 * the bar's. */
@interface BarHeightView : NSView
@end

@implementation BarHeightView
- (NSView *)hitTest:(NSPoint)point { return nil; }
- (BOOL)mouseDownCanMoveWindow { return YES; }
@end

@interface BarToolbar : NSToolbar <NSToolbarDelegate>
@property (nonatomic) CGFloat height;
@end

@implementation BarToolbar

- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar
{
    return @[ BarHeightItem ];
}

- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar
{
    return @[ BarHeightItem ];
}

- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar itemForItemIdentifier:(NSToolbarItemIdentifier)identifier
    willBeInsertedIntoToolbar:(BOOL)flag
{
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:identifier];
    NSSize size = NSMakeSize(1, self.height);

    [item setView:[[BarHeightView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)]];
    [item setMinSize:size];
    [item setMaxSize:size];
    return item;
}

@end

void BarToolbarSetHeight(NSWindow *window, CGFloat height)
{
    BarToolbar *toolbar = [[BarToolbar alloc] initWithIdentifier:@"Bar"];
    NSRect frame = [window frame];

    toolbar.height = height;
    [toolbar setDelegate:toolbar];
    [toolbar setAllowsUserCustomization:NO];
    [toolbar setAutosavesConfiguration:NO];
    [toolbar setDisplayMode:NSToolbarDisplayModeIconOnly];
    [window setToolbarStyle:NSWindowToolbarStyleUnified];
    [window setToolbar:toolbar];
    [window setFrame:frame display:NO];
}
