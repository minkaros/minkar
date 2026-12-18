/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A network interface (the documentation's nw_interface_t).
 */

#ifndef __NETWORK_INTERFACE_H__
#define __NETWORK_INTERFACE_H__

#include <Network/nw_object.h>

NW_ASSUME_NONNULL_BEGIN
__BEGIN_DECLS

NW_OBJECT_DECL(nw_interface);

/*
 * The kinds of interface. Names: the public documentation of
 * nw_interface_type_t and of each case. Values: dotnet/macios (MIT),
 * commit ad895c1b1871edbed00ad97eb75f3036d1d3d9e4,
 * https://github.com/dotnet/macios/blob/ad895c1b1871edbed00ad97eb75f3036d1d3d9e4/src/Network/NWEnums.cs
 * (SHA-256 52a7c319ab4d12948ba554101a4c1585ba6d7c47918b88cda853486d3c936076),
 * enum NWInterfaceType, the numbers only (Docs/Licensing.md).
 */
typedef enum {
	nw_interface_type_other = 0,
	nw_interface_type_wifi = 1,
	nw_interface_type_cellular = 2,
	nw_interface_type_wired = 3,
	nw_interface_type_loopback = 4,
} nw_interface_type_t;

NW_EXPORT nw_interface_type_t nw_interface_get_type(nw_interface_t interface);
NW_EXPORT const char *nw_interface_get_name(nw_interface_t interface);
NW_EXPORT uint32_t nw_interface_get_index(nw_interface_t interface);

__END_DECLS
NW_ASSUME_NONNULL_END

#endif /* __NETWORK_INTERFACE_H__ */
