/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A network path: whether the system can reach the network and through
 * which interfaces (the documentation's nw_path_t).
 */

#ifndef __NETWORK_PATH_H__
#define __NETWORK_PATH_H__

#include <Network/nw_object.h>
#include <Network/interface.h>

NW_ASSUME_NONNULL_BEGIN
__BEGIN_DECLS

NW_OBJECT_DECL(nw_path);

/*
 * A path's status. Names: the public documentation of nw_path_status_t
 * and of each case. Values: dotnet/macios (MIT), commit
 * ad895c1b1871edbed00ad97eb75f3036d1d3d9e4,
 * https://github.com/dotnet/macios/blob/ad895c1b1871edbed00ad97eb75f3036d1d3d9e4/src/Network/NWEnums.cs
 * (SHA-256 52a7c319ab4d12948ba554101a4c1585ba6d7c47918b88cda853486d3c936076),
 * enum NWPathStatus, the numbers only (Docs/Licensing.md).
 */
typedef enum {
	nw_path_status_invalid = 0,
	nw_path_status_satisfied = 1,
	nw_path_status_unsatisfied = 2,
	nw_path_status_satisfiable = 3,
} nw_path_status_t;

NW_EXPORT nw_path_status_t nw_path_get_status(nw_path_t path);
NW_EXPORT bool nw_path_uses_interface_type(nw_path_t path, nw_interface_type_t interface_type);

typedef bool (^nw_path_enumerate_interfaces_block_t)(nw_interface_t interface);
NW_EXPORT void nw_path_enumerate_interfaces(nw_path_t path,
    NW_NOESCAPE nw_path_enumerate_interfaces_block_t enumerate_block);

NW_EXPORT bool nw_path_is_expensive(nw_path_t path);
NW_EXPORT bool nw_path_is_constrained(nw_path_t path);
NW_EXPORT bool nw_path_has_ipv4(nw_path_t path);
NW_EXPORT bool nw_path_has_ipv6(nw_path_t path);
NW_EXPORT bool nw_path_has_dns(nw_path_t path);
NW_EXPORT bool nw_path_is_equal(nw_path_t path, nw_path_t other_path);

__END_DECLS
NW_ASSUME_NONNULL_END

#endif /* __NETWORK_PATH_H__ */
