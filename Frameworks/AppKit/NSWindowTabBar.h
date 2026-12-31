/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * AppKit's own: a window's tab bar (NSWindowTabBar.m) and what it asks of
 * the window's tab group (NSWindowTabGroup.m).
 */

#import <AppKit/NSView.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSWindowTabGroup.h>

/* The strip's height, under the title bar and the toolbar, and the title
   bar's with the tabs in it. */
extern const CGFloat NSWindowTabBarHeight, NSWindowTabTitleBarHeight;

@interface NSWindowTabBarView : NSView
/* In the title bar, after the window's buttons, and not in the strip. */
@property (nonatomic) BOOL inTitleBar;
/* The group, a title or the bar's width changed. */
-(void)reloadTabs;
@end

@interface NSWindow (NSWindowTabBar)
-(NSWindowTabGroup *)_existingTabGroup;
-(BOOL)_showsTabsInTitleBar;
/* Whether it can be a tab: titled, not a panel, not disallowed. */
-(BOOL)_canBeTab;
/* The height from the window's top where a dragged tab joins it. */
-(CGFloat)_tabDropHeight;
/* What + does: a new window from the responder chain (newWindowForTab:),
   as this window's new tab. */
-(void)_newTabFromBar;
@end

@interface NSWindowTabGroup (NSWindowTabBar)
-(void)_moveWindow:(NSWindow *)window toIndex:(NSInteger)index;
@end
