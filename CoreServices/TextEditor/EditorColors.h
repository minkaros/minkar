/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What Text Editor's bars and its text ask about the appearance. The
 * colours themselves are AppKit's, by name; a mix of them is made when it
 * is drawn, so it follows a change of appearance.
 */

#ifndef EDITORCOLORS_H
#define EDITORCOLORS_H

#import <Cocoa/Cocoa.h>

static inline BOOL EditorDark(void)
{
    return [[[NSApp effectiveAppearance] name] isEqualToString:NSAppearanceNameDarkAqua];
}

#endif
