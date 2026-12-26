/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

/*
 * What an app's tile in the Dock shows, from the app (AppKit's NSDockTile):
 * a plain Mach message to the Dock's service, sent without waiting. For a
 * window's tile (-[NSWindow dockTile]), shown while the window is
 * minimized, the server's window and its badge and picture; for the app's
 * tile (window 0), its picture (its badge goes through notificationd).
 *
 * The Dock trusts none of it: the sender is who the kernel says (the
 * message's audit trailer), a window is taken only from the process the
 * window server says owns it, the badge is plain text of a bounded length,
 * the picture a PNG of bounded size, decoded as an image and nothing more.
 * Nothing in a message names anything for the Dock to open or run.
 */

#ifndef DOCK_TILE_MESSAGE_H
#define DOCK_TILE_MESSAGE_H

#include <mach/mach.h>
#include <stdint.h>

#define kDockTileServiceName	"org.minkar.dock.tile"
#define kDockTileMessageID	0x444b544c	/* 'DKTL' */

/* The limits (Minkar's own): a badge of up to 63 bytes of UTF-8 (the Dock
 * shows its first 16 characters), a PNG of up to 1 MiB and 512 pixels a
 * side. */
#define kDockTileMaxBadgeBytes	64
#define kDockTileMaxImageBytes	(1024 * 1024)
#define kDockTileMaxImageSide	512

enum {
	kDockTileHasBadge	= 1 << 0,	/* badge holds the badge ("" clears it) */
	kDockTileHasImage	= 1 << 1,	/* image holds the picture (none: back to the window's) */
};

typedef struct DockTileMessage {
	mach_msg_header_t		header;		/* complex: one descriptor */
	mach_msg_body_t			body;
	mach_msg_ool_descriptor_t	image;		/* the PNG; size 0 for none */
	uint32_t			window;		/* the server window, 0: the app's tile */
	uint32_t			flags;		/* kDockTileHas* */
	char				badge[kDockTileMaxBadgeBytes];	/* NUL-terminated */
} DockTileMessage;

#endif
