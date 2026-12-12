/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Definitions shared by libsystem_info's sources.
 *
 * LIBINFO_EXPORT marks a function or variable that libsystem_info
 * exports to the rest of libSystem and to applications. The library is
 * built without -fvisibility=hidden, so every external symbol is
 * exported anyway; the mark keeps the symbol visible if that changes.
 */

#ifndef _LIBINFO_COMMON_H_
#define _LIBINFO_COMMON_H_

#define LIBINFO_EXPORT __attribute__((visibility("default")))

#endif /* !_LIBINFO_COMMON_H_ */
