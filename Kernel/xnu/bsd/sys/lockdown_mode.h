/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Lockdown mode's state, as the kernel asks for it (exec and the code
 * signing checks at startup). Minkar has no lockdown mode: it is always
 * off.
 *
 * Written for Minkar from its callers (bsd/kern/kern_exec.c,
 * bsd/kern/kern_codesigning.c) and the symbols config/Private.exports
 * names, without reading the file it replaces.
 */

#ifndef _MINKAR_SYS_LOCKDOWN_MODE_H_
#define _MINKAR_SYS_LOCKDOWN_MODE_H_

#include <sys/cdefs.h>

__BEGIN_DECLS

/* Non-zero when lockdown mode is on: never, on Minkar. */
int get_lockdown_mode_state(void);

/* Asking for it to be turned on or off changes nothing. */
void enable_lockdown_mode(void);
void disable_lockdown_mode(void);

__END_DECLS

#endif /* _MINKAR_SYS_LOCKDOWN_MODE_H_ */
