// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// A toolbar item that shows a menu (API 19). Written in a clean room
// (group cr/iina-utm-libs, 19 Dec 2026) from the public documentation of
// NSMenuToolbarItem (menu, showsIndicator); IINA imports the class.

#import <AppKit/NSToolbarItem.h>

@class NSMenu;

NS_ASSUME_NONNULL_BEGIN

@interface NSMenuToolbarItem : NSToolbarItem

/* The menu the item shows: an empty one until one is given. */
@property (strong) NSMenu *menu;
/* Whether the item shows that it has a menu (YES by default). */
@property BOOL showsIndicator;

@end

NS_ASSUME_NONNULL_END
