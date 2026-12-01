/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The BSD side of stackshots: the stack_snapshot_with_config and
 * microstackshot system calls, and kern_stack_snapshot_with_reason for
 * kernel extensions. The work is done in osfmk/kern/kern_stackshot.c;
 * this file checks the caller, brings the configuration in and turns
 * the Mach result into an errno.
 *
 * Written for Minkar in a clean room, from kern_stackshot.c, the system
 * call table and <sys/stackshot.h>, and from what the file it replaces
 * does in every case: its error for each kern_return_t, the order of its
 * checks and the configuration kern_stack_snapshot_with_reason passes,
 * measured by compiling it against stand-ins for what it calls.
 */

#include <sys/param.h>
#include <sys/systm.h>
#include <sys/proc_internal.h>
#include <sys/kauth.h>
#include <sys/sysproto.h>
#include <sys/stackshot.h>
#include <sys/errno.h>

#include <mach/kern_return.h>
#include <kern/debug.h>

extern kern_return_t kern_stack_snapshot_internal(int stackshot_config_version,
    void *stackshot_config, size_t stackshot_config_size,
    boolean_t stackshot_from_user);
extern kern_return_t kern_stack_snapshot_with_reason(char *reason);
#if CONFIG_TELEMETRY
extern kern_return_t stack_microstackshot(user_addr_t tracebuf,
    uint32_t tracebuf_size, uint32_t flags, int32_t *retval);
#endif

/* The errno for a stackshot's Mach result. */
static int
stackshot_errno(kern_return_t kr)
{
	switch (kr) {
	case KERN_SUCCESS:
		return 0;
	case KERN_NO_SPACE:
	case KERN_INSUFFICIENT_BUFFER_SIZE:
		return ENOSPC;
	case KERN_FAILURE:
		return EBUSY;
	case KERN_RESOURCE_SHORTAGE:
		return ENOMEM;
	case KERN_NO_ACCESS:
		return EPERM;
	case KERN_NOT_IN_SET:
		return ENOENT;
	case KERN_ABORTED:
		return EINTR;
	case KERN_MEMORY_PRESENT:
		return EEXIST;
	case KERN_NOT_SUPPORTED:
		return ENOTSUP;
	case KERN_OPERATION_TIMED_OUT:
		return ETIMEDOUT;
	default:
		return EINVAL;
	}
}

/*
 * stack_snapshot_with_config(version, config, size): a stackshot as the
 * user's stackshot_config_t describes it. Only the superuser may take
 * one.
 */
int
stack_snapshot_with_config(struct proc *p,
    struct stack_snapshot_with_config_args *uap, __unused int *retval)
{
	stackshot_config_t config;
	int error;

	if ((error = suser(kauth_cred_get(), &p->p_acflag)) != 0) {
		return error;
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
	return stackshot_errno(kern_stack_snapshot_internal(
		    uap->stackshot_config_version, &config, sizeof(config), TRUE));
}

#if CONFIG_TELEMETRY
/*
 * microstackshot(tracebuf, size, flags): the telemetry samples, or turning
 * them on and off. Only the superuser may call it.
 */
int
microstackshot(struct proc *p, struct microstackshot_args *uap,
    int32_t *retval)
{
	int error;

	if ((error = suser(kauth_cred_get(), &p->p_acflag)) != 0) {
		return error;
	}
	return stackshot_errno(stack_microstackshot(uap->tracebuf,
	           uap->tracebuf_size, uap->flags, retval));
}
#endif /* CONFIG_TELEMETRY */

/*
 * A stackshot of the whole system kept in the kernel's buffer, for a
 * kernel extension to have one taken; the caller's reason is not kept.
 * The result is an errno, as for the system calls.
 */
kern_return_t
kern_stack_snapshot_with_reason(__unused char *reason)
{
	stackshot_config_t config = {
		.sc_pid = -1,
		.sc_flags = STACKSHOT_SAVE_LOADINFO | STACKSHOT_GET_GLOBAL_MEM_STATS |
	    STACKSHOT_SAVE_IN_KERNEL_BUFFER | STACKSHOT_KCDATA_FORMAT |
	    STACKSHOT_ENABLE_BT_FAULTING | STACKSHOT_COLLECT_SHAREDCACHE_LAYOUT |
	    STACKSHOT_ENABLE_UUID_FAULTING | STACKSHOT_NO_IO_STATS |
	    STACKSHOT_THREAD_WAITINFO,
	};

	return stackshot_errno(kern_stack_snapshot_internal(STACKSHOT_CONFIG_TYPE,
	           &config, sizeof(config), FALSE));
}
