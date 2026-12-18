/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Built into the AppKit overlay only (shims/module.modulemap): AppKit's
 * NSApplicationMain, under a name the overlay's own NSApplicationMain(_:_:)
 * does not hide.
 */

#ifndef _MINKAR_APPKIT_H_
#define _MINKAR_APPKIT_H_

#import <AppKit/NSApplication.h>

static inline int
_minkar_NSApplicationMain(int argc, const char *argv[])
{
	return NSApplicationMain(argc, argv);
}

#endif /* _MINKAR_APPKIT_H_ */
