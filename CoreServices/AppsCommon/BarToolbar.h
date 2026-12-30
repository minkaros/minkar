/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A window's title bar as tall as the bar an app draws in it: a toolbar
 * in the title bar's row (NSWindowToolbarStyleUnified) that holds nothing
 * but its height. The app draws and lays out its bar at the top of a
 * full-size content view, under it; AppKit centers the window's buttons in
 * the row, moves the window by it and hangs the sheets below it.
 */

#import <Cocoa/Cocoa.h>

/* Gives the window, whose content view is full-size, a title bar of this
 * height. The window keeps its frame. */
void BarToolbarSetHeight(NSWindow *window, CGFloat height);
