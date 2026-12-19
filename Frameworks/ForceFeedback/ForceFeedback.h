/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Force feedback devices and their effects. Minkar has no force feedback
 * plug-in for any device: no device supports force feedback, none can be
 * opened, and so no effect can be made.
 */

#ifndef _FORCEFEEDBACK_FORCEFEEDBACK_H_
#define _FORCEFEEDBACK_FORCEFEEDBACK_H_

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOTypes.h>
#include <ForceFeedback/ForceFeedbackConstants.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void *FFDeviceObjectReference;
typedef void *FFEffectObjectReference;
typedef UInt32 FFEffectParameterFlag;
typedef UInt32 FFEffectStartFlag;

/* Declared without their members: nothing here reads or writes one. */
typedef struct FFEFFECT FFEFFECT;
typedef struct FFCAPABILITIES FFCAPABILITIES;

HRESULT FFIsForceFeedback(io_service_t hidDevice);
HRESULT FFCreateDevice(io_service_t hidDevice, FFDeviceObjectReference *pDeviceReference);
HRESULT FFReleaseDevice(FFDeviceObjectReference deviceReference);
HRESULT FFDeviceCreateEffect(FFDeviceObjectReference deviceReference, CFUUIDRef uuidRef, FFEFFECT *pEffectDefinition,
                             FFEffectObjectReference *pEffectReference);
HRESULT FFDeviceReleaseEffect(FFDeviceObjectReference deviceReference, FFEffectObjectReference effectReference);
HRESULT FFDeviceGetForceFeedbackCapabilities(FFDeviceObjectReference deviceReference, FFCAPABILITIES *pFFCapabilities);
HRESULT FFEffectSetParameters(FFEffectObjectReference effectReference, FFEFFECT *pEffectDefinition,
                              FFEffectParameterFlag flags);
HRESULT FFEffectStart(FFEffectObjectReference effectReference, UInt32 iterations, FFEffectStartFlag flags);
HRESULT FFEffectStop(FFEffectObjectReference effectReference);

#ifdef __cplusplus
}
#endif

#endif
