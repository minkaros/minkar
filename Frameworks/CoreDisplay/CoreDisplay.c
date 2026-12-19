/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * See CoreDisplay.h.
 */

#include <CoreDisplay/CoreDisplay.h>
#include <minkar/stub.h>

CFDictionaryRef CoreDisplay_DisplayCreateInfoDictionary(CGDirectDisplayID display) {
    MINKAR_STUB();
    return CFDictionaryCreate(NULL, NULL, NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
}
