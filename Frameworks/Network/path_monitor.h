/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The path monitor (the documentation's nw_path_monitor_t): it calls its
 * update handler on its queue with the current path when it starts and
 * whenever the path changes, and its cancel handler once it is cancelled.
 */

#ifndef __NETWORK_PATH_MONITOR_H__
#define __NETWORK_PATH_MONITOR_H__

#include <Network/nw_object.h>
#include <Network/interface.h>
#include <Network/path.h>

NW_ASSUME_NONNULL_BEGIN
__BEGIN_DECLS

NW_OBJECT_DECL(nw_path_monitor);

typedef void (^nw_path_monitor_update_handler_t)(nw_path_t path);
typedef void (^nw_path_monitor_cancel_handler_t)(void);

NW_EXPORT NW_RETURNS_RETAINED nw_path_monitor_t nw_path_monitor_create(void);
NW_EXPORT NW_RETURNS_RETAINED nw_path_monitor_t
nw_path_monitor_create_with_type(nw_interface_type_t required_interface_type);
NW_EXPORT void nw_path_monitor_prohibit_interface_type(nw_path_monitor_t monitor,
    nw_interface_type_t interface_type);
NW_EXPORT void nw_path_monitor_set_queue(nw_path_monitor_t monitor, dispatch_queue_t queue);
NW_EXPORT void nw_path_monitor_set_update_handler(nw_path_monitor_t monitor,
    nw_path_monitor_update_handler_t _Nullable update_handler);
NW_EXPORT void nw_path_monitor_set_cancel_handler(nw_path_monitor_t monitor,
    nw_path_monitor_cancel_handler_t _Nullable cancel_handler);
NW_EXPORT void nw_path_monitor_start(nw_path_monitor_t monitor);
NW_EXPORT void nw_path_monitor_cancel(nw_path_monitor_t monitor);

__END_DECLS
NW_ASSUME_NONNULL_END

#endif /* __NETWORK_PATH_MONITOR_H__ */
