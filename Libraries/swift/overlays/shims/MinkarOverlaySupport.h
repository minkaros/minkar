/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Built into Minkar's own Swift overlays only (shims/module.modulemap).
 */

#ifndef _MINKAR_OVERLAY_SUPPORT_H_
#define _MINKAR_OVERLAY_SUPPORT_H_

#include <stdarg.h>
#include <os/log.h>

/*
 * libsystem_trace's noisy stub entry point, as <minkar/stub.h> declares
 * it: what, the stub's name; caller, an address in the overlay (the log
 * names its image). It says so once per name.
 */
extern void _minkar_stub(const char *what, const void *caller);

/*
 * libsystem_trace's os_log with a va_list (exported by libsystem_trace,
 * Libraries/Libsystem/libsystem_trace/log.c; no public header declares it).
 */
extern void os_log_with_args(os_log_t oslog, os_log_type_t type,
    const char *format, va_list args, void *ret_addr);

/* OS_LOG_DEFAULT, which Swift cannot take the address of itself. */
static inline os_log_t
_minkar_os_log_default(void)
{
	return OS_LOG_DEFAULT;
}

#endif /* _MINKAR_OVERLAY_SUPPORT_H_ */
