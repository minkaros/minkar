/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Document Viewer (Atlas, A6b): PDF documents through PDFKit; the pages'
 * thumbnails, zoom and display modes, find, selection and copy, export
 * and print. Made from the Atlas app template (Developer/Templates/AtlasApp).
 */

#import "DVAppDelegate.h"

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        DVAppDelegate *delegate = [DVAppDelegate new];

        [app setDelegate:delegate];
        [app run];
    }
    return 0;
}
