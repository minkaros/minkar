/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * The layout profile: which API's window behavior an app gets (toolbar
 * styles, where a toolbar goes, what "automatic" means), chosen once per
 * process from the SDK the app's binary was linked against. Atlas's look
 * and measures are drawn over every profile.
 *
 *   19  SDK 10.15 or older
 *   20  SDK 11 to 15 (API 20 to API 24)
 *   25  SDK 26 or newer
 *
 * For diagnosis a profile can be forced with the environment variable
 * MINKAR_LAYOUT_PROFILE or the app's default MinkarLayoutProfile (19, 20
 * or 25); the process logs it once.
 */

#ifndef _NSLAYOUTPROFILE_H_
#define _NSLAYOUTPROFILE_H_

#include <stdint.h>

enum {
    NSLayoutProfile19 = 19,
    NSLayoutProfile20 = 20,
    NSLayoutProfile25 = 25,
};

#ifdef __cplusplus
extern "C" {
#endif

/* The process's profile; the first call chooses it, later calls read it. */
int _NSLayoutProfileCurrent(void);

/* The profile for a packed SDK version (0xMMMMmmpp, as dyld reports it). */
int _NSLayoutProfileForSDKVersion(uint32_t sdk);

#ifdef __cplusplus
}
#endif

#endif
