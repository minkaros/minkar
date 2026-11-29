/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * System Information (Atlas, A8): system_profiler's report, browsable by
 * data type, as the reference's. Made from the Atlas app template
 * (Developer/Templates/AtlasApp).
 */

#import "SIAppDelegate.h"

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        SIAppDelegate *delegate = [SIAppDelegate new];

        [app setDelegate:delegate];
        [app run];
    }
    return 0;
}
