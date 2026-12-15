/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * <sys/code_signing_internal.h>: what the kernel's code signing files
 * share (bsd/kern/kern_codesigning.c, bsd/kern/kern_trustcache.c,
 * bsd/kern/code_signing/xnu.c). Exported to xnu only (bsd/sys/Makefile);
 * nothing else includes it, so all of it is Minkar's own.
 */

#ifndef _SYS_CODE_SIGNING_INTERNAL_H_
#define _SYS_CODE_SIGNING_INTERNAL_H_

#ifdef XNU_KERNEL_PRIVATE

#include <sys/cdefs.h>
#include <sys/code_signing.h>
#include <sys/sysctl.h>
#include <stdbool.h>
#include <stdint.h>
#include <mach/kern_return.h>
#include <os/atomic_private.h>
#include <sys/systm.h>

__BEGIN_DECLS

/* security.codesigning, a node of the MAC framework's security node. */
SYSCTL_DECL(_security_codesigning);

/*
 * Logs, once for each *logged flag, that a code signing function nothing
 * in Minkar supports was called (a noisy stub).
 */
static inline void
code_signing_unsupported(const char *name, bool *logged)
{
	if (!os_atomic_xchg(logged, true, relaxed)) {
		printf("code signing: %s is not supported on this system\n", name);
	}
}

/*
 * The functions below are exported to kexts (config/Private.exports) and
 * defined by the reference build (measured: its global symbols), but no caller
 * in the tree calls them, so nothing gives their arguments or results
 * (MINKAR-OWN-INTERFACE (Docs/Decisions.md, 2026-12-15): seen only by kexts,
 * and kexts built for the reference platform are not a target). Each is a noisy
 * stub with one of two shapes of Minkar's own, by what its name says it does:
 *
 * CODE_SIGNING_UNSUPPORTED_OPERATION: does nothing and returns
 *     KERN_NOT_SUPPORTED;
 * CODE_SIGNING_UNSUPPORTED_QUESTION: answers 0 (no, nothing, NULL).
 *
 * Neither reads its arguments. A caller that comes to need one gives it
 * its real interface.
 */
#define CODE_SIGNING_UNSUPPORTED_OPERATION(name) \
	kern_return_t name(void); \
	kern_return_t \
	name(void) \
	{ \
	        static bool name ## _logged; \
	        code_signing_unsupported(#name, &name ## _logged); \
	        return KERN_NOT_SUPPORTED; \
	}

#define CODE_SIGNING_UNSUPPORTED_QUESTION(name) \
	uintptr_t name(void); \
	uintptr_t \
	name(void) \
	{ \
	        static bool name ## _logged; \
	        code_signing_unsupported(#name, &name ## _logged); \
	        return 0; \
	}

__END_DECLS

#endif /* XNU_KERNEL_PRIVATE */

#endif /* _SYS_CODE_SIGNING_INTERNAL_H_ */
