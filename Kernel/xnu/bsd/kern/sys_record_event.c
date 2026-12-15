/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * record_system_event (system call 552, bsd/kern/syscalls.master): a
 * process puts a line in the kernel's system event log, as the kernel's
 * own record_system_event() does (libkern/os/system_event_log.c). Its
 * user-space side is record_system_event_as_kernel() (<sys/event_log.h>,
 * libsyscall/wrappers/event_wrappers.c).
 *
 *   EPERM   the caller lacks SYSTEM_EVENT_ENTITLEMENT; checked before
 *           anything else, root included (measured on the reference)
 *   EINVAL  the type or the subsystem is not one of <sys/event_log.h>'s,
 *           strictly between its _FIRST and _LAST values
 *   EFAULT  the event or the payload cannot be read
 *
 * The event and the payload are cut to SYSTEM_EVENT_EVENT_MAX and
 * SYSTEM_EVENT_PAYLOAD_MAX bytes (with their NUL), the sizes the kernel's
 * own events are cut to.
 *
 * MINKAR-OWN-INTERFACE (Docs/Decisions.md, 2026-12-15): only a process with
 * SYSTEM_EVENT_ENTITLEMENT, a restricted entitlement that only the trust
 * cache's binaries get, reads them. The result for a type or subsystem out of
 * range, for an event or payload that is too long, and for one that cannot
 * be read. No allowed input gives them, and the reference cannot be made
 * to show them: every caller without the entitlement gets EPERM first.
 */

#include <sys/param.h>
#include <sys/systm.h>
#include <sys/proc.h>
#include <sys/errno.h>
#include <sys/event_log.h>
#include <sys/sysproto.h>
#include <IOKit/IOBSD.h>
#include <os/system_event_log.h>

static int
copyin_event_string(user_addr_t uaddr, char *buf, size_t size)
{
	size_t done = 0;
	int error;

	error = copyinstr(uaddr, buf, size, &done);
	if (error == ENAMETOOLONG) {
		/* Too long: keep what fits. */
		buf[size - 1] = '\0';
		error = 0;
	}
	return error;
}

int
sys_record_system_event(__unused proc_t p, struct record_system_event_args *uap,
    __unused int32_t *retval)
{
	char event[SYSTEM_EVENT_EVENT_MAX];
	char payload[SYSTEM_EVENT_PAYLOAD_MAX];
	int error;

	if (!IOCurrentTaskHasEntitlement(SYSTEM_EVENT_ENTITLEMENT)) {
		return EPERM;
	}
	if (uap->type <= SYSTEM_EVENT_TYPE_FIRST ||
	    uap->type >= SYSTEM_EVENT_TYPE_LAST ||
	    uap->subsystem <= SYSTEM_EVENT_SUBSYSTEM_FIRST ||
	    uap->subsystem >= SYSTEM_EVENT_SUBSYSTEM_LAST) {
		return EINVAL;
	}
	if ((error = copyin_event_string(uap->event, event, sizeof(event))) != 0 ||
	    (error = copyin_event_string(uap->payload, payload, sizeof(payload))) != 0) {
		return error;
	}

	record_system_event_no_varargs((uint8_t)uap->type, (uint8_t)uap->subsystem,
	    event, payload);
	return 0;
}
