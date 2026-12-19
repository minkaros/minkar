/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CoreMediaIO's objects and their properties. Minkar has no CoreMediaIO
 * devices: the system object is the only object, and it lists none.
 */

#ifndef _COREMEDIAIO_CMIOHARDWARE_H_
#define _COREMEDIAIO_CMIOHARDWARE_H_

#include <CoreFoundation/CoreFoundation.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef UInt32 CMIOObjectID;
typedef UInt32 CMIOObjectPropertySelector;
typedef UInt32 CMIOObjectPropertyScope;
typedef UInt32 CMIOObjectPropertyElement;

typedef struct CMIOObjectPropertyAddress {
    CMIOObjectPropertySelector mSelector;
    CMIOObjectPropertyScope mScope;
    CMIOObjectPropertyElement mElement;
} CMIOObjectPropertyAddress;

/* MINKAR-INTERFACE-UNSOURCED: these values have no source of
   CoreMediaIO's own; they are those of the tree's same-named CoreAudio
   values (AudioHardware.h). */
enum {
    kCMIOObjectSystemObject = 1,
    kCMIOHardwarePropertyDevices = 'dev#',
    kCMIOHardwareNoError = 0,
    kCMIOHardwareUnknownPropertyError = 'who?',
    kCMIOHardwareIllegalOperationError = 'nope',
    kCMIOHardwareBadObjectError = '!obj',
};

OSStatus CMIOObjectGetPropertyData(CMIOObjectID objectID, const CMIOObjectPropertyAddress *address,
                                   UInt32 qualifierDataSize, const void *qualifierData, UInt32 dataSize,
                                   UInt32 *dataUsed, void *data);

#ifdef __cplusplus
}
#endif

#endif
