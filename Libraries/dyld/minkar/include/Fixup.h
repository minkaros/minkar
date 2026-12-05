/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * dyld-1378's libdyld/utils.cpp includes "Fixup.h", a header its
 * published sources do not have: mach_o/Fixups.h declares what it uses
 * (mach_o::Fixup).
 */
#include "Fixups.h"
