/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The user's caption appearance. Minkar has no caption settings yet: the
 * notification below is never posted.
 */

#ifndef _MEDIAACCESSIBILITY_MACAPTIONAPPEARANCE_H_
#define _MEDIAACCESSIBILITY_MACAPTIONAPPEARANCE_H_

#include <CoreFoundation/CoreFoundation.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Posted on the local notification center when the settings change. */
CF_EXPORT const CFStringRef kMACaptionAppearanceSettingsChangedNotification;

#ifdef __cplusplus
}
#endif

#endif
