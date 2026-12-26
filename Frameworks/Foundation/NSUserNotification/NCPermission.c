/* SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Whether this app may show notifications, asked of permissionsd (ADR 0010;
 * CoreServices/permissionsd/Permissions.h). In C: XPC's objects are libxpc's,
 * not Objective-C objects ARC could manage. Not exported.
 */
#include "Permissions.h"

#define HIDDEN __attribute__((visibility("hidden")))

HIDDEN int _NCPermissionStatus(int64_t *options);
HIDDEN int _NCPermissionRequest(int64_t options);

/* The state (Permissions.h's PERMISSION_*), and the options granted. */
HIDDEN int _NCPermissionStatus(int64_t *options)
{
    return permission_status_options(PERMISSION_NOTIFICATIONS, options);
}

/* The user asked when nothing is decided; waits for the answer. */
HIDDEN int _NCPermissionRequest(int64_t options)
{
    return permission_request(PERMISSION_NOTIFICATIONS, options);
}
