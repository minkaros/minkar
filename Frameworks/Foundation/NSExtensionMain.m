/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSExtensionMain: the entry point of an app extension (.appex), which a
 * host process starts and talks to. Minkar does not run app extensions
 * yet (no host starts them; see QuickLookUI's QLPreviewProvider), so an
 * extension started by hand says so once in the system log and on its
 * standard error, and ends with a failure instead of waiting for a host
 * that never comes.
 */

#import <Foundation/Foundation.h>
#include <minkar/stub.h>
#include <stdio.h>
#include <stdlib.h>

FOUNDATION_EXPORT int NSExtensionMain(int argc, char *argv[]);

int NSExtensionMain(int argc, char *argv[]) {
    (void)argc;
    MINKAR_STUB();
    fprintf(stderr, "%s: app extensions are not run on this system yet\n",
            (argc > 0 && argv != NULL && argv[0] != NULL) ? argv[0] : "extension");
    return EXIT_FAILURE;
}
