/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The interface dyld uses to ask the system's code-signing policy what a
 * process may do (DYLD_* variables, @-paths, interposing). The output
 * flags are the ones dyld-1378 itself declares for its other builds
 * (dyld/DyldProcessConfig.cpp); the input flags are only passed through.
 * Minkar has no such policy in the kernel: amfi_check_dyld_policy_self()
 * is Minkar's stub in dyld (minkar/dyld_stubs.c).
 */

#ifndef _MINKAR_LIBAMFI_H_
#define _MINKAR_LIBAMFI_H_

#include <stdint.h>

enum {
	AMFI_DYLD_INPUT_PROC_IN_SIMULATOR	= (1 << 0),
	AMFI_DYLD_INPUT_PROC_HAS_RESTRICT_SEG	= (1 << 1),
	AMFI_DYLD_INPUT_PROC_IS_ENCRYPTED	= (1 << 2),
};

enum amfi_dyld_policy_output_flag_set {
	AMFI_DYLD_OUTPUT_ALLOW_AT_PATH			= (1 << 0),
	AMFI_DYLD_OUTPUT_ALLOW_PATH_VARS		= (1 << 1),
	AMFI_DYLD_OUTPUT_ALLOW_CUSTOM_SHARED_CACHE	= (1 << 2),
	AMFI_DYLD_OUTPUT_ALLOW_FALLBACK_PATHS		= (1 << 3),
	AMFI_DYLD_OUTPUT_ALLOW_PRINT_VARS		= (1 << 4),
	AMFI_DYLD_OUTPUT_ALLOW_FAILED_LIBRARY_INSERTION	= (1 << 5),
	AMFI_DYLD_OUTPUT_ALLOW_LIBRARY_INTERPOSING	= (1 << 6),
	AMFI_DYLD_OUTPUT_ALLOW_EMBEDDED_VARS		= (1 << 7),
	AMFI_DYLD_OUTPUT_ALLOW_DEVELOPMENT_VARS		= (1 << 8),
	AMFI_DYLD_OUTPUT_ALLOW_LIBSYSTEM_OVERRIDE	= (1 << 9),
};

#ifdef __cplusplus
extern "C"
#endif
int amfi_check_dyld_policy_self(uint64_t input_flags, uint64_t *output_flags);

#endif /* _MINKAR_LIBAMFI_H_ */
