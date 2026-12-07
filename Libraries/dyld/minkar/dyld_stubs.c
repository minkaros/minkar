/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What dyld-1378 asks of parts of the system Minkar does not have, linked
 * into dyld itself (it is static):
 *
 * amfi_check_dyld_policy_self: the code-signing policy's answer to what
 * the process may do. Minkar's kernel has none, so dyld allows what
 * dyld-750 allowed every process: @-paths, DYLD_* path and print
 * variables, a custom shared cache, fallback paths, failed insertions
 * and interposing. Not the embedded, development or libSystem-override
 * variables, which dyld-750 did not have.
 *
 * sandbox_check: whether the sandbox would deny the process a path or a
 * system call, which dyld only asks to word its errors. libsystem_sandbox
 * is a dynamic library dyld cannot call: the answer is "not denied", as
 * dyld-750 built without the sandbox assumed.
 */

#include <stdint.h>
#include <sys/types.h>
#include <libamfi.h>
#include <sandbox/private.h>

int
amfi_check_dyld_policy_self(uint64_t input_flags, uint64_t *output_flags)
{
	(void)input_flags;
	*output_flags = AMFI_DYLD_OUTPUT_ALLOW_AT_PATH |
	    AMFI_DYLD_OUTPUT_ALLOW_PATH_VARS |
	    AMFI_DYLD_OUTPUT_ALLOW_CUSTOM_SHARED_CACHE |
	    AMFI_DYLD_OUTPUT_ALLOW_FALLBACK_PATHS |
	    AMFI_DYLD_OUTPUT_ALLOW_PRINT_VARS |
	    AMFI_DYLD_OUTPUT_ALLOW_FAILED_LIBRARY_INSERTION |
	    AMFI_DYLD_OUTPUT_ALLOW_LIBRARY_INTERPOSING;
	return 0;
}

int
sandbox_check(pid_t pid, const char *operation, enum sandbox_filter_type type, ...)
{
	(void)pid;
	(void)operation;
	(void)type;
	return 0;
}
