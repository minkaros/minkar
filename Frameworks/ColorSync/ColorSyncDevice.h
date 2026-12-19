/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * ColorSync's devices: a display's UUID, which names the display across
 * restarts, where its display ID may change.
 */

#ifndef _COLORSYNC_COLORSYNCDEVICE_H_
#define _COLORSYNC_COLORSYNCDEVICE_H_

#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CGDirectDisplay.h>

#ifdef __cplusplus
extern "C" {
#endif

CF_IMPLICIT_BRIDGING_ENABLED

/* The display's UUID, or NULL if there is no such display online. */
CFUUIDRef _Nullable CGDisplayCreateUUIDFromDisplayID(uint32_t displayID);
/* The online display with that UUID, or kCGNullDirectDisplay. */
CGDirectDisplayID CGDisplayGetDisplayIDFromUUID(CFUUIDRef _Nullable uuid);

CF_IMPLICIT_BRIDGING_DISABLED

#ifdef __cplusplus
}
#endif

#endif /* !_COLORSYNC_COLORSYNCDEVICE_H_ */
