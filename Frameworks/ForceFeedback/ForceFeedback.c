/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See ForceFeedback.h. With no force feedback plug-in, no device object
 * is ever made, so every device or effect reference given is invalid.
 */

#include <ForceFeedback/ForceFeedback.h>

HRESULT FFIsForceFeedback(io_service_t hidDevice) {
    if (hidDevice == IO_OBJECT_NULL)
        return FFERR_INVALIDPARAM;
    return FFERR_NOINTERFACE;
}

HRESULT FFCreateDevice(io_service_t hidDevice, FFDeviceObjectReference *pDeviceReference) {
    if (pDeviceReference == NULL)
        return FFERR_INVALIDPARAM;
    *pDeviceReference = NULL;
    if (hidDevice == IO_OBJECT_NULL)
        return FFERR_INVALIDPARAM;
    return FFERR_NOINTERFACE;
}

HRESULT FFReleaseDevice(FFDeviceObjectReference deviceReference) {
    return FFERR_INVALIDPARAM;
}

HRESULT FFDeviceCreateEffect(FFDeviceObjectReference deviceReference, CFUUIDRef uuidRef, FFEFFECT *pEffectDefinition,
                             FFEffectObjectReference *pEffectReference) {
    if (pEffectReference != NULL)
        *pEffectReference = NULL;
    return FFERR_INVALIDPARAM;
}

HRESULT FFDeviceReleaseEffect(FFDeviceObjectReference deviceReference, FFEffectObjectReference effectReference) {
    return FFERR_INVALIDPARAM;
}

HRESULT FFDeviceGetForceFeedbackCapabilities(FFDeviceObjectReference deviceReference, FFCAPABILITIES *pFFCapabilities) {
    return FFERR_INVALIDPARAM;
}

HRESULT FFEffectSetParameters(FFEffectObjectReference effectReference, FFEFFECT *pEffectDefinition,
                              FFEffectParameterFlag flags) {
    return FFERR_INVALIDPARAM;
}

HRESULT FFEffectStart(FFEffectObjectReference effectReference, UInt32 iterations, FFEffectStartFlag flags) {
    return FFERR_INVALIDPARAM;
}

HRESULT FFEffectStop(FFEffectObjectReference effectReference) {
    return FFERR_INVALIDPARAM;
}
