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
 * profilecheckd: the provisioning profile service
 * (Docs/ProvisioningProfiles.md). MinkarCodeIntegrity asks it, at every
 * launch of a program signed outside the trust cache that asks for a
 * restricted entitlement, whether the program's provisioning profile
 * allows it (Kernel/Extensions/MinkarCodeIntegrity/ProfileService.h).
 * launchd keeps it running; while it is not, those launches are refused.
 *
 *	profilecheckd		serve the kernel
 *	profilecheckd -c PATH	judge PATH (an app's executable) now, and say
 *				why; the kernel is not asked or told
 */

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include <CoreFoundation/CoreFoundation.h>

#include "ProfileService.h"
#include "check.h"

int __mac_syscall(const char *policy, int call, void *arg);

static void
logline(const char *fmt, const char *a, const char *b)
{
	char when[32];
	time_t now = time(NULL);
	struct tm tm;

	strftime(when, sizeof(when), "%Y-%m-%d %H:%M:%S", localtime_r(&now, &tm));
	fprintf(stderr, "%s profilecheckd: ", when);
	fprintf(stderr, fmt, a, b);
	fputc('\n', stderr);
}

static int
check_one(const char *path)
{
	char reason[MCI_PROFILE_REASON_MAX];

	if (pc_check(path, NULL, CFAbsoluteTimeGetCurrent(), reason, sizeof(reason))) {
		printf("%s: allowed\n", path);
		return 0;
	}
	printf("%s: refused: %s\n", path, reason);
	return 1;
}

int
main(int argc, char *argv[])
{
	struct mci_profile_request request;
	struct mci_profile_reply reply;

	if (argc == 3 && strcmp(argv[1], "-c") == 0)
		return check_one(argv[2]);
	if (argc != 1) {
		fprintf(stderr, "usage: profilecheckd [-c path]\n");
		return 2;
	}

	setvbuf(stderr, NULL, _IOLBF, 0);
	for (;;) {
		if (__mac_syscall("MinkarCodeIntegrity", MCI_SYSCALL_PROFILE_WAIT, &request) != 0) {
			if (errno == EINTR)
				continue;
			/* Not allowed, or another one serves: launchd tries later. */
			logline("cannot serve the kernel: %s%s", strerror(errno), "");
			return 1;
		}
		request.path[sizeof(request.path) - 1] = '\0';
		memset(&reply, 0, sizeof(reply));
		reply.id = request.id;
		reply.allow = pc_check(request.path, request.cdhash, CFAbsoluteTimeGetCurrent(),
		    reply.reason, sizeof(reply.reason)) ? 1 : 0;
		logline(reply.allow ? "allowed %s%s" : "refused %s: %s", request.path, reply.reason);
		if (__mac_syscall("MinkarCodeIntegrity", MCI_SYSCALL_PROFILE_REPLY, &reply) != 0)
			logline("the answer for %s was not taken: %s", request.path, strerror(errno));
	}
}
