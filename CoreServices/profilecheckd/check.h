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
 */

#ifndef PROFILECHECK_CHECK_H
#define PROFILECHECK_CHECK_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <CoreFoundation/CoreFoundation.h>

/*
 * Whether the program at path (an app bundle's Contents/MacOS/NAME) may
 * start with the restricted entitlements its signature asks for, by its
 * provisioning profile, judged at now. cdhash is the kernel's for the
 * launch (20 bytes): the signature read from disk must be that one. NULL
 * (profilecheckd -c) takes the signature on disk as it is. On false,
 * reason says why.
 */
bool pc_check(const char *path, const uint8_t *cdhash, CFAbsoluteTime now,
    char *reason, size_t reasonlen);

/*
 * Whether the profile's value for an entitlement allows the signature's:
 * a true boolean only if the profile's is true (a false one asks for
 * nothing); a string allowed by the profile's string or by one of its
 * list's (pc_string_allowed); a list, each of its strings so. Anything
 * else, or no value in the profile, is not allowed.
 */
bool pc_value_allowed(CFTypeRef profile, CFTypeRef value);

/*
 * Whether a profile's signer (its chain, the signer first, as built to
 * the vendor's roots) is the vendor's profile signer
 * (Docs/ProvisioningProfiles.md, R5).
 */
bool pc_profile_signer_allowed(CFArrayRef chain, char *reason, size_t reasonlen);

#endif
