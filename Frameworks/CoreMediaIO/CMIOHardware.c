/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See CMIOHardware.h.
 */

#include <CoreMediaIO/CMIOHardware.h>

OSStatus CMIOObjectGetPropertyData(CMIOObjectID objectID, const CMIOObjectPropertyAddress *address,
                                   UInt32 qualifierDataSize, const void *qualifierData, UInt32 dataSize,
                                   UInt32 *dataUsed, void *data) {
    (void)objectID; (void)qualifierDataSize; (void)qualifierData; (void)dataSize; (void)data;
    if (address == NULL || dataUsed == NULL)
        return -50;     /* paramErr (MacErrors.h, in CoreServices) */
    *dataUsed = 0;
    return noErr;
}
