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

#include <string.h>

#include "match.h"

/* MinkarCodeIntegrity.cpp, kUnrestrictedPrefixes and kUnrestrictedNames. */
static const char *const kUnrestrictedPrefixes[] = {
	"com.apple.security.",
	"com.apple.developer.",
};
static const char *const kUnrestrictedNames[] = {
	"com.apple.application-identifier",
};

bool
pc_restricted(const char *entitlement)
{
	for (size_t i = 0; i < sizeof(kUnrestrictedPrefixes) / sizeof(kUnrestrictedPrefixes[0]); i++)
		if (strncmp(entitlement, kUnrestrictedPrefixes[i], strlen(kUnrestrictedPrefixes[i])) == 0)
			return false;
	for (size_t i = 0; i < sizeof(kUnrestrictedNames) / sizeof(kUnrestrictedNames[0]); i++)
		if (strcmp(entitlement, kUnrestrictedNames[i]) == 0)
			return false;
	return true;
}

bool
pc_string_allowed(const char *pattern, const char *value)
{
	size_t plen = strlen(pattern);

	if (strcmp(pattern, value) == 0)
		return true;
	/* "TEAM.*": the prefix keeps its dot, so TEAMX.foo is not under it;
	   a lone "*" or ".*" allows nothing. */
	if (plen < 3 || pattern[plen - 1] != '*' || pattern[plen - 2] != '.')
		return false;
	return strncmp(pattern, value, plen - 1) == 0 && strlen(value) > plen - 1;
}
