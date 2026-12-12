/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What dyld-1378 asks of parts of the system Minkar does not have, linked
 * into dyld itself (it is static):
 *
 * amfi_check_dyld_policy_self: the code-signing policy's answer to what
 * the process may do, from the kernel: MinkarCodeIntegrity answers for the
 * calling process (MCI_SYSCALL_DYLD_POLICY; the rule is in its
 * AMFIInterface.cpp, mci_dyld_policy). If it cannot be asked, the call
 * fails and dyld allows nothing (DyldDelegates.cpp, amfiFlags).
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

/* Kernel/Extensions/MinkarCodeIntegrity/MinkarCodeIntegrity.h */
#define MCI_SYSCALL_DYLD_POLICY	1
struct mci_dyld_policy_args {
	uint64_t input;
	uint64_t output;
};

int __mac_syscall(const char *policy, int call, void *arg);

int
amfi_check_dyld_policy_self(uint64_t input_flags, uint64_t *output_flags)
{
	struct mci_dyld_policy_args args = { .input = input_flags, .output = 0 };

	if (__mac_syscall("MinkarCodeIntegrity", MCI_SYSCALL_DYLD_POLICY, &args) != 0) {
		return -1;
	}
	*output_flags = args.output;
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
