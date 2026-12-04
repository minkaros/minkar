/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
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
 *
 * What Darwin 25's libmalloc and Libc ask of dyld that dyld-750 does not
 * have: version constants its <mach-o/dyld_priv.h> stops short of (it ends
 * at macOS 10.16), as LC_BUILD_VERSION encodes them; and the program's SDK
 * version token, which libmalloc only stores in its configuration (never
 * reads), so 0 here. Gone when dyld-1378 moves (stage 3, block 1,
 * step 7) with Kernel/AvailabilityVersions' dyld_version_defines.h.
 */

#ifndef _MINKAR_DYLD_VERSIONS_H
#define _MINKAR_DYLD_VERSIONS_H

#include <mach-o/dyld_priv.h>

#ifndef dyld_platform_version_macOS_13_0
#define dyld_platform_version_macOS_13_0 \
	((dyld_build_version_t){ .platform = PLATFORM_MACOS, .version = 0x000d0000 })
#endif

#ifndef DYLD_MACOSX_VERSION_15_4
#define DYLD_MACOSX_VERSION_15_4 0x000f0400
#endif

#ifndef dyld_get_program_sdk_version_token
#define dyld_get_program_sdk_version_token() ((uint64_t)0)
#endif

#endif /* _MINKAR_DYLD_VERSIONS_H */
