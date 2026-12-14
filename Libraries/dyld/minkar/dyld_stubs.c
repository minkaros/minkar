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
 * is a dynamic library dyld cannot call, so dyld asks the kernel's
 * sandbox policy (MinkarSandbox) itself, with the call libsystem_sandbox
 * makes.
 */

#include <stdarg.h>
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

/* Libraries/Libsystem/libsystem_sandbox/sbblob.h */
#define SB_POLICY_NAME	"MinkarSandbox"
#define SB_CALL_CHECK	2
#define SB_DENY		0
struct sb_check_args {
	int32_t pid;
	int32_t name_kind;	/* 0 for a path, -1 for none */
	uint64_t operation;
	uint64_t name;
	int32_t result;
	int32_t sandboxed;
};

int
sandbox_check(pid_t pid, const char *operation, enum sandbox_filter_type type, ...)
{
	struct sb_check_args args = {
		.pid = pid,
		.name_kind = -1,
		.operation = (uint64_t)(uintptr_t)operation,
	};

	if ((type & ~SANDBOX_CHECK_NO_REPORT) == SANDBOX_FILTER_PATH) {
		va_list ap;
		va_start(ap, type);
		args.name = (uint64_t)(uintptr_t)va_arg(ap, const char *);
		va_end(ap);
		args.name_kind = 0;
	}
	/*
	 * The policy has no filter for a system call's number: the operation
	 * is asked without one, as libsystem_sandbox asks it. No policy, or
	 * an error: not denied.
	 */
	if (operation == NULL || __mac_syscall(SB_POLICY_NAME, SB_CALL_CHECK, &args) != 0) {
		return 0;
	}
	return args.sandboxed && args.result == SB_DENY ? 1 : 0;
}
