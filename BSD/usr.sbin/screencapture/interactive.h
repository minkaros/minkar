/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * screencapture's interactive selection (interactive.m).
 */

#include <CoreGraphics/CoreGraphics.h>

enum {
	SCSelectRegion = 0,	/* -i: a region; Space turns to windows */
	SCSelectRegionOnly,	/* -s */
	SCSelectWindowOnly,	/* -w */
	SCSelectWindowFirst,	/* -W: a window; Space turns to a region */
};

/* 0 and the region (CG coordinates) or the window chosen; -1 when the
 * user gave up (Escape). */
int SCSelectInteractively(int mode, CGRect *rect, CGWindowID *window);
