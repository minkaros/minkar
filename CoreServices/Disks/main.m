/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Disks (Atlas, A7): disks, partitions and volumes; mount, unmount and
 * eject; erase (HFS+, FAT, exFAT); First Aid; blank disk images made and
 * images opened, through diskutil and hdiutil, as the reference's disk
 * utility. Made from the Atlas app template (Developer/Templates/AtlasApp).
 */

#import "DKAppDelegate.h"

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        DKAppDelegate *delegate = [DKAppDelegate new];

        [app setDelegate:delegate];
        [app run];
    }
    return 0;
}
