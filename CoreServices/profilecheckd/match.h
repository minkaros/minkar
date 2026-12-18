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

/*
 * What a provisioning profile allows, as plain C (no CoreFoundation), so
 * the rules can be tested alone (tests/profilecheck-match.c).
 *
 * The rules (Docs/ProvisioningProfiles.md): an entitlement a signature
 * asks for outside the trust cache is restricted unless it is one any
 * valid signature may carry; each restricted one must be in the profile's
 * entitlements, a true boolean only if the profile's is true, and each
 * string the signature asks for equal to one of the profile's values or
 * under one of its prefixes ending in ".*".
 */

#ifndef PROFILECHECK_MATCH_H
#define PROFILECHECK_MATCH_H

#include <stdbool.h>

/* Whether a signature outside the trust cache needs a profile for it
   (MinkarCodeIntegrity.cpp's rule, the same names). */
bool pc_restricted(const char *entitlement);

/* Whether the profile's string value pattern allows value: equal, or
   pattern is "PREFIX.*" and value starts with "PREFIX." and goes on. */
bool pc_string_allowed(const char *pattern, const char *value);

#endif
