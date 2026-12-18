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
#include <stdbool.h>
#include <stdint.h>
#include <os/log.h>
#include <os/signpost.h>

/*
 * libsystem_trace's noisy stub entry point, as <minkar/stub.h> declares
 * it: what, the stub's name; caller, an address in the overlay (the log
 * names its image). It says so once per name.
 */
extern void _minkar_stub(const char *what, const void *caller);

/*
 * libsystem_trace's os_log with a va_list (exported by libsystem_trace,
 * Libraries/Libsystem/libsystem_trace/log.c; no public header declares it).
 * The log is passed as a pointer and the type as its byte: Swift's API
 * notes for os (in the compiler's resource directory) make os_log_t
 * unavailable to Swift, which names the class OSLog.
 */
extern void os_log_with_args(void *oslog, uint8_t type,
    const char *format, va_list args, void *ret_addr);

/*
 * The calls the os overlay makes with a log. Swift's API notes for os
 * make members of a class OSLog of os_log_create and os_log_type_enabled,
 * and hide the signpost functions, but Minkar's os/log.h declares the log
 * as OS_OBJECT_DECL's protocol, which Swift imports as the class
 * OS_os_log, so those names reach no type: the overlay calls them here,
 * the log as a pointer (+1 from create, +0 otherwise).
 */
static inline void *
_minkar_os_log_default(void)
{
	return (__bridge void *)OS_LOG_DEFAULT;
}

static inline void *
_minkar_os_log_create(const char *subsystem, const char *category)
{
	return (__bridge_retained void *)os_log_create(subsystem, category);
}

static inline bool
_minkar_os_log_type_enabled(void *log, uint8_t type)
{
	return os_log_type_enabled((__bridge os_log_t)log, (os_log_type_t)type);
}

static inline bool
_minkar_os_signpost_enabled(void *log)
{
	return os_signpost_enabled((__bridge os_log_t)log);
}

static inline os_signpost_id_t
_minkar_os_signpost_id_generate(void *log)
{
	return os_signpost_id_generate((__bridge os_log_t)log);
}

static inline os_signpost_id_t
_minkar_os_signpost_id_make_with_pointer(void *log, const void *ptr)
{
	return os_signpost_id_make_with_pointer((__bridge os_log_t)log, ptr);
}

#endif /* _MINKAR_OVERLAY_SUPPORT_H_ */
