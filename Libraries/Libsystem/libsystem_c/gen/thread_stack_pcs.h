/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * thread_stack_pcs: the return addresses on the calling thread's stack,
 * innermost first. Written for Minkar from its implementation
 * (gen/thread_stack_pcs.c) and its user (libsystem_malloc's stack logging).
 */

#ifndef _THREAD_STACK_PCS_H_
#define _THREAD_STACK_PCS_H_

#include <sys/cdefs.h>
#include <mach/vm_types.h>

__BEGIN_DECLS

/* Fills buffer with at most max addresses and sets *nb to their count. */
extern void thread_stack_pcs(vm_address_t *buffer, unsigned max, unsigned *nb);

__END_DECLS

#endif /* _THREAD_STACK_PCS_H_ */
