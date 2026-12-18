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
 * profilecheck-match-test: profilecheckd's rules for entitlements, alone
 * (match.c and check.c's pc_value_allowed). Prints one line a case and
 * exits 0 when all hold.
 *
 *	profilecheck-match-test signer LEAF.der INTERMEDIATE.der ROOT.der
 * says whether that chain's first certificate is the vendor's profile
 * signer (check.c's pc_profile_signer_allowed; the chain's trust is not
 * judged): "allowed", or "refused: why", exit 0 or 1.
 */

#include <stdio.h>
#include <string.h>
#include <CoreFoundation/CoreFoundation.h>
#include <Security/Security.h>

#include "match.h"
#include "check.h"

static int failures;

static void
expect(const char *what, bool got, bool want)
{
	printf("%s %s\n", got == want ? "ok  " : "FAIL", what);
	if (got != want)
		failures++;
}

static CFArrayRef
list(const char *a, const char *b)
{
	CFStringRef items[2];
	CFIndex n = 0;

	if (a != NULL)
		items[n++] = CFStringCreateWithCString(NULL, a, kCFStringEncodingUTF8);
	if (b != NULL)
		items[n++] = CFStringCreateWithCString(NULL, b, kCFStringEncodingUTF8);
	return CFArrayCreate(NULL, (const void **)items, n, &kCFTypeArrayCallBacks);
}

static int
signer(int count, char **files)
{
	CFMutableArrayRef chain = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	char reason[256];

	for (int i = 0; i < count; i++) {
		FILE *f = fopen(files[i], "rb");
		uint8_t buf[16384];
		size_t n;
		if (f == NULL) {
			perror(files[i]);
			return 2;
		}
		n = fread(buf, 1, sizeof(buf), f);
		fclose(f);
		CFDataRef data = CFDataCreate(NULL, buf, (CFIndex)n);
		SecCertificateRef certificate = SecCertificateCreateWithData(NULL, data);
		CFRelease(data);
		if (certificate == NULL) {
			fprintf(stderr, "%s: not a certificate\n", files[i]);
			return 2;
		}
		CFArrayAppendValue(chain, certificate);
		CFRelease(certificate);
	}
	if (pc_profile_signer_allowed(chain, reason, sizeof(reason))) {
		printf("allowed\n");
		return 0;
	}
	printf("refused: %s\n", reason);
	return 1;
}

int
main(int argc, char *argv[])
{
	if (argc >= 2 && strcmp(argv[1], "signer") == 0)
		return signer(argc - 2, argv + 2);

	/* Which entitlements need a profile. */
	expect("keychain-access-groups is restricted", pc_restricted("keychain-access-groups"), true);
	expect("com.apple.vm.device-access is restricted", pc_restricted("com.apple.vm.device-access"), true);
	expect("com.apple.security.app-sandbox is not", pc_restricted("com.apple.security.app-sandbox"), false);
	expect("com.apple.developer.team-identifier is not", pc_restricted("com.apple.developer.team-identifier"), false);
	expect("com.apple.application-identifier is not", pc_restricted("com.apple.application-identifier"), false);
	expect("com.apple.securityx.y is (the prefix keeps its dot)", pc_restricted("com.apple.securityx.y"), true);
	expect("com.apple.developer alone is", pc_restricted("com.apple.developer"), true);

	/* Strings. */
	expect("TEAM.* allows TEAM.org.app", pc_string_allowed("TEAM.*", "TEAM.org.app"), true);
	expect("TEAM.* does not allow TEAMX.foo", pc_string_allowed("TEAM.*", "TEAMX.foo"), false);
	expect("TEAM.* does not allow TEAM. alone", pc_string_allowed("TEAM.*", "TEAM."), false);
	expect("* alone allows nothing", pc_string_allowed("*", "TEAM.org.app"), false);
	expect(".* alone allows nothing", pc_string_allowed(".*", ".x"), false);
	expect("an equal string is allowed", pc_string_allowed("TEAM.org.app", "TEAM.org.app"), true);
	expect("another string is not", pc_string_allowed("TEAM.org.app", "TEAM.org.other"), false);
	expect("a * not after a dot is no wildcard", pc_string_allowed("TEAM*", "TEAMX"), false);

	/* Values. */
	expect("true allowed by true", pc_value_allowed(kCFBooleanTrue, kCFBooleanTrue), true);
	expect("true not allowed by false", pc_value_allowed(kCFBooleanFalse, kCFBooleanTrue), false);
	expect("false asks for nothing", pc_value_allowed(kCFBooleanFalse, kCFBooleanFalse), true);
	expect("true not allowed by a string", pc_value_allowed(CFSTR("true"), kCFBooleanTrue), false);
	expect("nothing in the profile allows nothing", pc_value_allowed(NULL, kCFBooleanTrue), false);
	CFArrayRef teamWide = list("TEAM.*", NULL);
	CFArrayRef asked = list("TEAM.org.app", NULL);
	CFArrayRef mixed = list("TEAM.org.app", "OTHER.org.app");
	expect("a list under TEAM.* is allowed", pc_value_allowed(teamWide, asked), true);
	expect("a list with one value outside is not", pc_value_allowed(teamWide, mixed), false);
	expect("a string under a list's TEAM.* is allowed", pc_value_allowed(teamWide, CFSTR("TEAM.x")), true);
	expect("a number is not allowed", pc_value_allowed(kCFBooleanTrue, CFSTR("1")) , false);

	printf("%s: %d failed\n", failures ? "FAIL" : "ok", failures);
	return failures ? 1 : 0;
}
