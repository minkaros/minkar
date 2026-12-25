/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Foundation/Foundation.h>

@class NSImage;

NS_ASSUME_NONNULL_BEGIN

/* The Dock's tile service (DockTileMessage.h): what each well-formed
   message says, on the main thread, with the sender's process as the
   kernel gives it. badge is nil when the message carries none (the app's
   tile), "" to clear it; png is nil when it carries no picture. Nothing
   in them is checked further here: the handler checks the window's owner
   and decodes the picture. */
typedef void (^DockTileHandler)(pid_t pid, uint32_t window, NSString *_Nullable badge, NSData *_Nullable png);

/* Registers the service and serves it on a thread of its own; NO when the
   name could not be registered. */
BOOL DockTileServerStart(DockTileHandler handler);

/* The picture of a message as an image, when it is a PNG within the
   limits; nil otherwise. */
NSImage *_Nullable DockTileImageFromPNG(NSData *png);

/* A badge as shown: no control characters, at most 16 characters; nil
   when nothing is left. */
NSString *_Nullable DockTileCleanBadge(NSString *_Nullable badge);

NS_ASSUME_NONNULL_END
