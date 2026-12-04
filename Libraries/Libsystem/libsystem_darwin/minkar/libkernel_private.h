/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What libdarwin's variant.c uses of libsystem_kernel without a published
 * header to declare it: _os_xbs_chrooted, which Darwin 25's
 * _libkernel_init.c defines and exports.
 */
#ifndef _MINKAR_LIBKERNEL_PRIVATE_H
#define _MINKAR_LIBKERNEL_PRIVATE_H
#include <stdbool.h>
extern bool _os_xbs_chrooted;
#endif
