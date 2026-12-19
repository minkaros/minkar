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
    if (address == NULL || dataUsed == NULL)
        return kCMIOHardwareIllegalOperationError;
    if (objectID != kCMIOObjectSystemObject)
        return kCMIOHardwareBadObjectError;
    if (address->mSelector != kCMIOHardwarePropertyDevices)
        return kCMIOHardwareUnknownPropertyError;
    /* No devices: an empty list of CMIOObjectIDs. */
    *dataUsed = 0;
    return kCMIOHardwareNoError;
}
