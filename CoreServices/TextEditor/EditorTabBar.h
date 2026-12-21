/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/* The title bar's height, with the tabs in it. */
static const CGFloat EditorTabBarHeight = 39;

/* The window's title bar with its documents' tabs in it, as Terminal has
 * them: one tab for each window of its tab group (the window alone has
 * one too), the one shown open on the formatting bar below it, the others
 * set off from the bar; a tab's cross closes its document; + makes a new
 * document as a tab, and the arrow beside it opens a menu of the tab
 * commands. A tab dragged moves in the bar, joins another window's tabs
 * when let go on its title bar, or becomes a window of its own. AppKit's
 * tab bar is not shown on the window. */
@interface EditorTabBar : NSView
- (instancetype)initWithWindow:(NSWindow *)window;
- (void)reload;
@end

NS_ASSUME_NONNULL_END
