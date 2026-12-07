/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The version of dyld's PrebuiltLoader layout, which a PrebuiltLoaderSet
 * on disk must match. dyld's own build hashes the layout of its
 * structures with the vendor's internal SDK; Minkar has no prebuilt
 * loaders (they only come from a shared cache, and it has none), so any
 * constant will do while dyld and a future cache builder agree on it.
 */
#define PREBUILTLOADER_VERSION 0x4d4b0001
