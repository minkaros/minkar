/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Image Viewer (Atlas, A6a): PNG, JPEG, TIFF, GIF, BMP and WebP through
 * ImageIO; zoom, turns and flips, the folder's images one after another,
 * a slideshow, the inspector, export. Made from the Atlas app template
 * (Developer/Templates/AtlasApp).
 */

#import "IVAppDelegate.h"

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        IVAppDelegate *delegate = [IVAppDelegate new];

        [app setDelegate:delegate];
        [app run];
    }
    return 0;
}
