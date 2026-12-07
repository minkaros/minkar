/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What dyld asks the sandbox: whether a path or a system call would be
 * denied to the process (only to word its error messages). dyld is
 * linked statically and cannot call libsystem_sandbox: Minkar's dyld
 * answers "not denied" itself (minkar/dyld_stubs.c), as dyld-750 did when
 * built without the sandbox. The names and the filter values are
 * libsystem_sandbox's (its sandbox.h).
 */

#ifndef _MINKAR_DYLD_SANDBOX_PRIVATE_H_
#define _MINKAR_DYLD_SANDBOX_PRIVATE_H_

#include <sys/types.h>

#ifndef SANDBOX_CHECK_NO_REPORT
enum sandbox_filter_type {
	SANDBOX_FILTER_NONE = 0,
	SANDBOX_FILTER_PATH = 1,
	SANDBOX_FILTER_GLOBAL_NAME = 2,
	SANDBOX_FILTER_LOCAL_NAME = 3,
	SANDBOX_FILTER_APPLEEVENT_DESTINATION = 4,
	SANDBOX_FILTER_RIGHT_NAME = 5,
	SANDBOX_FILTER_PREFERENCE_DOMAIN = 6,
	SANDBOX_FILTER_KEXT_BUNDLE_ID = 7,
	SANDBOX_FILTER_INFO_TYPE = 8,
	SANDBOX_FILTER_NOTIFICATION = 9,
};
#define SANDBOX_CHECK_NO_REPORT 0x40000000
#endif
/* A system call's number (an int after the type). */
#define SANDBOX_FILTER_SYSCALL_NUMBER ((enum sandbox_filter_type)10)

typedef enum sandbox_filter_type sandbox_filter_type;

#ifdef __cplusplus
extern "C"
#endif
int sandbox_check(pid_t pid, const char *operation, enum sandbox_filter_type type, ...);

#endif /* _MINKAR_DYLD_SANDBOX_PRIVATE_H_ */
