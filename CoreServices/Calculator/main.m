/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Calculator (Atlas, A9): basic, scientific and programmer modes, the
 * paper tape, the keyboard. Made from the Atlas app template
 * (Developer/Templates/AtlasApp).
 */

#import "CLAppDelegate.h"

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        CLAppDelegate *delegate = [CLAppDelegate new];

        [app setDelegate:delegate];
        [app run];
    }
    return 0;
}
