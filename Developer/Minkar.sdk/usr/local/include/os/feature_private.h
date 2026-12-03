/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Feature flags, as Darwin 25's libmalloc, objc4, Libinfo and Libsystem
 * ask for them: os_feature_enabled(domain, feature) and
 * os_feature_enabled_simple(domain, feature, default). Minkar has no
 * feature-flag store, so every flag has its default: false for the first,
 * the given default for the second. The arguments are bare names, as the
 * callers write them.
 */
#ifndef _OS_FEATURE_PRIVATE_H_
#define _OS_FEATURE_PRIVATE_H_

#include <stdbool.h>

#define os_feature_enabled(domain, feature) ((void)0, false)
#define os_feature_enabled_simple(domain, feature, default_value) \
	((void)0, (bool)(default_value))

#endif /* _OS_FEATURE_PRIVATE_H_ */
