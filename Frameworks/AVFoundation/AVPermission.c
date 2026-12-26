/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Whether this app may record from the microphone, asked of permissionsd
 * (ADR 0010; CoreServices/permissionsd/Permissions.h). In C: XPC's objects
 * are libxpc's, not Objective-C objects ARC could manage. Not exported.
 */
#include "Permissions.h"

#define HIDDEN __attribute__((visibility("hidden")))

HIDDEN int _AVMicrophoneStatus(void);
HIDDEN int _AVMicrophoneRequest(void);

HIDDEN int _AVMicrophoneStatus(void)
{
    return permission_status(PERMISSION_MICROPHONE);
}

/* The user asked when nothing is decided; waits for the answer. */
HIDDEN int _AVMicrophoneRequest(void)
{
    return permission_request(PERMISSION_MICROPHONE, 0);
}
