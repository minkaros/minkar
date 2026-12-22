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

/*
 * MINKAR-INTERFACE-UNSOURCED-WAITING: the values of the objects, the selectors and
 * the result codes; no allowed input gives them, so none is defined.
 * Minkar has no CoreMediaIO devices: every property of every object reads
 * as empty (no bytes, no error), so the system object's device list is
 * empty. A NULL address or dataUsed is paramErr.
 * Searched for in group cr/unsourced-11 (21 Dec 2026) without a source; not
 * searched again (Docs/Licensing.md).
 */

OSStatus CMIOObjectGetPropertyData(CMIOObjectID objectID, const CMIOObjectPropertyAddress *address,
                                   UInt32 qualifierDataSize, const void *qualifierData, UInt32 dataSize,
                                   UInt32 *dataUsed, void *data);

#ifdef __cplusplus
}
#endif

#endif
