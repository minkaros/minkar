/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The one call of the tracing library Darwin 25's notifyd makes:
 * os_trace_set_mode(OS_TRACE_MODE_DISABLE), to turn its own tracing off.
 * Minkar's tracing has no per-process mode, so it does nothing.
 */
#ifndef _OS_TRACE_PRIVATE_H_
#define _OS_TRACE_PRIVATE_H_

#include <stdint.h>

#define OS_TRACE_MODE_DISABLE	0x0100u

static inline void
os_trace_set_mode(uint32_t mode)
{
	(void)mode;
}

#endif /* _OS_TRACE_PRIVATE_H_ */
