/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * libdarwin's variant.c asks libtrace whether the base system (the
 * installer's) has storage for the full log. Minkar's libsystem_trace
 * keeps no separate store for it and logs the same everywhere, so the
 * answer is always yes. Hidden: libdarwin's own, not exported.
 */
#include <stdbool.h>

__attribute__((visibility("hidden")))
bool _os_trace_basesystem_storage_available(void);

bool
_os_trace_basesystem_storage_available(void)
{
	return true;
}
