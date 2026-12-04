/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The BSD side of stackshot: the system calls and sysctls through which
 * user space reaches osfmk/kern/kern_stackshot.c, and the call kexts use
 * to take a stackshot into the kernel's buffer.
 *
 * stack_snapshot_with_config (491), as libsyscall's
 * stackshot_capture_with_config() makes it, with a stackshot_config_t
 * (<sys/stackshot.h>), checks in this order (measured on the reference):
 *   EPERM    the caller is not the superuser
 *   EINVAL   the configuration's address is NULL
 *   ENOTSUP  the version is not STACKSHOT_CONFIG_TYPE
 *   EINVAL   the size is not sizeof(stackshot_config_t)
 *   EFAULT   the configuration cannot be read
 * and then gives kern_stack_snapshot_internal() a copy of it, turning its
 * result into an errno with stackshot_errno().
 *
 * microstackshot (492) is stack_microstackshot() for the superuser (EPERM
 * otherwise), with the same conversion; its value is the number of bytes
 * written.
 *
 * kern.stackshot_stats (read-only, hidden, superuser): stackshot_stats_t
 * from stackshot_get_timing(); a buffer smaller than the structure gets
 * its first bytes. kern.stackshot_estimate_adj: the percentage
 * kern_stackshot.c adds to its estimate of a stackshot's size, 0 to 100,
 * a legacy experiment factor. kern.stackshot_single_thread (hidden): the
 * boot-arg of that name.
 */

#include <sys/param.h>
#include <sys/systm.h>
#include <sys/errno.h>
#include <sys/proc.h>
#include <sys/proc_internal.h>
#include <sys/kauth.h>
#include <sys/sysctl.h>
#include <sys/sysproto.h>
#include <sys/stackshot.h>
#include <sys/ubc.h>              /* mach_to_bsd_errno() */
#include <kern/debug.h>
#include <kern/locks.h>
#include <mach/kern_return.h>

/* osfmk/kern/kern_stackshot.c */
extern kern_return_t kern_stack_snapshot_internal(int stackshot_config_version,
    void *stackshot_config, size_t stackshot_config_size, boolean_t stackshot_from_user);
#if CONFIG_TELEMETRY
extern kern_return_t stack_microstackshot(user_addr_t tracebuf, uint32_t tracebuf_size,
    uint32_t flags, int32_t *retval);
#endif
extern void stackshot_get_timing(uint64_t *last_abs_start, uint64_t *last_abs_end,
    uint64_t *count, uint64_t *total_duration);
extern uint32_t stackshot_estimate_adj;
extern unsigned int stackshot_single_thread;

kern_return_t kern_stack_snapshot_with_reason(char *reason);

/*
 * The reference kernel has a lock group of this name, with one mutex
 * (host_lockgroup_info), for its report of the processes that take
 * stackshots with or without the stackshot entitlement, a CoreAnalytics
 * event (tests/stackshot_tests.m, stackshot_entitlement_report_test).
 * Minkar has no CoreAnalytics and the report is not made: the lock and its
 * group are kept, under the same name, for when it is.
 */
static LCK_GRP_DECLARE(stackshot_entitlement_report_grp, "stackshot_entitlement_repot");
static LCK_MTX_DECLARE(stackshot_entitlement_report_mtx, &stackshot_entitlement_report_grp);

/*
 * kern_stack_snapshot_internal() and stack_microstackshot() return Mach
 * errors, and pass on some errnos as they are (a failed copyout's EFAULT
 * arrives as 14, KERN_ABORTED). The conversion the reference makes:
 */
static int
stackshot_errno(kern_return_t kr)
{
	switch (kr) {
	case KERN_SUCCESS:
		return 0;
	case KERN_NO_SPACE:
		return ENOSPC;
	case KERN_NO_ACCESS:
		return EPERM;
	case KERN_NOT_IN_SET:
		return ENOENT;
	case KERN_ABORTED:
		return EINTR;
	case KERN_RESOURCE_SHORTAGE:
		return ENOMEM;
	case KERN_NOT_SUPPORTED:
		return ENOTSUP;
	case KERN_INVALID_ARGUMENT:
		return EINVAL;
	default:
		return mach_to_bsd_errno(kr);
	}
}

int
stack_snapshot_with_config(proc_t p, struct stack_snapshot_with_config_args *uap,
    __unused int *retval)
{
	stackshot_config_t config;
	int error;

	if ((error = proc_suser(p)) != 0) {
		return error;
	}
	if (uap->stackshot_config == USER_ADDR_NULL) {
		return EINVAL;
	}
	if (uap->stackshot_config_version != STACKSHOT_CONFIG_TYPE) {
		return ENOTSUP;
	}
	if (uap->stackshot_config_size != sizeof(config)) {
		return EINVAL;
	}
	if ((error = copyin(uap->stackshot_config, &config, sizeof(config))) != 0) {
		return error;
	}

	return stackshot_errno(kern_stack_snapshot_internal(uap->stackshot_config_version,
	           &config, sizeof(config), TRUE));
}

int
microstackshot(proc_t p, struct microstackshot_args *uap, int32_t *retval)
{
	int error;

	if ((error = proc_suser(p)) != 0) {
		return error;
	}
#if CONFIG_TELEMETRY
	return stackshot_errno(stack_microstackshot(uap->tracebuf, uap->tracebuf_size,
	           uap->flags, retval));
#else
#pragma unused(uap, retval)
	return ENOTSUP;
#endif
}

/*
 * For kexts: a whole-system stackshot kept in the kernel's buffer, which
 * user space then collects with STACKSHOT_RETRIEVE_EXISTING_BUFFER. The
 * reason goes to the kernel log.
 */
kern_return_t
kern_stack_snapshot_with_reason(char *reason)
{
	stackshot_config_t config = {
		.sc_pid = -1,
		.sc_flags = STACKSHOT_SAVE_LOADINFO | STACKSHOT_GET_GLOBAL_MEM_STATS |
	    STACKSHOT_SAVE_IN_KERNEL_BUFFER | STACKSHOT_KCDATA_FORMAT |
	    STACKSHOT_ENABLE_UUID_FAULTING | STACKSHOT_THREAD_WAITINFO,
	};

	printf("stackshot: taking a stackshot: %s\n",
	    reason != NULL ? reason : "(no reason)");
	return kern_stack_snapshot_internal(STACKSHOT_CONFIG_TYPE, &config,
	           sizeof(config), FALSE);
}

/* OID_AUTO numbers them in this order, as on the reference. */
EXPERIMENT_FACTOR_LEGACY_UINT(_kern, stackshot_estimate_adj, &stackshot_estimate_adj, 0, 100,
    "adjust stackshot estimates up by this percentage");

/*
 * The stackshot_single_thread boot-arg (kern_stackshot.c): stackshots are
 * taken on one CPU. Read-only in a release kernel, where the tunable is
 * fixed after startup; writeable in a development or debug one, where it is
 * an ordinary variable (TUNABLE_DEV_WRITEABLE).
 */
SYSCTL_UINT(_kern, OID_AUTO, stackshot_single_thread,
#if DEVELOPMENT || DEBUG
    CTLFLAG_RW | CTLFLAG_MASKED | CTLFLAG_LOCKED,
#else
    CTLFLAG_RD | CTLFLAG_MASKED | CTLFLAG_LOCKED,
#endif
    &stackshot_single_thread, 0, "Single-threaded stackshots");

static int
sysctl_stackshot_stats SYSCTL_HANDLER_ARGS
{
#pragma unused(oidp, arg1, arg2)
	stackshot_stats_t stats = { 0 };
	size_t len = sizeof(stats);
	int error;

	if ((error = proc_suser(req->p)) != 0) {
		return error;
	}
	stackshot_get_timing(&stats.ss_last_start, &stats.ss_last_end,
	    &stats.ss_count, &stats.ss_duration);
	if (req->oldptr != USER_ADDR_NULL && req->oldlen < len) {
		len = req->oldlen;
	}
	return SYSCTL_OUT(req, &stats, len);
}

SYSCTL_PROC(_kern, OID_AUTO, stackshot_stats,
    CTLTYPE_STRUCT | CTLFLAG_RD | CTLFLAG_MASKED | CTLFLAG_KERN | CTLFLAG_LOCKED,
    NULL, 0, sysctl_stackshot_stats, "S,stackshot_stats",
    "Get stackshot statistics");
