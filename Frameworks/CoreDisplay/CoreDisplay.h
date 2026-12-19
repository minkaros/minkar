/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CoreDisplay.framework: the one function IINA imports (group
 * cr/iina-utm-libs, 19 Dec 2026). No allowed source documents it: its
 * signature is Minkar's own (a display's ID in, a dictionary the caller
 * releases out), and it is a noisy stub that gives an empty dictionary,
 * no information about the display, rather than NULL.
 */

#ifndef _COREDISPLAY_COREDISPLAY_H_
#define _COREDISPLAY_COREDISPLAY_H_

#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CGDirectDisplay.h>

CF_EXTERN_C_BEGIN

/* MINKAR-INTERFACE-UNSOURCED: the signature. */
CFDictionaryRef CoreDisplay_DisplayCreateInfoDictionary(CGDirectDisplayID display);

CF_EXTERN_C_END

#endif
