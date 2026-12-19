/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#ifndef _IOBLUETOOTH_IOBLUETOOTHUSERLIB_H_
#define _IOBLUETOOTH_IOBLUETOOTHUSERLIB_H_

#include <IOKit/IOReturn.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Turns the Bluetooth controller on or off. Minkar drives none: a noisy
   stub that changes nothing (IOBluetoothUserLib.m). */
void IOBluetoothPreferenceSetControllerPowerState(int state);

#ifdef __cplusplus
}
#endif

#endif
