/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Screenshot (Atlas, A5): the reference's Shift-Command-5 bar. The whole
 * screen, a window or a region, to the Desktop, Documents or the
 * clipboard, now or after a few seconds, through screencapture. Made from
 * the Atlas app template (Developer/Templates/AtlasApp).
 */

#import "SSAppDelegate.h"

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        SSAppDelegate *delegate = [SSAppDelegate new];

        [app setDelegate:delegate];
        [app run];
    }
    return 0;
}
