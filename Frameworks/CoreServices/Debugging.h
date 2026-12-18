/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Text for status codes, for programs' logs.
 */

#ifndef __DEBUGGING__
#define __DEBUGGING__

#include <MacTypes.h>

#ifdef __cplusplus
extern "C" {
#endif

/* A short description of a status code of MacErrors.h, in English; an
   empty string for a code Minkar does not describe. Never NULL. */
const char *GetMacOSStatusCommentString(OSStatus err);

#ifdef __cplusplus
}
#endif

#endif
