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
 * The provisioning profile service: between MinkarCodeIntegrity and
 * profilecheckd (CoreServices/profilecheckd). Plain C, for both.
 *
 * A program signed outside the trust cache whose signature asks for a
 * restricted entitlement starts only if profilecheckd says that its
 * provisioning profile allows it. The kernel asks at every launch (exec and
 * posix_spawn); with no answer (profilecheckd not running, or too slow) the
 * launch is refused.
 *
 * profilecheckd takes the requests with __mac_syscall("MinkarCodeIntegrity",
 * MCI_SYSCALL_PROFILE_WAIT, &request), which blocks until there is one, and
 * answers each with MCI_SYSCALL_PROFILE_REPLY. Only a platform binary whose
 * signature has MCI_PROFILE_SERVICE_ENTITLEMENT may make these calls, and
 * only one process at a time.
 */

#ifndef MINKAR_CODE_INTEGRITY_PROFILE_SERVICE_H
#define MINKAR_CODE_INTEGRITY_PROFILE_SERVICE_H

#include <stdint.h>

#define MCI_SYSCALL_PROFILE_WAIT	2
#define MCI_SYSCALL_PROFILE_REPLY	3

#define MCI_PROFILE_SERVICE_ENTITLEMENT	"org.minkar.code-integrity.profile-service"

#define MCI_PROFILE_PATH_MAX	1024
#define MCI_PROFILE_REASON_MAX	256

struct mci_profile_request {
	uint64_t id;			/* echoed in the reply */
	int32_t pid;			/* the process being launched */
	uint32_t hash_type;		/* the CodeDirectory's (CS_HASHTYPE_*) */
	uint8_t cdhash[20];		/* CS_CDHASH_LEN */
	uint8_t reserved[4];
	char path[MCI_PROFILE_PATH_MAX];	/* its executable */
};

struct mci_profile_reply {
	uint64_t id;
	int32_t allow;			/* 1: it may start */
	uint32_t reserved;
	char reason[MCI_PROFILE_REASON_MAX];	/* why not, for the log */
};

#endif /* MINKAR_CODE_INTEGRITY_PROFILE_SERVICE_H */
