/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Archive Manager (Atlas, A10): zip, tar, gzip, bzip2 and xz archives
 * opened from Files expanded beside themselves, and archives made of a
 * selection, as the reference's archive utility. Made from the Atlas app
 * template (Developer/Templates/AtlasApp).
 */

#import "AMAppDelegate.h"

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        AMAppDelegate *delegate = [AMAppDelegate new];

        [app setDelegate:delegate];
        [app run];
    }
    return 0;
}
